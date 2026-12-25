#pragma once
#include "Settings.h"
namespace fd {
class Engine {
public:
    Engine();
    ~Engine();
    void prepare(double sr);
    void reset() noexcept;
    void begin(Context host) noexcept;
    Frame tick(Frame in,const State& s,bool bypass=false,Frame key={}) noexcept;
    bool transparent() const noexcept;
    void finish() noexcept;
    Meters meters() const noexcept { return meterFeed.read(); }
    double sampleRate() const noexcept;
private:
    struct Core;
    std::unique_ptr<Core> core;
    Feed meterFeed;
};
} // namespace fd

