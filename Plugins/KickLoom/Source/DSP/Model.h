#pragma once
#include "Base.h"
namespace fd {
enum ID {
    Click, Output, Trim, FilterHz, Nudge, Flip, Body, Root, Cents, Length, PitchDrop,
    Sweep, Shape, Drive, BPM, Clock, Layer, Amplitude, PitchCurve=Amplitude+13, N=PitchCurve+13
};
constexpr int lowestNote=21;
constexpr const char* noteNames[]{"C","C#","D","D#","E","F","F#","G","G#","A","A#","B"};
inline double hz(double midi) noexcept {return 440.*std::exp2((midi-69.)/12.);}
inline double note(double freq) noexcept {return 69.+12.*std::log2(std::max(1.,freq)/440.);}
inline const char* pitchClass(double freq) noexcept {return noteNames[(int(std::round(note(freq)))+120)%12];}
inline std::string tag(double freq) {
    char value[64]{};
    std::snprintf(value,sizeof(value),"%s  %.1f Hz",pitchClass(freq),freq);
    return value;
}
template<class S> inline double fundamental(const S& s) noexcept {
    return hz(lowestNote+s[Root]+.01*s[Cents]);
}
constexpr int point(int lane,int i) {return (lane?PitchCurve:Amplitude)+i;}
using Envelope=std::array<float,13>;
constexpr Envelope amp{95,100,93,84,73,62,50,39,29,20,12,5,0};
constexpr Envelope bend{100,61,39,28,19,13,9,5,3,1.6f,.8f,.4f,0};
template<class S> inline float curve(const S& s,int lane,double progress) noexcept {
    float p=13*clamp01(progress);
    int i=std::min(12,int(p));
    float x=p-i;
    float a=s[point(lane,i)],b=i==12?0.f:s[point(lane,i+1)];
    return (a+(b-a)*x*x*(3-2*x))*.01f;
}
} // namespace fd
