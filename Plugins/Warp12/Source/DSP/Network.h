#pragma once

#include "Processor.h"
#include <array>
#include <bit>
#include <numbers>
#include <vector>

namespace warp::network {
constexpr float pi = std::numbers::pi_v<float>;
inline float blend(float a, float b, float x) noexcept { return a + x * (b-a); }
inline Frame blend(Frame a, Frame b, float x) noexcept { return a + (b-a)*x; }
inline float pole(float hz, float fs) noexcept { return 1.f-std::exp(-2*pi*hz/fs); }
inline float timePole(float seconds, float fs) noexcept { return -std::expm1(-1.f/(seconds*fs)); }

// Non-power-of-two allocation for long stereo buffers. Invalidating a delay on
// the drop is O(1), including at high sample rates. Reads never see old tails.
template<class T>
class Line {
public:
    void size(int maxDelay) {
        data.resize(maxDelay+4);
        n = int(data.size());
        reset();
    }
    void reset() noexcept { pos = valid = 0; }
    void push(T x) noexcept {
        data[pos] = x;
        if (++pos == n) pos = 0;
        if (valid < n) ++valid;
    }
    T tap(int d) const noexcept {
        if (d>valid || d<1) return {};
        int i = pos-d;
        return data[i<0 ? i+n : i];
    }
    T read(float d) const noexcept {
        int ix = int(d);
        float frac = d-float(ix);
        return blend(tap(ix), tap(ix+1), frac);
    }
    // Hermite interpolation for the resampling heads (not used in feedback).
    T cubic(float d) const noexcept {
        int i = int(d);
        float f = d-float(i);
        T a=tap(i-1), b=tap(i), c=tap(i+1), e=tap(i+2);
        T c1=(c-a)*.5f, c2=a-b*2.5f+c*2.f-e*.5f, c3=(e-a)*.5f+(b-c)*1.5f;
        return ((c3*f+c2)*f+c1)*f+b;
    }
private:
    std::vector<T> data;
    int pos=0, valid=0, n=0;
};

struct OnePole {
    Frame y;
    Frame low(Frame x, float k) noexcept { y=blend(y,x,k); return y; }
    Frame high(Frame x, float k) noexcept { return x-low(x,k); }
};

// Topology preserving state variable, coefficients shared across channels.
struct Coeff {
    float g=0, k=0, a=1;
    static Coeff make(float hz, float q, float fs) noexcept {
        const float g = std::tan(pi*std::min(.43f,hz/fs)), k=1/q;
        return {g,k,1/(1+g*(g+k))};
    }
};
struct SVF {
    Frame s1, s2;
    Frame high(Frame x, Coeff c) noexcept {
        Frame v3 = x - s2;
        Frame v1 = (s1 + v3*c.g)*c.a;
        Frame v2 = s2 + v1*c.g;
        s1=v1*2.f-s1;
        s2=v2*2.f-s2;
        return x-v1*c.k-v2;
    }
    Frame low(Frame x, Coeff c) noexcept {
        Frame v1 = (s1 + (x-s2)*c.g)*c.a;
        Frame v2 = s2 + v1*c.g;
        s1=v1*2.f-s1;
        s2=v2*2.f-s2;
        return v2;
    }
};

struct Clock {
    float delay=0, next=0, target=0, fade=1, step=0;
    void prepare(float fs) noexcept { step=1.f/(fs*.042f); delay=next=target=0; fade=1; }
    void sync(float fs, double tempo) noexcept {
        target=float(fs*60./tempo);
        if (delay == 0) delay=next=target;
    }
    void snap() noexcept { delay=next=target; fade=1; }
    // Fixed read heads avoid the pitch dive of a continuously retimed delay.
    void advance() noexcept {
        if (fade<1.f) {
            fade+=step;
            if (fade>=1.f) { fade=1; delay=next; }
        } else if (std::abs(target-delay)>.005f) {
            next=target; fade=0;
        }
    }
    Frame read(const Line<Frame>& line, const Patch& p) const noexcept {
        auto taps=[&](float beat){
            Frame sum{};
            if (p.eighth>0) sum=sum+line.read(beat*.5f)*p.eighth;
            if (p.quarter>0) sum=sum+line.read(beat)*p.quarter;
            if (p.half>0) sum=sum+line.read(beat*2)*p.half;
            return sum;
        };
        const auto a=taps(delay);
        return fade==1 ? a : blend(a,taps(next),fade);
    }
};

class GrainPair {
    Line<Frame> line;
    SVF lowpass;
    float length=1, phase=0;
public:
    void prepare(float fs) {
        length=.061f*fs;
        line.size(int(length)+10);
        reset();
    }
    void reset() noexcept { phase=0; lowpass={}; line.reset(); }
    Frame process(Frame input, float delta, Coeff antiAlias) noexcept {
        // Two overlapping variable-speed read heads. The sine-squared windows
        // sum to unity, with zero slope at each change of grain.
        float p=phase, q=p<.5f ? p+.5f : p-.5f;
        float w=std::sin(pi*p);
        Frame a=line.cubic(3+length*(1-p)), b=line.cubic(3+length*(1-q));
        line.push(lowpass.low(input,antiAlias));
        phase+=delta/length;
        if (phase>=1) phase-=1;
        if (phase<0) phase+=1;
        return blend(b,a,w*w);
    }
};

class Diffuser {
    std::array<Line<float>,2> line;
    std::array<int,2> samples{};
public:
    void prepare(float fs, float left, float right) {
        samples={int(fs*left*.001f),int(fs*right*.001f)};
        for (int i=0;i<2;++i) line[i].size(samples[i]);
    }
    void reset() noexcept { for (auto& s:line) s.reset(); }
    Frame tick(Frame x, float gain) noexcept {
        auto step=[&](float v,int i) {
            float y=line[i].tap(samples[i])-gain*v;
            line[i].push(v+gain*y);
            return y;
        };
        return {step(x.l,0),step(x.r,1)};
    }
};

struct Orbit {
    float s=0,c=1,ds=0,dc=1;
    void set(float phase,float hz,float fs) noexcept {
        s=std::sin(phase); c=std::cos(phase);
        const float w=2*pi*hz/fs;
        ds=std::sin(w); dc=std::cos(w);
    }
    float tick() noexcept {
        const float old=s;
        s=dc*s+ds*c; c=dc*c-ds*old;
        return old;
    }
    void correct() noexcept {
        const float k=1.f/std::sqrt(std::max(1e-12f,s*s+c*c));
        s*=k; c*=k;
    }
};

// An eight-line orthogonal feedback delay network. The lines have independent
// fractional modulation and decay losses. Three input allpasses per side keep
// the early field dense without sacrificing the tempo delay's transients.
class Hall {
    static constexpr std::array<float,8> ms{24.31f,30.73f,34.13f,39.61f,43.39f,48.77f,54.83f,61.19f};
    static constexpr float r8=.35355339f;
    std::array<Line<float>,8> line;
    std::array<Orbit,8> lfo;
    std::array<float,8> length{}, low{}, dc{}, loss{};
    std::array<Diffuser,3> diff;
    float mod=0,hp=0,lp=0,rate=0;
    unsigned count=0;

