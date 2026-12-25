#import "Art.h"
namespace fd::ui {
const Finish tint{0xe9e9e5,0xdadad5,0x979b95,0x232623,0x535752,0xcd4c1f,
                  0x131615,0x1b1e1c,0xb9bfbb,0xff9660,false};
namespace {
constexpr int coral=0xff8b7a,ice=0x7bdcf8;
void group(NSString* name,double left,double right,double y=452) {
    double half=std::min((right-left)*.48,14.+name.length*3.9),mid=(left+right)*.5;
    separator(left,y,mid-half-left,0); separator(mid+half,y,right-mid-half,0);
    label(name,{left,y-10,right-left,20},tint.ink,10.6,1.35);
}
void sky(const Meters& m,double rise,double time) {
    auto ctx=context();
    CGContextSaveGState(ctx);
    [roundBox({29,90,982,333},8) addClip];
    solid({28,89,984,344},0x131615);
    // The contours trace a different altitude as the gesture rises.
    for(int i=0;i<8;++i) {
        auto* wave=[NSBezierPath bezierPath];
        for(int k=0;k<=250;++k) {
            double x=29+982*k/250.;
            const double jitter=std::sin(x*.017+time*.53+i*.09)*16+std::sin(x*.042+i*.168-time*.36)*8;
            const double u=(x-520.)/495;
            double y=316.-(85+135*rise)*std::pow(1-std::abs(u),1.35)+jitter+i*7.4;
            if(k==0)[wave moveToPoint:{x,y}];else [wave lineToPoint:{x,y}];
        }
        stroke(wave,i<4?ice:accent,i==0?2.45:1.4,.84-i*.07);
    }
    for(int i=0;i<5;i++)for(int j=0;j<2;j++) {
        const double x=j==0?337.5-9.3*i:702.5+9.3*i;
        double h=15+13*i;
        line({x,137+h*.5},{x,137-h*.5+20},accent,1.8,.34);
    }
    for (int i=0;i<2;++i) {
        double x0=i==0?65:706;
        auto* path=[NSBezierPath bezierPath];
        for(int j=0;j<170;++j) {
            int q=(int(m.marks[0].phase)+scopeSize-170+j)%scopeSize;
            double x=x0+j*1.59;
            double peak=i?m.output[q]:m.input[q];
            double y=382-std::min(55.,std::sqrt(std::max(0.,peak))*64.);
            if (!j) [path moveToPoint:{x,y}]; else [path lineToPoint:{x,y}];
        }
        int color=i?accent:ice;
        NSBezierPath* fill=[path copy]; [fill lineToPoint:{x0+269,383}]; [fill lineToPoint:{x0,383}]; [fill closePath];
        [ink(color,.11) setFill]; [fill fill];
        stroke(path,color,1.4,.91); line({x0,383},{x0+269,383},color,.5,.61);
        label(i?@"WASH":@"INPUT",{x0,388,167,22},color,10.6,1.2,NSTextAlignmentLeft);
    }
    CGContextRestoreGState(ctx);
}
}
void glyph(NSRect r,int c,int other) {
    auto ctx=context();
    CGContextSaveGState(ctx); CGContextTranslateCTM(ctx,r.origin.x,r.origin.y);
    CGContextScaleCTM(ctx,r.size.width/44,r.size.height/44);
    arc({22,27},12,pi,2*pi,other,4);
    for (int j=0;j<7;++j) {
        double a=pi*(1+j/6.);
        line(radial({22,27},16,a),radial({22,27},20,a),other,3);
    }
    line({2,32},{42,32},c,4); line({9,39},{35,39},c,3);
    CGContextRestoreGState(ctx);
}
void appendLayout(Layout& a,int) {
    a.push_back(knob(Rise,520,252,105,"-"));
    a.push_back(select(Cycle,{62,119,234,40},"Ramp",ice));
    a.push_back(select(Release,{62,170,234,40},"Return"));
    a.push_back(select(Division,{744,119,234,40},"Echo time"));
    a.push_back(select(Voice,{744,170,234,40},"Harmony",coral));
    const int ids[]{Bend,Floor,Bloom,Length,Echo,Spark,Spread,Shade,Mix,Output};
    const char* names[]{"Curve","Low cut","Wash","Decay","Echo","Shimmer","Width","Light","Mix","Output"};
    for (int i=0;i<10;++i)
        a.push_back(knob(ids[i],67.+96.2*i,535,30.5,names[i],
            i<2?ice:i<4?coral:i<6?int(accent):i<8?ice:int(accent)));
}
void panelArt() {
    inset({24,85,992,343},12);
    group(@"SWEEP",28,204); group(@"SPACE",222,397);
    group(@"REPEATS",414,590); group(@"COLOR",606,782);
    group(@"MASTER",799,1008);
    for (double x:{212.,405.,598.,790.}) separator(x,467,0,133);
    label(@"L  R",{966,470,51,19},tint.dim,9.5,.9);
}
void liveArt(const Snapshot& s,const Motion& motion) {
    auto& v=s.values;
    auto& m=s.meters;
    bool timed=v[Cycle]>0;
    float rise=m.serial?m.amount:trajectory(v[Rise]*.01f,v[Bend]);
    sky(m,rise,motion.paused?0:motion.time);
    NSPoint c{520,252};
    dot(c,129,0x121413);
    ring(c,129,0x9b9e95,.95,.43);
    ring(c,124,0x484c49,3);
    arc(c,124,angle(0),angle(rise),accent,3.4);
    dot(radial(c,124,angle(rise)),3,screenWhite);
    auto* tempo=[NSString stringWithFormat:@"%g BPM",std::round(m.bpm*10.)*.1];
    text(tempo,{410,91,220,29},mono(12),screenWhite,.92);
    for (int i=0;i<2;++i) {
        double x=i?745:63;
        box({x,222,232,46},5,0x262a28,.98);
        label(i?@"LOW CUT":timed?@"RAMP":@"SHAPED",{x+10,228,92,21},tint.light,10.4,1.05,NSTextAlignmentLeft);
        auto* value=i?(v[Floor]>0 && rise>0?[NSString stringWithFormat:@"%.0f Hz",m.serial?m.progress:24*std::exp2(v[Floor]*rise*(.0055+.0045*rise)*6.9)]:@"Off"):
             [NSString stringWithFormat:@"%.1f%%",100.*(timed?m.phase:rise)];
        text(value,{x+90,228,130,21},mono(13.3),i?0xffdb9b:ice,.1,NSTextAlignmentRight);
        double amount=i?rise*v[Floor]*.01:timed?m.phase:rise;
        for(int j=0;j<32;++j) solid({x+12+j*6.6,253,4.15,6},i?accent:ice,j<amount*32?1.:.22);
    }
    meter(m.after,{978,490,27,99},accent);
}
void partArt(const Part&,const Snapshot&,const Motion&,bool,bool) {}
void action(const Part&,int&,State&) {}
int graphParameter(NSPoint,int) { return -1; }
void brush(State&,int,NSPoint,NSPoint) {}
} // namespace fd::ui
