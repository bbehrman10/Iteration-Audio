#pragma once
#include "Engine.h"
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
    Audio audio,key;
    State values=initial();
    double bpm=defaultBpm;
    bool follow=false,bypass=false,tail=false;
    double extraSeconds=6;
    std::uint64_t length() const;
};
struct Playhead { std::uint64_t frame=0; bool playing=false; };
struct Key {
    explicit Key(Audio side,bool sync);
    Frame at(std::uint64_t frame,double bpm,double sampleRate) const noexcept;
    const Audio sample;
    const bool follow;
};
class Playback {
public:
    explicit Playback(const Plan& plan);
    enum Action { play,pause,stop,seek };
    bool command(Action what,std::uint64_t cursor=0) noexcept;
    Controls params;
    std::atomic<double> tempo{defaultBpm};
    void render(float* left,float* right,int count) noexcept;
    Playhead position() const noexcept;
    Snapshot snapshot() const;
    auto take() const {return effect.printer;}
    const Audio clip;
    const Key key;
private:
    Engine effect;
    struct Message { Action what; std::uint64_t cursor; };
    std::array<Message,128> pending{};
    std::atomic<unsigned> read{0},write{0};
    std::atomic<std::uint64_t> bits{0};
    std::uint64_t cursor=0;
    bool running=false;
    float fade=0,step=0;
    Frame last,from;
    void receive() noexcept;
};
class Bounce {
public:
    explicit Bounce(const Plan& plan);
    int read(float* left,float* right,int capacity) noexcept;
private:
    Plan p;
    Engine effect;
    Key key;
    std::uint64_t cursor=0,start=0,total=0;
};
} // namespace fd::demo