    static void scatter(std::array<float,8>& x) noexcept {
        for (int k=1;k<=4;k*=2)
            for (int i=0;i<8;i+=k*2)
                for (int j=i;j<i+k;++j) {
                    float a=x[j], b=x[j+k];
                    x[j]=a+b;
                    x[j+k]=a-b;
                }
    }
public:
    void prepare(float fs) {
        rate=fs;
        for (int i=0;i<8;++i) {
            length[i]=ms[i]*fs*.001f;
            line[i].size(int(length[i]+fs*.001f));
        }
        diff[0].prepare(fs,4.73f,5.17f);
        diff[1].prepare(fs,9.31f,7.03f);
        diff[2].prepare(fs,13.19f,16.43f);
        hp=pole(135.f,fs);
        reset();
    }
    void reset() noexcept {
        for (int i=0;i<8;++i) {
            line[i].reset();
            lfo[i].set(2.13f*i,.141f+.0371f*i,rate);
        }
        low={}; dc={}; count=0;
        for (auto& d:diff) d.reset();
    }
    void set(float seconds, float brightness, float depth) noexcept {
        const float exponent=-.006907755f/seconds;
        for (int i=0;i<8;++i) loss[i]=r8*std::exp(exponent*ms[i]);
        lp=pole(brightness,rate);
        mod=depth*rate*.00039f;
    }
    Frame tick(Frame input) noexcept {
        Frame early=diff[0].tick(input,.656f);
        Frame spread=diff[2].tick(diff[1].tick(early,-.62f),.57f);
        if ((++count & 4095)==0) for (auto& o:lfo) o.correct();
        std::array<float,8> v;
        for (int i=0;i<8;++i) {
            float a=line[i].read(length[i]+mod*lfo[i].tick());
            low[i]+=lp*(a-low[i]);
            dc[i]+=hp*(low[i]-dc[i]);
            v[i]=low[i]-dc[i]*.67f;
        }
        Frame field{v[0]-v[1]+v[2]+v[3]-v[4]+v[5]-v[6]-v[7],
                    v[0]+v[1]-v[2]+v[3]+v[4]+v[5]+v[6]-v[7]};
        scatter(v);
        const float l=spread.l*.5f, r=spread.r*.5f;
        const std::array<float,8> send{l,-r,r,l,-l,r,l,r};
        for (int i=0;i<8;++i) line[i].push(send[i]+loss[i]*v[i]);
        return field*.235f+spread*.315f+early*.147f;
    }
};
} // namespace warp::network
