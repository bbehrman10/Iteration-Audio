#pragma once
#include "Space.h"
#include "Settings.h"
#include "Repeat.h"
namespace fd {
class Effect {
    float rate=48000,decay=0,smooth=0,lastTime=-1,edge=260,threshold=-24,level=0;
    float detector=0,env=0,gain=1,pan=0,filterMix=0,cut=1,res=0,filterType=0;
    float pole=0,limit=0;
    double bpm=120,elapsed=0;
    int prior=-1,dead=0,lastBin=-1;
    unsigned guard=0;
    bool armed=true,keyed=false,first=true;
    network::OnePole keyLP;
    network::SVF svf;
    network::Coeff coeff{};
    float latestPhase=0;
    Repeat sampler;
public:
    void prepare(float fs) {
        sampler.prepare(fs);
        rate=fs; decay=network::timePole(.014f,fs);
        pole=network::pole(195.f,fs);
        limit=network::timePole(.018f,fs);
        reset();
    }
    void reset() noexcept {
        sampler.reset(); detector=env=level=0; keyLP={}; svf={};
        elapsed=1; prior=-1; dead=guard=0; lastBin=-1; armed=true; first=true;
        gain=1; pan=0; filterMix=0; cut=1; lastTime=-1; threshold=-99;
    }
    void begin(double t,bool key) noexcept { bpm=t; keyed=key; }
    Frame dry(Frame x) const noexcept { return x; }
    Frame mix(Frame a,Frame b,float x) const noexcept { return network::blend(a,b,x); }
    Frame ceiling(Frame x,float) const noexcept { return x; }
    Frame process(Frame x,Frame side,const State& s,double beat,Meters& m) noexcept {
        using namespace network;
        const int trigger=int(s[Trigger]);
        const double period=periods[int(s[Rate])];
        const bool newTrigger=trigger!=prior;
        if (newTrigger) {
            elapsed=1; prior=trigger; dead=0; detector=0; keyLP={}; armed=true;
        }
        if (s[Threshold]!=threshold) { threshold=s[Threshold]; level=dbGain(threshold); }
        if (s[Smooth]!=lastTime) { lastTime=s[Smooth]; smooth=timePole(.001f*lastTime,rate); }
        Frame raw=trigger==2?(keyed?side:Frame{}):x;
        auto lo=keyLP.low(raw,pole);
        float hit=(s[Detect]>.5f?raw:lo).peak();
        detector=std::max(hit,detector*(1-decay));
        if (dead>0) --dead;
        if (detector<level*.53f) armed=true;
        env+=limit*(hit-env);
        if (trigger && dead==0 && detector>level && (armed || hit>std::max(.002f,env*4.5f))) {
            dead=int(rate*s[Hold]*.001f);
            elapsed=0;
            armed=false;
        }
        double position=trigger?elapsed:wrap(beat/period);
        if (!trigger && position>1.-1.e-10) position=0;
        float phase=trigger?clamp01(position+s[Offset]*.01f):float(wrap(position+s[Offset]*.01f));
        if (trigger) elapsed=std::min(1.,elapsed+bpm/(period*60*rate));
        // The one-shot rests at its final point. No trigger means no movement.
        latestPhase=phase;
        x=sampler.tick(x,s,position,period,bpm/(60*rate),phase,smooth,newTrigger || (trigger && position==0),m);
        float vol=curve(s,0,phase),f=curve(s,1,phase),p=curve(s,2,phase);
        const float weights=first?1:smooth;
        auto follow=[&](float& z,float v){z+=weights*(v-z);};
        follow(gain,1-s[VolumeOn]*s[VolumeDepth]*.01f*(1-vol));
        follow(pan,s[PanOn]*s[PanDepth]*.01f*(2*p-1));
        follow(filterMix,s[FilterOn]*std::min(1.f,.1f*s[FilterDepth]));
        follow(cut,(1-f)*s[FilterDepth]*.01f);
        follow(res,s[Resonance]*.01f); follow(edge,s[Edge]); follow(filterType,s[Mode]);
        first=false;
        if ((guard++&7)==0) {
            float open=blend(std::min(19850.f,rate*.422f),23.f,filterType);
            float hz=open*std::pow(std::max(.001f,edge/open),std::clamp(cut,0.f,1.f));
            coeff=Coeff::make(hz,.707f+4.3f*res*res,rate);
        }
        auto previous=svf.s2;
        auto high=svf.high(x,coeff);
        // Both filter responses come from the same pair of integrators.
        auto low=(previous+svf.s2)*.5f;
        Frame filtered=blend(low,high,filterType);
        auto shaped=blend(x,filtered,filterMix)*gain;
        m.phase=phase; m.activity=detector; m.aux=gain; m.amount=pan; m.progress=cut;
        return {shaped.l*std::sqrt(std::max(0.f,1-pan)),shaped.r*std::sqrt(std::max(0.f,1+pan))};
    }
    void monitor(Frame x,Frame y,Meters& m) noexcept {
        int i=std::min(scopeSize-1,int(latestPhase*scopeSize));
        if (i!=lastBin || (prior && elapsed>=1)) {
            m.input[i]=0; m.output[i]=0; lastBin=i;
        }
        m.input[i]=std::max(m.input[i],x.peak());
        m.output[i]=std::max(m.output[i],y.peak());
    }
    void finish(Meters&) noexcept {}
};
} // namespace fd

