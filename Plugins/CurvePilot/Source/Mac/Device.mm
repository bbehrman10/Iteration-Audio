#import "Art.h"
namespace fd::ui {
const Finish tint{0xe9e9e5,0xdadad5,0x979b95,0x232623,0x535752,0xcd4c1f,
                  0x131615,0x1b1e1c,0xb9bfbb,0xffb853,false};
namespace {
constexpr int colors[]{int(accent),0xffb953,0x8fb3ff,0xff8db3};
constexpr NSRect graph{76,151,630,193};
constexpr double x0=76,x1=706,y0=151,y1=344;
int node(NSPoint p) { return int(std::round(16*clamp01((p.x-x0)/(x1-x0)))); }
NSPoint at(double x,float y) { return {x0+(x1-x0)*x,y1-y*(y1-y0)}; }
void group(NSString* str,double left,double right,int c) {
    double mid=(left+right)/2;
    separator(left,453,mid-54-left,0); separator(mid+54,453,right-mid-54,0);
    label(str,{mid-57,444,114,18},c,10.5,1.5);
}
}
void glyph(NSRect r,int color,int second) {
    auto ctx=context(); CGContextSaveGState(ctx);
    CGContextTranslateCTM(ctx,r.origin.x,r.origin.y);
    CGContextScaleCTM(ctx,r.size.width/44,r.size.height/44);
    auto* path=[NSBezierPath bezierPath];
    [path moveToPoint:{2,36}];
    [path curveToPoint:{36,8} controlPoint1:{20,36} controlPoint2:{10,8}];
    path.lineCapStyle=NSLineCapStyleRound; stroke(path,color,5);
    dot({36,8},6,second);
    dot({36,8},2,tint.top);
    line({21,36},{39,36},second,4);
    line({29,28},{39,28},second,4);
    CGContextRestoreGState(ctx);
}
void appendLayout(Layout& a,int lane) {
    for (int i=0;i<4;++i) {
        double x=37+106.*i;
        a.push_back({Kind::Tab,-20-i,{x,98,100,32},lanes[i],i,colors[i]});
        a.push_back({Kind::Lamp,enabled(i),{x+2,100,27,28},"",i,colors[i]});
    }
    a.push_back({Kind::Canvas,Drawing,grow(graph,9),"Drag across the grid to draw a curve"});
    for (int i=0;i<11;++i)
        a.push_back({Kind::Custom,-30-i,{42.+62*i,379,56,40},i<patterns?patternNames[i]:(i==9?"Reverse":"Invert"),i});
    a.push_back(select(Trigger,{769,98,229,36},"Trigger"));
    a.push_back(select(Rate,{769,144,229,36},"Cycle"));
    a.push_back(slider(Offset,{771,194,225,40}));
    a.push_back(select(Detect,{769,255,229,32},"Detector"));
    a.push_back(slider(Threshold,{771,298,225,37}));
    a.push_back(slider(Hold,{771,343,225,37}));
    a.push_back(knob(depthID(lane),86,537,34,"Depth",colors[lane]));
    a.push_back(knob(bendID(lane),208,537,34,"Bend",colors[lane]));
    a.push_back(knob(Smooth,330,537,34));
    if (lane==3) {
        a.push_back(select(Slice,{409,503,113,36},"",colors[3]));
        a.push_back({Kind::Switch,StutterOn,{409,555,113,32},"Enable",0,colors[3]});
        a.push_back(select(Direction,{535,503,108,36},"",colors[3]));
        a.push_back(knob(Gate,692,537,30,"Gate",colors[3]));
    } else {
    a.push_back(select(Mode,{410,511,117,39}));
    a.push_back({Kind::Switch,FilterOn,{410,559,117,30},"Enable",0,colors[1]});
    a.push_back(knob(Edge,584,537,31,"Edge",colors[1]));
    a.push_back(knob(Resonance,688,537,31,"Resonance",colors[1]));
    }
    a.push_back(knob(Mix,814,537,35));
    a.push_back(knob(Output,925,537,35));
}
void panelArt() {
    inset({23,85,719,349},10);
    box({755,85,257,349},8,tint.top,.32);
    outline({755,85,257,349},8,tint.edge,1,.59);
    separator(769,244,229,0);
    group(@"SHAPING",32,382,tint.ink); group(@"MASTER",771,1008,tint.ink);
    separator(395,467,0,135); separator(749,467,0,135);
    label(@"L   R",{966,475,49,14},tint.dim,9.5,.6);
    for (int i=0;i<5;++i) {
        auto y=y0+(y1-y0)*i/4;
        line({x0,y},{x1,y},0x74a8bb,1,i==2?.34:.22);
    }
    for (int i=0;i<=16;++i) {
        double x=x0+(x1-x0)*i/16;
        line({x,y0},{x,y1},0x8db8c4,i%4?1:1.2,i%4?.15:.36);
        if (i<16 && i%4==0) {
            text([NSString stringWithFormat:@"%d",1+i/4],{x-12,351,24,16},mono(11.3),tint.light);
        }
    }
    text(@"END",{679,351,36,16},mono(10.2),tint.light,.6,NSTextAlignmentRight);
}
void liveArt(const Snapshot& s,const Motion& m) {
    int lane=m.lane,color=colors[lane];
    const auto& v=s.values;
    auto& data=s.meters;
    group(lane==3?@"REPEAT":@"FILTER",410,730,tint.ink);
    if (lane==3) {
        label(@"SLICE",{409,474,113,18},tint.ink);
        label(@"DIRECTION",{535,474,108,18},tint.ink,10.6,.7);
        double steps=periods[int(v[Rate])]/slices[int(v[Slice])];
        if (steps<=1.00001) {
            text(@"Shorten slice",{529,554,120,30},sans(12),0xa64134);
        } else {
            text([NSString stringWithFormat:@"%g ×",std::round(steps*10)/10],{533,554,112,30},mono(15),tint.ink);
            if (steps<=64) for (int i=1;i<steps-.001;++i) {
                double x=x0+(x1-x0)*i/steps;
                line({x,y0},{x,y1},colors[3],1,.27);
            }
            if (data.marks[0].weight>0) {
                double x=535.+105*data.marks[0].phase;
                line({535,585},{x,585},tint.print,3);
            }
        }
    } else label(@"FILTER TYPE",{410,474,117,18},tint.ink);
    if (!v[enabled(lane)]) color=blend(color,tint.light,.64);
    for (int i=0;i<5;++i) {
        NSString* t=lane==2?@[@"R",@"50",@"C",@"50",@"L"][i]:[NSString stringWithFormat:@"%d",100-i*25];
        text(t,{30,y0+(y1-y0)*i/4-10,30,20},mono(11.6),tint.light,0,NSTextAlignmentRight);
    }
    label(data.synced?@"SYNC":@"TEMPO",{464,100,49,28},tint.light,10.4,.55);
    text([NSString stringWithFormat:@"%g",std::round(data.bpm*10)*.1],{514,100,47,28},mono(12.7),screenWhite);
    line({566,105},{566,124},tint.light,.8,.44);
    bool editing=NSPointInRect(m.cursor,grow(graph,9));
    int n=node(m.cursor);
    NSString* name=editing?[NSString stringWithFormat:@"PT %02d    %@",n+1,number(point(lane,n),v[point(lane,n)])]:
        [NSString stringWithFormat:@"%@   %@",v[enabled(lane)]?@"DEPTH":@"OFF",number(depthID(lane),v[depthID(lane)])];
    text(name,{568,100,144,28},mono(12.4),color,.2,NSTextAlignmentRight);
    // Input and post-effect peaks are collected at each phase of the cycle.
    double mid=NSMidY(graph);
    for (int j=0;j<scopeSize;++j) {
        double x=x0+(x1-x0)*(j+.5)/scopeSize;
        double front=std::min(83.,std::sqrt(data.output[j])*95.);
        double rear=std::min(83.,std::sqrt(data.input[j])*95.);
        if (rear>.5) solid({x,mid-rear,1.2,2*rear},0xb2caef,.27);
        if (front>.5) solid({x,mid-front,1.4,2*front},color,.34);
    }
    auto* inkPath=[NSBezierPath bezierPath];
    for (int i=0;i<=640;++i) {
        float x=i/640.f;
        auto pt=at(x,curve(v,lane,x));
        if (i==0) [inkPath moveToPoint:pt]; else [inkPath lineToPoint:pt];
    }
    NSBezierPath* fill=[inkPath copy];
    [fill lineToPoint:{x1,y1}]; [fill lineToPoint:{x0,y1}]; [fill closePath];
    NSGradient* g=[[NSGradient alloc] initWithStartingColor:ink(color,.25) endingColor:ink(color,.018)];
    [g drawInBezierPath:fill angle:90];
    int phase=std::round(data.phase*(x1-x0));
    if (data.serial) {
        double x=x0+phase;
        auto pt=at(data.phase,curve(v,lane,data.phase));
        line({x,y0-6},{x,y1+5},0xffffff,1.3,.78);
        polygon({{x-5,y0-9},{x+5,y0-9},{x,y0-3}},0xffffff);
        dot(pt,8,color,.48); dot(pt,4,0xffffff);
    }
    stroke(inkPath,color,8,.08); stroke(inkPath,color,4.6,.14); stroke(inkPath,color,2.3);
    for (int i=0;i<=16;++i) {
        auto p=at(i/16.,v[point(lane,i)]*.01f);
        bool hot=editing && n==i;
        dot(p,hot?7:4.6,tint.first);
        ring(p,hot?6:3.7,color,1.8);
        if (!(i%4)||hot) dot(p,hot?3:1.4,0xffffff);
    }
    bool keyed=int(v[Trigger])==2;
    auto* source=keyed?(data.keyActive?@"SIDECHAIN":@"NO KEY"):(v[Trigger]==0?@"CLOCK":@"INPUT");
    badge(source,{770,395,91,22},keyed&&!data.keyActive?0xa0492e:tint.ink);
    cutout({870,396,128,20});
    ledBar({874,401,120,10},v[Trigger]==0?data.phase:clamp01(1+asDb(data.activity)/60),int(accent));
    meter(data.after,{977,495,28,97},accent);
}
void partArt(const Part& p,const Snapshot& s,const Motion& m,bool over,bool down) {
    auto r=p.r;
    if (p.kind==Kind::Tab) {
        bool active=p.index==m.lane;
        box(r,4,active?p.color:0x293f53,active?.17:.69);
        outline(r,4,active||over?p.color:0x4c697d,1.15,active?.86:.6);
        r.origin.x+=18; r.size.width-=18;
        label(p.name().uppercaseString,r,active?p.color:screenWhite,11.5,.65);
        return;
    }
    int i=p.index;
    bool match=i<patterns;
    if (match) for (int j=0;j<17;++j)
        if (std::abs(s.values[point(m.lane,j)]-bank[i][j])>.01) match=false;
    int c=colors[m.lane];
    box(r,4,match?c:0x263d4f,match?1:.64);
    outline(r,4,match||over?c:0x4b687e,over?1.4:1,over?1:.7);
    if (down) box(r,4,c,.23);
    int fg=match?tint.ink:screenWhite;
    NSPoint pt{NSMidX(r),NSMidY(r)-7};
    if (i<patterns) {
        auto* linePath=[NSBezierPath bezierPath];
        for (int k=0;k<=16;++k) {
            NSPoint q{pt.x-16+k*2,pt.y+6-bank[i][k]*.114};
            if (k==0) [linePath moveToPoint:q]; else [linePath lineToPoint:q];
        }
        stroke(linePath,match?fg:c,1.6);
    } else {
        auto ctx=context(); CGContextSaveGState(ctx);
        CGContextTranslateCTM(ctx,pt.x,pt.y);
        if (i==10) CGContextRotateCTM(ctx,pi/2);
        line({-9,0},{9,0},c,1.5);
        for (double d:{-1.,1.}) path({{5*d,-4},{9*d,0},{5*d,4}},c,1.6);
        CGContextRestoreGState(ctx);
    }
    label(p.name(),{r.origin.x,NSMaxY(r)-18,r.size.width,16},fg,10.9,.1);
}
void action(const Part& p,int& lane,State& s) {
    if (p.kind==Kind::Tab) { lane=p.index; return; }
    if (p.kind!=Kind::Custom) return;
    if (p.index<patterns) shape(s,lane,p.index);
    else if (p.index==9) {
        for (int i=0;i<8;++i) std::swap(s[point(lane,i)],s[point(lane,16-i)]);
    } else for (int i=0;i<17;++i) {
        auto& x=s[point(lane,i)]; x=100-x;
    }
    s[enabled(lane)]=1;
}
int graphParameter(NSPoint p,int lane) { return point(lane,node(p)); }
void brush(State& s,int lane,NSPoint from,NSPoint to) {
    int a=node(from),b=node(to);
    int step=a<b?1:-1;
    float start=s[point(lane,a)],stop=100*clamp01((y1-to.y)/(y1-y0));
    if (a==b) s[point(lane,a)]=stop;
    else for (int j=a+step;j!=b+step;j+=step)
        s[point(lane,j)]=start+(stop-start)*float(j-a)/(b-a);
    s[enabled(lane)]=1;
}
} // namespace fd::ui
