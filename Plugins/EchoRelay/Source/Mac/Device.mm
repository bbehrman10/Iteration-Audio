#import "Art.h"
namespace fd::ui {
const Finish tint{0xe9e9e5,0xdadad5,0x979b95,0x232623,0x535752,0xcd4c1f,
                  0x131615,0x1b1e1c,0xb9bfbb,0xffb75e,false};
namespace {
constexpr int orange=0xffb26b,blue=0x71ded9,red=0xff8674;
constexpr NSRect strips{57,167,656,131};
constexpr double yTop=167,yBottom=298;
int slot(NSPoint p){return std::clamp(int((p.x-57)/82),0,7);}
void group(NSString* name,double left,double right,double y=452) {
    double half=std::min((right-left)*.48,14.+name.length*3.9),mid=(left+right)*.5;
    separator(left,y,mid-half-left,0); separator(mid+half,y,right-mid-half,0);
    label(name,{left,y-10,right-left,20},tint.ink,10.6,1.35);
}
}
void glyph(NSRect r,int c,int other) {
    CGContextSaveGState(context());
    CGContextTranslateCTM(context(),r.origin.x,r.origin.y);
    CGContextScaleCTM(context(),r.size.width/44,r.size.height/44);
    for(int j=0;j<4;++j) {
        double x=6.+10*j,h=18.-j*3.6;
        line({x,22-h},{x,22+h},j%2?other:c,5.2);
    }
    CGContextRestoreGState(context());
}
void appendLayout(Layout& a,int) {
    a.push_back({Kind::Canvas,Drawing,grow(strips,4),"Draw repeat levels"});
    a.push_back({Kind::Custom,RecordWet,{43,378,113,34},"Record up to 30 seconds of the wet signal"});
    a.push_back({Kind::Custom,DragWet,{167,378,124,34},"Drag a take to Live, or click to save a WAV"});
    a.push_back({Kind::Switch,InputOn,{762,92,76,35},"Feed",0,int(accent)});
    a.push_back({Kind::Switch,HoldLoop,{847,92,80,35},"Hold",0,orange});
    a.push_back({Kind::Switch,Kill,{936,92,75,35},"Cut",0,red});
    a.push_back(select(Beat,{762,143,249,39},"Division"));
    a.push_back(slider(FreeMs,{763,195,246,40},"Free time"));
    a.push_back(select(Voice,{762,248,249,38},"Color",orange));
    a.push_back(select(Pattern,{762,297,249,38},"Route",blue));
    a.push_back(slider(Width,{763,349,246,39},"Width",blue));
    const int ids[]{Repeats,Retain,Rush,FirstPitch,PitchStep,Low,High,Duck,Mix,Output};
    const char* names[]{"Repeats","Sustain","Speed up","First","Step","Low cut","High cut","Duck","Mix","Output"};
    for (int i=0;i<10;++i) a.push_back(knob(ids[i],67.+96.2*i,536,30.5,names[i],i<3?int(accent):i<5?orange:i<8?blue:int(accent)));
}
void panelArt() {
    inset({24,85,715,343},10);
    line({43,128},{717,128},tint.light,.95,.3);
    line({43,365},{717,365},tint.light,.95,.3);
    label(@"TAP LEVELS",{43,96,110,24},accent,11.6,1.36,NSTextAlignmentLeft);
    group(@"TIMING",28,300); group(@"PITCH",318,495);
    group(@"TONE",512,779); group(@"MASTER",798,1008);
    for(double x:{309.,503.,790.}) separator(x,469,0,131);
    label(@"L  R",{966,470,51,19},tint.dim,9.5,.9);
}
void liveArt(const Snapshot& s,const Motion& m) {
    const auto& v=s.values; const auto& data=s.meters;
    int taps=int(v[Repeats]);
    bool hover=NSPointInRect(m.cursor,grow(strips,4));
    int chosen=slot(m.cursor);
    auto* info=hover?[NSString stringWithFormat:@"TAP %d    %@",chosen+1,number(Tap+chosen,v[Tap+chosen])]:
        v[Kill]?@"ECHOES CUT":v[HoldLoop]?@"HOLDING LOOP":!v[InputOn]?@"FEED CLOSED":@"DRAG TO DRAW";
    text(info,{192,96,219,25},mono(11.9),v[Kill]?red:v[HoldLoop]?orange:screenWhite,.6);
    text([NSString stringWithFormat:@"%g BPM     %.0f ms",std::round(data.bpm*10)*.1,baseTime(v,data.bpm)],
        {472,96,243,25},mono(12.7),blue,.4,NSTextAlignmentRight);
    double attenuation=1;
    const double end=onsetMs(v,data.bpm,taps-1);
    for(int j=0;j<8;++j) {
        bool on=j<taps;
        double x=98+82.*j,level=v[Tap+j]*.01;
        int c=on?j%2?blue:accent:0x55706b;
        bool hot=hover && chosen==j;
        text([NSString stringWithFormat:@"%02d",j+1],{x-31,138,24,21},mono(12.5),on?screenWhite:c);
        int shift=semitones(v,j);
        text([NSString stringWithFormat:@"%+d",shift],{x-3,138,35,21},mono(12.5),on?orange:c,.18,NSTextAlignmentRight);
        box({x-33,166,65,133},5,0x021316,.71);
        if (hot) outline({x-33,166,65,133},5,c,1.3);
        for (int k=0;k<18;++k) {
            double y=yBottom-4.-k*7.06;
            solid({x-26,y-3.5,46,4.6},c,(k+.35)/18.<level?(on?.39:.32):.09);
            if (on && (k+.35)/18.<level*attenuation) solid({x-26,y-3.5,46,4.6},c,.85);
            if ((k+.35)/18.<clamp01(std::sqrt(data.marks[j].weight)*1.75))
                solid({x+23,y-3.5,3,4.6},screenWhite,.9);
        }
        double y=yBottom-level*(yBottom-yTop);
        box({x-28,y-1.5,50,3},1.5,on?screenWhite:c,.9);
        double ms=onsetMs(v,data.bpm,j);
        auto* lab=ms>=1000?[NSString stringWithFormat:@"%.2f s",ms*.001]:
            [NSString stringWithFormat:@"%.0f ms",ms];
        text(lab,{x-40,303,80,23},mono(11.2),on?tint.light:c);
        if (on) {
            double p=62+644.*ms/end;
            line({p,338},{p,354},c,2.1); dot({p,346},3.2,c);
        }
        attenuation*=v[Retain]*.01;
    }
    line({62,346},{706,346},tint.light,.85,.57);
    triangle({61,346},4.3,screenWhite,1);
    double len=m.seconds;
    auto* status=m.status?m.status:m.recording?[NSString stringWithFormat:@"Recording  %.1f / 30 s",len]:
        m.ready?[NSString stringWithFormat:@"%.2f s    •    Drag or click to save",len]:
        @"Capture the echoes, then drag to Live";
    text(status,{306,379,403,30},mono(11.9),m.recording?orange:tint.light,.08,NSTextAlignmentLeft);
    label(@"DUCK",{762,395,60,21},tint.dim,10.6,.96,NSTextAlignmentLeft);
    cutout({816,399,114,14},3);
    ledBar({819,402,108,8},data.serial?1-data.aux:0,blue,false);
    text([NSString stringWithFormat:@"%.1f dB",data.serial?asDb(data.aux):0],{933,395,77,21},mono(11.7),tint.ink,.12,NSTextAlignmentRight);
    meter(data.after,{978,490,27,99},accent);
}
void partArt(const Part& p,const Snapshot&,const Motion& m,bool over,bool down) {
    bool rec=p.id==RecordWet;
    int c=rec?m.recording?red:orange:m.ready?accent:0x577169;
    box(p.r,5,c,(over||down||m.recording||m.ready)?.25:.12);
    outline(p.r,5,c,over?1.65:1.05,.93);
    auto r=p.r;
    if (rec) {
        if (m.recording) box({56,391,9,9},2,c);
        else dot({60,395},4.6,red);
        r.origin.x+=16; r.size.width-=16;
    }
    label(rec?(m.recording?@"STOP":@"REC WET"):@"DRAG WAV ↗",r,rec||m.ready?screenWhite:tint.light,11.4,.95);
}
void action(const Part&,int&,State&) {}
int graphParameter(NSPoint pt,int) {return Tap+slot(pt);}
void brush(State& s,int,NSPoint a,NSPoint b) {
    int x=slot(a),y=slot(b),inc=x<=y?1:-1;
    float from=s[Tap+x],to=100*clamp01((yBottom-b.y)/(yBottom-yTop));
    if (x==y) s[Tap+y]=to;
    else for (int i=x+inc;i!=y+inc;i+=inc) s[Tap+i]=from+(to-from)*(i-x)/(y-x);
    s[Repeats]=std::max(s[Repeats],float(y+1));
}
} // namespace fd::ui
