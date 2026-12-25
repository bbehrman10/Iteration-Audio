#pragma once
#include "Base.h"
namespace fd {
// Editor-initiated, wet-only take. Allocation and file access stay on the
// user interface thread. The audio writer never waits or takes a mutex.
class Printer {
    std::atomic_flag busy{};
    std::atomic<bool> running{false};
    std::atomic<int> cursor{0};
    std::atomic<double> rate{0};
    std::vector<Frame> buffer;
    double recordedRate=0;
    static_assert(std::atomic<double>::is_always_lock_free);
    void lockUI() noexcept { while (busy.test_and_set(std::memory_order_acquire)) {} }
public:
    void prepare(double sr) noexcept {
        if (rate.exchange(sr)!=sr) running.store(false);
    }
    bool start() {
        double sr=rate.load();
        if (!(sr>=8000 && sr<=384000)) return false;
        std::vector<Frame> fresh;
        try { fresh.resize(size_t(std::round(sr*30))); } catch (...) { return false; }
        lockUI();
        buffer.swap(fresh); recordedRate=sr; cursor=0; running=true;
        busy.clear(std::memory_order_release);
        return true;
    }
    void stop() noexcept {
        running=false;
        lockUI(); busy.clear(std::memory_order_release);
    }
    bool active() const noexcept { return running.load(std::memory_order_acquire); }
    int frames() const noexcept { return cursor.load(std::memory_order_acquire); }
    double sampleRate() const noexcept {return recordedRate;}
    const Frame* data() const noexcept {return buffer.data();}
    void write(Frame x) noexcept {
        if (!running.load(std::memory_order_relaxed)) return;
        if (busy.test_and_set(std::memory_order_acquire)) return;
        if (running.load(std::memory_order_acquire)) {
            auto i=cursor.load(std::memory_order_relaxed);
            if (i<int(buffer.size()) && recordedRate==rate.load(std::memory_order_relaxed)) {
                buffer[i]=finite(x); cursor.store(++i,std::memory_order_release);
                if (i==int(buffer.size())) running=false;
            } else running=false;
        }
        busy.clear(std::memory_order_release);
    }
};
} // namespace fd
