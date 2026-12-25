#pragma once
#include "Space.h"
namespace fd {
// Upward transpositions need lower input bandwidth. A small precomputed
// polyphase windowed-sinc table avoids keeping multiple 19 s histories.
class PitchTable {
    static constexpr int phases=96;
    static constexpr int taps=16;
    using Row=std::array<float,taps>;
    using Set=std::array<Row,phases+1>;
    std::array<Set,24> tables{};
public:
    void prepare() {
        for (int i=1;i<=24;++i) {
            double cutoff=.904*std::exp2(-i/12.);
            for (int p=0;p<=phases;++p) {
                auto& row=tables[i-1][p];
                double sum=0;
                for (int j=0;j<taps;++j) {
                    double t=j-7.-double(p)/phases;
                    double a=t*std::numbers::pi;
                    double w=.42+.5*std::cos(a/8)+.08*std::cos(a/4);
                    double value=w*(t==0?cutoff:std::sin(a*cutoff)/a);
                    row[j]=float(value); sum+=value;
                }
                for (auto& k:row) k/=float(sum);
            }
        }
    }
    Frame sample(const network::Line<Frame>& history,float d,int pitch) const noexcept {
        if (pitch<=0) return history.cubic(d);
        int base=int(d);
        int p=std::clamp(int((d-base)*phases+.5f),0,phases);
        const auto& row=tables[pitch-1][p];
        Frame acc{};
        for (int j=0;j<taps;++j) acc=acc+history.tap(base-7+j)*row[j];
        return acc;
    }
};
class PitchHead {
    struct Voice {
        float lag=0,size=0,offsetA=0,offsetB=0,previous=.5f;
        int spread=0,stride=1;
        int key=0;
        double phase=.5,delta=0;
        void set(float fs,float delay,int semis) noexcept {
            lag=delay; key=semis; phase=previous=.5; offsetA=offsetB=0;
            size=std::min(.079f*fs,(delay-16.f)*1.42f);
            spread=int(std::min(fs*.006f,lag-size*.5f-12.f));
            stride=std::max(1,int(fs*.00023f));
            delta=(1.-std::exp2(semis/12.))/size;
        }
        // At zero window gain, align the incoming grain with the audible
        // one. A fixed offset would make sustained pitches lock to the
        // grain clock. The small, bounded search never changes read speed.
        float align(const network::Line<Frame>& line,float incoming,float active) const noexcept {
            constexpr int n=24;
            Frame ref[n];
            float energy=0;
            for (int i=0;i<n;++i) {
                ref[i]=line.read(active+i*stride);
                energy+=ref[i].power();
            }
            if (energy<1e-8f || spread<2) return 0;
            int nominal=int(incoming+.5f);
            auto score=[&](int shift){
                float diff=0,sum=energy;
                for (int i=0;i<n;++i) {
                    auto v=line.tap(nominal+i*stride+shift);
                    diff+=(v-ref[i]).power();
                    sum+=v.power();
                }
                float d=float(shift)/spread;
                return diff/sum+.0012f*d*d;
            };
            int best=0,step=std::max(1,spread/32);
            float bestScore=score(0);
            auto consider=[&](int i) {
                float z=score(i);
                if (z<bestScore) {bestScore=z; best=i;}
            };
            for (int j=-spread;j<=spread;j+=step) consider(j);
            while (step>1) {
                int center=best;
                step=(step+1)/2;
                if (center-step>=-spread) consider(center-step);
                if (center+step<=spread) consider(center+step);
            }
            if (bestScore>.31f) return 0;
            float neg=score(best-1),pos=score(best+1);
            float sub=.5f*(neg-pos)/std::max(.000001f,neg+pos-2*bestScore);
            return float(nominal+best)-incoming+std::clamp(sub,-.5f,.5f);
        }
        Frame read(const network::Line<Frame>& line,const PitchTable& table) noexcept {
            if (!key) return line.read(lag);
            float a=float(phase),b=a<.5f?a+.5f:a-.5f;
            float da=lag+(a-.5f)*size,db=lag+(b-.5f)*size;
            if (std::abs(a-previous)>.5f) offsetA=align(line,da,db+offsetB);
            else if ((previous<.5f)!=(a<.5f)) offsetB=align(line,db,da+offsetA);
            previous=a;
            phase=wrap(phase+delta);
            float w=.5f-.5f*std::cos(a*2*network::pi);
            return network::blend(table.sample(line,db+offsetB,key),
                                  table.sample(line,da+offsetA,key),w);
        }
    } a,b;
    float fade=1,speed=1;
    bool empty=true;
public:
    void reset(float fs) noexcept { speed=1.f/(fs*.027f); empty=true; fade=1; }
    void update(float fs,float target,int key) noexcept {
        if (empty) { b.set(fs,target,key); empty=false; }
        if (fade<1 || (key==b.key && std::abs(target-b.lag)<.01f)) return;
        a=b; b.set(fs,target,key); fade=0;
    }
    Frame read(const network::Line<Frame>& line,const PitchTable& table) noexcept {
        auto out=b.read(line,table);
        if (fade>=1) return out;
        fade=std::min(1.f,fade+speed);
        return network::blend(a.read(line,table),out,fade*fade*(3-2*fade));
    }
};
} // namespace fd
