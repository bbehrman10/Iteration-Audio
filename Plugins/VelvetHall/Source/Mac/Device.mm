#import "Art.h"
namespace fd::ui {
const Finish tint{0xe9e9e5,0xdadad5,0x979b95,0x232623,0x535752,0xcd4c1f,
                  0x131615,0x1b1e1c,0xb9bfbb,0xffc867,false};
namespace {
constexpr int gold=0xffc57a,blue=0x94c6ff;
void group(NSString* name,double left,double right,double y=452) {
    double half=std::min((right-left)*.48,14.+name.length*3.9),mid=(left+right)*.5;
    separator(left,y,mid-half-left,0); separator(mid+half,y,right-mid-half,0);
    label(name,{left,y-10,right-left,20},tint.ink,10.6,1.35);
}
void reflectionPlot(const Snapshot& s,const Motion& motion) {
    auto& v=s.values;
    auto& m=s.meters;
    bool hold=v[Freeze]>.5f;
    auto time=motion.paused?0:motion.time;
    double pre=waitMs(v,m.bpm)*.001;
    double span=std::max(1.,std::ceil((v[Decay]+pre)*1.03));
    double offset=pre/span;
    auto ctx=context();
    CGContextSaveGState(ctx);
    [roundBox({42,139,503,170},3) addClip];
    // Each ridge is an illustrative T60 curve, from high frequencies at
    // the back to bass at the front. The strip below uses measured peaks.
    for (int j=0;j<=4;++j) {
        double x=45+123.5*j;
        line({x,139},{x,309},0xd3b3dd,.8,.19);
    }
    if (offset>.006) box({45,139,494*offset,170},0,screenWhite,.055);
    for (int j=0;j<=19;++j) {
        double t=j/19.,hue=std::min(1.,t*1.4);
        int color=t<.5?blend(blue,accent,t*2):blend(accent,gold,2*t-1);
        const double high=std::min(1.,std::sqrt(v[Damping]/16000.));
        double rt=v[Decay]*(t<.65?high+(1-high)*t/.65:1+(v[BassTime]-1)*(t-.65)/.35);
        auto* path=[NSBezierPath bezierPath];

        double baseline=219+88*t;
        double start=45+494*offset;
        [path moveToPoint:{start,baseline}];
        for (int i=0;i<=222;++i) {
            double f=i/222.;
            double sec=f*(span-pre);
            double envelope=hold?1.:std::exp(-sec*3.45/rt);
            double shape=1-std::exp(-sec/(.012+v[Size]*.00053));
            double angle=(12+t*4)*f+t*6-time*(.35+v[Speed])*1.7;
            double motionDepth=(v[Drift]*.002+.035)*std::sin(angle);
            double contour=std::sin(17*f+t*3+time*.22)*.09+std::sin(56*f-t*7)*.045;
            double edge=(1.15-v[Density]*.0105)*(.105+.165*std::cos(267*f+t*4)*std::cos(87*f+t*2.2));
            double er=(v[Early]*.007)*std::exp(-23*f)*(.52+std::sin(f*181)*.42);
            double y=baseline-envelope*(er+shape*(.86+motionDepth+contour-edge))*(71-22*t);
            [path lineToPoint:{start+(539-start)*f,y}];
        }
        NSBezierPath* fill=[path copy]; [fill lineToPoint:{539,baseline}]; [fill closePath];
        [ink(blend(0x211329,0x60364a,hue*.61),.89) setFill]; [fill fill];
        stroke(path,color,1.1,.74+.15*t);
    }
    CGContextRestoreGState(ctx);
    for (int i=0;i<=4;++i) {
        double x=45+123.5*i;
        text([NSString stringWithFormat:@"%g s",span*.25*i],{x-(i==0?1:i==4?56:28),310,56,18},
             mono(10.8),tint.light,.15,i==0?NSTextAlignmentLeft:i==4?NSTextAlignmentRight:NSTextAlignmentCenter);
    }
}
}
void glyph(NSRect r,int a,int b) {
    auto ctx=context();
    CGContextSaveGState(ctx); CGContextTranslateCTM(ctx,r.origin.x,r.origin.y);
    CGContextScaleCTM(ctx,r.size.width/44,r.size.height/44);
    for (int i=0;i<3;++i) {
        auto* p=[NSBezierPath bezierPath]; double radius=18.-6*i;
        [p moveToPoint:{22-radius,39}]; [p lineToPoint:{22-radius,20}];
        [p curveToPoint:{22+radius,20} controlPoint1:{22-radius,20-radius*1.32} controlPoint2:{22+radius,20-radius*1.32}];
        [p lineToPoint:{22+radius,39.-i*5}];
        p.lineCapStyle=NSLineCapStyleRound; stroke(p,i==1?b:a,3.7);
    }
    dot({22,27},2.5,b);
    CGContextRestoreGState(ctx);
}
void appendLayout(Layout& a,int) {
    a.push_back(select(Room,{580,93,161,40},"Space"));
    a.push_back(select(Color,{751,93,149,40},"Color",gold));
    a.push_back({Kind::Switch,Freeze,{910,94,99,38},"Freeze",0,blue});
    a.push_back(knob(Size,639,237,38,"Size",gold));
    a.push_back(knob(Decay,788,240,57));
    a.push_back(knob(Pre,942,237,38,"Pre-delay",blue));
    a.push_back(slider(Density,{581,359,127,44}));
    a.push_back(slider(Early,{728,359,116,44},"Early",gold));
    a.push_back(select(Grid,{863,358,147,41},"Sync",blue));
    const int ids[]{BassTime,Damping,LowCut,HighCut,Drift,Speed,Width,Duck,Mix,Output};
    const char* names[]{"Bass time","Damping","Low cut","High cut","Drift","Rate","Width","Duck","Mix","Output"};
    for (int i=0;i<10;++i) a.push_back(knob(ids[i],67.+96.2*i,531,30.5,names[i],
        i<2?gold:i<4?blue:i<6?int(accent):i<8?gold:int(accent)));
}
void panelArt() {
    inset({24,85,536,338},11);
    for (int i=0;i<90;++i) {
        double x=43+491*hash(i+57),y=137+162*hash(i+513);
        dot({x,y},.44+.54*hash(i+881),0xffdeb8,.21+.36*hash(i+71));
    }
    line({42,132},{544,132},tint.light,.8,.27);
    line({42,334},{544,334},tint.light,.8,.27);
    label(@"DRY",{42,345,39,18},tint.light,10.1,.75,NSTextAlignmentLeft);
    label(@"WET",{42,380,39,18},accent,10.1,.75,NSTextAlignmentLeft);
    label(@"DUCK",{469,345,76,18},tint.light,10.1,.8);
    separator(581,337,429,0);
    group(@"DECAY",28,204,445); group(@"FILTERS",222,397,445);
    group(@"MODULATION",414,590,445); group(@"FIELD",606,782,445);
    group(@"MASTER",799,1008,445);
    for (double x:{212.,405.,598.,790.}) separator(x,462,0,138);
    label(@"L  R",{966,469,51,19},tint.dim,9.5,.9);
}
void liveArt(const Snapshot& s,const Motion& motion) {
    const auto& v=s.values;
    const auto& m=s.meters;
    label(v[Freeze]?@"FROZEN":@"DECAY PROFILE",{42,96,146,25},v[Freeze]?blue:accent,11.7,1.4,NSTextAlignmentLeft);
    text([NSString stringWithFormat:@"PRE   %.1f ms",waitMs(v,m.bpm)],{205,96,160,25},mono(12.2),screenWhite);
    text([NSString stringWithFormat:@"%g BPM",std::round(m.bpm*10)/10],{381,96,153,25},mono(12.2),gold,.45,NSTextAlignmentRight);
    reflectionPlot(s,motion);
    for (int i=0;i<scopeSize;++i) {
        int j=(int(m.phase)+i)%scopeSize;
        double x=87+1.16*i;
        double a=.45+13.5*clamp01(std::sqrt(m.input[j])*1.5);
        double b=.45+13.5*clamp01(std::sqrt(m.output[j])*1.5);
        solid({x,354-a,1,2*a},tint.light,.84);
        solid({x,389-b,1,2*b},accent,.95);
    }
    text([NSString stringWithFormat:@"%.1f dB",m.serial?asDb(m.aux):0],{462,372,87,26},mono(12.4),gold);
    if (v[Grid]) text(@"SYNCED",{879,307,125,18},mono(10.4),tint.print,1.35);
    meter(m.after,{978,489,27,99},accent);
}
void partArt(const Part&,const Snapshot&,const Motion&,bool,bool) {}
void action(const Part&,int&,State&) {}
int graphParameter(NSPoint,int) { return -1; }
void brush(State&,int,NSPoint,NSPoint) {}
} // namespace fd::ui
