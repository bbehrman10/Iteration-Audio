#pragma once
#include "Space.h"
#include "Settings.h"
namespace fd {
// Sixteen independent recirculation paths. A normalized Walsh transform,
// a signed permutation and incommensurate delays redistribute the energy.
// The early reflection network is not part of the feedback path.
class Tank {
    static constexpr int count=16;
    using Bank=std::array<float,count>;
    static constexpr Bank times{17.83f,19.43f,23.77f,25.93f,28.11f,31.57f,
        35.11f,38.69f,41.11f,44.81f,48.37f,53.21f,55.93f,60.13f,67.93f,73.79f};
    static constexpr Bank polarity{1,-1,1,1,-1,1,-1,-1,1,1,-1,1,1,-1,-1,-1};
    static constexpr Bank left{1,1,-1,1, 1,-1,1,-1, -1,1,1,1, 1,1,-1,1};
    static constexpr Bank right{1,-1,1,-1, 1,1,1,1, -1,-1,-1,1, 1,-1,-1,-1};
    std::array<network::Line<float>,count> loop;
    std::array<network::Orbit,count> orbit;
    std::array<network::Diffuser,5> spread;
    network::Line<Frame> early;
    Bank current{},delta{},loss{},lowGain{},lp{},low{};
    float fs=0,lpK=0,bassK=0,wave=0,width=0,level=1,inj=1,earlyScale=1;
    float diffuse=0,reflect=0,freeze=0,rise=0;
    int tickNo=0;
    bool first=true;
    static void rotate(Bank& v) noexcept {
        for (int n=1;n<count;n*=2)
            for (int i=0;i<count;i+=2*n)
                for (int j=i;j<i+n;++j) {
                    float a=v[j],b=v[j+n];
                    v[j]=a+b; v[j+n]=a-b;
                }
    }
    void adjust(const State& s) noexcept {
        using namespace network;
        int space=int(s[Room]);
        constexpr float scale[]{1.f,.62f,.42f,1.53f};
        constexpr float spreadTime[]{1,.68f,.48f,1.45f};
        constexpr float diffuseBias[]{0,.105f,-.09f,.035f};
        float spaceScale=(.46f+s[Size]*.009f)*scale[space];
        const float hold=s[Freeze];
        const float norm=(1-hold);
        earlyScale=spreadTime[space]*(.57f+s[Size]*.0062f)*.001f*fs;
        freeze=hold;
        lpK=blend(pole(s[Damping],fs),1.f,hold);
        float diffusion=std::clamp(.2f+.00505f*s[Density]+diffuseBias[space],.18f,.785f);
        diffuse=diffusion;
        width=s[Width]*.01f;
        reflect=s[Early]*.01f;
        float lengthMean=.04f*spaceScale;
        float energy=1-std::exp(-13.81551f*lengthMean/s[Decay]);
        level=std::clamp(2.48f*std::sqrt(energy),.25f,1.65f);
        inj=.35355339f*norm;
        float targetWave=.000012f*s[Drift]*fs;
        float slew=first?1.f:rise;
        wave+=slew*(targetWave-wave);
        for (int i=0;i<count;++i) {
            float ms=times[i]*spaceScale;
            float want=std::round(ms*.001f*fs);
            float original=first?want:current[i];
            current[i]=original;
            // Interpolate the delay length at audio rate between controls.
            delta[i]=std::clamp((want-original)*slew/32.f,-.28f,.28f)*norm;
            float midGain=std::exp(-.006907755f*ms/s[Decay]);
            float bassGain=std::exp(-.006907755f*ms/(s[Decay]*s[BassTime]));
            loss[i]=blend(midGain,1.f,hold);
            lowGain[i]=(bassGain-midGain)*norm;
            const float angle=(2*pi/fs)*s[Speed]*(.51f+.0671f*i)*norm;
            orbit[i].ds=std::sin(angle);
            orbit[i].dc=std::cos(angle);
        }
        first=false;
    }
public:
    void prepare(float rate) {
        fs=rate;
        using namespace network;
        for (int i=0;i<count;++i) loop[i].size(int(.175f*fs));
        early.size(int(.094f*fs));
        spread[0].prepare(fs,1.71f,2.39f);
        spread[1].prepare(fs,3.37f,2.83f);
        spread[2].prepare(fs,6.19f,5.11f);
        spread[3].prepare(fs,10.51f,12.47f);
        spread[4].prepare(fs,18.11f,16.33f);
        bassK=pole(235,fs); rise=timePole(.105f,fs/32.f);
        reset();
    }
    void reset() noexcept {
        tickNo=0; first=true; wave=0;
        lp={}; low={}; early.reset();
        for (int i=0;i<count;++i) {
            loop[i].reset(); orbit[i].set(i*2.399963f,.1f,fs);
        }
        for (auto& stage:spread) stage.reset();
    }
    Frame tick(Frame x,const State& s) noexcept {
        using namespace network;
        if (!(tickNo&31)) adjust(s);
        if (++tickNo>=8192) {
            for (auto& o:orbit) o.correct();
            tickNo=0;
        }
        early.push(x*(1-freeze));
        auto tap=[&](float ms){ return early.read(1+ms*earlyScale); };
        Frame cluster=tap(4.73f)*Frame{.58f,.06f}+tap(7.97f)*Frame{.08f,-.51f}
            +tap(12.13f).swap()*Frame{-.42f,.29f}+tap(16.89f).swap()*Frame{.35f,.18f}
            +tap(21.73f)*Frame{.19f,.37f}+tap(28.61f)*Frame{-.23f,.22f}
            +tap(34.07f).swap()*Frame{.16f,-.18f}+tap(43.21f)*Frame{.11f,.16f};
        Frame cloud=spread[0].tick(x+cluster*.28f,diffuse);
        cloud=spread[1].tick(cloud,-diffuse);
        Frame close=cluster*.78f+cloud*.43f*(1-freeze);
        cloud=spread[2].tick(cloud,diffuse*.94f);
        cloud=spread[3].tick(cloud,-diffuse*.91f);
        cloud=spread[4].tick(cloud,diffuse*.96f);
        Bank v{};
        Frame sum{};
        for (int i=0;i<count;++i) {
            current[i]+=delta[i];
            float at=current[i]+wave*orbit[i].tick();
            // Move onto integer samples for a unity, non-dissipative freeze.
            if (freeze>0) at=blend(at,std::round(at),freeze);
            float a=loop[i].read(at);
            lp[i]+=lpK*(a-lp[i]);
            low[i]+=bassK*(lp[i]-low[i]);
            float b=lp[i]*loss[i]+low[i]*lowGain[i];
            v[i]=b;
            sum.l+=a*left[i]; sum.r+=a*right[i];
        }
        rotate(v);
        for (int i=0;i<count;++i) {
            float send=(i%2?cloud.r:cloud.l)*(i&2?-inj:inj);
            float fb=v[(i*5+3)&15]*(polarity[i]*.25f);
            loop[i].push(std::clamp(fb+send,-4.f,4.f));
        }
        float late=1-.55f*reflect;
        Frame wash=sum*(.25f*level)+cloud*((.055f+.09f*reflect)*(1-freeze));
        return (wash*late+close*(reflect*.86f)).width(width);
    }
};
} // namespace fd
