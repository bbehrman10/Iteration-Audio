#pragma once
#include <cstdint>
#include <cmath>
#define FD_HAS_KEY 1
#define FD_VST_UID 0xA796D84F,0x6798473E,0xA35739DB,0xFAA10420
#if defined(FD_VST)
#define FD_CLASS1(n) CurvePilotVST##n
#elif defined(FD_AU)
#define FD_CLASS1(n) CurvePilotAU##n
#else
#define FD_CLASS1(n) CurvePilotLocal##n
#endif
#define FD_CLASS(n) FD_CLASS1(n)
#define FDPanel FD_CLASS(Panel)
#define FDItem FD_CLASS(Item)
#define FDPlayer FD_CLASS(Player)
#define FDControl FD_CLASS(Control)
#define FDDelegate FD_CLASS(Delegate)
#define FDAUFactory CurvePilotAUFactory
namespace fd {
inline constexpr char title[]="Curve Pilot", code[]="Cp17",subtitle[]="Rhythmic modulation",abbr[]="CP";
inline constexpr bool hasKey=FD_HAS_KEY;
inline constexpr unsigned signature=0xA796D84F,accent=0x64e4c0,deep=0x11231F;
inline constexpr double tailSeconds=96;
inline constexpr double latencyMs=0;
inline int latencyFor(double sampleRate) noexcept {
    return int(std::round(.001*sampleRate*latencyMs));
}
} // namespace fd

