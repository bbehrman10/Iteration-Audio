#pragma once
#include <algorithm>
#include <array>
#include <atomic>
#include <bit>
#include <cmath>
#include <cctype>
#include <cstdint>
#include <cstdlib>
#include <cstdio>
#include <cstring>
#include <limits>
#include <memory>
#include <numbers>
#include <string>
#include <string_view>
#include <vector>
#if defined(__x86_64__)
#include <xmmintrin.h>
#endif

namespace fd {
struct Frame {
    float l=0,r=0;
    constexpr Frame operator+(Frame b) const noexcept { return {l+b.l,r+b.r}; }
    constexpr Frame operator-(Frame b) const noexcept { return {l-b.l,r-b.r}; }
    constexpr Frame operator*(float k) const noexcept { return {l*k,r*k}; }
    constexpr Frame operator*(Frame b) const noexcept { return {l*b.l,r*b.r}; }
    constexpr float mono() const noexcept { return .5f*(l+r); }
    constexpr float power() const noexcept { return .5f*(l*l+r*r); }
    float peak() const noexcept { return std::max(std::abs(l),std::abs(r)); }
    constexpr Frame swap() const noexcept { return {r,l}; }
    constexpr Frame width(float w) const noexcept {
        float a=mono(),b=(l-r)*(.5f*w);
        return {a+b,a-b};
    }
};
inline float clamp01(double x) noexcept { return std::isfinite(x)?float(std::clamp(x,0.,1.)):0; }
inline float dbGain(float db) noexcept { return std::exp2(db*.1660964f); }
inline float asDb(float x) noexcept { return 20*std::log10(std::max(.000001f,x)); }
inline double wrap(double a) noexcept { return a-std::floor(a); }
inline Frame finite(Frame f) noexcept {
    return {std::isfinite(f.l)?f.l:0,std::isfinite(f.r)?f.r:0};
}
inline float guardPeak(float v) noexcept {
    if (!std::isfinite(v)) return 0;
    if (std::abs(v)<.83f) return v;
    return std::copysign(.83f+.163f*std::tanh((std::abs(v)-.83f)/.163f),v);
}
inline Frame protect(Frame v) noexcept { return {guardPeak(v.l),guardPeak(v.r)}; }
struct NoDenormals {
    std::uint64_t old=0;
    NoDenormals() noexcept {
#if defined(__aarch64__)
        asm volatile("mrs %0, fpcr" : "=r"(old));
        auto tmp=old|(std::uint64_t(1)<<24);
        asm volatile("msr fpcr, %0" :: "r"(tmp));
#elif defined(__x86_64__)
        old=_mm_getcsr(); _mm_setcsr(unsigned(old)|0x8040);
#endif
    }
    ~NoDenormals() noexcept {
#if defined(__aarch64__)
        asm volatile("msr fpcr, %0" :: "r"(old));
#elif defined(__x86_64__)
        _mm_setcsr(unsigned(old));
#endif
    }
};

// Control-rate timing and spread use a repeatable sequence on every render.
struct Scatter {
    unsigned seed=73471231;
    float next() noexcept {
        seed^=seed<<13; seed^=seed>>17; seed^=seed<<5;
        return float(seed>>8)*(1.f/16777216.f);
    }
    float signedValue() noexcept { return next()*2-1; }
};
struct Param {
    std::string label,unit;
    float low=0,high=100,initial=0;
    int precision=1;
    std::vector<std::string> items;
    bool stepped=false;
    bool exponential=false;
    bool toggle() const { return items.size()==2 && items[0]=="Off" && items[1]=="On"; }
    int steps() const noexcept { return stepped?int(high-low):0; }
    float limit(float value) const noexcept {
        if (!std::isfinite(value)) return initial;
        value=std::clamp(value,low,high);
        return stepped?std::round(value):value;
    }
    float fromUnit(double x) const noexcept {
        // Preserve projected frequency values and exact unity during host
        // read/write cycles. Narrow to float only at the final parameter.
        if (!(x>0)) return low;
        if (x>=1) return high;
        double plain=exponential?low*std::pow(double(high)/low,x):low+(double(high)-low)*x;
        if (std::abs(plain)<1.e-12 && low<=0 && high>=0) plain=0;
        return limit(float(plain));
    }
    double toUnit(float x) const noexcept {
        x=limit(x);
        return exponential?std::log(double(x)/low)/std::log(double(high)/low):(double(x)-low)/(high-low);
    }
    std::string display(float x,bool units=true) const {
        x=limit(x);
        if (!items.empty()) return items[std::size_t(x-low)];
        char b[48]{};
        if (std::abs(x)<.0001f) x=0;
        std::snprintf(b,sizeof b,"%.*f",precision,x);
        std::string t=b;
        if (precision>0) {
            while (t.ends_with("0")) t.pop_back();
            if (t.ends_with(".")) t.pop_back();
        }
        if (units && !unit.empty()) t+=(unit=="%"?"":" ")+unit;
        return t;
    }
    bool parse(std::string s,float& v) const {
        auto clean=[](std::string t) {
            std::string out;
            for (unsigned char c:t) if (c>32) out+=c==','?'.':char(std::tolower(c));
            return out;
        };
        s=clean(s);
        for (std::size_t i=0;i<items.size();++i)
            if (s==clean(items[i])) { v=low+float(i); return true; }
        if (!unit.empty() && s.ends_with(clean(unit))) s.resize(s.size()-unit.size());
        bool kilo=unit=="Hz" && s.ends_with("k");
        if (kilo) s.pop_back();
        char* end=nullptr;
        float f=std::strtof(s.c_str(),&end)*(kilo?1000:1);
        if (!std::isfinite(f) || !end || *end || end==s.c_str()) return false;
        v=limit(f);
        return true;
    }
};
inline Param linear(std::string name,float lo,float hi,float d,std::string unit="",int decimals=1,bool discrete=false) {
    return {name,unit,lo,hi,d,decimals,{},discrete,false};
}
inline Param level(std::string name,float d) { return linear(name,0,100,d,"%"); }
inline Param frequency(std::string name,float lo,float hi,float d) {
    return {name,"Hz",lo,hi,d,0,{},false,true};
}
inline Param options(std::string name,std::vector<std::string> values,int d=0) {
    return {name,"",0,float(values.size()-1),float(d),0,values,true,false};
}
inline Param flip(std::string name,bool d=true) { return options(name,{"Off","On"},int(d)); }
struct Context {
    double bpm=0,beat=NAN;
    bool keyConnected=false;
};
constexpr int scopeSize=320;
struct Dot {
    float phase=0,speed=0,pan=0,weight=0;
};
struct Meters {
    Frame before,after;
    float bpm=120,phase=0,activity=0,aux=0,amount=0,progress=0;
    bool synced=false,keyActive=false;
    unsigned serial=0;
    std::array<float,scopeSize> input{},output{};
    std::array<Dot,40> marks{};
};

// Only the render thread publishes. It skips a display update rather than
// waiting on an editor, and never allocates or locks the OS audio thread.
class Feed {
    mutable std::atomic_flag copying{};
    Meters data;
public:
    void publish(const Meters& m) noexcept {
        if (copying.test_and_set(std::memory_order_acquire)) return;
        data=m;
        copying.clear(std::memory_order_release);
    }
    Meters read() const noexcept {
        while (copying.test_and_set(std::memory_order_acquire)) {}
        auto m=data;
        copying.clear(std::memory_order_release);
        return m;
    }
};
} // namespace fd

