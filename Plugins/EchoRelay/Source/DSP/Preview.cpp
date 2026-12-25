#include "Preview.h"
#include <stdexcept>
namespace fd::demo {
namespace {
constexpr std::uint64_t playingBit=std::uint64_t(1)<<63;
inline double safeTempo(double bpm) noexcept {
    return std::isfinite(bpm)?std::clamp(bpm,20.,400.):defaultBpm;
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


std::uint64_t Plan::length() const {
    return audio?audio->frames.size()+std::uint64_t(tail&&!bypass&&values[Mix]>0?std::round(audio->sampleRate*std::clamp(std::isfinite(extraSeconds)?extraSeconds:0.,0.,90.)):0):0;
}
Key::Key(Audio side,bool sync):sample(std::move(side)),follow(sync) {}
Frame Key::at(std::uint64_t frame,double bpm,double sr) const noexcept {
    if (!hasKey || !sample || sample->frames.empty()) return {};
    double at=frame*sample->sampleRate/sr;
    if (follow) at*=bpm/safeTempo(sample->tempo);
    double pos=std::fmod(at,double(sample->frames.size()));
    auto i=std::size_t(pos),j=i+1<sample->frames.size()?i+1:0;
    return sample->frames[i]+(sample->frames[j]-sample->frames[i])*float(pos-i);
}
Playback::Playback(const Plan& p):clip(p.audio),key(p.key,p.follow) {
    if (!clip || clip->frames.empty()) throw std::invalid_argument("No audio loaded");
    tempo=safeTempo(p.bpm);
    params.store(p.values); params.bypass=p.bypass;
    effect.prepare(clip->sampleRate);
    step=float(1./(.004*clip->sampleRate));
}
bool Playback::command(Action what,std::uint64_t pos) noexcept {
    unsigned next=(write.load(std::memory_order_relaxed)+1)%pending.size();
    if (next==read.load(std::memory_order_acquire)) return false;
    pending[write.load(std::memory_order_relaxed)]={what,pos};
    write.store(next,std::memory_order_release);
    return true;
}
Playhead Playback::position() const noexcept {
    auto value=bits.load(std::memory_order_relaxed);
    return {value&~playingBit,bool(value&playingBit)};
}
Snapshot Playback::snapshot() const {return {params.read(),params.bypass.load(),effect.meters()};}
void Playback::receive() noexcept {
    auto r=read.load(std::memory_order_relaxed);
    unsigned end=write.load(std::memory_order_acquire);
    while (r!=end) {
        auto change=pending[r]; r=(r+1)%pending.size();
        fade=1; from=last;
        switch (change.what) {
            case play: running=true; break;
            case pause: running=false; break;
            case stop: running=false; cursor=0; effect.reset(); break;
            case seek: cursor=std::min<std::uint64_t>(change.cursor,clip->frames.size()-1); effect.reset(); break;
        }
    }
    read.store(r,std::memory_order_release);
}
void Playback::render(float* l,float* r,int n) noexcept {
    NoDenormals guard;
    receive();
    auto controls=params.read();
    double bpm=safeTempo(tempo.load()),beats=bpm/(60*clip->sampleRate);
    bool pass=params.bypass.load();
    if (running) effect.begin({bpm,beats*cursor,bool(key.sample)});
    for (int i=0;i<n;++i) {
        Frame out{};
        if (running) {
            out=effect.tick(clip->frames[cursor],controls,pass,key.at(cursor,bpm,clip->sampleRate));
            if (++cursor==clip->frames.size()) {
                cursor=0;
                effect.begin({bpm,0,bool(key.sample)});
            }
        }
        if (fade>0) {
            out=out+(from-out)*fade;
            fade=std::max(0.f,fade-step);
        }
        last=out;
        l[i]=std::clamp(out.l,-1.f,1.f); r[i]=std::clamp(out.r,-1.f,1.f);
    }
    if (running) effect.finish();
    bits.store(cursor|(running?playingBit:0),std::memory_order_release);
}
Bounce::Bounce(const Plan& plan):p(plan),key(p.key,p.follow) {
    sanitize(p.values);
    p.bpm=safeTempo(p.bpm);
    effect.prepare(p.audio->sampleRate);
    start=latencyFor(p.audio->sampleRate);
    total=p.length()+start;
}
int Bounce::read(float* l,float* r,int capacity) noexcept {
    if (cursor>=total || capacity<=0) return 0;
    NoDenormals guard;
    int done=0;
    double sr=p.audio->sampleRate;
    effect.begin({p.bpm,cursor*p.bpm/(60*sr),bool(key.sample)});
    while (done<capacity && cursor<total) {
        auto x=cursor<p.audio->frames.size()?p.audio->frames[cursor]:Frame{};
        auto output=effect.tick(x,p.values,p.bypass,key.at(cursor,p.bpm,sr));
        if (p.tail && !p.bypass && p.values[Mix]>0 && cursor>=start+p.audio->frames.size()) {
            const auto n=std::min<double>(sr*.045,total-start-p.audio->frames.size());
            float t=clamp01((total-cursor-1)/std::max(1.,n));
            output=output*(t*t*(3.f-2.f*t));
        }
        if (cursor>=start) { l[done]=output.l; r[done]=output.r; ++done; }
        ++cursor;
    }
    effect.finish();
    return done;
}
} // namespace fd::demo
