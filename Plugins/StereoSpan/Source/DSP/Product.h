#pragma once
#include <cstdint>
#include <cmath>
#define FD_HAS_KEY 0
#define FD_VST_UID 0x755AFC96,0x80394286,0xBF8DB075,0x32F47145
#if defined(FD_VST)
#define FD_CLASS1(n) StereoSpanVST##n
#elif defined(FD_AU)
#define FD_CLASS1(n) StereoSpanAU##n
#else
#define FD_CLASS1(n) StereoSpanLocal##n
#endif
#define FD_CLASS(n) FD_CLASS1(n)
#define FDPanel FD_CLASS(Panel)
#define FDItem FD_CLASS(Item)
#define FDPlayer FD_CLASS(Player)
#define FDControl FD_CLASS(Control)
#define FDDelegate FD_CLASS(Delegate)
#define FDAUFactory StereoSpanAUFactory
namespace fd {
inline constexpr char title[]="Stereo Span", code[]="Ss84",subtitle[]="Stereo width",abbr[]="SS";
inline constexpr bool hasKey=FD_HAS_KEY;
inline constexpr unsigned signature=0x755AFC96,accent=0x62d6ff,deep=0x122638;
inline constexpr double tailSeconds=0.18;
inline constexpr double latencyMs=0;
inline int latencyFor(double sampleRate) noexcept {
    return int(std::round(.001*sampleRate*latencyMs));
}
} // namespace fd

