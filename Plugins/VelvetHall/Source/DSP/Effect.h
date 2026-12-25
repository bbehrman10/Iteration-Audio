#pragma once
#include "Tank.h"
#include "SwitchingTap.h"
namespace fd {
class Effect {
    network::Line<Frame> predelay;
    network::SwitchingTap tap;
    network::SVF highpass,lowpass;
    network::Coeff low,high;
    network::OnePole color;
    Tank tank;
    State settings{};
    double tempo=120;
    float fs=48000,rate=0,rise=0,fall=0,filter=0,gain=1,drive=0,amount=0;
    float open=0,env=0,time=0,level=0,inPeak=0,outPeak=0;
    int index=0,step=0,interval=0;
    unsigned block=0;
    bool first=true;
public:
    void prepare(float sr) {
        using namespace network;
        fs=sr;
        predelay.size(int(3.01f*fs)); tank.prepare(fs);
        rate=timePole(.027f,fs);
        rise=timePole(.003f,fs); fall=timePole(.225f,fs);
        interval=std::max(1,int(std::round(fs*3/scopeSize)));
        reset();
    }
    void reset() noexcept {
        tank.reset(); predelay.reset(); tap.reset(fs); highpass={}; lowpass={}; color={};
        env=level=drive=open=amount=0; inPeak=outPeak=0; gain=1; first=true;
        step=index=block=0;
    }
    void begin(double bpm,bool) noexcept {tempo=bpm;}
    Frame dry(Frame a) const noexcept {return a;}
    Frame mix(Frame a,Frame b,float x) const noexcept {
        float t=x*1.57079632679f;
        return x>=1?b:a*std::cos(t)+b*std::sin(t);
    }
    Frame ceiling(Frame x,float) const noexcept {return x;}
    Frame process(Frame x,Frame,const State& s,double,Meters& m) noexcept {
        using namespace network;
        if (first) settings=s;
        for (int i=Decay;i<N;++i) {
            if (std::abs(s[i]-settings[i])<.00001f) settings[i]=s[i];
            else settings[i]+=rate*(s[i]-settings[i]);
        }
        settings[Room]=s[Room];
        float k=first?1.f:rate;
        first=false;
        open+=k*(float(s[Color]==1)-open);
        drive+=k*(float(s[Color]==2)-drive);
        if (!(block++&31)) {
            time=std::round(float(waitMs(s,tempo))*fs*.001f);
            low=Coeff::make(settings[LowCut],.7071f,fs);
            high=Coeff::make(settings[HighCut],.7071f,fs);
            filter=pole(10300+open*9400-drive*4200,fs);
        }
        float hit=x.peak();
        env+=(hit>env?rise:fall)*(hit-env);
        amount=std::min(1.f,settings[Duck]*.01f);
        gain=1/(1+env*amount*14);
        predelay.push(x);
        Frame delayed=tap.read(predelay,time+1);
        Frame send=highpass.high(delayed,low);
        send=color.low(send,filter);
        auto tint=[&](float a){
            return a/(1+drive*1.85f*a*a);
        };
        Frame field=tank.tick({tint(send.l),tint(send.r)},settings);
        Frame out=lowpass.low(field,high)*gain;
        level=std::max(out.peak(),level*(1-fall));
        m.activity=level; m.aux=gain; m.amount=time*1000.f/fs; m.progress=settings[Freeze];
        inPeak=std::max(inPeak,hit); outPeak=std::max(outPeak,out.peak());
        if (++step>=interval) {
            m.input[index]=inPeak; m.output[index]=outPeak;
            index=(index+1)%scopeSize; step=0; inPeak=outPeak=0;
        }
        m.phase=float(index);
        return out;
    }
    void monitor(Frame,Frame,Meters&) noexcept {}
    void finish(Meters&) noexcept {}
};
} // namespace fd
