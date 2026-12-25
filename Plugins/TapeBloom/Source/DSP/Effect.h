#pragma once
#include "Space.h"
#include "Settings.h"
namespace fd {
// Four nonlinear evaluations per sample, followed by a symmetric decimation
// filter with exactly two host samples of delay.
class Preamp {
    std::array<Frame,17> taps{};
    std::array<float,17> weight{};
    int pos=0;
    Frame previous;
public:
    void reset() noexcept { taps={}; pos=0; previous={}; }
    void prepare() noexcept {
        float total=0;
        for (int i=0;i<17;++i) {
            float a=float(i-8)*network::pi;
            weight[i]=(i==8?.226f:std::sin(.226f*a)/a)*(.42f+.5f*std::cos(a/8)+.08f*std::cos(a/4));
            total+=weight[i];
        }
        for (auto& w:weight) w/=total;
        reset();
    }
    Frame run(Frame x,float drive,float tube,float desk) noexcept {
        const float g=1+7.7f*drive*drive;
        const float trim=1.f/(1.f+4.4f*drive*drive);
        auto f=[=](float a) {
            float v=a*g;
            float core=std::tanh(v);
            if (tube>.0001f) core=network::blend(core,std::tanh(v+.29f)-.2821348f,tube);
            if (desk>.0001f) {
                float s=std::clamp(v*.68f,-1.f,1.f);
                core=network::blend(core,1.47f*s*(1-s*s/3.f),desk);
            }
            return a+(core*trim-a)*std::min(1.f,drive*2.7f);
        };
        for (int i=1;i<=4;++i) {
            auto v=previous+(x-previous)*(i*.25f);
            taps[pos]={f(v.l),f(v.r)};
            if (++pos==17) pos=0;
        }
        previous=x;
        Frame y{};
        for (int i=0;i<17;++i) y=y+taps[(pos+i)%17]*weight[i];
        return y;
    }
};
class Effect {
    network::Line<Frame> line;
    network::OnePole body,toneLP,post,dcb,ageLP;
    network::Hall hall;
    Preamp amp;
    Scatter rnd;
    std::array<float,6> depths{};
    float rate=0,lag=0,wow=0,flutter=0,knock=0,go=0,drop=0,damping=0;
    float wear=0,tone=0,width=1,tube=0,desk=0,hiss=0,vinyl=0,follower=0;
    float low=0,lower=0,hp=0,smooth=0,dc=0,roomPole=0,envRise=0,envFall=0;
    float saturation=0,crushMix=0,clock=1,step=1,quant=8192;
    float inPower=0,outPower=0,track=0,makeup=1,trim=1;
    float wearAmount=0,noiseGain=0;
    float tapeSpeed=.5f;
    unsigned counter=0;
    int countdown=1,remaining=0;
    double slow=0,fast=0,turn=0,noiseCursor=0;
    bool first=true;
    Frame held;
public:
    void prepare(float fs) {
        using namespace network;
        rate=fs; lag=float(latencyFor(rate));
        line.size(int(.02*rate)+12); hall.prepare(rate); amp.prepare();
        low=pole(1650,fs); lower=pole(126,fs); hp=pole(13,fs);
        smooth=timePole(.017f,rate/16.f); dc=timePole(.0034f,rate);
        envRise=timePole(.003f,rate); envFall=timePole(.206f,rate);
        track=timePole(.18f,rate);
        reset();
    }
    void reset() noexcept {
        line.reset(); hall.reset(); amp.reset();
        body=toneLP=post=dcb=ageLP={};
        slow=fast=turn=noiseCursor=0;
        rnd={}; first=true; counter=0; clock=1;
        held={}; knock=go=drop=0;
        countdown=int(.21*rate); remaining=0;
        follower=inPower=outPower=0; makeup=trim=1;
    }
    void begin(double,bool) noexcept {}
    Frame dry(Frame) const noexcept { return line.tap(int(lag)); }
    Frame mix(Frame a,Frame b,float x) const noexcept { return network::blend(a,b,x); }
    Frame ceiling(Frame x,float s) const noexcept {
        return network::blend(x,protect(x),std::min(1.f,wearAmount*s*10));
    }
    void adjust(const State& s) noexcept {
        using namespace network;
        const float a=first?1:smooth;
        auto slew=[&](float& state,float value){state+=a*(value-state);};
        first=false;
        float w=s[Wear]*.01f;
        slew(wear,w);
        for (int i=0;i<6;++i) slew(depths[i],s[Noise+i]*.01f*w*s[NoiseOn+i]);
        slew(tone,s[Tone]*.01f*w);
        slew(width,1+(s[Width]*.01f-1)*w);
        slew(tube,float(s[Type]==1)); slew(desk,float(s[Type]==2));
        slew(hiss,s[NoiseMode]==2?.68f:float(s[NoiseMode]==0));
        slew(vinyl,s[NoiseMode]==2?.68f:float(s[NoiseMode]==1));
        slew(tapeSpeed,s[Speed]);
        slew(flutter,s[Flutter]*.01f*w*s[DropoutOn]);
        noiseGain=.35f*std::pow(depths[0],1.91f);
        wow=std::pow(depths[1],1.6f)*rate*.00445f;
        saturation=depths[2];
        crushMix=std::min(1.f,depths[3]*1.52f);
        quant=std::exp2(14.5f-11.3f*depths[3]);
        step=std::min(1.f,1000.f*s[Bandwidth]/rate);
        float dim=std::max(0.f,-tone)*2.45f+.83f*depths[5]+.27f*saturation;
        damping=pole(21600.f*std::exp2(-dim),rate);
        roomPole=pole(6800,rate);
        hall.set(s[Decay],5900+tone*3150,.54f);
        float energy=std::sqrt((inPower+1.e-6f)/(outPower+1.e-6f));
        trim=1.f+std::min(1.f,1.7f*saturation+.65f*depths[3])*(std::clamp(energy,.48f,1.67f)-1.f);
        wearAmount=clamp01(wear*6);
    }
    Frame process(Frame input,Frame,const State& s,double,Meters& m) noexcept {
        using namespace network;
        if ((counter++&15)==0) adjust(s);
        slow=wrap(slow+tapeSpeed/rate);
        fast=wrap(fast+6.87/rate);
        turn=wrap(turn+.231/rate);
        float angle=2*pi*float(slow),b=2*pi*float(fast),c=2*pi*float(turn);
        float a0=std::sin(angle+.18f*std::sin(c));
        float a1=std::sin(2*angle+c);
        float a2=std::sin(b+.44f*std::sin(angle));
        float a3=std::sin(2*b-c);
        float wave=wow*(.81f*a0+.17f*a1)+flutter*rate*.00048f*(.60f*a2+.25f*a3);
        float stereo=wow*.048f*std::cos(angle+c)+flutter*.000071f*rate*std::cos(b);
        float delay=lag-2.f+wave;
        // Each read head stays behind the writer, including the highest
        // combination of wow, flutter and stereo excursion.
        Frame aligned=line.tap(int(lag));
        Frame source{line.cubic(delay+stereo).l,line.cubic(delay-stereo).r};
        line.push(input);
        if (--countdown<=0) {
            go=.21f+.72f*rnd.next(); remaining=int((.012f+.057f*rnd.next())*rate);
            countdown=int((.21f+1.32f*rnd.next())*rate);
        }
        if (remaining>0 && --remaining==0) go=0;
        knock+=dc*(go-knock);
        drop=knock*depths[5];
        auto bump=body.low(source,lower);
        Frame record=source+bump*(saturation*.29f);
        Frame cooked=amp.run(record,saturation,tube,desk);
        Frame processed=blend(aligned,cooked,clamp01((depths[1]+saturation+flutter)*15));
        Frame dcPart=dcb.low(processed,hp);
        processed=processed-dcPart*std::min(1.f,4*saturation);
        inPower+=track*(aligned.power()-inPower);
        outPower+=track*(processed.power()-outPower);
        makeup+=track*(trim-makeup);
        processed=processed*makeup;
        clock+=step;
        if (clock>=1) {
            clock-=std::floor(clock);
            held={std::round(processed.l*quant)/quant,std::round(processed.r*quant)/quant};
        }
        processed=blend(processed,held,crushMix);
        Frame base=toneLP.low(processed,low);
        processed=base*(1-.26f*tone)+(processed-base)*(1+.83f*tone);
        processed=blend(processed,post.low(processed,damping),std::min(1.f,std::abs(tone)*3+depths[5]+saturation));
        auto smear=ageLP.low(processed,roomPole);
        processed=blend(processed,smear,drop)*(1-.87f*drop);
        processed=processed.width(width);
        Frame reflections=hall.tick(smear);
        processed=processed*(1-.28f*depths[4])+reflections*(1.31f*depths[4]);
        float strength=aligned.peak();
        follower+=(strength>follower?envRise:envFall)*(strength-follower);
        float follow=s[Follow]>.5f?clamp01(follower*16.f):1;
        Frame bed=textures[0].at(noiseCursor)*hiss+textures[1].at(noiseCursor)*(.77f*vinyl);
        noiseCursor+=32000./rate;
        if (noiseCursor>=textures[0].size) noiseCursor-=textures[0].size;
        processed=processed+bed*(noiseGain*follow);
        m.phase=float(slow); m.progress=float(turn);
        m.activity=clamp01(std::abs(aligned.peak()-cooked.peak())*6);
        m.aux=wave*1000/rate; m.amount=drop;
        if (s[Wear]<=0) { wearAmount=0; return aligned; }
        return blend(aligned,processed,wearAmount);
    }
    void monitor(Frame,Frame,Meters&) const noexcept {}
    void finish(Meters&) const noexcept {}
};
} // namespace fd
