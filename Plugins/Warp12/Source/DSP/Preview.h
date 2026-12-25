#pragma once
#include "Processor.h"
#include <array>
#include <cstdint>
#include <vector>

namespace warp::demo {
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
    std::uint64_t cue=0;
    double bpm=defaultBpm;
    int bars=4;
    Settings preset;
    enum Kind { buildAndDrop, buildOnly, fixed, wholeFile } kind=buildAndDrop;
    std::uint64_t barFrames(int numBars) const;
    std::uint64_t riseFrames() const { return barFrames(std::clamp(bars,1,32)); }
    bool fits() const;
    std::uint64_t length() const;
};

struct Position {
    std::uint64_t frame=0;
    bool playing=false;
    bool automatic=false;
    bool afterDrop=false;
    float value=0;
};

// One immutable clip, one render thread. The controller puts transport changes
// in a bounded single-producer queue. Continuous controls are independent.
class Playback {
public:
    explicit Playback(Audio source);
    enum Action { play,pause,rewind,seek,launch,drop,takeOver,stop };
    bool command(Action what, std::uint64_t cue=0, int bars=4) noexcept;
    void setAmount(float v) noexcept;
    std::atomic<int> program{0};
    std::atomic<bool> bypass{false};
    std::atomic<double> tempo{defaultBpm};
    void render(float* left,float* right,int count,bool audition=true) noexcept;
    Position position() const noexcept;
    Display display() const noexcept;
    const Audio clip;
private:
    Processor effect;
    struct Message { Action what; std::uint64_t cue; int bars; double bpm; };
    std::array<Message,128> pending{};
    std::atomic<unsigned> read{0},write{0};
    std::atomic<float> manual{0}, automation{0};
    std::atomic<std::uint64_t> positionBits{0};
    std::uint64_t cursor=0,origin=0,elapsed=0,dropAt=0,endAt=0;
    bool running=false,autoBuild=false,returnToCue=false;
    double buildTempo=defaultBpm;
    float fade=0, increment=0;
    Frame last,fadeFrom;
    void receive() noexcept;
};
// Offline rendering shares the exact control trajectory and processor, with
// monitor fades disabled. Call only from outside the audio thread.
class Bounce {
public:
    explicit Bounce(const Plan& plan);
    int read(float* l,float* r,int capacity) noexcept;
    std::uint64_t length() const { return total; }
private:
    Playback session;
    std::uint64_t total,remaining,start=0,end=0;
};
} // namespace warp::demo
