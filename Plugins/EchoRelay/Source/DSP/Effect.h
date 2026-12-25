#pragma once
#include "Settings.h"
#include "PitchHead.h"
namespace fd {
class Effect {
    struct TapState {
        PitchHead reader;
        network::OnePole lpf,hpf;
        float gain=0,pan=0,want=0,panning=0,lp=.2f,hp=.03f,peak=0;
        void reset(float fs) noexcept {
            *this={}; reader.reset(fs);
        }
    };
    std::array<TapState,8> taps;
    network::Line<Frame> record;
    PitchTable table;
    double tempo=120;
    float fs=48000,rise=0,release=0,inputK=0,glide=0,fall=0,send=1,duck=1;
    float env=0,amount=0,warm=0,normalize=1,target=1,shape=0,color=0;
    int hold=0,held=0,fader=0;
    unsigned frame=0;
    bool first=true,empty=true;
    static float saturate(float x) noexcept { return x/std::sqrt(1+3.1f*x*x); }
    void clear() noexcept {
        for (auto& t:taps) t.reset(fs);
        record.reset(); hold=held=0; frame=0; empty=true;
    }
    void update(const State& s,Meters& m) noexcept {
        using namespace network;
        float total=0,atten=1;
        double gap=baseTime(s,tempo),at=gap;
        double factor=std::exp2(-s[Rush]*.0047);
        const int count=int(s[Repeats]),style=int(s[Voice]),route=int(s[Pattern]);
        float width=s[Width]*.01f;
        color=style==0?0:style==1?.62f:1.f;
        shape=s[Duck]*.01f;
        constexpr float orbit[]{-.87f,.02f,.87f,.55f,-.24f,-1.f,.29f,1.f};
        for (int i=0;i<8;++i) {
            auto& t=taps[i];
            float spot=route==0?0:route==1?(i%2?1.f:-1.f):orbit[i];
            int transpose=semitones(s,i);
            t.panning=spot*width;
            t.want=i<count?s[Tap+i]*.01f*atten:0;
            total+=t.want*t.want;
            float low=style==2?std::max(340.f,s[Low]):s[Low];
            float high=style==2?std::min(3890.f,s[High]):s[High];
            float dark=style==0?.982f:style==1?.887f:.903f;
            t.lp=pole(std::min(.43f*fs,high*std::pow(dark,float(i))),fs);
            t.hp=pole(low*(1+.037f*i),fs);
            t.reader.update(fs,float(at*fs*.001),transpose);
            m.marks[i].phase=float(at);
            m.marks[i].speed=float(transpose);
            m.marks[i].pan=t.panning;
            gap=std::clamp(gap*factor,24.,2400.);
            at+=gap;
            atten*=s[Retain]*.01f;
            if (first) {t.pan=t.panning; t.gain=t.want;}
        }
        target=1/std::sqrt(std::max(1.f,total*.8f));
        if (first) { normalize=target; warm=color; amount=shape; send=s[InputOn]; }
    }
public:
    void prepare(float sr) {
        fs=sr;
        // 2 s initial delay plus seven intervals up to 2.4 s, with room for
        // the two granular pitch heads and anti-alias interpolation taps.
        record.size(int(18.91f*fs));
        table.prepare();
        using namespace network;
        glide=timePole(.012f,fs); rise=timePole(.003f,fs);
        release=timePole(.183f,fs); inputK=timePole(.0017f,fs);
        fall=timePole(.13f,fs); fader=std::max(2,int(.0015f*fs));
        reset();
    }
    void reset() noexcept {
        clear(); env=amount=warm=shape=color=0;
        send=duck=normalize=target=1; first=true;
    }
    void begin(double bpm,bool) noexcept {tempo=bpm;}
    Frame dry(Frame x) const noexcept { return x; }
    Frame mix(Frame a,Frame b,float x) const noexcept {
        // Unity dry through 50%. A 100% mix is suitable for a return track.
        return a*std::min(1.f,2-2*x)+b*std::min(1.f,2*x);
    }
    Frame ceiling(Frame x,float) const noexcept {return x;}
    Frame process(Frame x,Frame,const State& s,double beat,Meters& m) noexcept {
        if (s[Kill]) {
            if (!empty) clear();
            first=true; m.marks={}; m.activity=0; m.aux=1;
            return {};
        }
        if ((frame++&15)==0 || first) update(s,m);
        first=false;
        empty=false;
        send+=inputK*(s[InputOn]-send);
        warm+=glide*(color-warm); amount+=glide*(shape-amount);
        normalize+=glide*(target-normalize);
        float level=x.peak();
        env+=(level>env?rise:release)*(level-env);
        duck=1/(1+env*amount*12);
        Frame writing=x*send;
        if (s[HoldLoop]) {
            // Recirculate an exact integer number of frames. Taper the seam
            // only on the first pass so a held word does not fade away.
            if (!hold) {hold=int(std::round(baseTime(s,tempo)*fs*.001)); held=0;}
            Frame loop=record.tap(hold);
            if (held<hold) {
                float edge=clamp01(double(std::min(held,hold-1-held))/fader);
                loop=loop*(edge*edge*(3-2*edge));
                ++held;
            }
            writing=loop;
        } else {hold=held=0;}
        Frame total{};
        for (int j=0;j<8;++j) {
            auto& t=taps[j];
            t.pan+=glide*(t.panning-t.pan); t.gain+=glide*(t.want-t.gain);
            Frame current=t.reader.read(record,table);
            Frame dry=t.lpf.low(t.hpf.high(current,t.hp),t.lp);
            Frame tone=network::blend(dry,Frame{saturate(dry.l),saturate(dry.r)},warm);
            float pan=t.pan;
            // A balance that feeds the near channel from both inputs at an
            // extreme, retaining a one-sided word on the opposite repeat.
            float a=std::abs(pan);
            Frame far=pan>=0?Frame{0,tone.mono()*1.41421356f}:Frame{tone.mono()*1.41421356f,0};
            Frame out=network::blend(tone,far,a)*t.gain;
            t.peak=std::max(out.peak(),t.peak*(1-fall));
            total=total+out;
        }
        record.push(writing);
        m.phase=float(wrap(beat)); m.activity=send; m.aux=duck;
        m.progress=float(hold)/fs; m.amount=normalize;
        return total*(normalize*duck);
    }
    void monitor(Frame,Frame,Meters&) noexcept {}
    void finish(Meters& m) noexcept {
        for (int i=0;i<8;++i) m.marks[i].weight=taps[i].peak*normalize*duck;
    }
};
} // namespace fd
