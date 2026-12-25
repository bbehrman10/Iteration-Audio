#import "Art.h"
namespace fd::ui {
const Finish tint{0xe9e9e5,0xdadad5,0x979b95,0x232623,0x535752,0xcd4c1f,
                  0x131615,0x1b1e1c,0xb9bfbb,0xffae59,false};
namespace {
constexpr int colors[]{0xffbf62,0x5aead1,0x5ed9ff};
constexpr NSPoint origin{215,222};
void group(NSString* name,double left,double right,double y=452) {
    double half=std::min((right-left)*.48,14.+name.length*3.9),mid=(left+right)*.5;
    separator(left,y,mid-half-left,0); separator(mid+half,y,right-mid-half,0);
    label(name,{left,y-10,right-left,20},tint.ink,10.6,1.35);
}
void oscilloscope(const Meters& data) {
    // Plot true sample pairs. Mono is vertical. Polarity inversion is horizontal.
    auto ctx=context();
    CGContextSaveGState(ctx);
    [roundBox({39,115,352,214},8) addClip];
    double g=85/std::max(.027f,data.activity*2.18f);
    auto* trace=[NSBezierPath bezierPath];
    for (int i=0;i<scopeSize;++i) {
        int j=(int(data.phase)+i)%scopeSize;
        double left=data.input[j],right=data.output[j];
        NSPoint p{origin.x+(right-left)*.5*g,origin.y-(left+right)*.5*g};
        if (!i) [trace moveToPoint:p]; else [trace lineToPoint:p];
        if (i%4==0) dot(p,1.4,screenWhite,.66);
    }
    stroke(trace,accent,5,.04); stroke(trace,colors[1],1.1,.57);
    CGContextRestoreGState(ctx);
    for (int i=0;i<93;++i) {
        double v=(i-46)/46.;
        int c=v<0?0xff9670:v<.27?0xffc36b:0x5ce6c3;
        solid({49.+i*3.58,364,2.25,10},c,.48);
    }
    auto draw=[&](float value,int c,bool above){
        double x=214.8+164.7*value;
        if (above) polygon({{x-4,357},{x+4,357},{x,364}},c);
        else polygon({{x-4,381},{x+4,381},{x,374}},c);
        line({x,364},{x,374},c,2);
    };
    if (data.activity>.00001) {
        draw(data.aux,0xffc36b,true);
        draw(data.amount,screenWhite,false);
    }
}
}
void glyph(NSRect r,int c,int other) {
    auto ctx=context();
    CGContextSaveGState(ctx); CGContextTranslateCTM(ctx,r.origin.x,r.origin.y);
    CGContextScaleCTM(ctx,r.size.width/44,r.size.height/44);
    for (int sign:{-1,1}) {
        int color=sign<0?c:other;
        line({22.+sign*9,10},{22.+sign*9,34},color,4.4);
        path({{22.+sign*14,14},{22.+sign*20,22},{22.+sign*14,30}},color,3.2);
    }
    line({22,4},{22,40},c,3);
    CGContextRestoreGState(ctx);
}
void appendLayout(Layout& a,int) {
    for (int i=0;i<3;++i) a.push_back(slider(LowBand+i,{446,141.+i*86,267,43},
        i==0?"Low":i==1?"Mid":"High",colors[i]));
    a.push_back(knob(Span,887,212,73));
    a.push_back({Kind::Switch,LimitSide,{781,339,213,32},"Guard",0,colors[1]});
    a.push_back(select(Listen,{781,381,213,32},"Monitor"));
    a.push_back(knob(Lower,84,535,33,"Low split",colors[0]));
    a.push_back(knob(Upper,194,535,33,"High split",colors[2]));
    a.push_back({Kind::Switch,BassMono,{270,510,100,48},"Mono",0,colors[0]});
    a.push_back(knob(BassHz,433,535,32,"Below",colors[0],BassMono));
    a.push_back(knob(Create,557,535,33,"Spread",colors[1]));
    a.push_back(select(Style,{614,512,116,45},"",colors[1]));
    a.push_back(knob(Mix,814,535,35));
    a.push_back(knob(Output,926,535,35));
}
void panelArt() {
    inset({24,85,383,346},12);
    label(@"STEREO FIELD",{42,92,157,24},tint.light,10.8,1.45,NSTextAlignmentLeft);
    for (int i=1;i<=4;++i) ring(origin,25.8*i,tint.light,.8,.22);
    for (int i=0;i<8;++i) {
        auto end=radial(origin,i%4?104:161,pi*i/4.);
        line(origin,end,tint.light,.9,i%2?.28:.4);
    }
    for (auto l:{-1,1}) {
        text(l<0?@"L":@"R",{origin.x+l*85.-12,125,24,22},mono(12),tint.light);
        for (int i=0;i<5;++i) {
            double x=origin.x+25.8*i*l;
            line({x,219},{x,225},tint.light,1,.55);
        }
    }
    label(@"PHASE",{46,331,120,23},tint.light,10.8,1.45,NSTextAlignmentLeft);
    text(@"−1",{44,383,35,20},mono(11.5),tint.light,0,NSTextAlignmentLeft);
    text(@"0",{200,383,30,20},mono(11.5),tint.light);
    text(@"+1",{347,383,35,20},mono(11.5),tint.light,0,NSTextAlignmentRight);
    box({425,86,309,345},9,tint.top,.41);
    outline({425,86,309,345},9,tint.edge,1,.79);
    group(@"BAND WIDTH",445,713,110);
    for (int i=0;i<3;++i) {
        double y=189.+86*i;
        cutout({445,y,269,13},3);
        line({579.5,y-4},{579.5,y+15},tint.ink,.9,.7);
    }
    label(@"SIDE LEVEL",{446,390,140,18},tint.dim,10,.95,NSTextAlignmentLeft);
    label(@"−54   →   0 dB",{571,390,141,18},tint.dim,10,.8,NSTextAlignmentRight);
    group(@"CROSSOVERS",28,245); group(@"BASS",265,485);
    group(@"MONO SPREAD",505,735); group(@"MASTER",766,1010);
    for (double x:{255.,495.,751.}) separator(x,466,0,135);
    label(@"BASS LOCK",{259,468,122,23},tint.ink,11,1);
    label(@"MODE",{614,468,116,23},tint.ink,11,1);
    label(@"L  R",{964,470,52,21},tint.dim,10,.9);
}
void liveArt(const Snapshot& s,const Motion&) {
    const auto& data=s.meters;
    oscilloscope(data);
    bool signal=data.activity>.00001f;
    bool caution=signal && data.amount<-.03;
    auto* status=signal?(caution?@"CHECK MONO":@"L   /   R"):@"NO SIGNAL";
    text(status,{241,92,148,24},mono(11.5),caution?0xff9873:accent,.8,NSTextAlignmentRight);
    auto corr=[&](NSString* title,float value,double x,int c){
        auto* str=signal?[NSString stringWithFormat:@"%@  %+.2f",title,value]:[title stringByAppendingString:@"   —"];
        text(str,{x,331,107,23},mono(12.3),c,.2,NSTextAlignmentRight);
    };
    corr(@"IN",data.aux,151,colors[0]); corr(@"OUT",data.amount,277,screenWhite);
    for (int i=0;i<3;++i) {
        double y=192.+86*i;
        double peak=clamp01(1.+asDb(data.marks[i].weight)/54.);
        for (int j=0;j<46;++j) solid({449+5.69*j,y,4.1,7},colors[i],j<peak*46?1:.09);
    }
    if (data.serial && s.values[LimitSide] && data.progress<.985 && signal)
        text([NSString stringWithFormat:@"%.1f dB",asDb(data.progress)],{941,94,66,20},mono(11.8),tint.print);
    meter(data.after,{977,495,28,97},accent);
}
void partArt(const Part&,const Snapshot&,const Motion&,bool,bool) {}
void action(const Part&,int&,State&) {}
int graphParameter(NSPoint,int) { return -1; }
void brush(State&,int,NSPoint,NSPoint) {}
} // namespace fd::ui
