#pragma once
#include <cstdint>
#include <cmath>
#define FD_HAS_KEY 0
#define FD_VST_UID 0x16E776BF,0xF602470D,0xA55E26E6,0xB0AADA7F
#if defined(FD_VST)
#define FD_CLASS1(n) VelvetHallVST##n
#elif defined(FD_AU)
#define FD_CLASS1(n) VelvetHallAU##n
#else
#define FD_CLASS1(n) VelvetHallLocal##n
#endif
#define FD_CLASS(n) FD_CLASS1(n)
#define FDPanel FD_CLASS(Panel)
#define FDItem FD_CLASS(Item)
#define FDPlayer FD_CLASS(Player)
#define FDControl FD_CLASS(Control)
#define FDDelegate FD_CLASS(Delegate)
#define FDAUFactory VelvetHallAUFactory
namespace fd {
inline constexpr char title[]="Velvet Hall", code[]="Vh86",subtitle[]="Modulated reverb",abbr[]="VH";
inline constexpr bool hasKey=FD_HAS_KEY;
inline constexpr unsigned signature=0x16E776BF,accent=0xff9dba,deep=0x30172E;
inline constexpr double tailSeconds=50;
inline constexpr double latencyMs=0;
inline int latencyFor(double sampleRate) noexcept {
    return int(std::round(.001*sampleRate*latencyMs));
}
} // namespace fd

