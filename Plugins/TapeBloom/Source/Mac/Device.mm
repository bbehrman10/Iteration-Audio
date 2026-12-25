#import "Art.h"
namespace fd::ui {
const Finish tint{0xe9e9e5,0xdadad5,0x979b95,0x232623,0x535752,0xcd4c1f,
                  0x131615,0x1b1e1c,0xb9bfbb,0xffc758,false};
namespace {
constexpr int stripColors[]{0xff9662,0xffc747,0xff7044,0x67c4a6,0x89bdeb,0xb3a8df};
constexpr NSPoint supply{135,183},takeup{332,183};
constexpr double radius=79;
constexpr int cream=0xffefd1;
void drum(NSPoint p,double a,double tape) {
    dot(p,radius,0xf2f0e6);
    dot(p,radius-3,0x161815);
    // Winding stays still under an independently rotating, punched reel.
    dot(p,tape,0xa44d31);
    for(int i=25;i<tape;i+=4)ring(p,i,0x29201a,1.7,.62);
    auto* disk=[NSBezierPath bezierPathWithOvalInRect:circle(p,radius-7)];
    disk.windingRule=NSWindingRuleEvenOdd;
    for(int k=0;k<3;++k) {
        double theta=a+k*(2*pi/3);
        [disk appendBezierPathWithOvalInRect:circle(radial(p,45,theta),19.7)];
    }
    [ink(0xe4e3da) setFill]; [disk fill];
    for(int j=0;j<3;++j) {
        double theta=a+(j+.5)*2*pi/3;
        line(radial(p,34,theta),radial(p,61,theta),j?0x282c28:0xff5e25,j?2.8:6);
    }
    dot(p,20,0x161816);
    ring(p,14,0x6a7069,1.45);
    for(int j=0;j<3;++j) dot(radial(p,10,a+j*2*pi/3),2.5,0xe4e3da);
    dot(p,3.1,0xff652d);
}
void transportPlate() {
    inset({23,85,421,242},10);
    for(int k=0;k<9;++k)box({225.,142.+k*8,17,3.2},1.55,0x444942);
    path({{93,206},{76,270},{123,301},{336,301},{390,270},{372,206}},0xff773b,2.5);
    for(auto p:{NSPoint{88,269},NSPoint{378,269},NSPoint{128,289},NSPoint{338,289}}) {
        dot(p,11,0x1a1e1b);
        ring(p,10,0xe2e5df,2);
        dot(p,3.1,0xff773b);
    }
    box({157,269,153,38},5,0x141615);
    outline({157,269,153,38},5,0x616763,1);
    text(@"stereo  /  15 ips",{160,272,147,32},mono(12),cream);
}
constexpr double meterY=195;
double needle(double fraction) {return pi*(1.29+.42*std::clamp(fraction,0.,1.));}
void gauge(double x,NSString* name) {
    inset({x-86,85,172,119},8);
    NSRect r{x-79,92,158,105};
    box(r,3,0xf2ecd9);
    auto c=context(); CGContextSaveGState(c); [roundBox(r,3) addClip];
    NSPoint p{x,meterY};
    arc(p,70,needle(0),needle(.74),tint.ink,1.4);
    arc(p,70,needle(.74),needle(1),0xbc3b1e,3.6);
    for (int i=0;i<=40;++i) {
        double a=needle(i/40.);
        int col=i>=30?0xb43d26:tint.ink;
        line(radial(p,70,a),radial(p,i%5==0?61:66,a),col,i%5==0?1.5:.8);
    }
    NSString* points[]{@"−24",@"−18",@"−12",@"−9",@"−6",@"−3",@"0",@"+3",@"+6"};
    for (int i=0;i<=8;++i) {
        NSPoint q=radial(p,82,needle(i/8.));
        text(points[i],{q.x-16,q.y-7,32,14},mono(8.85),i>5?0xb33325:tint.ink,-.5);
    }
    label(name,{x-45,147,90,17},tint.ink,12.6,1.6);
    label(@"dB",{x-20,163,40,14},tint.dim,9.5,.9);
    for (int i=0;i<6;++i) outline(grow(r,-i),3,tint.ink,1,.24-.04*i);
    CGContextRestoreGState(c);
}
void hand(double x,float level) {
    NSPoint p{x,meterY};
    double db=asDb(level)+12;
    double f=db<-12?(db+24)/48:.25+(db+12)/24;
    NSPoint q=radial(p,75,needle(f));
    line({p.x+1,p.y},{q.x+2,q.y+1},tint.ink,1.8,.22);
    line(p,q,0xc6381a,1.65);
    auto ctx=context(); CGContextSaveGState(ctx);
    CGContextClipToRect(ctx,{x-25,178,50,19});
    oval({x,meterY+1},12,0x534231,0x160f0d);
    dot(p,6,0x222522);dot(p,2.3,accent);
    CGContextRestoreGState(ctx);
}
}
void glyph(NSRect r,int c,int second) {
    double d=r.size.width;
    for (int i=0;i<2;++i) {
        NSPoint p{r.origin.x+d*(i?.72:.28),r.origin.y+d*.4};
        ring(p,d*.196,c,d*.071);
        dot(p,d*.06,second);
    }
    line({r.origin.x+d*.12,r.origin.y+d*.73},{r.origin.x+d*.88,r.origin.y+d*.73},second,d*.072);
}
void appendLayout(Layout& a,int) {
    a.push_back(knob(Tone,512,266,23));
    a.push_back(knob(Width,760,266,23));
    a.push_back({Kind::Switch,Follow,{571,251,130,31},"Follow",0,stripColors[0]});
    a.push_back(knob(Wear,920,201,61,"Wear"));
    for (int i=0;i<6;++i) {
        double x=92+138.*i;
        a.push_back({Kind::Switch,NoiseOn+i,{x-59,363,118,32},sectionNames[i],0,stripColors[i]});
        a.push_back(knob(Noise+i,x,461,37,"-",stripColors[i],NoiseOn+i));
        if (i==0 || i==2) a.push_back(select(NoiseMode+i,{x-56,559,112,37},"",stripColors[i]));
        else a.push_back(slider(NoiseMode+i,{x-56,549,112,45},i==1?"Rate":i==3?"Clock":i==4?"Time":"Flutter",stripColors[i]));
    }
    a.push_back(knob(Mix,919,411,26));
    a.push_back(knob(Output,919,550,26));
}
void panelArt() {
    transportPlate();
    gauge(545,@"INPUT"); gauge(727,@"OUTPUT");
    label(@"NOISE",{566,221,140,22},tint.dim,10.5,1.2);
    label(@"INPUT LEVEL",{564,291,144,17},tint.dim,9.7,1.2);
    outline({829,85,183,242},8,tint.dim,1,.55);
    for (double y:{99.,312.}) for (double x:{844.,997.}) {
        dot({x,y},2.1,tint.dim);
        dot({x+.3,y+.5},1.4,tint.top);
    }
    separator(29,337,983,0);
    for (int i=0;i<6;++i) {
        double x=92+138.*i;
        box({x-65,348,130,260},6,tint.top,.32);
        outline({x-65,348,130,260},6,tint.dim,1,.47);
        box({x-57,349,114,4},1.5,blend(stripColors[i],tint.ink,.15));
        separator(x-52,537,104,0);
        if (i==0||i==2) label(i==0?@"SURFACE":@"CIRCUIT",{x-57,539,114,18},tint.ink,10.1,1.1);
    }
    label(@"L   R",{973,381,38,17},tint.dim,10,.6);
    separator(877,481,84,0);
}
void liveArt(const Snapshot& s,const Motion&) {
    double angle=2*pi*s.meters.progress;
    drum(supply,angle+.29,57);
    drum(takeup,angle+1.32,50);
    hand(545,s.meters.before.peak());
    hand(727,s.meters.after.peak());
    meter(s.meters.after,{978,403,28,155},accent);
    double x=920;
    for (double f:{-1.,1.}) {
        double y=306;
        for (int j=0;j<7;++j) {
            double pos=x+f*(6+j*7.5);
            box({pos-2,y-4,4,8},1,asDb(s.meters.after.peak())+45>j*6?0xd56727:tint.edge,.9);
        }
    }
}
void partArt(const Part&,const Snapshot&,const Motion&,bool,bool) {}
void action(const Part&,int&,State&) {}
int graphParameter(NSPoint,int) { return -1; }
void brush(State&,int,NSPoint,NSPoint) {}
} // namespace fd::ui
