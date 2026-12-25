#pragma once
#include "Base.h"
namespace fd {
enum ID {Mix, Output, Rise, Cycle, Release, Division, Voice, Bend, Floor, Bloom, Echo,
         Spark, Length, Spread, Shade, N};
constexpr double times[]{.125,1./6,.25,1./3,.5,.75,1.,1.5};
constexpr double bars[]{0,1,2,4,8,16,32};
inline float trajectory(float amount,float curve) noexcept {
    float c=curve*.008f;
    return clamp01(amount*(1-c)/(1+c-2*c*amount));
}
} // namespace fd
