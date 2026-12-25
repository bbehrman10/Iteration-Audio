#pragma once
#include <cstdint>
#include <cmath>
#define FD_HAS_KEY 0
#define FD_VST_UID 0xDD22143B,0x889A4C5B,0xBA6547A0,0xFD2C0006
#if defined(FD_VST)
#define FD_CLASS1(n) TapeBloomVST##n
#elif defined(FD_AU)
#define FD_CLASS1(n) TapeBloomAU##n
#else
#define FD_CLASS1(n) TapeBloomLocal##n
#endif
#define FD_CLASS(n) FD_CLASS1(n)
#define FDPanel FD_CLASS(Panel)
#define FDItem FD_CLASS(Item)
#define FDPlayer FD_CLASS(Player)
#define FDControl FD_CLASS(Control)
#define FDDelegate FD_CLASS(Delegate)
#define FDAUFactory TapeBloomAUFactory
namespace fd {
inline constexpr char title[]="Tape Bloom", code[]="Tb61",subtitle[]="Vintage color",abbr[]="TB";
inline constexpr bool hasKey=FD_HAS_KEY;
inline constexpr unsigned signature=0xDD22143B,accent=0xff8d55,deep=0x331B14;
inline constexpr double tailSeconds=12;
inline constexpr double latencyMs=8;
inline int latencyFor(double sampleRate) noexcept {
    return int(std::round(.001*sampleRate*latencyMs));
}
} // namespace fd

