#pragma once
namespace fd {
enum ID { Rise, Output, Time, Division, BPM, Decay, Pitch, Tone, Width, Gap, Combined, Clock, N };
inline constexpr double beats[]{0,.5,1,1.5,2,3,4,8,16};
} // namespace fd
