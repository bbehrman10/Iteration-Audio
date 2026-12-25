#pragma once
#include "Settings.h"
#include <array>
#include <cstdint>
#include <vector>

namespace fd::demo {
inline constexpr double defaultBpm=120;
struct Clip {
    double sampleRate = 48000;
    double tempo = defaultBpm;
    std::vector<Frame> frames;
    std::array<float,720> peaks{};
    void scan();
    double estimateTempo() const;
};
using Audio = std::shared_ptr<const Clip>;

struct Plan {
    Audio audio;
    std::size_t length() const {return audio?audio->frames.size():0;}
};
class Bounce {
    Audio audio;
    std::size_t at=0;
public:
    explicit Bounce(const Plan& plan):audio(plan.audio) {}
    int read(float* l,float* r,int max) {
        int n=0;
        while (at<audio->frames.size() && n<max) {
            auto x=audio->frames[at++];
            l[n]=x.l; r[n]=x.r; ++n;
        }
        return n;
    }
};
} // namespace fd::demo
