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
    while (start<n && clip.frames[start].peak()<peak*.034f) ++start;
    if (start==n) start=0;
    start-=std::min(start,std::size_t(.0006*clip.sampleRate));
    auto size=std::size_t(std::round(.425*clip.sampleRate));
    return clampTo({start,std::min(start+size,n)},n);
}
double duration(const State& s,double) {return .001*s[Length];}
Audio crop(Audio source,Section r) {
    if (!source || source->frames.empty()) return {};
    r=clampTo(r,source->frames.size());
    auto clip=std::make_shared<Clip>();
    clip->tempo=source->tempo; clip->sampleRate=source->sampleRate;
    clip->frames.assign(source->frames.begin()+r.first,source->frames.begin()+r.last);
    clip->scan();
    return clip;
}
Audio starter() {
    static const Audio original=[] {
    // An original short drum voice for auditioning the editor before import.
    auto raw=std::make_shared<Clip>();
    raw->sampleRate=48000; raw->tempo=120;
    raw->frames.resize(23520);
    double phase=0;
    for (size_t i=0;i<raw->frames.size();++i) {
        double t=i/raw->sampleRate;
        phase+=2.*std::numbers::pi*(hz(29)+231*std::exp(-t/.012)+1130*std::exp(-t/.0017))/raw->sampleRate;
        double body=.72*std::sin(phase)*std::exp(-8.3*t);
        double knock=(.28*std::sin(3*phase)+.11*std::sin(6*phase))*std::exp(-239*t);
        float x=float((body+knock)*std::min(1.,11000*t)*clamp01((.487-t)*25));
        raw->frames[i]={x,x};
    }
    raw->scan(); return raw;
    }();
    return original;
}
Estimate estimate(const Clip& clip,Section selection) {
    // Normalized autocorrelation of the decaying body. Avoid measuring the
    // first pitch dive, the click and the silence after a very short kick.
    const double fs=clip.sampleRate;
    auto range=clampTo(selection,clip.frames.size());
    if (range.size()<.075*fs) return {};
    int hop=std::max(1,int(std::round(fs/3100.)));
    double rate=fs/hop;
    int n=int(std::min<double>(range.size(),.36*fs))/hop;
    std::vector<double> y(n);
    float z1=0,z2=0,dc=0;
    float k=network::pole(198.f,float(fs)),hp=network::pole(19,float(fs));
    float peak=0;
    for (int i=0;i<n;++i) {
        for (int j=0;j<hop;++j) {
            float v=std::clamp(clip.frames[range.first+i*hop+j].mono(),-4.f,4.f);
            z1+=k*(v-z1); z2+=k*(z1-z2); dc+=hp*(z2-dc);
        }
        y[i]=z2-dc; peak=std::max(peak,std::abs(z2-dc));
    }
    if (peak<.00009f) return {};
    int last=n;
    while (last>0 && std::abs(y[last-1])<peak*.035) --last;
    if (last<rate*.074) return {};
    int first=int(std::min(.092*rate,.38*last));
    int from=int(std::floor(rate/139.)),to=std::min(int(rate/26.),int((last-first)*.44));
    if (to<=from+2) return {};
    std::vector<double> corr(to+2);
    for (int lag=from-1;lag<=to+1;++lag) {
        double xx=0,yy=0,xy=0;
        for (int i=first;i<last-lag;++i) {
            double a=y[i],b=y[i+lag];
            xx+=a*a; yy+=b*b; xy+=a*b;
        }
        corr[lag]=xy/std::sqrt(std::max(1.e-26,xx*yy));
    }
    int best=0; double top=0;
    for (int i=from;i<=to;++i) {
        if (corr[i]<corr[i-1] || corr[i]<corr[i+1]) continue;
        double score=corr[i]-.065*i/to;
        // Favor the first strong peak over a multiple of the same period.
        if (top<score-.021) {top=score; best=i;}
    }
    if (!best || corr[best]<.52) return {};
    double l=corr[best-1],r=corr[best+1],center=corr[best];
    double offset=std::clamp(.5*(r-l)/std::max(1.e-10,2*center-r-l),-.5,.5);
    double freq=rate/(best+offset);
    if (freq<hz(20.5) || freq>hz(48.5)) return {};
    float support=clamp01((last-first)/(4.*best));
    return {freq,clamp01(center*support)};
}

