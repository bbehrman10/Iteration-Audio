#include "Engine.h"
#include "Space.h"
namespace fd {
Section clampTo(Section r,std::size_t n) {
    if (!n) return {};
    r.first=std::min(r.first,n-1);
    r.last=std::clamp(r.last,r.first+1,n);
    return r;
}
Section onset(const Clip& clip) {
    if (clip.frames.empty()) return {};
    float peak=.000001f;
    for (auto x:clip.frames) peak=std::max(peak,x.peak());
    std::size_t start=0,n=clip.frames.size();
    while (start<n && clip.frames[start].peak()<peak*.018f) ++start;
    start-=std::min(start,std::size_t(.002*clip.sampleRate));
    auto size=std::size_t(std::round(.72*clip.sampleRate));
    return clampTo({start,std::min(start+size,n)},n);
}
double duration(const State& s,double hostBpm) {
    double bpm=s[Clock] && hostBpm>0 && std::isfinite(hostBpm)?hostBpm:s[BPM];
    int grid=int(s[Division]);
    return grid?60.*beats[grid]/std::clamp(bpm,40.,300.):s[Time];
}
Audio crop(Audio source,Section r) {
    if (!source || source->frames.empty()) return {};
    r=clampTo(r,source->frames.size());
    auto clip=std::make_shared<Clip>();
    clip->tempo=source->tempo; clip->sampleRate=source->sampleRate;
    clip->frames.assign(source->frames.begin()+r.first,source->frames.begin()+r.last);
    clip->scan();
    return clip;
}
namespace {
// Static pitch offset on the exciter. A short sinc kernel suppresses aliasing
// for pitched-up transients. The dry clip stays at its original pitch.
struct Resampler {
    float coefficients[128][24]{};
    explicit Resampler(double speed) {
        double cut=.94/std::max(1.,speed);
        for (unsigned j=0;j<128;++j) {
            double sum=0;
            for (int k=0;k<24;++k) {
                double t=k-11-j/128.;
                double a=t*std::numbers::pi;
                double window=.42+.5*std::cos(a/12)+.08*std::cos(a/6);
                auto c=t?std::sin(cut*a)/a:cut;
                coefficients[j][k]=float(c*window); sum+=c*window;
            }
            for (auto& x:coefficients[j]) x/=sum;
        }
    }
    Frame sample(const Frame* x,std::int64_t n,double at) const {
        auto ix=std::int64_t(at);
        int phase=std::clamp(int((at-ix)*128),0,127); Frame result{};
        for (int k=0;k<24;++k) {
            auto j=ix+k-11;
            if (j>=0 && j<n) result=result+x[j]*coefficients[phase][k];
        }
        return result;
    }
};
}
Result generate(Audio source,Section range,const State& values,double bpm,const std::function<bool()>& cancel) {
    if (!source || source->frames.empty()) return {};
    NoDenormals guard;
    auto s=values; sanitize(s);
    range=clampTo(range,source->frames.size());
    double sr=source->sampleRate;
    auto seconds=duration(s,bpm);
    int frames=int(std::round(seconds*sr));
    int gap=std::min(int(std::round(s[Gap]*.001*sr)),int(frames*.75));
    int size=frames-gap;
    auto wet=std::make_shared<Clip>();
    wet->frames.resize(frames);
    wet->sampleRate=sr;
    wet->tempo=s[Clock] && bpm>0?bpm:s[BPM];
    // Feed the selected source backwards through a stereo, modulated eight-line
    // hall. Keep only what the room does AFTER the backwards source has ended.
    // Reversing that tail gives a true pre-echo with no dry transient in it.
    network::Hall room;
    room.prepare(float(sr));
    float tone=s[Tone]*.01f,amount=s[Decay]*.01f;
    float reflect=.26f+float(size/sr)*(.72f+3.58f*amount);
    room.set(reflect,3700*std::exp2(1.37f*tone+.71f),.38f+.43f*amount);
    network::OnePole roll,hp,air;
    network::Diffuser d1,d2;
    d1.prepare(float(sr),2.33f,3.23f); d2.prepare(float(sr),5.13f,7.67f);
    auto low=network::pole(8900*std::exp2(1.84f*tone),sr);
    auto high=network::pole(100*std::exp2(tone),sr);
    auto mid=network::pole(860,sr);
    double speed=std::exp2(s[Pitch]/12.);
    auto* sourceStart=source->frames.data()+range.first;
    int sourceCount=int(std::min(range.size(),std::size_t(15*sr)));
    int reversed=int(std::ceil(sourceCount/speed));
    float rise=s[Rise]*.01f;
    Resampler resampler(speed);
    float peak=0;
    int startFade=std::max(2,int(std::min(.045*sr,.18*size)));
    int endFade=std::max(2,int(std::min(.0035*sr,.05*size)));
    int launchFade=std::min(int(.008*sr),reversed/5);
    for (int i=-reversed;i<size;++i) {
        if ((i&4095)==0 && cancel && cancel()) return {};
        Frame input{};
        if (i<0) {
            double position=std::min(sourceCount-1.,(-i-1)*speed);
            input=s[Pitch]==0?sourceStart[-i-1]:resampler.sample(sourceStart,sourceCount,position);
            if (launchFade && i+reversed<launchFade) input=input*(float(i+reversed)/launchFade);
            input=finite(input);
        }
        Frame excitement=hp.high(input,high);
        Frame result=room.tick(excitement);
        result=d2.tick(d1.tick(result,-.58f),.59f);
        Frame body=air.low(result,mid);
        result=roll.low(body*(1-tone*.39f)+(result-body)*(1+tone*.69f),low);
        if (i<0) continue;
        int j=size-1-i;
        double u=double(j)/size;
        // Tune the approach independently from room decay, with cosine edges
        // and an optional gap included in the musical length.
        float gain=float(std::pow(u,.08+2.9*rise*rise));
        auto soft=[](double t){return float(.5-.5*std::cos(std::numbers::pi*t));};
        if (j<startFade) gain*=soft(double(j)/startFade);
        if (i<endFade) gain*=soft(double(i)/endFade);
        auto y=finite(result.width(s[Width]*.01f)*gain);
        peak=std::max(peak,y.peak());
        wet->frames[j]=y;
    }
    float target=dbGain(s[Output]);
    float scale=peak>1.e-8f?target/peak:0;
    peak=0;
    for (auto& x:wet->frames) { x=x*scale; peak=std::max(peak,x.peak()); }
    wet->scan();
    auto full=std::make_shared<Clip>();
    full->sampleRate=sr; full->tempo=wet->tempo;
    full->frames.reserve(wet->frames.size()+range.size());
    full->frames.insert(full->frames.end(),wet->frames.begin(),wet->frames.end());
    full->frames.insert(full->frames.end(),source->frames.begin()+range.first,source->frames.begin()+range.last);
    full->scan();
    return {wet,full,peak,frames/sr};
}
void Recorder::prepare(double rate) {
    std::lock_guard<std::mutex> lock(swapLock);
    sr=std::clamp(rate,8000.,384000.);
    take=std::make_shared<Take>(sr);
    reset();
}
std::shared_ptr<Recorder::Take> Recorder::current() const {
    std::lock_guard<std::mutex> lock(swapLock);
    return take;
}
void Recorder::reset() noexcept {
    consumed=issued.load(); position=0; sounding=false;
}
void Recorder::start() {
    auto next=epoch.fetch_add(1)+1;
    arm=next;
}
void Recorder::cancel() noexcept { arm=0; }
double Recorder::seconds() const {
    auto t=current(); auto id=arm.load();
    return t && id && t->serial==id?t->ready.load()/t->rate:0.;
}
bool Recorder::full() const {
    auto t=current(); auto id=arm.load();
    return t && id && t->serial==id && t->ready.load()==t->samples.size();
}
Audio Recorder::finish() {
    auto t=current();
    auto id=arm.exchange(0);
    if (!t || !id || t->serial!=id) return {};
    auto n=t->ready.load(std::memory_order_acquire);
    if (!n) return {};
    auto clip=std::make_shared<Clip>();
    clip->sampleRate=t->rate;
    clip->tempo=tempo.load()>0?tempo.load():120;
    clip->frames.assign(t->samples.begin(),t->samples.begin()+n);
    clip->scan();
    return clip;
}
bool Recorder::preview(Audio audio) {
    auto j=issued.load(std::memory_order_relaxed);
    if (j-consumed.load(std::memory_order_acquire)>=pending.size()-1) return false;
    auto& msg=pending[j%pending.size()];
    msg.clip=std::move(audio);
    issued.store(j+1,std::memory_order_release);
    return true;
}
bool Recorder::tick(Frame input,Frame& out,bool bypass) noexcept {
    auto recording=arm.load(std::memory_order_relaxed);
    if (recording && take && !bypass) {
        auto& t=*take;
        if (t.serial.load(std::memory_order_relaxed)!=recording) {
            t.cursor=0; t.found=false; t.ready=0; t.serial=recording;
        }
        t.found|=input.peak()>.00008f;
        if (t.found && t.cursor<t.samples.size()) {
            t.samples[t.cursor++]=finite(input);
            t.ready.store(t.cursor,std::memory_order_release);
        }
    }
    auto commands=issued.load(std::memory_order_acquire);
    if (commands!=consumed.load(std::memory_order_relaxed)) {
        playing=(commands-1)%pending.size(); position=0;
        auto& msg=pending[playing];
        msg.step=msg.clip?msg.clip->sampleRate/sr:1.;
        sounding=msg.clip && !msg.clip->frames.empty();
        consumed.store(commands,std::memory_order_release);
    }
    if (!sounding.load(std::memory_order_relaxed) || bypass) return false;
    auto& msg=pending[playing]; auto& a=msg.clip->frames;
    std::size_t i=std::size_t(position),j=i+1<a.size()?i+1:i;
    out=a[i]+(a[j]-a[i])*float(position-i);
    position+=msg.step;
    if (position>=a.size()) sounding=false;
    return true;
}
} // namespace fd
