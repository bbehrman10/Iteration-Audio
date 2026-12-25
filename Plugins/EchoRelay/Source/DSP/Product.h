#pragma once
#include <cstdint>
#include <cmath>
#define FD_HAS_KEY 0
#define FD_VST_UID 0x5CDBC521,0x404D487F,0x8C45C0A3,0xCFE6959C
#if defined(FD_VST)
#define FD_CLASS1(n) EchoRelayVST##n
#elif defined(FD_AU)
#define FD_CLASS1(n) EchoRelayAU##n
#else
#define FD_CLASS1(n) EchoRelayLocal##n
#endif
#define FD_CLASS(n) FD_CLASS1(n)
#define FDPanel FD_CLASS(Panel)
#define FDItem FD_CLASS(Item)
#define FDPlayer FD_CLASS(Player)
#define FDControl FD_CLASS(Control)
#define FDDelegate FD_CLASS(Delegate)
#define FDAUFactory EchoRelayAUFactory
namespace fd {
inline constexpr char title[]="Echo Relay", code[]="Er70",subtitle[]="Pitch delay",abbr[]="ER";
inline constexpr bool hasKey=FD_HAS_KEY;
inline constexpr unsigned signature=0x5CDBC521,accent=0xb8ed6d,deep=0x14261F;
inline constexpr double tailSeconds=125;
inline constexpr double latencyMs=0;
inline int latencyFor(double sampleRate) noexcept {
    return int(std::round(.001*sampleRate*latencyMs));
}
} // namespace fd

