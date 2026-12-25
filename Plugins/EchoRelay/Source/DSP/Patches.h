#pragma once
namespace fd {
inline Specs makeSpecs() {
    Specs v{};
    v[Mix]=level("Mix",34);
    v[Output]=linear("Output",-24,12,0,"dB");
    v[Beat]=options("Division",{"Free","1/32","1/16 T","1/16","1/8 T","1/16 D","1/8","1/4 T","1/8 D","1/4","1/4 D","1/2"},8);
    v[FreeMs]=linear("Free time",25,2000,345,"ms");
    v[FreeMs].exponential=true;
    v[Rush]=linear("Speed up",-100,100,0,"%");
    v[FirstPitch]=linear("First pitch",-12,12,0,"st",0,true);
    v[PitchStep]=linear("Pitch step",-12,12,0,"st",0,true);
    v[Repeats]=linear("Repeats",1,8,6,"",0,true);
    v[Retain]=level("Sustain",69);
    v[Pattern]=options("Route",{"Center","Ping pong","Orbit"},1);
    v[Width]=level("Width",83);
    v[Voice]=options("Color",{"Clean","Tape","Radio"},1);
    v[Low]=frequency("Low cut",25,1800,161);
    v[High]=frequency("High cut",800,20000,8700);
    v[Duck]=level("Duck",35);
    v[InputOn]=flip("Feed");
    v[HoldLoop]=flip("Hold",false);
    v[Kill]=flip("Cut",false);
    for (int i=0;i<8;++i) v[Tap+i]=level("Tap "+std::to_string(i+1),100);
    return v;
}
inline std::vector<Preset> makePresets() {
    std::vector<Preset> out;
    State s=initial();
    auto add=[&](const char* label) {out.push_back({label,s});s=initial();};
    add("Night Train");
    s[Rush]=58; s[Retain]=86; s[PitchStep]=2; s[Repeats]=8; s[Duck]=56;
    s[Mix]=42; s[Beat]=9; s[Voice]=0; s[High]=14600; add("Stairway Throw");
    s[Beat]=4; s[Pattern]=2; s[PitchStep]=-2; s[Rush]=28; s[Retain]=76;
    s[Mix]=38; s[Repeats]=7; s[Tap+1]=48; s[Tap+4]=60; add("Falling Triplets");
    s[Beat]=6; s[Voice]=0; s[Pattern]=1; s[Width]=100; s[Duck]=69; s[Low]=280;
    s[Mix]=40; s[High]=12000; add("Answer the Voice");
    s[Beat]=0; s[FreeMs]=94; s[Repeats]=2; s[Retain]=29; s[Pattern]=0;
    s[Duck]=0; s[Mix]=21; s[High]=4560; add("Reel Slap");
    s[FirstPitch]=12; s[Beat]=9; s[PitchStep]=0; s[Pattern]=2; s[Voice]=0;
    s[Duck]=26; s[Low]=360; s[Mix]=29; s[Rush]=-35; add("Glass Octave");
    s[Voice]=2; s[Beat]=3; s[Retain]=91; s[Repeats]=8; s[Duck]=42;
    s[Tap+1]=0; s[Tap+3]=42; s[Tap+4]=0; s[Tap+6]=0; add("Radio Chops");
    s[Rush]=93; s[Beat]=10; s[Width]=98; s[Repeats]=8; s[Retain]=91;
    s[Duck]=0; s[Mix]=46; s[Pattern]=2; add("Run to the Drop");
    s[Beat]=6; s[FirstPitch]=-12; s[Low]=68; s[High]=6800; s[Duck]=60; s[Mix]=24;
    s[Pattern]=0; s[Repeats]=3; add("Octave Shadow");
    s[Rush]=-63; s[PitchStep]=-1; s[Beat]=3; s[Voice]=2; s[Retain]=82;
    s[Repeats]=8; s[Tap+5]=37; s[High]=5300; add("Power Down");
    s[Mix]=100; s[Voice]=0; s[High]=13000; s[Repeats]=5; s[Duck]=0; add("Dotted Send");
    s[Mix]=100; s[PitchStep]=3; s[Beat]=9; s[Rush]=79; s[Retain]=83; s[Repeats]=8;
    s[Duck]=0; s[Voice]=0; s[Pattern]=2; s[Width]=99; add("Print the Climb");
    return out;
}
} // namespace fd
