#pragma once
namespace fd {
inline Specs makeSpecs() {
    Specs s;
    s[Rise]=level("Rise",47);
    s[Output]=linear("Peak",-36,0,-6,"dB");
    s[Time]=linear("Time",.08f,12,1.75f,"s",3);
    s[Division]=options("Length",{"Free","1/8","1/4","1/4 D","1/2","1/2 D","1 bar","2 bars","4 bars"},6);
    s[BPM]=linear("Tempo",40,300,120,"BPM");
    s[Decay]=level("Room",74);
    s[Pitch]=linear("Pitch",-12,12,0,"st",0,true);
    s[Tone]=linear("Tone",-100,100,12,"%");
    s[Width]=linear("Width",0,150,98,"%");
    s[Gap]=linear("Gap",0,250,0,"ms",0);
    s[Combined]=options("Export",{"Swell only","With source"});
    s[Clock]=flip("Follow host",true);
    return s;
}
inline std::vector<Preset> makePresets() {
    std::vector<Preset> list;
    auto add=[&](const char* name,std::initializer_list<std::pair<int,float>> fields) {
        State s=initial(); for (auto [i,v]:fields) s[i]=v;
        list.push_back({name,s});
    };
    add("Vocal Bloom",{});
    add("Quick Breath",{{Division,2},{Decay,63},{Tone,34},{Rise,30},{Gap,12},{Output,-8}});
    add("Cloud Nine",{{Pitch,12},{Tone,12},{Width,133},{Rise,34},{Decay,96},{Division,7},{Output,-9}});
    add("Snare Pickup",{{Division,1},{Tone,49},{Width,111},{Rise,82},{Decay,26},{Output,-5}});
    add("Deep Pull",{{Pitch,-12},{Decay,85},{Rise,39},{Tone,-41},{Width,72},{Gap,20}});
    add("Half Bar",{{Division,4},{Tone,-18},{Width,83},{Rise,62},{Decay,56}});
    add("Before Midnight",{{Division,7},{Decay,94},{Rise,35},{Tone,-32},{Output,-9}});
    add("High Fifth",{{Pitch,7},{Division,4},{Decay,80},{Tone,27},{Width,142},{Output,-10}});
    add("Dotted Air",{{Division,3},{Gap,18},{Tone,52},{Rise,60},{Decay,86}});
    add("Negative Space",{{Gap,125},{Tone,-8},{Decay,76},{Width,63},{Rise,59}});
    add("Tape Ghost",{{Division,0},{Time,1.3f},{Tone,-51},{Width,42},{Pitch,-5},{Rise,57},{Decay,70}});
    add("Four Bar Lift",{{Division,8},{Tone,30},{Decay,100},{Width,124},{Rise,25},{Output,-5}});
    return list;
}
} // namespace fd
