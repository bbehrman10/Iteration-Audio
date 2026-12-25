#import "Art.h"
namespace fd::ui {
const Finish tint{0xe9e9e5,0xdadad5,0x979b95,0x232623,0x535752,0xcd4c1f,
                  0x131615,0x1b1e1c,0xb9bfbb,0x76e8ea,false};
namespace {
constexpr NSRect chart{68,140,640,153};
constexpr double cy=216.5;
constexpr int ice=0x6be6ff, pink=0xff9bc9, lilac=0xc0a5ff;
constexpr int amps[]{lilac,lilac,lilac,lilac,lilac,lilac,ice};
double xFor(float ms) { return NSMaxX(chart)-ms*chart.size.width/4000; }
double yFor(float semitones) { return cy-semitones*chart.size.height/48; }
void orbit(NSPoint center,double width,double height,double angle,int c,double alpha,double weight=1) {
    auto ctx=context();
    CGContextSaveGState(ctx);
    CGContextTranslateCTM(ctx,center.x,center.y); CGContextRotateCTM(ctx,angle);
    auto* ring=[NSBezierPath bezierPathWithOvalInRect:{-width*.5,-height*.5,width,height}];
    stroke(ring,c,weight,alpha);
    CGContextRestoreGState(ctx);
}
void mist(NSPoint p,double w,double h,int color,double opacity) {
    auto ctx=context(); CGContextSaveGState(ctx);
    CGContextTranslateCTM(ctx,p.x,p.y); CGContextScaleCTM(ctx,w,h);
    NSGradient* glow=[[NSGradient alloc] initWithStartingColor:ink(color,opacity) endingColor:ink(color,0)];
    [glow drawFromCenter:{0,0} radius:0 toCenter:{0,0} radius:1 options:0];
    CGContextRestoreGState(ctx);
}
void nebula() {
    auto ctx=context();
    CGContextSaveGState(ctx);
    [roundBox({28,90,710,243},6) addClip];
    wash({28,90,710,243},5,0x0e0b23,0x15102c);
    mist({344,247},390,181,0x54237c,.56);
    mist({674,199},270,173,0x233485,.59);
    mist({99,232},213,132,0x69206a,.41);
    for (int j=0;j<6800;++j) {
        double u=hash(j+104),q=hash(j+50185)-.5;
        double y=cy+31*std::sin(6*u-1)+17*std::sin(10*u-4);
        double z=(hash(777+j)+hash(413+j)+hash(22+j)-1.5)*21;
        int c=u>.46?0x98a4ff:0xee93ef;
        double size=hash(9854+j);
        dot({26+707*u,y+z+q*(33+55*std::sin(10*u))},.2+size*size*2,c,.03+.15*hash(j+947));
    }
    for (int j=1;j<=550;++j) {
        NSPoint p{37+693*hash(j),129+175*hash(324+j)};
        double d=hash(552+j),a=.18+.62*hash(99+j);
        int c=j%3?0xf3eaff:0xaaa4ff;
        dot(p,.32+d*d*.7,c,a);
        if (j%27==0) {
            line({p.x-2.6,p.y},{p.x+2.6,p.y},c,.7,.75);
            line({p.x,p.y-3},{p.x,p.y+3},c,.7,.77);
        }
    }
    CGContextRestoreGState(ctx);
}
}
void glyph(NSRect r,int c,int second) {
    NSPoint p=center(r); double d=r.size.width;
    dot(p,d*.21,c);
    orbit(p,d*.96,d*.36,-.64,second,1,d*.071);
    dot(radial(p,d*.437,-.64),d*.106,c);
    dot({p.x-.21*d,p.y-.305*d},d*.06,second);
}
void appendLayout(Layout& parts,int) {
    parts.push_back({Kind::Canvas,Drawing,grow(chart,7),"Drag horizontally for lookback and vertically for pitch"});
    parts.push_back({Kind::Custom,Freeze,{768,99,232,54},"Freeze the recording buffer"});
    parts.push_back(select(Division,{768,167,232,40},"Grid"));
    parts.push_back(select(Window,{768,219,232,40},"Envelope"));
    parts.push_back(select(Interval,{768,271,232,40},"Scatter"));
    int upper[]{Position,Pitch,Size,Density,Spray,PitchSpread,Drift};
    int lower[]{Reverse,Width,Feedback,Space,Tone,Mix,Output};
    const char* first[]{"Lookback","Pitch","Size","Density","Spray","Detune","Scan"};
    const char* last[]{"Reverse","Spread","Feedback","Space","Tone","Mix","Output"};
    for (int i=0;i<7;++i) {
        double x=91.+142*i;
        parts.push_back(knob(upper[i],x,413,29,first[i],amps[i]));
        parts.push_back(knob(lower[i],x-(i==6?18:i==5?8:0),556,29,last[i],i>=5?ice:pink));
    }
}
void panelArt() {
    inset({23,85,720,253},10);
    nebula();
    box({755,85,258,253},8,tint.top,.33);
    outline({755,85,258,253},8,tint.dim,1,.55);
    for (int i=0;i<=16;++i) {
        double x=chart.origin.x+chart.size.width*i/16;
        line({x,140},{x,293},tint.light,1,i%4?.1:.28);
        if (!(i%4)) text(i==16?@"NOW":[NSString stringWithFormat:@"−%d s",4-i/4],
            {x-23,300,46,18},mono(10.6),tint.light,.1);
    }
    for (int i=0;i<=4;++i) {
        double y=140+chart.size.height*i/4;
        line({68,y},{708,y},tint.light,1,i==2?.48:.14);
        text(@[@"+24",@"+12",@"0",@"−12",@"−24"][i],{29,y-9,32,18},mono(10.5),tint.light,0,NSTextAlignmentRight);
    }
    for (double x:{68.,708.}) for (double y:{140.,293.})
        corner({x,y},x==68?6:-6,y==140?6:-6,lilac);
    separator(35,483,970,0);
    separator(730,496,0,112);
    separator(306,359,0,108);
    label(@"L   R",{969,494,44,14},tint.dim,10,.5);
}
void liveArt(const Snapshot& s,const Motion& m) {
    auto& v=s.values;
    auto& data=s.meters;
    NSPoint focus{xFor(v[Position]),yFor(v[Pitch])};
    bool frozen=data.aux>.5f,marked=v[Freeze]>.5f;
    int c=marked?ice:lilac;
    int n=0;
    for (auto dot:data.marks) if (dot.weight>.001) ++n;
    dot({53,112},4,c);
    label(marked?(frozen?@"FROZEN":@"ARMED"):@"CAPTURE",{66,100,93,24},c,11.6,1.3,NSTextAlignmentLeft);
    text([NSString stringWithFormat:@"%02d GRAINS",n],{160,100,94,24},mono(12),screenWhite,.1);
    line({270,104},{270,120},tint.light,.9,.42);
    text([NSString stringWithFormat:@"−%.0f ms   %+.2f st",v[Position],v[Pitch]],
        {285,100,202,24},mono(12.6),screenWhite,.1);
    text([NSString stringWithFormat:@"%g BPM",std::round(data.bpm*10)*.1],{589,100,115,24},
        mono(12.5),tint.light,.2,NSTextAlignmentRight);
    auto ctx=context(); CGContextSaveGState(ctx);
    CGContextClipToRect(ctx,grow(chart,5));
    // The narrow band follows the actual scan oscillator. The outer target
    // remains stationary while the user sets the pitch and lookback.
    double playhead=data.serial?xFor(data.amount*4000):focus.x;
    double spread=23+v[Spray]*1.65;
    mist({playhead,cy},spread+27,110,c,.24);
    line({playhead,140},{playhead,293},c,1.3,.85);
    for (int j=0;j<scopeSize;++j) {
        double amp=std::min(71.,std::sqrt(data.input[j])*84.);
        if (amp<=.5) continue;
        double x=69+j*2;
        int col=blend(lilac,ice,clamp01(1-std::abs(playhead-x)/spread));
        solid({x,cy-amp,1.3,2*amp},col,.68);
        solid({x,cy-amp,1.4,2},0xffffff,.77);
        solid({x,cy+amp-2,1.4,2},0xffffff,.77);
    }
    for (int j=0;j<3;++j)
        orbit(focus,73+spread*(1+j*.66),20+12*j,-.28+j*.25,c,.46-j*.095);
    for (auto mark:data.marks) {
        if (mark.weight<=.001) continue;
        double pitch=std::clamp(12.*std::log2(std::abs(mark.speed)),-23.,23.);
        NSPoint q{68+mark.phase*640,yFor(pitch)+mark.pan*16};
        int shine=mark.speed<0?pink:ice;
        double size=1.85+mark.weight*3.2;
        line({q.x,q.y},{q.x-std::copysign(10+14*mark.weight,mark.speed),q.y+mark.pan*3},shine,1.8,.75);
        dot(q,size*2.3,shine,.16); dot(q,size,shine,.96); dot(q,size*.57,screenWhite);
    }
    const CGFloat dash[]{3,5};
    CGContextSetLineDash(ctx,0,dash,2);
    line({68,focus.y},{708,focus.y},screenWhite,1,.52);
    line({focus.x,140},{focus.x,293},screenWhite,1,.57);
    CGContextRestoreGState(ctx);
    double strength=NSPointInRect(m.cursor,chart)?1:.76;
    ring(focus,13,c,1.3,strength);
    dot(focus,6,screenWhite);
    dot(focus,3,tint.ink);
    for (int i=0;i<4;++i) line(radial(focus,10,pi*.5*i),radial(focus,17,pi*.5*i),c,1.5);
    meter(data.after,{978,513,27,88},ice);
}
void partArt(const Part& p,const Snapshot& s,const Motion&,bool over,bool down) {
    bool on=s.values[Freeze]>.5f;
    keycap(p.r,down,over,on?ice:0,6);
    NSPoint c{804,125};
    int fg=tint.ink;
    for (int i=0;i<6;++i) {
        double a=i*pi/3+pi/2;
        line(c,radial(c,13,a),fg,1.8);
        for (int dir:{-1,1}) line(radial(c,7,a),radial(c,11,a+dir*.4),fg,1.65);
    }
    label(on?@"FROZEN":@"FREEZE",{820,103,131,43},fg,16,2.1);
    lamp({971,125},5,ice,on);
}
void action(const Part& p,int&,State& s) { if (p.id==Freeze) s[Freeze]=1-s[Freeze]; }
int graphParameter(NSPoint,int) { return Position; }
void brush(State& s,int,NSPoint,NSPoint to) {
    s[Position]=4000*clamp01((NSMaxX(chart)-to.x)/chart.size.width);
    s[Pitch]=std::round(48*clamp01((NSMaxY(chart)-to.y)/chart.size.height))-24;
}
} // namespace fd::ui
