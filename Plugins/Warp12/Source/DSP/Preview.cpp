#include "Preview.h"
#include <stdexcept>
namespace warp::demo {
namespace {
constexpr std::uint64_t playingBit=std::uint64_t(1)<<63;
constexpr std::uint64_t autoBit=std::uint64_t(1)<<62;
constexpr std::uint64_t dropBit=std::uint64_t(1)<<61;
inline double safeTempo(double bpm) noexcept {
    return std::isfinite(bpm)?std::clamp(bpm,20.,400.):defaultBpm;
}
std::uint64_t duration(double rate,double bpm,int bars) noexcept {
    return std::uint64_t(std::llround(rate*(240.*bars)/safeTempo(bpm)));
}
}
void Clip::scan() {
    peaks.fill(0);
    float peak=.001f;
    for (std::size_t i=0;i<frames.size();++i) {
        auto& f=frames[i];
        if (!std::isfinite(f.l)) f.l=0;
        if (!std::isfinite(f.r)) f.r=0;
        auto& bin=peaks[i*peaks.size()/frames.size()];
        bin=std::max({bin,std::abs(f.l),std::abs(f.r)});
        peak=std::max(peak,bin);
    }
    for (auto& v:peaks) v=std::sqrt(v/peak);
}

double Clip::estimateTempo() const {
    // Use a short onset envelope to rank periodicities, giving a bonus to
    // exact whole-bar loop lengths. Never changes playback speed or duration.
    const int hop=std::max(1,int(std::round(sampleRate/250.)));
    const double hz=sampleRate/hop;
    const int size=int(std::min(frames.size()/hop,std::size_t(hz*45.)));
    if (size<int(hz*1.35)) return defaultBpm;
    std::vector<float> env(size);
    float prev=0,bass=0,prior=0;
    double sum=0;
    const float low=float(1.-std::exp(-820/sampleRate));
    for (int i=0;i<size;++i) {
        float e=0,b=0;
        for (int j=0;j<hop;++j) {
            auto sample=frames[i*hop+j];
            float center=(sample.l+sample.r)*.5f;
            bass+=low*(center-bass);
            e+=sample.power(); b+=bass*bass;
        }
        float val=std::sqrt(e/hop), sub=std::sqrt(b/hop);
        env[i]=std::max(0.f,val-prev)+.82f*std::max(0.f,sub-prior);
        sum+=env[i]; prev=.58f*prev+.42f*val; prior=sub;
    }
    if (sum<.0001) return defaultBpm;
    for (auto& v:env) v-=float(sum/size);
    int maxLag=std::min(size-1,int(std::ceil(hz*4.1)));
    std::vector<double> corr(maxLag+2);
    for (int lag=0;lag<=maxLag;++lag) {
        double v=0;
        for (int i=lag;i<size;++i) v+=env[i]*env[i-lag];
        corr[lag]=v;
    }
    if (corr[0]<1e-7) return defaultBpm;
    auto at=[&](double lag) {
        int i=int(std::round(lag));
        double best=0;
        for (int j=std::max(0,i-2);j<=std::min(maxLag,i+2);++j)
            best=std::max(best,corr[j]*(1-.11*std::abs(lag-j))/corr[0]);
        return best;
    };
    double best=0, answer=defaultBpm;
    const double seconds=frames.size()/sampleRate;
    for (int k=650;k<=2100;++k) {
        double bpm=k/10., lag=60.*hz/bpm;
        double score=at(lag)+.76*at(2*lag)+.4*at(3*lag)+.71*at(4*lag)+.17*at(.5*lag);
        double bars=seconds*bpm/240.;
        const int n=int(std::round(bars));
        bool evenBars=n>0 && (n&(n-1))==0;
        if (evenBars && seconds<70)
            score+=.31*std::max(0.,1.-std::abs(bars-n)*70.);
        if (bpm<94 || bpm>186) score*=.9;
        if (score>best) { best=score; answer=bpm; }
    }
    if (best<.13) return defaultBpm;
    double bars=seconds*answer/240.;
    if (seconds<70 && std::abs(std::round(bars)-bars)<.025)
        answer=240.*std::round(bars)/seconds;
    return std::round(answer*10.)/10.;
}

std::uint64_t Plan::barFrames(int n) const { return duration(audio->sampleRate,bpm,n); }
bool Plan::fits() const {
    return audio && cue<audio->frames.size() && riseFrames()<=audio->frames.size()-cue;
}
std::uint64_t Plan::length() const {
    if (kind==wholeFile) return audio->frames.size();
    if (kind==fixed) return audio->frames.size()-std::min<std::uint64_t>(cue,audio->frames.size()-1);
    return barFrames(std::clamp(bars,1,32)+(kind==buildAndDrop));
}

Playback::Playback(Audio source):clip(std::move(source)) {
    if (!clip || clip->frames.empty() || !(clip->sampleRate>=8000 && clip->sampleRate<=768000))
        throw std::invalid_argument("Unsupported audio source");
    effect.prepare(clip->sampleRate);
    tempo=safeTempo(clip->tempo);
    increment=float(1./(.004*clip->sampleRate));
}
bool Playback::command(Action what,std::uint64_t cue,int bars) noexcept {
    auto w=write.load(std::memory_order_relaxed);
    if (w-read.load(std::memory_order_acquire)>=pending.size()) return false;
    pending[w%pending.size()]={what,std::min<std::uint64_t>(cue,clip->frames.size()-1),
                              std::clamp(bars,1,32),safeTempo(tempo.load())};
    write.store(w+1,std::memory_order_release);
    return true;
}
void Playback::setAmount(float v) noexcept {
    manual.store(unit(v));
    if (positionBits.load()&autoBit) command(takeOver);
}
Position Playback::position() const noexcept {
    auto bits=positionBits.load(std::memory_order_acquire);
    return {bits&(dropBit-1),bool(bits&playingBit),bool(bits&autoBit),bool(bits&dropBit),
            bits&autoBit?automation.load():manual.load()};
}
Display Playback::display() const noexcept {
    auto d=effect.meters().read();
    if (!(positionBits.load()&autoBit)) d.bpm=float(tempo.load());
    d.sync=true;
    return d;
}
void Playback::receive() noexcept {
    auto r=read.load(std::memory_order_relaxed);
    auto limit=write.load(std::memory_order_acquire);
    while (r!=limit) {
        auto c=pending[r++%pending.size()];
        switch (c.what) {
            case play: running=true; break;
            case pause: running=false; break;
            case stop:
            case rewind:
            case seek:
            case launch:
                if (running) { fadeFrom=last; fade=0; }
                if (c.what==stop) running=false;
                autoBuild=c.what==launch;
                returnToCue=false;
                origin=c.cue;
                cursor=origin;
                elapsed=0;
                effect.reset();
                if (autoBuild) {
                    manual.store(0);
                    buildTempo=c.bpm;
                    dropAt=duration(clip->sampleRate,c.bpm,c.bars);
                    endAt=duration(clip->sampleRate,c.bpm,c.bars+1);
                    running=true;
                }
                break;
            case drop:
                manual.store(0);
                autoBuild=false;
                break;
            case takeOver: autoBuild=false; break;
        }
    }
    read.store(r,std::memory_order_release);
}
void Playback::render(float* l,float* r,int count,bool audition) noexcept {
    QuietFloats noSubnormals;
    receive();
    const double bpm=autoBuild?buildTempo:safeTempo(tempo.load());
    Settings settings{manual.load(),modeIndex(program.load()),bypass.load()};
    if (running) effect.begin(bpm,double(elapsed)*bpm/(60.*clip->sampleRate));
    for (int i=0;i<count;++i) {
        Frame y{};
        if (running) {
            if (autoBuild) {
                settings.amount=elapsed<dropAt?float(double(elapsed)/std::max(1.,double(dropAt)-1)):0;
            }
            y=effect.tick(clip->frames[cursor],settings);
            if (++cursor==clip->frames.size()) cursor=0;
            ++elapsed;
            if (autoBuild && elapsed>=endAt) {
                running=false;
                returnToCue=true;
                autoBuild=false;
            }
        }
        if (audition) {
            if (running) {
                fade=std::min(1.f,fade+increment);
                last=y*fade+fadeFrom*(1-fade);
                if (fade>=1) fadeFrom={};
                y=last;
            } else {
                if (fade>0) {
                    fade=std::max(0.f,fade-increment);
                    y=last*fade;
                }
                if (!fade) { last={}; fadeFrom={}; }
            }
        }
        l[i]=y.l; r[i]=y.r;
    }
    if (returnToCue) { cursor=origin; elapsed=0; returnToCue=false; effect.reset(); }
    if (running) effect.end();
    automation.store(settings.amount,std::memory_order_relaxed);
    positionBits.store(cursor|(running?playingBit:0)|(autoBuild?autoBit:0)|
        (autoBuild && elapsed>=dropAt?dropBit:0),std::memory_order_release);
}

Bounce::Bounce(const Plan& plan):session(plan.audio),total(plan.length()),remaining(total) {
    end=total;
    if (plan.kind==Plan::wholeFile) {
        if (!plan.fits()) throw std::invalid_argument("Build exceeds the length of the source");
        start=plan.cue;
        end=start+plan.riseFrames();
    }
    session.program=modeIndex(plan.preset.program);
    session.tempo=safeTempo(plan.bpm);
    session.bypass=plan.preset.mutedFX;
    if (plan.kind==Plan::fixed) {
        session.setAmount(plan.preset.amount);
        session.command(Playback::seek,plan.cue);
        session.command(Playback::play);
    } else session.command(Playback::launch,plan.cue,plan.bars);
}
int Bounce::read(float* l,float* r,int capacity) noexcept {
    auto n=int(std::min<std::uint64_t>(std::max(0,capacity),remaining));
    if (!n) return 0;
    // Whole-track exports must preserve the surrounding audio even when the
    // cue and the drop both fall in the middle of a single render buffer.
    auto offset=total-remaining;
    auto index=[&](std::uint64_t at) { return int(std::clamp(at,offset,offset+n)-offset); };
    auto dry=[&](int from,int until) {
        for (int i=from;i<until;++i) {
            auto sample=session.clip->frames[offset+i];
            l[i]=sample.l; r[i]=sample.r;
        }
    };
    int a=index(start),b=index(end);
    dry(0,a);
    if (b>a) session.render(l+a,r+a,b-a,false);
    dry(b,n);
    remaining-=n;
    return n;
}
} // namespace warp::demo
