#pragma once
namespace fd {
inline Specs makeSpecs() {
    Specs v{
        level("Mix",32),linear("Output",-24,12,0,"dB"),
        options("Space",{"Hall","Plate","Chamber","Cathedral"}),
        options("Color",{"Silk","Bright","Copper"}),
        linear("Pre-delay",0,350,22,"ms",1),
        options("Pre-delay sync",{"Free","1/64","1/32","1/16 T","1/16","1/8 T","1/8","1/8 D","1/4"}),
        linear("Decay",.25f,30,4.8f,"s",2),
        level("Size",68),level("Diffusion",79),level("Early",24),
        linear("Bass time",.3f,1.6f,.85f,"x",2),
        frequency("Damping",1100,20000,8900),frequency("Low cut",22,1200,145),
        frequency("High cut",700,20000,12400),level("Drift",36),
        linear("Rate",.04f,2.4f,.31f,"Hz",2),
        linear("Width",0,175,113,"%"),level("Duck",16),flip("Freeze",false)
    };
    v[Decay].exponential=v[Speed].exponential=true;
    return v;
}
inline std::vector<Preset> makePresets() {
    std::vector<Preset> out;
    State s=initial();
    auto add=[&](const char* n){ out.push_back({n,s}); s=initial(); };
    add("Velvet Sky");
    s[Room]=1; s[Color]=1; s[Decay]=1.95f; s[Size]=50; s[Drift]=27; s[LowCut]=208;
    s[Early]=41; s[Mix]=24; s[Duck]=48; s[Pre]=46; add("Vocal Plate");
    s[Room]=3; s[Size]=92; s[Decay]=12; s[Mix]=47; s[Damping]=6800;
    s[Early]=9; s[Pre]=53; s[Drift]=52; s[Width]=134; add("Cathedral Air");
    s[Room]=2; s[Size]=22; s[Decay]=.64f; s[Mix]=22; s[Early]=73; s[Density]=48;
    s[Drift]=4; s[Duck]=0; s[Pre]=5; s[Width]=97; add("Drum Room");
    s[Color]=2; s[Damping]=3350; s[HighCut]=4600; s[LowCut]=88; s[Decay]=6.3f;
    s[BassTime]=1.32f; s[Mix]=38; s[Duck]=9; s[Speed]=.18f; add("Copper Dusk");
    s[Room]=1; s[Color]=1; s[Damping]=17400; s[HighCut]=17800; s[LowCut]=520; s[Mix]=28;
    s[Drift]=12; s[Pre]=7; s[Decay]=1.35f; s[Early]=45; add("Chrome Splash");
    s[Room]=3; s[Size]=98; s[Decay]=22; s[Mix]=53; s[Drift]=75; s[Speed]=.12f;
    s[Density]=95; s[Early]=4; s[BassTime]=.61f; s[Grid]=3; add("Midnight Float");
    s[Room]=2; s[Pre]=16; s[Size]=56; s[Decay]=1.22f; s[Early]=57;
    s[Drift]=8; s[Mix]=18; s[Width]=72; add("Wooden Stage");
    s[Color]=1; s[Decay]=3.8f; s[Grid]=4; s[Mix]=43; s[Duck]=76;
    s[LowCut]=270; s[HighCut]=10800; s[Drift]=29; add("Vocal Afterglow");
    s[Room]=1; s[Color]=2; s[Decay]=3.1f; s[Drift]=82; s[Speed]=.93f;
    s[Mix]=42; s[Pre]=44; s[Width]=150; s[Size]=80; add("Liquid Alloy");
    s[Mix]=100; s[Duck]=0; s[Pre]=12; s[LowCut]=185; s[Decay]=3.2f; add("Hall Send");
    s[Room]=3; s[Mix]=100; s[Duck]=0; s[Grid]=2; s[Early]=3; s[LowCut]=284;
    s[Color]=2; s[Decay]=9.4f; s[Density]=95; s[Width]=126; add("Deep Return");
    return out;
}
} // namespace fd
