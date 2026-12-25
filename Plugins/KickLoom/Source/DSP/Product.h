#pragma once
#include <cstdint>
#include <cmath>
#define FD_HAS_KEY 0
#define FD_VST_UID 0x92DD9389,0x2EE846A7,0x95DCB1B5,0x9143EA35
#if defined(FD_VST)
#define FD_CLASS1(n) KickLoomVST##n
#elif defined(FD_AU)
#define FD_CLASS1(n) KickLoomAU##n
#else
#define FD_CLASS1(n) KickLoomLocal##n
#endif
#define FD_CLASS(n) FD_CLASS1(n)
#define FDPanel FD_CLASS(Panel)
#define FDItem FD_CLASS(Item)
#define FDPlayer FD_CLASS(Player)
#define FDControl FD_CLASS(Control)
#define FDDelegate FD_CLASS(Delegate)
#define FDAUFactory KickLoomAUFactory
namespace fd {
inline constexpr char title[]="Kick Loom", code[]="Kl34",subtitle[]="Kick designer",abbr[]="KL";
inline constexpr bool hasKey=FD_HAS_KEY;
inline constexpr unsigned signature=0x92DD9389,accent=0xff8b5c,deep=0x321B24;
inline constexpr double tailSeconds=0;
inline constexpr double latencyMs=0;
inline int latencyFor(double sampleRate) noexcept {
    return int(std::round(.001*sampleRate*latencyMs));
}
} // namespace fd

