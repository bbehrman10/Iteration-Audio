#pragma once
#include "Base.h"
namespace fd {
enum ID {
    Mix,Output,Rate,Trigger,Offset,Smooth,Threshold,Hold,Detect,Mode,Resonance,Edge,
    VolumeDepth,FilterDepth,PanDepth,VolumeBend,FilterBend,PanBend,
    VolumeOn,FilterOn,PanOn,Points,
    LegacyCount=Points+3*17, StutterOn=LegacyCount, StutterDepth, StutterBend,
    Slice, Gate, Direction, StutterPoints, N=StutterPoints+17
};
// Version 1.0 exported 72 parameters and bypass at VST ID 72.
// New controls follow that ID. AU and JSON keep their contiguous indices.
static_assert(LegacyCount==72);
constexpr int hostID(int i) { return i==N ? LegacyCount : i>=LegacyCount ? i+1 : i; }
constexpr int localID(int i) { return i==LegacyCount ? N : i>LegacyCount ? i-1 : i; }
constexpr int point(int lane,int index) { return (lane==3?StutterPoints:Points+lane*17)+index; }
constexpr int enabled(int lane) { return lane==3?StutterOn:VolumeOn+lane; }
constexpr int depthID(int lane) { return lane==3?StutterDepth:VolumeDepth+lane; }
constexpr int bendID(int lane) { return lane==3?StutterBend:VolumeBend+lane; }
constexpr double slices[]{.0625,1./12,.125,1./6,.25,1./3,.5,2./3,1.};
constexpr float periods[]{.125f,.25f,1.f/3,.5f,2.f/3,.75f,1,1.5f,2,4,8,16,32};
constexpr const char* lanes[]{"Volume","Filter","Pan","Stutter"};
constexpr int patterns=9;
constexpr const char* patternNames[patterns]{
    "Pump","Kick","Gate","Double","Chop","Swell","Fall","Sine","Flat"
};
using Shape=std::array<float,17>;
inline constexpr Shape bank[patterns]{
    {0,2,13,36,63,83,94,99,100,100,100,100,100,100,100,100,100},
    {0,0,44,83,98,100,100,100,100,100,100,100,100,100,100,100,100},
    {100,100,100,100,100,100,100,100,0,0,0,0,0,0,0,0,0},
    {0,13,58,90,100,100,100,88,0,12,56,89,100,100,100,94,100},
    {100,100,18,8,100,95,16,4,100,90,7,5,100,100,19,0,0},
    {0,2,3,5,8,12,16,21,27,34,42,51,61,72,83,93,100},
    {100,97,88,78,67,56,45,37,29,22,15,11,8,5,3,1,0},
    {50,69,85,96,100,96,85,69,50,31,15,4,0,4,15,31,50},
    {100,100,100,100,100,100,100,100,100,100,100,100,100,100,100,100,100}
};
template<class S> inline void shape(S& s,int lane,int index) {
    for (int j=0;j<=16;++j) s[point(lane,j)]=bank[index][j];
}
template<class S> inline float curve(const S& s,int lane,float x) noexcept {
    float t=std::clamp(x,0.f,1.f)*16;
    int i=std::min(15,int(t));
    float a=s[point(lane,i)],b=s[point(lane,i+1)];
    float skew=s[bendID(lane)]*.0096f;
    t-=float(i);
    // Keep every node exact. The bend changes the approach within a cell.
    if (skew!=0) t=t*(1-skew)/(1+skew-2*skew*t);
    return (a+(b-a)*t)*.01f;
}
} // namespace fd

