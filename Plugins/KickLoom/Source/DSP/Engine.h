#pragma once
#include "Preview.h"
#include <functional>
#include <mutex>
namespace fd {
using demo::Clip;
using demo::Audio;
struct Section {
    std::size_t first=0,last=0;
    std::size_t size() const noexcept { return last>first?last-first:0; }
    bool operator==(const Section&) const=default;
};
struct Result {
    Audio hit;
    double measured=0;
    float confidence=0;
    float peak=0;
    double duration=0;
};
struct Estimate {double hz=0;float confidence=0;};
Estimate estimate(const Clip& clip,Section range);
Section onset(const Clip& clip);
Section clampTo(Section range,std::size_t count);
double duration(const State&,double hostBpm);
Result generate(Audio raw,Section range,const State&,double hostBpm,const std::function<bool()>& cancel={});
Audio crop(Audio source,Section range);
Audio previewFour(Audio source,double bpm);
Audio starter();

// Audio-thread capture and preview. No file or UI calls in tick(). The editor
// copies only the published, immutable prefix of the recording buffer.
class Recorder {
    struct Take {
        double rate;
        std::vector<Frame> samples;
        std::atomic<std::size_t> ready{0};
        std::atomic<std::uint32_t> serial{0};
        std::size_t cursor=0;
        bool found=false;
        explicit Take(double sr):rate(sr),samples(std::size_t(sr*15)) {}
    };
    mutable std::mutex swapLock;
    std::shared_ptr<Take> take;
    std::atomic<unsigned> epoch{0},arm{0};
    struct Preview { Audio clip; double step=0; };
    std::array<Preview,8> pending{};
    std::atomic<unsigned> issued{0},consumed{0};
    std::atomic<bool> sounding{false};
    double position=0;
    unsigned playing=0;
    double sr=48000;
    std::shared_ptr<Take> current() const;
public:
    // Main-thread editor state and a bounded copy of the selected sample
    // for VST3 recall. Neither is accessed by the audio callback.
    struct Saved {Audio source; Section range; unsigned revision=0;};
    mutable std::mutex storeLock;
    Saved saved;
    std::atomic<unsigned> revision{0};
    void remember(Audio src,Section range,bool publish);
    Saved recall() const;
    Audio source;
    Section region{};
    std::string name,filePath;
    std::atomic<double> tempo{0};
    void prepare(double sampleRate);
    void reset() noexcept;
    void start();
    void cancel() noexcept;
    bool armed() const { return arm.load()!=0; }
    double seconds() const;
    bool full() const;
    Audio finish();
    bool preview(Audio);
    bool busy() const { return sounding.load() || issued.load()!=consumed.load(); }
    bool readPlaying() const { return sounding.load(); }
    bool tick(Frame input,Frame& replace,bool bypass) noexcept;
};
} // namespace fd
