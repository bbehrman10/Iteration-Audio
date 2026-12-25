#pragma once
namespace fd {
inline Specs makeSpecs() {
    Specs v;
    v[Mix]=level("Mix",58);
    v[Output]=linear("Output",-24,12,0,"dB");
    v[Freeze]=flip("Freeze",false);
    v[Position]=linear("Lookback",0,4000,414,"ms",0);
    v[Pitch]=linear("Pitch",-24,24,12,"st",2);
    v[Size]=linear("Grain size",15,650,165,"ms",0);
    v[Density]=linear("Density",1,80,24,"Hz");
    v[Division]=options("Grid",{"Free","1/32","1/16 T","1/16","1/8 T","1/8","1/8 D","1/4","1/2"});
    v[Spray]=level("Spray",20);
    v[PitchSpread]=linear("Detune",0,120,15,"ct",0);
    v[Reverse]=level("Reverse odds",18);
    v[Window]=options("Envelope",{"Soft","Bell","Flat"});
    v[Width]=level("Spread",78);
    v[Feedback]=linear("Feedback",0,85,21,"%");
    v[Space]=level("Space",29);
    v[Tone]=linear("Tone",-100,100,4,"%");
    v[Drift]=level("Scan",9);
    v[Interval]=options("Scatter",{"Single","Octaves","Fifths"});
    return v;
}
inline std::vector<Preset> makePresets() {
    std::vector<Preset> list;
    auto add=[&](const char* name,std::initializer_list<std::pair<int,float>> items) {
        auto p=initial(); for (auto [id,v]:items) p[id]=v;
        list.push_back({name,p});
    };
    add("Moon Dust",{});
    add("Glass Garden",{{Size,332},{Density,35},{Position,610},{Spray,44},{PitchSpread,5},{Reverse,36},
        {Interval,1},{Drift,19},{Space,54},{Mix,70},{Feedback,27}});
    add("Half Speed",{{Pitch,-12},{Position,220},{Size,387},{Density,12},{Reverse,0},{PitchSpread,1},
        {Spray,2},{Width,46},{Mix,78},{Space,11},{Drift,0},{Feedback,11},{Tone,33}});
    add("Reverse Echo",{{Pitch,0},{Division,7},{Window,2},{Size,365},{Position,95},{Spray,0},
        {Reverse,100},{PitchSpread,0},{Width,44},{Space,15},{Drift,0},{Mix,57},{Feedback,45}});
    add("Star Shower",{{Pitch,7},{Interval,1},{Reverse,42},{Size,79},{Density,50},{Position,1285},
        {Spray,70},{Space,31},{Drift,34},{Width,100},{Mix,68},{PitchSpread,6}});
    add("Dusty Eighths",{{Pitch,0},{Division,5},{Window,2},{Size,164},{Position,250},
        {Spray,3},{Drift,2},{PitchSpread,5},{Reverse,0},{Feedback,35},{Space,9},{Mix,57}});
    add("Broken Clock",{{Pitch,-5},{Interval,2},{Division,3},{Size,71},{Position,310},{Spray,34},{Reverse,62},
        {Feedback,39},{Window,2},{Width,85},{Drift,24},{Space,18},{Mix,60}});
    add("Night Swell",{{Pitch,0},{Position,1510},{Size,594},{Density,20},{Spray,83},{Reverse,80},
        {PitchSpread,23},{Width,92},{Space,73},{Drift,53},{Feedback,31},{Mix,84},{Tone,-9}});
    add("Magnetic Choir",{{Pitch,0},{Size,213},{Density,39},{Spray,21},{Interval,2},{Reverse,6},
        {Window,1},{Feedback,30},{Width,97},{Space,43},{Mix,70}});
    add("Micro Chorus",{{Pitch,0},{PitchSpread,47},{Position,22},{Size,55},{Density,76},
        {Reverse,0},{Spray,.8f},{Feedback,6},{Space,5},{Width,85},{Mix,42},{Drift,0}});
    add("Red Giant",{{Pitch,-7},{Interval,2},{Position,546},{Reverse,48},{Size,291},{Density,13},
        {Feedback,56},{Space,57},{Width,65},{Tone,-24},{Mix,62},{Spray,59},{Drift,29}});
    add("Crystal Rain",{{Pitch,12},{Division,2},{Window,1},{Size,96},{Position,1085},{Spray,57},
        {PitchSpread,9},{Interval,2},{Reverse,47},{Width,94},{Space,51},{Drift,44},{Mix,73}});
    return list;
}
} // namespace fd
