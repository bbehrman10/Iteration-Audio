#pragma once
#include "Settings.h"
#include "Printer.h"
namespace fd {
class Engine {
public:
    const std::shared_ptr<Printer> printer=std::make_shared<Printer>();
    Engine();
    ~Engine();
    void prepare(double sr);
    void reset() noexcept;
    void begin(Context host) noexcept;
    Frame tick(Frame in,const State& s,bool bypass=false,Frame key={}) noexcept;
    void finish() noexcept;
    Meters meters() const noexcept { return meterFeed.read(); }
    double sampleRate() const noexcept;
private:
    struct Core;
    std::unique_ptr<Core> core;
    Feed meterFeed;
};
} // namespace fd

