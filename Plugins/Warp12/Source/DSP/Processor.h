#pragma once

#include "Programs.h"
#include <atomic>
#include <memory>

namespace warp {

struct Frame {
    float l = 0, r = 0;
    constexpr Frame operator+(Frame b) const noexcept { return {l+b.l, r+b.r}; }
    constexpr Frame operator-(Frame b) const noexcept { return {l-b.l, r-b.r}; }
    constexpr Frame operator*(float a) const noexcept { return {l*a, r*a}; }
    constexpr Frame swap() const noexcept { return {r,l}; }
    constexpr float power() const noexcept { return (l*l+r*r)*.5f; }
    constexpr Frame width(float s) const noexcept {
        const float m = (l+r)*.5f, d = (l-r)*(.5f*s);
        return {m+d, m-d};
    }
};

struct Display {
    float bpm = defaultBpm, left = 0, right = 0, cutoff = 0;
    bool sync = false;
    std::uint32_t tick = 0;
};

// Single writer (render callback), arbitrary GUI readers. No buffer pointers
// or queue ownership ever cross this boundary.
class Meters {
public:
    void publish(Display d) noexcept {
        tempo.store(d.sync ? d.bpm : -d.bpm, std::memory_order_relaxed);
        l.store(d.left, std::memory_order_relaxed);
        r.store(d.right, std::memory_order_relaxed);
        hp.store(d.cutoff, std::memory_order_relaxed);
        serial.fetch_add(1, std::memory_order_release);
    }
    Display read() const noexcept {
        const auto id=serial.load(std::memory_order_acquire);
        const auto t = tempo.load(std::memory_order_relaxed);
        return {std::abs(t),l.load(std::memory_order_relaxed),r.load(std::memory_order_relaxed),
                hp.load(std::memory_order_relaxed), t>0,id};
    }
private:
    std::atomic<std::uint32_t> serial{0};
    std::atomic<float> tempo{-defaultBpm}, l{0}, r{0}, hp{0};
};
static_assert(std::atomic<float>::is_always_lock_free);

class Processor {
public:
    Processor();
    ~Processor();
    Processor(const Processor&) = delete;
    Processor& operator=(const Processor&) = delete;
    void prepare(double sampleRate); // the only call that allocates delay memory
    void reset() noexcept;
    // Call once for each render slice. A NaN beat runs the LFO from its last phase.
    void begin(double bpm, double beat = NAN) noexcept;
    Frame tick(Frame in, Settings settings) noexcept;
    void end() noexcept;
    const Meters& meters() const noexcept { return screen; }
    double sampleRate() const noexcept;
private:
    class Core;
    std::unique_ptr<Core> dsp;
    Meters screen;
};

// Preserve the enclosing host's floating-point environment.
struct QuietFloats {
    QuietFloats() noexcept;
    ~QuietFloats();
private:
    std::uint64_t saved = 0;
};

} // namespace warp
