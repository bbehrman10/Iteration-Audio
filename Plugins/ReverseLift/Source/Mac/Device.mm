#import "Art.h"
namespace fd::ui {
const Finish tint{0xe9e9e5,0xdadad5,0x979b95,0x232623,0x535752,0xcd4c1f,
                  0x131615,0x1b1e1c,0xb9bfbb,0xff946a,false};
namespace {
constexpr int gold=0xffad7b,blue=0x64ddff;
NSString* shortened(NSString* value,int characters) {
    if (value.length<=NSUInteger(characters)) return value;
    auto range=[value rangeOfComposedCharacterSequencesForRange:NSMakeRange(0,characters-1)];
    return [[value substringWithRange:range] stringByAppendingString:@"…"];
}
void grid(NSRect r,int num) {
    int c=0xabc5e5;
    for (int i=0;i<=num;++i) {
        double x=NSMinX(r)+i*r.size.width/num;
        line({x,NSMinY(r)},{x,NSMaxY(r)},c,1,i%4==0?.25:.13);
    }
    for (int i=0;i<=4;++i) {
        double y=NSMinY(r)+i*r.size.height/4;
        line({NSMinX(r),y},{NSMaxX(r),y},c,1,i==2?.44:.14);
    }
}
void plot(const Audio& a,NSRect r,int color,bool luminous=false) {
    if (!a) return;
    int columns=int(r.size.width/1.85);
    for (int j=0;j<columns;++j) {
        int left=int(j*a->peaks.size()/columns),right=int((j+1)*a->peaks.size()/columns);
        double y=*std::max_element(a->peaks.begin()+left,a->peaks.begin()+right);
        y*=y;
        double height=y*r.size.height*.49;
        if (height<.25) continue;
        double x=r.origin.x+(j+.25)*r.size.width/columns;
        int col=luminous?blend(color,0xffe3df,.8*j/columns):color;
        solid({x,NSMidY(r)-height,1.4,2*height},col,.93);
        if (luminous) {
            solid({x,NSMidY(r)-height,1.5,1.5},0xffffff,.81);
            solid({x,NSMidY(r)+height-1.5,1.5,1.5},0xffffff,.81);
        }
    }
}
void smallTitle(NSString* str,double left,double right,int c) {
    double mid=(left+right)*.5;
    separator(left,444,mid-53-left,0); separator(mid+53,444,right-mid-53,0);
    label(str,{mid-54,432,108,23},c,10.4,1.55);
}
}
void glyph(NSRect r,int c,int second) {
    double w=r.size.width;
    for (int i=0;i<6;++i) {
        double size=.05+.38*std::pow(i/5.,1.65);
        double x=r.origin.x+w*(.08+i*.162);
        line({x,NSMidY(r)-w*size},{x,NSMidY(r)+w*size},i==5?second:c,.096*w);
    }
}
void appendLayout(Layout& a,int) {
    a.push_back({Kind::Canvas,Source,grow(selection,9),"Drag to select a word or transient. Drag an end handle to fine-tune."});
    a.push_back({Kind::Canvas,Wave,grow(outputPlot,9),"Drag this swell into a track in Live"});
    a.push_back({Kind::Custom,Load,{25,319,83,40},"Open"});
    a.push_back({Kind::Custom,Capture,{114,319,104,40},"Capture"});
    a.push_back({Kind::Custom,Detect,{224,319,61,40},"Auto"});
    a.push_back({Kind::Custom,All,{291,319,52,40},"All"});
    a.push_back({Kind::Custom,Raw,{349,319,64,40},"Play source"});
    a.push_back({Kind::Custom,Wet,{432,319,109,40},"Swell"});
    a.push_back({Kind::Custom,Both,{548,319,116,40},"Both"});
    a.push_back({Kind::Custom,Drag,{674,319,210,40},"Drag WAV to Live"});
    a.push_back({Kind::Custom,Save,{892,319,123,40},"Save WAV"});
    a.push_back(select(Division,{25,379,186,40},"Length"));
    a.push_back(slider(Time,{233,380,159,40},"Free time"));
    a.push_back(slider(BPM,{422,380,164,40},"Tempo"));
    a.push_back({Kind::Custom,Clock,{604,380,112,39},"Host sync"});
    a.push_back(select(Combined,{737,379,278,40},"Export"));
    constexpr int ids[]{Rise,Decay,Pitch,Tone,Width,Gap,Output};
    for (int i=0;i<7;++i) a.push_back(knob(ids[i],97.+141*i,535,36,"",i>=5?gold:blue));
}
void panelArt() {
    inset({23,86,393,221},9);
    inset({430,86,587,221},9);
    badge(@"01",{42,103,27,20},0x255373);
    badge(@"02",{449,103,27,20},0x994f31);
    label(@"SOURCE",{79,101,100,24},blue,12.4,1.35,NSTextAlignmentLeft);
    label(@"REVERSE REVERB",{485,101,177,24},gold,12.4,1.35,NSTextAlignmentLeft);
    grid(selection,16);
    grid(outputPlot,16);
    separator(407,381,0,34);
    smallTitle(@"SWELL",33,294,tint.ink);
    smallTitle(@"COLOR",329,707,tint.ink);
    smallTitle(@"LANDING",750,1006,tint.ink);
    separator(308,460,0,148); separator(732,460,0,148);
}
void liveArt(const Snapshot& snap,const Motion& m) {
    if (!m.studio) return;
    auto& u=*m.studio;
    auto& s=snap.values;
    double bpm=s[Clock]&&u.hostBpm>0?u.hostBpm:s[BPM];
    double seconds=duration(s,u.hostBpm);
    bool known=u.source!=nullptr;
    auto* sourceText=u.armed?@"RECORDING":known?shortened(format(u.name),25):@"";
    text(sourceText,{154,100,242,26},mono(12.5),screenWhite,.15,NSTextAlignmentRight);
    if (u.armed) {
        lamp({98,198},7,0xff674c,true);
        text([NSString stringWithFormat:@"%.2f s  /  15.00 s",u.taken],{115,173,242,48},mono(17),screenWhite);
        ledBar({84,226,263,8},u.taken/15,0xf27e63);
    } else if (known) {
        double x=selection.origin.x,l=selection.size.width/u.source->frames.size();
        double a=x+l*u.region.first,b=x+l*u.region.last;
        box({a,146,b-a,109},1,blue,.14);
        plot(u.source,selection,blue);
        solid({x,146,a-x,109},tint.first,.6);
        solid({b,146,x+selection.size.width-b,109},tint.first,.6);
        for (double z:{a,b}) {
            line({z,140},{z,261},blue,1.6);
            box({z-3.5,139,7,13},1.5,blue);
            box({z-3.5,248,7,13},1.5,blue);
        }
    } else {
        box({84,163,273,76},6,tint.first,.85);
        label(@"DROP AUDIO HERE",{80,172,281,30},blue,16,1.3);
        text(u.plugin?@"or capture from this track":@"or open a file to start",{76,202,289,22},sans(13),tint.light);
    }
    if (known && !u.armed) {
        auto sr=u.source->sampleRate;
        auto* time=[NSString stringWithFormat:@"%.3f   →   %.3f s",u.region.first/sr,u.region.last/sr];
        text(time,{43,267,224,22},mono(12.3),screenWhite,.2,NSTextAlignmentLeft);
        text([NSString stringWithFormat:@"%.0f ms",1000*u.region.size()/sr],{260,267,137,22},mono(12.3),blue,.2,NSTextAlignmentRight);
    } else {
        NSString* tip=u.armed?(u.taken>0?@"Press Finish when you have your sound":@"Waiting for audio from the track"):@"WAV  /  AIFF  /  MP3  /  M4A";
        text(tip,{37,264,365,26},sans(12.3),tint.light,.33);
    }
    NSString* info=[NSString stringWithFormat:@"%.3f s    %.1f BPM",seconds,bpm];
    text(info,{660,100,334,26},mono(13.2),screenWhite,.23,NSTextAlignmentRight);
    double landing=913;
    auto wet=u.result.swell;
    if (wet && u.result.combined) {
        plot(wet,{450,146,landing-450,109},gold,true);
        // Show a fixed-size preview of the exact source section at the seam.
        auto& full=*u.result.combined;
        std::size_t offset=wet->frames.size(),length=full.frames.size()-offset;
        for (int j=0;j<39;++j) {
            auto first=offset+j*length/39;
            auto last=offset+(j+1)*length/39;
            float peak=0.f;
            for (size_t k=first;k<last;k+=std::max<std::size_t>(1,length/900))
                peak=std::max(peak,full.frames[k].peak());
            double dy=std::min(53.,peak*109.);
            solid({landing+4+j*2,200.5-dy,1.43,dy*2},blue,s[Combined]?.95:.46);
        }
        if (u.processing) box(outputPlot,3,tint.first,.48);
    } else {
        auto* arc=[NSBezierPath bezierPath];
        for (int i=0;i<=90;++i) {
            double u=i/90.,z=13+28*std::pow(s[ Rise ]/100.,.9);
            double delta=(11+z)*std::pow(u,.28+2*s[Rise]/100.);
            if (i==0) [arc moveToPoint:{450,200}]; else [arc lineToPoint:{450+(landing-450)*u,200-delta}];
        }
        stroke(arc,gold,1.8,.78);
    }
    line({landing,140},{landing,258},0xffffff,1.5);
    polygon({{landing-5,137},{landing+5,137},{landing,143}},0xffffff);
    label(@"HIT",{landing-14,266,38,23},screenWhite,11.8,1);
    NSString* tip=u.loading?@"Opening audio…":u.processing?@"Rendering…":u.status;
    if (!tip) tip=known?(s[Combined]?@"Swell followed by the selected sound":@"Line up the right edge with your hit"):@"Choose a source to create a new clip";
    text(shortened(tip,51),{452,266,432,22},sans(12.8),tint.light,.2,NSTextAlignmentLeft);
    if (u.dropping) outline({26,89,387,215},8,blue,2);
}
void partArt(const Part& p,const Snapshot& s,const Motion& m,bool over,bool down) {
    if (!m.studio) return;
    auto& u=*m.studio;
    NSRect r=p.r; NSString* str=p.name();
    bool active=p.id==u.player;
    int c=p.id==Drag?int(accent):active?gold:0;
    if (p.id==Clock) {
        if (u.plugin) {
            str=s.values[Clock]?@"HOST":@"MANUAL";
            c=s.values[Clock]?int(accent):0;
        } else str=@"FILE BPM";
    }
    if (p.id==Capture) {
        if (!u.plugin) str=@"Demos";
        else if (u.armed) {c=0xff8359; str=@"Finish";}
    }
    keycap(r,down,over,c);
    auto title=NSOffsetRect(r,0,down?.5:-.85);
    bool preview=p.id==Raw || p.id==Wet || p.id==Both;
    if (preview) {
        NSPoint q{p.id==Raw?NSMidX(r):r.origin.x+23,NSMidY(title)};
        if (active) box({q.x-5,q.y-5,10,10},1.2,tint.ink);
        else triangle(q,7,tint.ink,1);
        if (p.id==Raw) return;
        title.origin.x+=20; title.size.width-=20;
    }
    if (p.id==Drag) {
        for (int i=0;i<6;++i) dot({r.origin.x+20+(i%2)*5,NSMidY(title)-5+(i/2)*5},1.4,tint.ink);
        title.origin.x+=12; title.size.width-=12;
    }
    if (p.id==Capture && u.plugin) {
        lamp({r.origin.x+17,NSMidY(title)},4.2,0xff4928,u.armed);
        title.origin.x+=12; title.size.width-=12;
    }
    if (p.id==Clock && u.plugin) {
        lamp({r.origin.x+16,NSMidY(title)},3.6,blue,s.values[Clock] && u.hostBpm>0);
        title.origin.x+=15; title.size.width-=15;
    }
    label(str,title,tint.ink,p.id==Clock?11.8:13.4,.32);
}
void action(const Part&,int&,State&) {}
int graphParameter(NSPoint,int) {return -1;}
void brush(State&,int,NSPoint,NSPoint) {}
} // namespace fd::ui
