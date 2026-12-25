#pragma once
#include "Base.h"
namespace fd {
enum ID {
    Mix,Output,Freeze,Position,Pitch,Size,Density,Division,Spray,PitchSpread,
    Reverse,Window,Width,Feedback,Space,Tone,Drift,Interval,N
};
constexpr double intervals[]{0,.125,1./6,.25,1./3,.5,.75,1,2};
constexpr float memorySeconds=4;
} // namespace fd
