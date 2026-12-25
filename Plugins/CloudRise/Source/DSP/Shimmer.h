#pragma once
#include "Space.h"
namespace fd {
// Two offset delay heads with complementary Hann windows. The read velocity
// determines the pitch. The pitch shifter only feeds the wash, preserving the
// input transient and leaving the direct path at zero latency.
class Shimmer {
    network::Line<Frame> history;
    network::SVF aa0,aa1;
    network::Coeff filter{};
    float fs=0,size=0;
    double phase=0,delta=0;
public:
    void prepare(float rate) {
        fs=rate;
        size=std::round(rate*.082f); history.size(int(size)+12); reset();
    }
    void reset() noexcept {
        phase=0; history.reset(); aa0={}; aa1={};
    }
    void tune(float ratio) noexcept {
        filter=network::Coeff::make(std::min(13700.f,.42f*fs/std::max(1.f,ratio)),.7071f,fs);
        delta=(1.-ratio)/size;
    }
    Frame tick(Frame x) noexcept {
        history.push(aa1.low(aa0.low(x,filter),filter));
        phase=wrap(phase+delta);
        float a=float(phase),b=a>=.5f?a-.5f:a+.5f;
        float wa=.5f-.5f*std::cos(2*network::pi*a);
        return network::blend(history.cubic(3+b*size),history.cubic(3+a*size),wa);
    }
};
} // namespace fd
