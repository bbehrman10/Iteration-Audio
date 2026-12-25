#pragma once
namespace fd {
inline Specs makeSpecs() {
    return {
        level("Mix",100),linear("Output",-24,12,0,"dB"),
        linear("Width",0,200,128,"%"),
        linear("Low width",0,200,85,"%"),linear("Mid width",0,200,100,"%"),
        linear("High width",0,200,114,"%"),frequency("Low split",80,860,310),
        frequency("High split",1200,13000,4200),
        flip("Mono bass"),frequency("Bass cutoff",35,450,115),
        level("Spread",14),options("Spread mode",{"Diffuse","Slap","Double"}),
        flip("Guard"),options("Monitor",{"Stereo","Mono","Sides","Change"})
    };
}
inline std::vector<Preset> makePresets() {
    std::vector<Preset> out;
    State s=initial();
    auto save=[&](const char* name){
        out.push_back({name,s});
        s=initial(); s[Create]=0; s[Span]=100; s[LimitSide]=0;
        s[LowBand]=s[BodyBand]=s[AirBand]=100;
    };
    save("Open Horizon");
    s[BassHz]=138; save("Anchor the Sub");
    s[Span]=32; s[LowBand]=0; s[AirBand]=70; save("Before the Drop");
    s[Span]=151; s[AirBand]=136; s[LowBand]=50; s[Create]=31; s[LimitSide]=1; s[Output]=-1.4f; save("Wide Landing");
    s[LowBand]=68; s[BodyBand]=93; s[Upper]=6000; s[AirBand]=168; s[LimitSide]=1; save("Cymbal Lift");
    s[Style]=2; s[Create]=62; s[BassHz]=180; s[Output]=-1; s[LimitSide]=1; save("Double the Lead");
    s[Create]=53; s[Style]=1; s[BassHz]=245; s[AirBand]=113; s[Output]=-1; save("Mono to Stereo");
    s[Create]=29; s[Lower]=420; s[LowBand]=18; s[BodyBand]=114; s[AirBand]=132; s[LimitSide]=1; save("Floating Pads");
    s[Lower]=175; s[Upper]=3050; s[LowBand]=80; s[BodyBand]=74; s[AirBand]=118; save("Centered Vocal");
    s[Span]=109; s[AirBand]=106; s[BassHz]=82; s[LimitSide]=1; save("Master Touch");
    s[Span]=0; s[BassMono]=0; save("Mono Check");
    s[BassMono]=0; save("Neutral Field");
    return out;
}
} // namespace fd
