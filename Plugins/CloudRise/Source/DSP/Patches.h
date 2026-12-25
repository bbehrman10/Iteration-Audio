#pragma once
namespace fd {
inline Specs makeSpecs() {
    return {
        level("Mix",100),linear("Output",-24,6,0,"dB"),level("Rise",54),
        options("Ramp",{"Manual","1 bar","2 bars","4 bars","8 bars","16 bars","32 bars"}),
        options("Return",{"Cut","Spill"}),
        options("Echo time",{"1/32","1/16 T","1/16","1/8 T","1/8","1/8 D","1/4","1/4 D"},5),
        options("Harmony",{"Octave","Fifth","Oct down","Detune"}),
        linear("Curve",-100,100,12,"%"),level("Low cut",77),level("Wash",78),level("Echo",43),
        level("Shimmer",39),linear("Decay",.6f,20,8.2f,"s"),
        linear("Width",0,175,127,"%"),level("Light",67)
    };
}
inline std::vector<Preset> makePresets() {
    State s=initial();
    std::vector<Preset> result;
    auto add=[&](const char* n){result.push_back({n,s});s=initial();};
    add("Daybreak");
    s[Rise]=100; s[Cycle]=3; s[Echo]=65; s[Spark]=61; s[Bend]=33; s[Floor]=93;
    add("Four Bar Launch");
    s[Rise]=100; s[Cycle]=2; s[Voice]=1; s[Spark]=46; s[Division]=3; s[Echo]=73; s[Bend]=18;
    add("Triplet Rush");
    s[Rise]=71; s[Release]=1; s[Bloom]=94; s[Length]=12.4f; s[Echo]=21;
    s[Spark]=72; s[Shade]=85; s[Spread]=149; add("Silk Clouds");
    s[Rise]=67; s[Voice]=2; s[Floor]=38; s[Shade]=21; s[Bend]=-19; s[Spark]=52;
    s[Division]=6; s[Echo]=47; s[Spread]=96; add("Night Tide");
    s[Rise]=56; s[Spark]=0; s[Floor]=0; s[Length]=4; s[Echo]=0; s[Bloom]=89; s[Release]=1;
    add("Keep the Kick");
    s[Rise]=85; s[Voice]=3; s[Echo]=76; s[Division]=2; s[Length]=2.1f; s[Spark]=85;
    s[Shade]=73; s[Spread]=156; add("Jet Stream");
    s[Rise]=66; s[Echo]=89; s[Bloom]=22; s[Division]=4; s[Floor]=65; s[Spark]=0; add("Delay Throw");
    s[Rise]=78; s[Voice]=1; s[Spark]=93; s[Shade]=82; s[Echo]=20; s[Bloom]=85;
    s[Bend]=-11; s[Length]=14; s[Release]=1; add("Fifth Heaven");
    s[Rise]=100; s[Cycle]=4; s[Bend]=54; s[Floor]=96; s[Bloom]=98;
    s[Division]=5; s[Spark]=61; s[Length]=15; add("Eight Bar Build");
    s[Rise]=100; s[Cycle]=1; s[Floor]=84; s[Echo]=91; s[Bloom]=39; s[Length]=2.8f;
    s[Division]=1; s[Voice]=3; s[Spark]=33; add("One Bar Fill");
    s[Rise]=0; add("Clean Start");
    return result;
}
} // namespace fd
