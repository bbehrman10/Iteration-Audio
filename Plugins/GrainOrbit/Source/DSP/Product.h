#pragma once
#include <cstdint>
#include <cmath>
#define FD_HAS_KEY 0
#define FD_VST_UID 0x72AB2650,0x43E44ABA,0x9394B15D,0x244B9BC9
#if defined(FD_VST)
#define FD_CLASS1(n) GrainOrbitVST##n
#elif defined(FD_AU)
#define FD_CLASS1(n) GrainOrbitAU##n
#else
#define FD_CLASS1(n) GrainOrbitLocal##n
#endif
#define FD_CLASS(n) FD_CLASS1(n)
#define FDPanel FD_CLASS(Panel)
#define FDItem FD_CLASS(Item)
#define FDPlayer FD_CLASS(Player)
#define FDControl FD_CLASS(Control)
#define FDDelegate FD_CLASS(Delegate)
#define FDAUFactory GrainOrbitAUFactory
namespace fd {
inline constexpr char title[]="Grain Orbit", code[]="Go24",subtitle[]="Granular processor",abbr[]="GO";
inline constexpr bool hasKey=FD_HAS_KEY;
inline constexpr unsigned signature=0x72AB2650,accent=0xc0a1ff,deep=0x211736;
inline constexpr double tailSeconds=25;
inline constexpr double latencyMs=0;
inline int latencyFor(double sampleRate) noexcept {
    return int(std::round(.001*sampleRate*latencyMs));
}
} // namespace fd

