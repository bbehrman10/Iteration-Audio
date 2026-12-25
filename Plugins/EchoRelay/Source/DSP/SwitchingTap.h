#pragma once
#include "Space.h"
namespace fd::network {
// Two fixed taps trade places over a short crossfade. Fast automation
// queues the newest value and never interrupts an ongoing transition.
struct SwitchingTap {
    float a=0,b=0,p=1,speed=1;
    bool first=true;
    void reset(float fs,float seconds=.026f) noexcept {
        first=true; a=b=0; p=1; speed=1.f/(fs*seconds);
    }
    Frame read(const Line<Frame>& line,float target) noexcept {
        if (first) { a=b=target; first=false; }
        if (p>=1) {
            if (std::abs(b-target)<.01f) return line.read(b);
            a=b; b=target; p=0;
        }
        p=std::min(1.f,p+speed);
        return blend(line.read(a),line.read(b),p*p*(3-2*p));
    }
};
} // namespace fd::network
