#pragma once
#include "Space.h"
#include "Settings.h"
namespace fd {
// A minimum-phase side path. The sum (mid) stays direct throughout. Even
// spread generated from a mono source enters with equal and opposite signs.
class Effect {
    struct Split {
        float z=0;
        float step(float x,float k) noexcept {
            float d=(x-z)*k;
            float v=d+z;
            z=v+d;
            return v;
        }
    } low,high;
    struct Energy {
        float l=0,r=0,dot=0;
        void push(Frame a,float pole) noexcept {
            l+=pole*(a.l*a.l-l); r+=pole*(a.r*a.r-r);
            dot+=pole*(a.l*a.r-dot);
        }
        float correlation() const noexcept {
            return l*r>1.e-18f ? std::clamp(dot/std::sqrt(l*r),-1.f,1.f) : 0.f;
        }
    } inPower,outPower;
    network::Line<float> delay;
    network::SVF monoA,monoB,tops;
    network::Coeff hp,remove;
    std::array<network::Diffuser,3> ap;
    std::array<float,3> bandEnergy{};
    std::array<float,4> monitorBlend{};
    std::array<float,3> spreadBlend{};
    State settings{};
    float fs=48000,slew=0,avg=0,fast=0,slow=0,guard=1,km=0,kh=0,kb=0;
    float midPow=0,sidePow=0,pan=0;
    int cursor=0,interval=3,skip=0,d0=0,d1=0,d2=0;
    bool first=true;
    unsigned step=0;
    Frame listen{};
    void update() noexcept {
        auto split=[this](float hz){
            float g=std::tan(network::pi*std::min(.43f,hz/fs));
            return g/(1+g);
        };
        km=split(settings[Lower]); kh=split(settings[Upper]);
        hp=network::Coeff::make(settings[BassHz],.70710678f,fs);
    }
public:
    void prepare(float rate) {
        fs=rate;
        using namespace network;
        slew=timePole(.008f,fs); avg=timePole(.17f,fs);
        fast=timePole(.008f,fs); slow=timePole(.195f,fs);
        kb=timePole(.045f,fs);
        d0=int(.00373f*fs); d1=int(.01063f*fs); d2=int(.01811f*fs);
        delay.size(d2+8);
        ap[0].prepare(fs,1.33f,2.19f);
        ap[1].prepare(fs,3.7f,4.31f);
        ap[2].prepare(fs,6.43f,8.73f);
        remove=Coeff::make(290,.70710678f,fs);
        interval=std::max(1,int(std::round(fs*.033f/scopeSize)));
        reset();
    }
    void reset() noexcept {
        low={}; high={}; inPower={}; outPower={}; monoA={}; monoB={}; tops={};
        for (auto& a:ap) a.reset();
        delay.reset(); monitorBlend={}; spreadBlend={}; bandEnergy={};
        settings={}; cursor=skip=0; midPow=sidePow=pan=0; step=0; guard=1; first=true;
    }
    void begin(double,bool) noexcept {}
    Frame dry(Frame x) const noexcept { return x; }
    Frame mix(Frame dry,Frame wet,float x) const noexcept {
        Frame main=network::blend(dry,wet,x);
        const float mono=main.mono(),side=.5f*(main.l-main.r);
        // Solo the difference channel centered for reliable audition on
        // headphones or a single speaker. Change includes the mix control.
        return main*monitorBlend[0]+Frame{mono,mono}*monitorBlend[1]+
            Frame{side,side}*monitorBlend[2]+(main-dry)*monitorBlend[3];
    }
    Frame ceiling(Frame x,float) const noexcept { return x; }
    Frame process(Frame x,Frame,const State& s,double,Meters& m) noexcept {
        if (first) settings=s;
        float k=first?1:slew;
        first=false;
        for (int i=Span;i<N;++i) settings[i]+=k*(s[i]-settings[i]);
        for (int i=0;i<4;++i) monitorBlend[i]+=k*(float(i==int(s[Listen]))-monitorBlend[i]);
        for (int i=0;i<3;++i) spreadBlend[i]+=k*(float(i==int(s[Style]))-spreadBlend[i]);
        if ((step++&15)==0) update();
        float mid=x.mono(),side=.5f*(x.l-x.r);
        float upper=tops.high({mid,mid},remove).l;
        Frame diffused=ap[2].tick(ap[1].tick(ap[0].tick({upper,upper},.57f),-.61f),.63f);
        float extra=(diffused.l-diffused.r)*.57f*spreadBlend[0]
                    +delay.tap(d1)*.72f*spreadBlend[1]
                    +(delay.tap(d0)-delay.tap(d2))*.51f*spreadBlend[2];
        delay.push(upper);
        side+=extra*settings[Create]*.01f;
        float lo=low.step(side,km),hi=side-high.step(side,kh);
        float parts[]{lo,side-lo-hi,hi};
        float processed=0;
        for (int i=0;i<3;++i) {
            float a=parts[i]*settings[LowBand+i]*.01f;
            bandEnergy[i]+=kb*(a*a-bandEnergy[i]);
            processed+=a;
        }
        float hpSide=monoB.high(monoA.high({processed,processed},hp),hp).l;
        side=network::blend(processed,hpSide,settings[BassMono])*settings[Span]*.01f;
        midPow+=kb*(mid*mid-midPow); sidePow+=kb*(side*side-sidePow);
        if ((step&15)==1) pan=std::min(1.f,std::sqrt((.84f*midPow+1e-9f)/(sidePow+1.e-10f)));
        guard+=(pan<guard?fast:slow)*(pan-guard);
        float control=network::blend(1.f,guard,settings[LimitSide]);
        side*=control;
        m.progress=control;
        listen={mid+side,mid-side};
        return listen;
    }
    void monitor(Frame x,Frame y,Meters& m) noexcept {
        inPower.push(x,avg); outPower.push(y,avg);
        if (++skip>=interval) {
            skip=0;
            m.input[cursor]=y.l; m.output[cursor]=y.r;
            if (++cursor==scopeSize) cursor=0;
        }
    }
    void finish(Meters& m) noexcept {
        m.amount=outPower.correlation(); m.aux=inPower.correlation(); m.phase=float(cursor);
        m.activity=std::sqrt(std::max(0.f,.5f*(outPower.l+outPower.r)));
        for (int i=0;i<3;++i) m.marks[i].weight=std::sqrt(std::max(0.f,bandEnergy[i]));
    }
};
} // namespace fd
