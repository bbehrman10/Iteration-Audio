#pragma once
namespace fd {
inline Specs makeSpecs() {
    Specs v;
    v[Mix]=level("Mix",100);
    v[Output]=linear("Output",-24,12,0,"dB");
    v[Rate]=options("Cycle",{"1/32","1/16","1/8 T","1/8","1/4 T","1/8 D","1/4","1/4 D","1/2","1 bar","2 bars","4 bars","8 bars"},6);
    v[Trigger]=options("Trigger",{"Clock","Input","Sidechain"});
    v[Offset]=linear("Phase",-50,50,0,"%");
    v[Smooth]=linear("Smooth",.4,60,3.5f,"ms");
    v[Threshold]=linear("Threshold",-60,0,-24,"dB");
    v[Hold]=linear("Retrigger",10,600,98,"ms",0);
    v[Detect]=options("Detector",{"Low","Full"});
    v[Mode]=options("Filter type",{"Low pass","High pass"});
    v[Resonance]=level("Resonance",16);
    v[Edge]=frequency("Filter edge",50,8000,260);
    for (int i=0;i<3;++i) {
        std::string n=lanes[i];
        v[VolumeDepth+i]=level(n+" depth",i==0?87:i==1?81:70);
        v[VolumeBend+i]=linear(n+" bend",-100,100,0,"%");
        v[VolumeOn+i]=flip(n+" enabled",i==0);
        for (int j=0;j<=16;++j)
            v[point(i,j)]=level(n+" point "+std::to_string(j+1),bank[i==0?0:i==1?5:7][j]);
    }
    v[StutterOn]=flip("Stutter enabled",false);
    v[StutterDepth]=level("Stutter depth",100);
    v[StutterBend]=linear("Stutter bend",-100,100,0,"%");
    v[Slice]=options("Slice",{"1/64","1/32 T","1/32","1/16 T","1/16","1/8 T","1/8","1/4 T","1/4"},4);
    v[Gate]=linear("Slice gate",10,100,96,"%");
    v[Direction]=options("Direction",{"Forward","Reverse","Ping pong"});
    for (int j=0;j<=16;++j) v[point(3,j)]=level("Stutter point "+std::to_string(j+1),100);
    return v;
}
inline std::vector<Preset> makePresets() {
    std::vector<Preset> list;
    State s;
    auto add=[&](const char* name) { list.push_back({name,s}); };
    auto start=[&](int rate,int v,int f=-1,int p=-1) {
        s=initial(); s[Rate]=rate;
        int shapes[3]{v,f,p};
        for (int i=0;i<3;++i) {
            s[VolumeOn+i]=shapes[i]>=0;
            if (shapes[i]>=0) shape(s,i,shapes[i]);
        }
    };
    s=initial(); add("House Pump");
    start(6,1); s[VolumeDepth]=100; s[Smooth]=1.5; add("Tight Kick");
    start(6,0); s[VolumeDepth]=51; s[Smooth]=12; add("Soft Knees");
    start(6,0); s[Trigger]=2; s[VolumeDepth]=96; s[Threshold]=-21; add("Follow the Kick");
    start(3,1); s[Trigger]=1; s[Detect]=1; s[Hold]=58; s[VolumeDepth]=64; add("Self Duck");
    start(9,4,7); s[VolumeDepth]=98; s[FilterDepth]=66; s[Smooth]=2; add("Trance Steps");
    start(8,3,0); s[Resonance]=35; s[FilterDepth]=90; add("Double Dip");
    start(8,-1,7); s[Resonance]=52; s[FilterDepth]=100; s[Edge]=145; add("Velvet Sweep");
    start(10,-1,6); s[Mode]=1; s[Edge]=1900; s[FilterDepth]=100; add("Bass Lift");
    start(9,-1,-1,7); s[PanDepth]=94; add("Wide Pendulum");
    start(8,3,7,2); s[Smooth]=14; s[PanDepth]=81; add("Cross Traffic");
    start(9,2,5,7); s[VolumeDepth]=76; s[FilterBend]=34; s[PanDepth]=52; add("Night Signal");
    start(6,-1); s[StutterOn]=1; s[Gate]=84; add("Sixteenth Roll");
    start(9,-1); s[StutterOn]=1; s[Gate]=77; s[Slice]=2;
    for (int i=0;i<13;++i) s[point(3,i)]=i==12?100:0;
    add("Last Beat Fill");
    start(8,-1,7); s[StutterOn]=1; s[Slice]=6; s[Direction]=2; s[Gate]=100;
    s[Edge]=620; s[FilterDepth]=68; add("Mirror Slice");
    start(8,-1); s[StutterOn]=1; s[Trigger]=2; s[Direction]=1; s[Slice]=5;
    shape(s,3,6); add("Backspin Key");
    return list;
}
} // namespace fd

