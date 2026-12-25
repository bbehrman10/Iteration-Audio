#pragma once
#include "Base.h"
namespace fd {
enum ID { Mix, Output, Beat, FreeMs, Rush, FirstPitch, PitchStep, Repeats, Retain, Pattern,
    Width, Voice, Low, High, Duck, InputOn, HoldLoop, Kill, Tap, N=Tap+8 };
constexpr double divisions[]{0,.125,1./6,.25,1./3,.375,.5,2./3,.75,1,1.5,2};
template<class S> inline double baseTime(const S& s,double bpm) noexcept {
    double value=s[Beat]?divisions[int(s[Beat])]*60000./std::clamp(bpm,20.,999.):s[FreeMs];
    return std::clamp(value,25.,2000.);
}
template<class S> inline float onsetMs(const S& s,double bpm,int index) noexcept {
    double gap=baseTime(s,bpm),time=gap;
    double factor=std::exp2(-s[Rush]*.0047);
    for (int i=0;i<index;++i) {
        gap=std::clamp(gap*factor,24.,2400.);
        time+=gap;
    }
    return float(time);
}
template<class S> inline int semitones(const S& s,int i) noexcept {
    return std::clamp(int(s[FirstPitch])+int(s[PitchStep])*i,-24,24);
}
} // namespace fd
