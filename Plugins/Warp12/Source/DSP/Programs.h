#pragma once

#include <algorithm>
#include <array>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <string_view>

namespace warp {

enum Parameter : int { build = 0, mode, bypass, count };
constexpr int numModes = 12;
constexpr double defaultBpm = 128.0;
constexpr double tailSeconds = 24.0;

inline float unit(double x) noexcept {
    return std::isfinite(x) ? float(std::clamp(x, 0., 1.)) : 0.f;
}
inline int modeIndex(int m) noexcept { return std::clamp(m, 0, numModes - 1); }
inline int normalizedMode(double x) noexcept { return int(unit(x) * (numModes - 1) + .5f); }
inline double normalizeMode(int i) noexcept { return double(modeIndex(i)) / (numModes - 1); }

struct Settings {
    float amount = 0;
    int program = 0;
    bool mutedFX = false;
};

// End points for twelve continuously variable patches. Delay taps are fractions
// of a whole note. The feedback loop has unity-or-less total tap weight.
struct Patch {
    float cutoff, q, focus;
    float eighth, quarter, half, echo, feedback, bounce;
    float space, seconds, brightness, width;
    float flange, comb, pan, pulse;
    float pitch, semitones, climb, shimmer;
    float drive, dry, roll=0;

    static Patch mix(const Patch& a, const Patch& b, float t) noexcept;
};
struct Program {
    const char* name;
    const char* character;
    const char* division;
    Patch patch;
};

inline constexpr std::array<Program, numModes> programs {{
    {"HORIZON", "Wide stereo wash", "1/4 + 1/2",
     {650, .83, .03, 0,.66,.34, .46,.49,.33,  1.31,5.5,8400,1.42, .12,.21, .08,0,  0,0,0,0, .06,.66}},
    {"FLARE", "Bright slap & bloom", "1/8 + 1/4",
     {855,1.04,.13, .72,.28,0, .73,.31,.42, 1.22,2.2,12800,1.29, .14,.12, .14,0, .65,12,0,.37, .24,.66}},
    {"FLYBY", "Rotating ping-pong", "1/4",
     {570,.89,0, 0,1,0, .93,.69,.95, .34,3.2,7900,1.40, .06,.11, .94,0, 0,0,0,0, .05,.85}},
    {"ECLIPSE", "Dark cavern", "1/2",
     {510,1.1,.32, 0,0,1, .67,.68,.52, 1.56,8.2,3100,1.13, .14,.16,.07,0, .47,-12,0,.10, .09,.54}},
    {"DIVE", "Falling pitch echoes", "1/4",
     {775,.94,.02, 0,1,0, .57,.55,.72, .53,3.4,6700,1.18, .18,.26,.17,0, .91,-7,1,.23, .08,.66}},
    {"JETWASH", "Sweeping jet flange", "1/8 + 1/2",
     {730,1.08,.19, .64,0,.36, .43,.56,.43, .58,3.8,6300,1.18, .96,.77,.12,0, 0,0,0,0, .13,.76}},
    {"CLIMB", "Rising octave repeats", "1/8",
     {820,.93,.06, 1,0,0, .58,.68,.63, .61,4.3,9400,1.24, .08,.31,.17,0, 1.04,12,1,.43, .12,.62}},
    {"AURORA", "Shimmer hall", "1/2",
     {610,.87,0, 0,0,1, .68,.73,.40, 1.56,10.4,10600,1.04, .06,.14,.04,0, .55,12,0,1.26, .03,.43}},
    {"ROTOR", "Tempo gate", "1/8 + 1/4",
     {690,.93,.13, .58,.42,0, .58,.53,.77, .55,3.6,7200,1.32, .11,.13,.12,1.07, 0,0,0,0, .11,.89,.56}},
    {"GLINT", "Stereo ricochet", "1/8",
     {940,1.02,.08, 1,0,0, 1.05,.75,1, .22,2.2,11600,1.38, .08,.19,.23,.09, .10,12,0,.12, .09,.63}},
    {"AIRLOCK", "Resonant suction", "1/4 + 1/2",
     {1600,1.52,.92, 0,.64,.36, .49,.56,.39, .87,5.2,5300,1.17, .36,-.48,.13,.03, 0,0,0,0, .17,.78}},
    {"IGNITION", "Accelerating liftoff", "1/8 + 1/4",
     {1190,1.22,.19, .69,.31,0, .81,.72,.81, .88,4.5,8600,1.29, .54,.59,.30,.88, .81,19,1,.44, .83,.57,1}},
}};

inline Patch Patch::mix(const Patch& a, const Patch& b, float t) noexcept {
    const auto fade = [=](float x, float y) { return x + t * (y - x); };
#define BLEND(p) fade(a.p, b.p)
    return {BLEND(cutoff), BLEND(q), BLEND(focus), BLEND(eighth), BLEND(quarter), BLEND(half),
            BLEND(echo), BLEND(feedback), BLEND(bounce), BLEND(space), BLEND(seconds),
            BLEND(brightness), BLEND(width), BLEND(flange), BLEND(comb), BLEND(pan),
            BLEND(pulse), BLEND(pitch), BLEND(semitones), BLEND(climb), BLEND(shimmer),
            BLEND(drive), BLEND(dry), BLEND(roll)};
#undef BLEND
}

} // namespace warp
