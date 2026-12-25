#pragma once
#include <cstdint>
#include <cmath>
#define FD_HAS_KEY 0
#define FD_VST_UID 0x942CC510,0xE6E041F9,0xB27539D4,0x2CB208F6
#if defined(FD_VST)
#define FD_CLASS1(n) ReverseLiftVST##n
#elif defined(FD_AU)
#define FD_CLASS1(n) ReverseLiftAU##n
#else
#define FD_CLASS1(n) ReverseLiftLocal##n
#endif
#define FD_CLASS(n) FD_CLASS1(n)
#define FDPanel FD_CLASS(Panel)
#define FDItem FD_CLASS(Item)
#define FDPlayer FD_CLASS(Player)
#define FDControl FD_CLASS(Control)
#define FDDelegate FD_CLASS(Delegate)
#define FDAUFactory ReverseLiftAUFactory
namespace fd {
inline constexpr char title[]="Reverse Lift", code[]="Rl57",subtitle[]="Reverse reverb",abbr[]="RL";
inline constexpr bool hasKey=FD_HAS_KEY;
inline constexpr unsigned signature=0x942CC510,accent=0x65c8ff,deep=0x0E2541;
inline constexpr double tailSeconds=0;
inline constexpr double latencyMs=0;
inline int latencyFor(double sampleRate) noexcept {
    return int(std::round(.001*sampleRate*latencyMs));
}
} // namespace fd

