#pragma once
#include "Settings.h"
#include "SwitchingTap.h"
#include "Shimmer.h"
namespace fd {
class Effect {
    network::Line<Frame> delay;
    network::SwitchingTap time;
    network::SVF body,sendHP;
    network::OnePole color,low;
    network::Hall hall;
    network::Coeff highpass{},thin{};
    Shimmer shifter;
    State u{};
    double bpm=120,previous=-1;
    float fs=0,slew=0,macro=0,ratio=2,bright=0,rate=0,follow=0,level=0;
    float riseTime=0,cut=0,weight=0;
    int frame=0,skip=0,interval=0,cursor=0;
    bool first=true,silent=true,dryNow=false;
    float wetPeak=0,dryPeak=0;
    void clear() noexcept {
        delay.reset(); time.reset(fs); shifter.reset(); hall.reset();
        body={}; sendHP={}; color={}; low={}; frame=0; level=0;
    }
    void update() noexcept {
        using namespace network;
        float tone=u[Shade]*.01f;
        float shimmer=u[Spark]*.01f;
        float lift=u[Floor]*macro*(.0055f+.0045f*macro);
        cut=std::min(fs*.36f,24.f*std::exp2(lift*6.9f));
        highpass=Coeff::make(cut,.707f+.22f*lift,fs);
        thin=Coeff::make(158.f+std::min(260.f,cut*.109f),.7f,fs);
        bright=pole(1700.f+15500.f*tone*tone,fs);
        rate=pole(166.f,fs);
        hall.set(u[Length]*(.54f+.46f*std::max(macro,weight)),2300+tone*11300,.25f+shimmer*1.45f);
        shifter.tune(ratio);
    }
public:
    void prepare(float sr) {
        fs=sr; hall.prepare(fs);
        delay.size(int(4.51f*sr)); shifter.prepare(sr);
        slew=network::timePole(.018f,sr);
        riseTime=network::timePole(.006f,sr);
        follow=network::timePole(.16f,sr);
        interval=std::max(1,int(std::round(.075f*fs)));
        reset();
    }
    void reset() noexcept {
        clear(); first=true; silent=true; previous=-1; dryNow=true;
        macro=weight=0; skip=cursor=0;
        wetPeak=dryPeak=0; ratio=2;
    }
    void begin(double t,bool) noexcept { bpm=t; }
    Frame dry(Frame a) const noexcept { return a; }
    Frame mix(Frame a,Frame b,float x) const noexcept {return network::blend(a,b,x);}
    Frame ceiling(Frame x,float) const noexcept { return x; }
    bool transparent() const noexcept {return dryNow;}
    Frame process(Frame x,Frame,const State& s,double beat,Meters& m) noexcept {
        using namespace network;
        const int cycle=int(s[Cycle]);
        double progress=cycle?wrap(beat/(bars[cycle]*4)):1.;
        if (cycle && (progress>1.-1.e-10 || progress<1.e-10)) progress=0;
        bool resetBeat=cycle && previous>=0 && progress<previous-.1;
        previous=progress;
        bool cutTail=s[Release]<.5f;
        float manual=s[Rise]*.01f;
        float target=s[Mix]>0?trajectory(float(progress)*manual,s[Bend]):0;
        if (first) u=s;
        for (int i=Bend;i<N;++i) u[i]+=slew*(s[i]-u[i]);
        // The exact zero sample is the edit point. At that point Cut empties
        // the feedback buffers in constant time, even for very long echoes.
        if (resetBeat || !target) {
            macro=0;
            if (cutTail && !silent) { clear(); silent=true; weight=0; }
        }
        if (first) macro=target;
        macro+=riseTime*(target-macro);
        if (target) silent=false;
        dryNow=silent;
        constexpr float ratios[]{2,1.4983071f,.5f,1.00986f};
        ratio+=float(first?1:slew)*(ratios[int(s[Voice])]-ratio);
        first=false;
        m.phase=float(progress); m.amount=macro;
        if (dryNow) {
            m.activity=0; m.aux=0; m.progress=0;
            measure(x,{},m);
            return x;
        }
        if (macro>0) weight=macro;
        if (!(frame++&15)) update();
        if (frame>=32768) frame=0;
        Frame thinned=body.high(x,highpass);
        float filter=std::min(1.f,macro*.12f*u[Floor]);
        Frame main=blend(x,thinned,filter);
        // Feed the cloud from above the bass before the main sweep. This
        // keeps the chord audible when the direct path turns very thin.
        Frame send=sendHP.high(x,thin)*macro;
        Frame harmony=shifter.tick(send);
        float shimmer=u[Spark]*.01f,bloom=u[Bloom]*.01f,echoLevel=u[Echo]*.01f;
        Frame source=send+harmony*(shimmer*.9f);
        float lag=float((60*fs/bpm)*times[int(s[Division])]);
        Frame tap=time.read(delay,lag);
        auto echo=color.low(low.high(tap,rate),bright);
        Frame feedback=blend(echo,echo.swap(),.88f)*(.25f+.49f*echoLevel*weight);
        delay.push(protect(source+feedback));
        Frame field=hall.tick(source+echo*(echoLevel*.55f));
        Frame wet=(field*(bloom*1.12f)+echo*(echoLevel*.86f)+harmony*(shimmer*.20f)).width(u[Spread]*.01f);
        level=std::max(wet.peak(),level*(1-follow));
        float attenuation=std::min(.87f,macro*(bloom*.73f+echoLevel*.29f))*std::min(1.f,u[Floor]*.04f);
        // Keep the dry transient coming back at zero, including under Spill.
        m.activity=level; m.progress=cut; m.aux=echo.peak();
        measure(x,wet,m);
        return main*(1-attenuation)+wet;
    }
    void measure(Frame dry,Frame wet,Meters& m) noexcept {
        dryPeak=std::max(dryPeak,dry.peak()); wetPeak=std::max(wetPeak,wet.peak());
        if (++skip>=interval) {
            skip=0; m.input[cursor]=dryPeak; m.output[cursor]=wetPeak;
            cursor=(cursor+1)%scopeSize;
            m.marks[0].phase=float(cursor);
            dryPeak=wetPeak=0;
        }
    }
    void monitor(Frame,Frame,Meters&) noexcept {}
    void finish(Meters&) noexcept {}
};
} // namespace fd
