#pragma once
#include "Base.h"
namespace fd {
enum ID { Mix,Output,Room,Color,Pre,Grid,Decay,Size,Density,Early,BassTime,Damping,
          LowCut,HighCut,Drift,Speed,Width,Duck,Freeze,N };
constexpr double division[]{0,1./16,1./8,1./6,1./4,1./3,.5,.75,1};
template<class S> double waitMs(const S& s,double tempo) noexcept {
    return s[Grid]>0?division[int(s[Grid])]*60000./std::clamp(tempo,20.,999.):s[Pre];
}
} // namespace fd
