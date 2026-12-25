#import "Art.h"
namespace fd::ui {
const Finish tint{0xe9e9e5,0xdadad5,0x979b95,0x232623,0x535752,0xcd4c1f,
                  0x131615,0x1b1e1c,0xb9bfbb,0xff7738,false};
namespace {
constexpr int mint=0x75edce,yellow=0xffca6e;
void group(NSString* name,double left,double right,double y=452) {
    double half=std::min((right-left)*.48,14.+name.length*3.9),mid=(left+right)*.5;
    separator(left,y,mid-half-left,0); separator(mid+half,y,right-mid-half,0);
    label(name,{left,y-10,right-left,20},tint.ink,10.6,1.35);
}
int node(NSPoint p){return std::clamp(int(std::round(13*(p.x-449.)/540)),0,12);}
void grid(NSRect r,int divisions) {
    for (int j=0;j<=divisions;++j) {
        double x=r.origin.x+r.size.width*j/divisions;
        line({x,NSMinY(r)},{x,NSMaxY(r)},tint.light,1,j%4?.135:.29);
    }
    for (int i=0;i<=4;++i) {
        double y=NSMinY(r)+i*r.size.height/4;
        line({NSMinX(r),y},{NSMaxX(r),y},tint.light,1,i==2?.45:.16);
    }
}
void sourcePanel(const Session& studio) {
    auto a=studio.source; if (!a || a->frames.empty()) return;
    auto r=selection;
    NSString* name=format(studio.name);
    if (name.length>20) name=[name substringWithRange:[name rangeOfComposedCharacterSequencesForRange:{0,19}]];
    label(@"SOURCE",{41,96,72,25},mint,11.4,1.37,NSTextAlignmentLeft);
    text(name,{128,96,260,25},sans(14),screenWhite,.2,NSTextAlignmentRight);
    double step=r.size.width/a->frames.size();
    double left=r.origin.x+step*studio.region.first,right=r.origin.x+step*studio.region.last;
    box({left,NSMinY(r),std::max(1.,right-left),NSHeight(r)},0,mint,.105);
    for (int i=0;i<210;++i) {
        double x=NSMinX(r)+(i+.25)*r.size.width/210.;
        size_t first=i*a->peaks.size()/210, last=(i+1)*a->peaks.size()/210;
        double h=std::pow(*std::max_element(a->peaks.begin()+first,a->peaks.begin()+last),1.54)*50;
        if (h>.02) solid({x,NSMidY(r)-h,1.22,2*h},x>=left&&x<=right?mint:0x8f8089,.85);
    }
    for (double x:{left,right}) {
        line({x,NSMinY(r)-3},{x,NSMaxY(r)+3},mint,1.6);
        box({x-3,NSMinY(r)-3,6,10},1.5,mint);
        box({x-3,NSMaxY(r)-7,6,10},1.5,mint);
    }
    const auto& stats=studio.result;
    auto* pitch=stats.measured>0?format(tag(stats.measured)):@"No clear pitch";
    text(pitch,{41,246,159,21},mono(13.1),mint,0,NSTextAlignmentLeft);
    auto* confidence=stats.measured>0?[NSString stringWithFormat:@"Confidence  %.0f%%",stats.confidence*100]:@"Try a longer tail";
    text(confidence,{203,246,185,21},mono(11.6),tint.light,0,NSTextAlignmentRight);
    auto* detail=[NSString stringWithFormat:@"%.0f – %.0f ms    /    %.2f s",studio.region.first*1000./a->sampleRate,
        studio.region.last*1000./a->sampleRate,a->frames.size()/a->sampleRate];
    text(detail,{41,270,346,20},mono(11.6),tint.light,.17,NSTextAlignmentLeft);
}
void drawKick(const Session& session,const State& s,const Motion& m) {
    int lane=m.lane,c=lane?yellow:int(accent);
    double duration=lane?std::min(s[Length],s[Sweep]):s[Length];
    auto r=outputPlot;
    auto clip=session.result.hit;
    if (clip && session.result.peak>0) {
        int n=int(clip->frames.size());
        if (lane) n=std::min(n,int(std::round(clip->sampleRate*duration*.001)));
        auto* pulse=[NSBezierPath bezierPath];
        for (int j=0;j<1152;++j) {
            const Frame v=clip->frames[j*n/1152];
            NSPoint where{449+j*540./1151,199-54*v.mono()/session.result.peak};
            if (!j) [pulse moveToPoint:where]; else [pulse lineToPoint:where];
        }
        stroke(pulse,0xffe6ce,2.8,.1); stroke(pulse,0xffe6ce,1.33,session.processing?.32:.78);
    }
    bool live=NSPointInRect(m.cursor,grow(r,8));
    int focus=node(m.cursor);
    auto* profile=[NSBezierPath bezierPath];
    auto pos=[&](double t)->NSPoint{return {449+540*t,257-116*curve(s,lane,t)};};
    for (int i=0;i<=540;++i) {
        NSPoint point=pos(i/540.);
        if (i==0) [profile moveToPoint:point]; else [profile lineToPoint:point];
    }
    NSBezierPath* fill=[profile copy]; [fill lineToPoint:{449,257}]; [fill closePath];
    NSGradient* g=[[NSGradient alloc] initWithStartingColor:ink(c,.22) endingColor:ink(c,.015)];
    [g drawInBezierPath:fill angle:90];
    stroke(profile,c,5,.2); stroke(profile,c,2.25);
    for(int i=0;i<13;++i) {
        NSPoint q=pos(i/13.);
        bool hot=live && i==focus;
        dot(q,hot?6.2:4.4,tint.first);
        ring(q,hot?5.7:3.6,c,1.8); if (hot) dot(q,2,screenWhite);
    }
    dot(pos(1.),2.5,c);
    auto* value=live?[NSString stringWithFormat:@"%.1f ms   %@",duration*focus/13,number(point(lane,focus),s[point(lane,focus)])]:
        [NSString stringWithFormat:@"TAIL   %@",format(tag(fundamental(s)))];
    text(value,{772,95,219,31},mono(13),c,.1,NSTextAlignmentRight);
    auto* info=lane?@"PITCH SWEEP":@"KICK LEVEL";
    label(info,{448,267,122,22},tint.light,10.3,.85,NSTextAlignmentLeft);
    text([NSString stringWithFormat:@"%.1f ms",duration],{892,267,97,22},mono(11.8),tint.light,.22,NSTextAlignmentRight);
    auto* word=session.armed?[NSString stringWithFormat:@"CAPTURE   %.1f / 15 s",session.taken]:
        session.loading?@"Opening file…":session.processing?@"Rendering…":session.status?session.status:
        [NSString stringWithFormat:@"%.1f dB   •   %.1f kHz",asDb(session.result.peak),clip?clip->sampleRate*.001:48];
    text(word,{551,267,352,22},mono(word.length>37?10.45:11.6),session.armed?mint:screenWhite);
}
}
void glyph(NSRect r,int c,int other) {
    CGContextSaveGState(context()); CGContextTranslateCTM(context(),r.origin.x,r.origin.y);
    CGContextScaleCTM(context(),r.size.width/44,r.size.height/44);
    ring({22,22},18,c,3.3);
    ring({22,22},11,c,2.7);
    dot({22,22},4.8,other); line({22,22},{37,7},other,3.6);
    dot({38,6},4.6,other);
    CGContextRestoreGState(context());
}
void appendLayout(Layout& a,int) {
    auto custom=[&](int id,NSRect r,const char* name,int color=0){a.push_back({Kind::Custom,id,r,name,0,color});};
    custom(Source,grow(selection,5),"Drag across a hit to choose the attack");
    a.push_back({Kind::Canvas,Drawing,grow(outputPlot,8),"Draw the envelope"});
    custom(EnvA,{442,96,90,29},"Level",accent);
    custom(EnvB,{540,96,90,29},"Pitch",yellow);
    custom(ResetShape,{644,96,91,29},"Reset");
    custom(Load,{25,315,73,38},"Open");
    custom(Capture,{106,315,100,38},"Capture",mint);
    custom(Detect,{215,315,75,38},"Auto");
    custom(Match,{299,315,105,38},"Match",mint);
    custom(Raw,{423,315,87,38},"Source");
    custom(Wet,{518,315,84,38},"Kick",accent);
    custom(Both,{610,315,93,38},"4 Beats");
    custom(Drag,{714,315,183,38},"Drag WAV to Live",accent);
    custom(Save,{906,315,108,38},"Save WAV");
    a.push_back(slider(Nudge,{28,385,143,43},"Nudge",mint));
    a.push_back({Kind::Switch,Flip,{184,385,83,38},"Flip",0,mint});
    a.push_back(select(Root,{286,383,178,42},"Note"));
    a.push_back(slider(Cents,{480,385,131,43},"Fine"));
    a.push_back(select(Layer,{629,383,118,42}));
    a.push_back(slider(BPM,{766,385,140,43},"Tempo",yellow));
    custom(Clock,{921,385,87,38},"Host",yellow);
    const int ids[]{Click,Trim,FilterHz,Body,Length,PitchDrop,Sweep,Shape,Drive,Output};
    const char* names[]{"Click","Trim","High pass","Body","Length","Drop","Sweep","Harmonics","Drive","Peak"};
    for (int i=0;i<10;++i) a.push_back(knob(ids[i],68.+100.*i,547,32.5,names[i],
        i<3?mint:i<5?int(accent):i<7?yellow:int(accent)));
}
void panelArt() {
    inset({23,85,382,217},10);
    inset({422,85,595,217},10);
    grid(selection,12); grid(outputPlot,13);
    separator(26,368,989,0);
    group(@"SOURCE ATTACK",29,306,457); group(@"BASS",328,506,457);
    group(@"PITCH",529,706,457); group(@"FINISH",730,1009,457);
    for (double x:{317.,518.,719.}) separator(x,473,0,143);
}
void liveArt(const Snapshot& snap,const Motion& m) {
    if (!m.studio) return;
    const auto& studio=*m.studio;
    sourcePanel(studio); drawKick(studio,snap.values,m);
    if (studio.dropping) {
        box({22,84,996,219},10,tint.first,.92);
        outline({27,89,986,209},8,mint,2);
        text(@"Drop a kick or drum loop",{100,156,840,70},sans(25),screenWhite);
    }
}
void partArt(const Part& p,const Snapshot& snap,const Motion& m,bool hover,bool active) {
    if (!m.studio || p.id==Source) return;
    auto& studio=*m.studio;
    auto r=p.r;
    bool tab=p.id==EnvA||p.id==EnvB||p.id==ResetShape;
    bool selected=(p.id==EnvA && !m.lane)||(p.id==EnvB && m.lane);
    bool playing=p.id==studio.player;
    bool arm=p.id==Capture && studio.armed;
    bool master=p.id==Clock && studio.plugin && snap.values[Clock];
    int tintColor=arm?0xff7759:p.color?p.color:int(accent);
    NSString* name=p.name();
    if (p.id==Capture) name=!studio.plugin?@"Demos":arm?@"Finish":@"Capture";
    if (p.id==Clock) name=!studio.plugin?@"File":master&&studio.hostBpm>0?
        [NSString stringWithFormat:@"%g BPM",std::round(studio.hostBpm*10.)/10.]:@"Host";
    if (playing) name=@"Stop";
    if (tab) {
        box(r,5,selected?tintColor:0x58384b,selected?.24:.6);
        outline(r,5,selected||hover?tintColor:0x9f7487,1.2,.7);
        label(name.uppercaseString,r,selected?tintColor:screenWhite,11.4,1.04);
        return;
    }
    int c=active||playing||arm||master||p.id==Drag||p.id==Wet?tintColor:0;
    keycap(r,active||playing||arm,hover,c,5);
    if (p.id==Raw || p.id==Both || p.id==Wet || p.id==Capture) {
        if (p.id==Capture && studio.plugin) dot({NSMinX(r)+14,NSMidY(r)},4.1,tint.ink);
        else if (playing) box({NSMinX(r)+10,NSMidY(r)-4,8,8},1,tint.ink);
        else triangle({NSMinX(r)+14,NSMidY(r)},4.5,tint.ink,p.id==Capture?0:1);
        r.origin.x+=14; r.size.width-=14;
    }
    if (p.id==Drag) {
        for (int i=0;i<5;++i) {
            double j=3.+(i*3)%8,x=NSMinX(r)+16+3.*i;
            line({x,NSMidY(r)-j},{x,NSMidY(r)+j},tint.ink,1.7);
        }
        r.origin.x+=20; r.size.width-=20;
    }
    text(name,NSOffsetRect(r,0,active?.6:-.8),sans(13.4,NSFontWeightBold),tint.ink);
}
void action(const Part&,int&,State&) {}
int graphParameter(NSPoint p,int lane) {return point(lane,node(p));}
void brush(State& s,int lane,NSPoint a,NSPoint b) {
    int x=node(a),y=node(b),step=x<y?1:-1;
    float start=s[point(lane,x)],end=100*clamp01((257-b.y)/116.);
    if (x==y) s[point(lane,y)]=end;
    else for (int i=x+step;i!=y+step;i+=step) s[point(lane,i)]=start+(end-start)*(i-x)/(y-x);
}
} // namespace fd::ui
