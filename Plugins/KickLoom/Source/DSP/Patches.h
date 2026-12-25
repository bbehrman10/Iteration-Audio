#pragma once
namespace fd {
inline Specs makeSpecs() {
    Specs v{};
    std::vector<std::string> notes;
    for (int i=lowestNote;i<=48;++i) notes.push_back(tag(hz(i)));
    v[Click]=level("Click",61); v[Output]=linear("Peak",-30,0,-4,"dB");
    v[Trim]=linear("Click length",2,160,36,"ms");
    v[FilterHz]=frequency("High pass",20,5000,238);
    v[Nudge]=linear("Nudge",-8,8,0,"ms",2);
    v[Flip]=flip("Invert click",false); v[Body]=level("Body",91);
    v[Root]=options("Note",notes,8); v[Cents]=linear("Fine",-50,50,0,"ct",1);
    v[Length]=linear("Length",65,1800,412,"ms",0); v[Length].exponential=true;
    v[PitchDrop]=linear("Sweep depth",0,58,34,"st");
    v[Sweep]=linear("Sweep time",8,270,78,"ms"); v[Sweep].exponential=true;
    v[Shape]=level("Harmonics",24); v[Drive]=level("Drive",23);
    v[BPM]=linear("Tempo",40,300,120,"BPM",1); v[Clock]=flip("Host tempo");
    v[Layer]=options("Layers",{"Full kick","Click","Body"});
    for (int i=0;i<=12;++i) {
        v[Amplitude+i]=level("Level point "+std::to_string(i+1),amp[i]);
        v[PitchCurve+i]=level("Pitch point "+std::to_string(i+1),bend[i]);
    }
    return v;
}
inline std::vector<Preset> makePresets() {
    std::vector<Preset> list;
    State s=initial();
    auto save=[&](const char* name){list.push_back({name,s}); s=initial();};
    auto body=[&](float time,float power){
        s[Length]=time;
        for (int i=0;i<=12;++i) s[Amplitude+i]=100*std::pow(1.f-i/13.f,power);
    };
    auto slope=[&](float size,float time,float power){
        s[PitchDrop]=size; s[Sweep]=time;
        for (int i=0;i<=12;++i) s[PitchCurve+i]=100*std::pow(1.f-i/13.f,power);
    };
    save("Solid Floor");
    s[Root]=9; body(278,1.74f); slope(40,47,4.8f); s[Click]=77; s[Trim]=26; s[Drive]=42; save("House Knock");
    s[Root]=6; body(710,.77f); slope(25,89,4); s[Click]=38; s[Shape]=14; s[FilterHz]=582; save("Deep Room");
    s[Root]=11; body(194,1.37f); slope(39,45,3.6f); s[Click]=84; s[Trim]=22; s[Shape]=42; save("Break Punch");
    s[Root]=5; body(1080,.68f); slope(32,107,5); s[Click]=33; s[Shape]=8; s[Drive]=15; save("Long Eight");
    s[Root]=8; s[Click]=14; s[Length]=490; s[Shape]=5; s[Drive]=9; slope(29,105,3.3f); save("Round Analog");
    s[Root]=10; s[Trim]=52; s[FilterHz]=520; s[Drive]=67; s[Shape]=62;
    body(342,1.2f); slope(44,91,3.8f); save("Redline");
    s[Root]=7; s[Body]=80; s[Click]=92; s[Trim]=78; s[FilterHz]=75; s[Nudge]=1.8f;
    body(364,1.56f); slope(23,47,4); save("Keep the Attack");
    s[Root]=12; s[Click]=48; s[Drive]=34; s[Trim]=15; s[Shape]=56; body(217,2.13f);
    slope(51,68,5.1f); save("Snap Back");
    s[Root]=3; s[Click]=31; s[Trim]=63; s[Drive]=61; s[Shape]=52; s[Cents]=4; body(880,.88f);
    slope(26,94,4); save("Warehouse");
    s[Click]=0; s[Root]=8; s[Shape]=0; s[Drive]=0; body(552,1.2f); slope(26,85,3); save("Pure Sine");
    s[Root]=14; s[Body]=79; s[Click]=59; s[FilterHz]=1520; s[Trim]=9; s[Shape]=11;
    body(151,1.1f); slope(31,48,2.84f); save("Short Pocket");
    return list;
}
} // namespace fd
