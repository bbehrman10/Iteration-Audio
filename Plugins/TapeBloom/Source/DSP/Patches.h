#pragma once
namespace fd {
inline Specs makeSpecs() {
    Specs v;
    v[Mix]=level("Mix",83);
    v[Output]=linear("Output",-24,12,0,"dB");
    v[Wear]=level("Wear",70);
    v[Tone]=linear("Tone",-100,100,-16,"%");
    v[Width]=linear("Width",0,160,91,"%");
    v[Noise]=level("Texture",26);
    v[Wobble]=level("Wobble",31);
    v[Drive]=level("Drive",44);
    v[Crush]=level("Digital",17);
    v[Reverb]=level("Space",16);
    v[Dropout]=level("Magnet",22);
    v[NoiseMode]=options("Surface",{"Cassette","Vinyl","Blend"});
    v[Speed]=linear("Wow rate",.12f,2.4f,.47f,"Hz",2);
    v[Type]=options("Circuit",{"Tape","Tube","Console"});
    v[Bandwidth]=linear("Clock",3,36,16,"kHz");
    v[Decay]=linear("Decay",.35f,6,1.65f,"s",2);
    v[Flutter]=level("Flutter",32);
    for (int i=0;i<6;++i) v[NoiseOn+i]=flip(std::string(sectionNames[i])+" enabled",i!=3);
    v[Follow]=flip("Noise follows signal");
    return v;
}
inline std::vector<Preset> makePresets() {
    std::vector<Preset> items;
    auto patch=[&](const char* name,std::initializer_list<std::pair<int,float>> changes) {
        State p=initial();
        for (auto [id,v]:changes) p[id]=v;
        items.push_back({name,p});
    };
    patch("Golden Hour",{});
    patch("Pressed Vinyl",{{NoiseMode,1},{Noise,52},{Speed,.55f},{Wobble,17},{Type,1},
          {Dropout,11},{Flutter,6},{Tone,-27},{Width,84},{Reverb,11},{Wear,79}});
    patch("Home Video",{{NoiseMode,2},{Noise,48},{Wobble,58},{Drive,58},{CrushOn,1},{Crush,38},{Bandwidth,13},
          {Tone,-32},{Dropout,46},{Flutter,51},{Reverb,23},{Wear,85},{Mix,94}});
    patch("Reel Bus",{{NoiseOn,0},{Wobble,8},{Drive,49},{Width,110},{ReverbOn,0},{Tone,5},
          {Dropout,8},{Wear,77},{Mix,100},{Flutter,6}});
    patch("Tube Console",{{NoiseOn,0},{WobbleOn,0},{Drive,72},{Type,1},{Tone,21},{Width,123},
          {ReverbOn,0},{DropoutOn,0},{Wear,81},{Mix,93}});
    patch("Lost Cassette",{{Noise,50},{Wobble,72},{Drive,71},{Type,0},{Speed,.32f},{Tone,-52},
          {Width,53},{Reverb,26},{Dropout,67},{Flutter,61},{Wear,91},{Mix,100}});
    patch("8-Bit Camera",{{NoiseOn,0},{Wobble,8},{Drive,45},{Type,2},{CrushOn,1},{Crush,84},
          {Bandwidth,8.2f},{Wear,93},{Reverb,19},{Tone,15},{Width,68},{Dropout,13}});
    patch("Piano Room",{{NoiseMode,1},{Noise,29},{Wobble,19},{Drive,40},{Reverb,53},{Decay,2.32f},
          {Width,118},{Tone,-6},{Dropout,12},{Mix,78}});
    patch("Amber Wash",{{Noise,17},{Wobble,65},{Drive,31},{Reverb,80},{Decay,4.5f},{Dropout,25},
          {Width,141},{Tone,-18},{Flutter,25},{Mix,81},{Wear,84}});
    patch("Broken Capstan",{{NoiseMode,2},{Noise,29},{Speed,1.36f},{Wobble,91},{Dropout,83},{Flutter,87},
          {CrushOn,1},{Crush,28},{Tone,-12},{Reverb,16},{Wear,89},{Mix,96}});
    patch("Drum Glue",{{NoiseOn,0},{WobbleOn,0},{Drive,79},{Type,2},{DropoutOn,0},{Tone,9},
          {Width,99},{Reverb,13},{Decay,.46f},{Mix,71},{Wear,85}});
    patch("After Midnight",{{NoiseMode,1},{Noise,56},{Wobble,38},{Drive,53},{Type,1},{Tone,-44},
          {Width,65},{Dropout,20},{Reverb,44},{Decay,3.3f},{Mix,90},{Wear,77}});
    return items;
}
} // namespace fd
