#pragma once
#include <cstdint>
#include <cmath>
#define FD_HAS_KEY 0
#define FD_VST_UID 0x19378791,0xAE2B4DDB,0xA0DEDB27,0x1BA2A89A
#if defined(FD_VST)
#define FD_CLASS1(n) CloudRiseVST##n
#elif defined(FD_AU)
#define FD_CLASS1(n) CloudRiseAU##n
#else
#define FD_CLASS1(n) CloudRiseLocal##n
#endif
#define FD_CLASS(n) FD_CLASS1(n)
#define FDPanel FD_CLASS(Panel)
#define FDItem FD_CLASS(Item)
#define FDPlayer FD_CLASS(Player)
#define FDControl FD_CLASS(Control)
#define FDDelegate FD_CLASS(Delegate)
#define FDAUFactory CloudRiseAUFactory
namespace fd {
inline constexpr char title[]="Cloud Rise", code[]="Cr45",subtitle[]="Transition wash",abbr[]="CR";
inline constexpr bool hasKey=FD_HAS_KEY;
inline constexpr unsigned signature=0x19378791,accent=0xffcd54,deep=0x282035;
inline constexpr double tailSeconds=50;
inline constexpr double latencyMs=0;
inline int latencyFor(double sampleRate) noexcept {
    return int(std::round(.001*sampleRate*latencyMs));
}
} // namespace fd