Result generate(Audio source,Section range,const State& values,double bpm,const std::function<bool()>& cancel) {
    if (!source || source->frames.empty()) return {};
    NoDenormals guard;
    State s=values; sanitize(s);
    range=clampTo(range,source->frames.size());
    const double sr=source->sampleRate;
    if (!(sr>=8000 && sr<=384000)) return {};
    const int frames=int(std::round(duration(s,bpm)*sr));
    auto result=std::make_shared<Clip>();
    result->frames.resize(frames);
    result->sampleRate=sr;
    result->tempo=s[Clock] && bpm>0?std::clamp(bpm,40.,300.):s[BPM];
    const int positive=int(std::round(s[Nudge]*.001*sr));
    const int startClick=std::max(0,-positive),startBody=std::max(0,positive);
    const int clickCount=std::min({int(range.size()),frames-startClick,int(std::round(s[Trim]*.001*sr))});
    auto smooth=[](double x){auto y=clamp01(x);return y*y*(3-2*y);};
    const auto hp=network::Coeff::make(s[FilterHz],.7071f,float(sr));
    network::SVF clean;
    float sourcePeak=0;
    for (int i=0;i<clickCount;++i) {
        Frame input=finite(source->frames[range.first+i]);
        input={std::clamp(input.l,-8.f,8.f),std::clamp(input.r,-8.f,8.f)};
        float edge=smooth((clickCount-1.-i)/std::max(1.,clickCount*.34))*smooth(i/(.00011*sr));
        Frame band=clean.high(input,hp)*edge;
        sourcePeak=std::max(sourcePeak,band.peak());
        result->frames[startClick+i]=band;
    }
    const float cg=(s[Layer]==2?0:s[Click])*.01f*(s[Flip]?-1:1)/std::max(.025f,sourcePeak);
    const float bg=(s[Layer]==1?0:s[Body])*.01f;
    const double root=fundamental(s),sweep=std::min(sr*.001*s[Sweep],double(frames-startBody));
    const double drive=1+4.8*s[Drive]*s[Drive]*.0001;
    const double harmonics=s[Shape]*.01;
    const double driveWet=std::min(1.,s[Drive]*.016);
    double phase=0;
    float peak=0;
    // Integrate frequency at four substeps. The second and third partials
    // fade out faster than the fundamental to keep the tail centered.
    for (int i=0;i<frames;++i) {
        if (!(i&2047) && cancel && cancel()) return {};
        Frame sample=result->frames[i]*cg;
        double oscillator=0;
        if (i>=startBody && bg>0) {
            double t=double(i-startBody);
            for(int q=0;q<4;++q) {
                double pos=t+(q+.5)*.25;
                double bend=curve(s,1,pos/sweep);
                double hz=std::min(.42*sr,root*std::exp2(bend*s[PitchDrop]/12));
                phase+=2*std::numbers::pi*hz/(sr*4.);
                double env=curve(s,0,pos/(frames-startBody));
                double edge=smooth(pos/(.00038*sr));
                double partials=harmonics*std::exp(-pos/(.058*sr));
                double y=std::sin(phase);
                if (hz<.15*sr) y+=partials*(.52*std::sin(2*phase)+.26*std::sin(3*phase));
                oscillator+=env*edge*(y+driveWet*(std::tanh(y*drive)-y));
            }
        }
        float value=float(oscillator*.25)*bg;
        auto blend=sample+Frame{value,value};
        float release=smooth((frames-1.-i)/(.005*sr))*smooth(i/(.00009*sr));
        result->frames[i]=finite(blend*release);
        peak=std::max(peak,result->frames[i].peak());
    }
    const float target=dbGain(s[Output]);
    const float scale=peak>1.e-7?target/peak:0;
    peak=0;
    for (auto& x:result->frames) { x=x*scale; peak=std::max(peak,x.peak()); }
    result->scan();
    auto input=estimate(*source,range);
    return {result,input.hz,input.confidence,peak,frames/sr};
}
Audio previewFour(Audio source,double bpm) {
    if (!source || source->frames.empty()) return {};
    double sr=source->sampleRate,step=sr*60./std::clamp(std::isfinite(bpm)?bpm:120.,40.,300.);
    auto out=std::make_shared<Clip>();
    out->tempo=bpm; out->sampleRate=sr;
    out->frames.resize(std::size_t(std::round(step*3.))+source->frames.size());
    for (int j=0;j<4;++j) {
        auto start=std::size_t(std::round(j*step));
        for (std::size_t i=0;i<source->frames.size();++i)
            out->frames[start+i]=out->frames[start+i]+source->frames[i];
    }
    float peak=0;
    for (auto x:out->frames) peak=std::max(peak,x.peak());
    if (peak>.94f) for (auto& x:out->frames) x=x*(.94f/peak);
    return out;
}
void Recorder::remember(Audio src,Section range,bool publish) {
    std::lock_guard<std::mutex> lock(storeLock);
    saved.source=std::move(src); saved.range=range;
    if (publish) {++saved.revision; revision.store(saved.revision,std::memory_order_release);}
}
Recorder::Saved Recorder::recall() const {
    std::lock_guard<std::mutex> lock(storeLock);
    return saved;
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
