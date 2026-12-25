#pragma once
#include "Settings.h"
#include "Space.h"
namespace fd {
// Time and pitch are independent. Each grain reads a slice of the recorded
// stereo signal with an interpolated, speed-dependent bandlimit.
class History {
    static constexpr int taps=16,phases=64,banks=13;
    float tables[banks][phases][taps]{};
    std::vector<Frame> data;
    int head=0,valid=0,length=0;
public:
    void prepare(float fs) {
        length=int(fs*memorySeconds);
        data.resize(length+taps);
        for (int band=0;band<banks;++band) {
            float cutoff=.94f/std::exp2(band/6.f);
            for (int i=0;i<phases;++i) {
                auto& row=tables[band][i]; double sum=0;
                for (int j=0;j<taps;++j) {
                    double x=(j-7)-double(i)/phases;
                    double a=std::numbers::pi*x;
                    double sinc=x==0?cutoff:std::sin(a*cutoff)/a;
                    double win=.42+.5*std::cos(a/8)+.08*std::cos(a/4);
                    row[j]=float(sinc*win); sum+=row[j];
                }
                for (float& c:row) c/=float(sum);
            }
        }
        reset();
    }
    void reset() noexcept { head=valid=0; }
    int available() const noexcept { return valid; }
    void push(Frame v) noexcept {
        data[head]=v;
        if (head<taps) data[head+length]=v;
        if (++head==length) head=0;
        if (valid<length) ++valid;
    }
    Frame fetch(double delay,int band) const noexcept {
        if (!(delay>=10 && delay<=valid-10)) return {};
        double v=head-delay;
        if (v<0) v+=length;
        int base=int(v),p=std::clamp(int((v-base)*phases),0,phases-1);
        int offset=base-7;
        auto* src=data.data()+(offset<0?offset+length:offset);
        auto& row=tables[band][p];
        Frame sum{};
        for (int i=0;i<taps;++i) sum=sum+src[i]*row[i];
        return sum;
    }
};
class Effect {
    struct Voice {
        double delay=0;
        float speed=0,pan=0,env=0,sine=0,cosine=1,sd=0,cd=1,left=0,right=0;
        int remaining=0,band=0,shape=0;
    };
    std::array<Voice,40> voices{};
    History history;
    network::Hall hall;
    network::OnePole hp,dark,feedbackFilter;
    Frame returnPath;
    Scatter random;
    std::array<float,scopeSize> peaks{};
    int slot=0;
    float sparse=0;
    float rate=48000,highest=0,lp=0,hi=0,room=0,send=0,slew=0,damp=0;
    double bpm=120,clock=0,prior=-1,cycle=0,binTime=0;
    unsigned counter=0;
    bool frozen=false,first=true;
    int lastDivision=-1;
    void grain(const State& v) noexcept {
        if (history.available()<128) return;
        Voice* free=nullptr;
        for (auto& g:voices) if (!g.remaining) { free=&g; break; }
        if (!free) return;
        Voice& g=*free;
        float pitch=v[Pitch]+random.signedValue()*v[PitchSpread]*.01f;
        float roll=random.next();
        if (v[Interval]>.5f && roll<.53f) {
            float interval=v[Interval]<1.5f?12.f:7.f;
            pitch+=(random.next()<.55f?interval:-interval);
        }
        float speed=std::exp2(std::clamp(pitch,-24.f,24.f)/12.f);
        g.band=std::clamp(int(std::ceil(std::log2(speed)*6)),0,12);
        g.speed=random.next()<v[Reverse]*.01f?-speed:speed;
        g.pan=random.signedValue()*v[Width]*.01f;
        g.left=std::sqrt(1-g.pan); g.right=std::sqrt(1+g.pan);
        float span=std::max(0,history.available()-26);
        float relative=(frozen?0.f:1.f)-g.speed;
        float duration=rate*v[Size]*.001f;
        if (std::abs(relative)>.0001f)
            duration=std::min(duration,span/std::abs(relative));
        int length=int(duration);
        if (length<rate*.005f) return;
        g.remaining=length;
        float minStart=13+std::max(0.f,-relative*length);
        // The oldest boundary stands still until the full four seconds have
        // been captured. Keep reverse grains away from unfilled memory.
        float reserve=std::max(0.f,relative*length);
        if (!frozen) reserve=std::max(0.f,reserve-std::min(float(length),float(rate*memorySeconds-history.available())));
        float maxStart=std::max(minStart,float(history.available()-13)-reserve);
        float jitter=v[Spray]*.01f;
        float move=std::sin(float(cycle)*2*network::pi)*v[Drift]*.012f;
        float wanted=rate*(.001f*v[Position]+move+jitter*jitter*random.signedValue()*2.4f);
        // Fold out-of-range positions back into recorded material.
        float region=maxStart-minStart;
        g.delay=region<=1?minStart:minStart+std::abs(std::remainder(wanted-minStart,2.f*region));
        float w=network::pi/float(length);
        g.sine=0; g.cosine=1; g.sd=std::sin(w); g.cd=std::cos(w);
        g.shape=int(v[Window]); g.env=0;
    }
public:
    void prepare(float fs) {
        rate=fs; history.prepare(fs); hall.prepare(fs);
        slew=network::timePole(.015f,rate); damp=network::pole(5800,rate);
        reset();
    }
    void reset() noexcept {
        history.reset(); hall.reset(); hp=dark=feedbackFilter={}; returnPath={};
        voices={}; peaks={}; highest=0; slot=0; binTime=0;
        random={}; clock=1; cycle=0; prior=-1; counter=0; lastDivision=-1;
        first=true; frozen=false; sparse=room=send=0;
    }
    void begin(double tempo,bool) noexcept { bpm=tempo; }
    Frame dry(Frame in) const noexcept { return in; }
    Frame mix(Frame dry,Frame wet,float x) const noexcept {
        // Power-matched crossfade. Sparse grain grids leave a little more of
        // the underlying performance in the gaps between attacks.
        float d=(1-x)*(1+.52f*x*sparse);
        return (dry*d+wet*x)*(1/std::sqrt((1-x)*(1-x)+x*x));
    }
    Frame ceiling(Frame x,float mix) const noexcept {
        return network::blend(x,protect(x),std::min(1.f,20*mix));
    }
    Frame process(Frame input,Frame,const State& v,double beat,Meters& m) noexcept {
        using namespace network;
        bool hold=v[Freeze]>.5 && (frozen || history.available()>=int(.45f*rate));
        if (hold!=frozen) {
            // A transition only affects future read heads. Shorten any head
            // about to cross the live write boundary instead of wrapping it.
            frozen=hold;
            for (auto& g:voices) if (g.remaining) {
                g.remaining=std::min(g.remaining,int(.024f*rate));
            }
            clock=1;
        }
        float interp=first?1:slew;
        room+=interp*(v[Space]*.01f-room);
        send+=interp*(v[Feedback]*.01f-send);
        first=false;
        if ((counter++&31)==0) {
            auto tone=v[Tone]*.01f;
            lp=pole(17800.f*std::exp2(4.f*std::min(0.f,tone)),rate);
            hi=pole(35.f*std::exp2(5.f*std::max(0.f,tone)),rate);
            hall.set(1.6f+room*7.4f,7500+3000*tone,.73f);
        }
        if (!frozen) {
            auto delayed=feedbackFilter.low(returnPath.swap(),damp);
            Frame in=input+delayed*send;
            history.push({in.l/(1+.27f*std::abs(in.l)),in.r/(1+.27f*std::abs(in.r))});
            highest=std::max(highest,input.peak());
            binTime+=scopeSize/(rate*memorySeconds);
            if (binTime>=1) {
                peaks[slot]=highest;
                highest=0; slot=(slot+1)%scopeSize; binTime-=1;
            }
        }
        cycle=wrap(cycle+.117/rate);
        int division=int(v[Division]);
        float hz=division?float(bpm/(60.*intervals[division])):v[Density];
        sparse+=interp*(clamp01(1.f-v[Size]*hz*.00036f)-sparse);
        bool launch=false;
        if (division==0) {
            if (clock>=1 || lastDivision!=0) { launch=true; clock=wrap(clock); }
            clock+=v[Density]/rate; m.phase=float(clock);
        } else {
            auto position=beat/intervals[division];
            double grid=std::floor(position+1.e-8);
            launch=lastDivision!=division || grid!=prior;
            prior=grid; m.phase=float(wrap(position));
        }
        lastDivision=division;
        if (launch) grain(v);
        Frame sum{};
        float energy=0,weights=0;
        for (auto& g:voices) {
            if (!g.remaining) continue;
            float window=g.sine*g.sine;
            if (g.shape==1) window*=window;
            if (g.shape==2) window=std::min(1.f,window*5);
            float guard=clamp01(float(std::min(g.delay-10,history.available()-10-g.delay))/(rate*.003));
            if (!frozen && g.speed==1 && g.delay>10 && g.delay<history.available()-10)
                guard=1;
            window*=guard*std::min(1.f,g.remaining/(rate*.008f));
            g.env=window;
            auto signal=history.fetch(g.delay,g.band);
            sum=sum+Frame{signal.l*g.left,signal.r*g.right}*window;
            energy+=window*window; weights+=window;
            auto prev=g.sine;
            g.sine=prev*g.cd+g.cosine*g.sd;
            g.cosine=g.cosine*g.cd-prev*g.sd;
            g.delay+=(frozen?0.:1.)-g.speed;
            --g.remaining;
        }
        float norm=1.32f/std::sqrt(1+.83f*energy+.078f*weights*weights);
        Frame taps=dark.low(hp.high(sum*norm,hi),lp);
        returnPath=taps;
        Frame field=hall.tick(taps);
        m.activity=std::min(1.f,weights*.23f);
        m.aux=frozen?1:0;
        m.progress=history.available()/(rate*memorySeconds);
        m.amount=clamp01(v[Position]*.00025f+std::sin(cycle*2*pi)*v[Drift]*.003);
        return taps*(1-.55f*room)+field*(1.2f*room);
    }
    void monitor(Frame,Frame,Meters&) const noexcept {}
    void finish(Meters& m) const noexcept {
        for (int i=0;i<scopeSize;++i) m.input[i]=peaks[(slot+i)%scopeSize];
        for (int i=0;i<int(voices.size());++i) {
            auto& g=voices[i];
            m.marks[i]={1-clamp01(g.delay/(rate*memorySeconds)),g.speed,g.pan,g.remaining?g.env:0};
        }
    }
};
} // namespace fd
