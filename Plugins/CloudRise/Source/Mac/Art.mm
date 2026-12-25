#import "Art.h"
#include <cstdint>
#include "Surface.h"

namespace fd::ui {

NSBezierPath* roundBox(NSRect r,double rad) {
    return [NSBezierPath bezierPathWithRoundedRect:r xRadius:rad yRadius:rad];
}
void stroke(NSBezierPath* p,int hex,double w,double a) {
    [ink(hex,a) setStroke];
    p.lineWidth=w;
    [p stroke];
}
void shade(NSBezierPath* path,int top,int bottom,double deg) {
    NSGradient* grad=[[NSGradient alloc] initWithStartingColor:ink(top) endingColor:ink(bottom)];
    [grad drawInBezierPath:path angle:deg];
}
void depth(double y,double blur,int color,double strength) {
    auto ctx=context();
    CGContextSetShadowWithColor(ctx,CGSizeMake(0,y),blur,ink(color,strength).CGColor);
}
void oval(NSPoint pt,double r,int top,int bottom,double angle) {
    shade([NSBezierPath bezierPathWithOvalInRect:circle(pt,r)],top,bottom,angle);
}
void ring(NSPoint p,double r,int hex,double w,double alpha) {
    stroke([NSBezierPath bezierPathWithOvalInRect:circle(p,r)],hex,w,alpha);
}
void arc(NSPoint pt,double r,double a,double b,int hex,double w,double opacity) {
    if (b<=a) return;
    auto* p=[NSBezierPath bezierPath];
    [p appendBezierPathWithArcWithCenter:pt radius:r startAngle:a*180/pi
                                endAngle:b*180/pi clockwise:NO];
    p.lineCapStyle=NSLineCapStyleRound;
    stroke(p,hex,w,opacity);
}
NSBezierPath* chain(std::initializer_list<NSPoint> pts) {
    NSBezierPath* path=[NSBezierPath bezierPath];
    for (const auto& p:pts) {
        if (!path.elementCount) [path moveToPoint:p]; else [path lineToPoint:p];
    }
    path.lineCapStyle=NSLineCapStyleRound;
    path.lineJoinStyle=NSLineJoinStyleRound;
    return path;
}
uint32_t scramble(uint32_t i) {
    i^=i>>16; i*=0x7feb352du; i^=i>>15; i*=0x846ca68bu; i^=i>>16;
    return i;
}
double hash(uint32_t i) { return double(scramble(i))/4294967296.; }
void solid(NSRect r,int c,double a) { [ink(c,a) setFill]; NSRectFillUsingOperation(r,NSCompositingOperationSourceOver); }
void box(NSRect r,double rad,int c,double a) { [ink(c,a) setFill]; [roundBox(r,rad) fill]; }
void outline(NSRect r,double rad,int c,double w,double a) { stroke(roundBox(r,rad),c,w,a); }
void wash(NSRect r,double rad,int c1,int c2) { shade(roundBox(r,rad),c1,c2); }
void line(NSPoint a,NSPoint b,int c,double w,double opacity) {
    path({a,b},c,w,opacity);
}
void dot(NSPoint p,double radius,int c,double a) {
    [ink(c,a) setFill];
    [[NSBezierPath bezierPathWithOvalInRect:circle(p,radius)] fill];
}
void path(std::initializer_list<NSPoint> pts,int hex,double width,double opacity) {
    stroke(chain(pts),hex,width,opacity);
}
void polygon(std::initializer_list<NSPoint> pts,int hex,double opacity) {
    [ink(hex,opacity) setFill];
    auto* shape=chain(pts); [shape closePath]; [shape fill];
}

NSFont* mono(double size,CGFloat weight) { return [NSFont monospacedSystemFontOfSize:size weight:weight]; }
NSFont* sans(double size,CGFloat weight) { return [NSFont systemFontOfSize:size weight:weight]; }
void text(NSString* str, NSRect bounds, NSFont* font, int c, CGFloat kern, NSTextAlignment align, CGFloat alpha) {
    if (!str.length) return;
    auto* attr=@{NSFontAttributeName:font,NSForegroundColorAttributeName:ink(c,alpha),NSKernAttributeName:@(kern)};
    auto size=[str sizeWithAttributes:attr];
    CGFloat x=bounds.origin.x;
    if (align==NSTextAlignmentCenter) x=NSMidX(bounds)-(size.width-kern)*.5;
    else if (align==NSTextAlignmentRight) x=NSMaxX(bounds)-size.width+kern;
    CGFloat y=NSMidY(bounds)-size.height*.5;
    [str drawAtPoint:NSMakePoint(x,y) withAttributes:attr];
}
NSImage* render(NSSize size,CGFloat scale,void (^draw)(void)) {
    const size_t w=size_t(std::round(size.width*scale)), h=size_t(std::round(size.height*scale));
    auto rgb=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    auto bitmap=CGBitmapContextCreate(nullptr,w,h,8,0,rgb,
        static_cast<CGBitmapInfo>(kCGImageAlphaPremultipliedFirst)|kCGBitmapByteOrder32Host);
    CGColorSpaceRelease(rgb);
    if (!bitmap) return nil;
    [NSGraphicsContext saveGraphicsState];
    CGContextTranslateCTM(bitmap,0,h);
    CGContextScaleCTM(bitmap,scale,-scale);
    NSGraphicsContext.currentContext=[NSGraphicsContext graphicsContextWithCGContext:bitmap flipped:YES];
    @autoreleasepool { draw(); }
    [NSGraphicsContext restoreGraphicsState];
    CGImageRef cg=CGBitmapContextCreateImage(bitmap);
    auto* img=[[NSImage alloc] initWithCGImage:cg size:size];
    CGImageRelease(cg);
    CGContextRelease(bitmap);
    return img;
}
void savePNG(NSImage* image,NSString* path) {
    CGImageRef cg=[image CGImageForProposedRect:nullptr context:nil hints:nil];
    auto* rep=[[NSBitmapImageRep alloc] initWithCGImage:cg];
    NSData* d=[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    if (![d writeToFile:path atomically:YES]) NSLog(@"Cannot write %@",path);
}
void blit(NSImage* image,NSRect bounds) {
    [image drawInRect:bounds fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1
        respectFlipped:YES hints:nil];
}
void screw(NSPoint p,double a) {
    dot({p.x,p.y+.55},3.5,0xffffff,.9);
    dot(p,3.4,0x868783);
    dot(p,2.65,0xb5b6b1);
    line(radial(p,1.78,a),radial(p,1.78,a+pi),0x444744,.95);
}
int blend(int a,int b,double t) {
    t=std::clamp(t,0.,1.);
    int v=0;
    for (int shift:{0,8,16}) v|=int(std::round(((a>>shift)&255)*(1-t)+((b>>shift)&255)*t))<<shift;
    return v;
}
void label(NSString* str,NSRect r,int c,double sz,double tracking,NSTextAlignment align) {
    text(str,r,panel::type(sz+.18,true),c,tracking*.58,align);
}
void corner(NSPoint p,double dx,double dy,int color,double opacity) {
    path({{p.x+dx,p.y},p,{p.x,p.y+dy}},color,1.2,opacity);
}
void inset(NSRect r,double rad) {
    box(NSOffsetRect(r,0,1.05),rad,0xffffff,.83);
    box(r,rad,0x575955);
    box(grow(r,-.7),rad-.6,0x0e1110);
    wash(grow(r,-3),std::max(1.,rad-2.4),tint.first,tint.last);
}
void separator(double x,double y,double dx,double dy) {
    line({x,y},{x+dx,y+dy},tint.ink,.85,.29);
}
void badge(NSString* title,NSRect r,int c) {
    box(r,3,c); label(title,r,0xffffff,10,1.2);
}
void lamp(NSPoint p,double r,int color,bool on) {
    dot(p,r+.75,tint.ink);
    dot(p,r-.45,on?color:0x474b49);
    if(on) dot(p,r*.46,0xfffcdd,.79);
}
void triangle(NSPoint p,double size,int c,int direction) {
    if (direction==0) polygon({{p.x-size,p.y-.48*size},{p.x+size,p.y-.48*size},{p.x,p.y+.67*size}},c);
    else polygon({{p.x-direction*.55*size,p.y-size},{p.x-direction*.55*size,p.y+size},{p.x+direction*.7*size,p.y}},c);
}
void keycap(NSRect r,bool down,bool over,int fill,double rad) {
    panel::pad(r,down,over,fill,rad);
}
void cutout(NSRect r,double radius) {
    box(NSOffsetRect(r,0,1),radius,0xffffff,.72);
    box(r,radius,0x646661);
    box(grow(r,-.8),radius-.65,panel::lcd);
}
void ledBar(NSRect r,double f,int c,bool vertical) {
    double n=vertical?r.size.height:r.size.width;
    int count=std::max(4,int(n/4.5));
    for (int i=0;i<count;++i) {
        double pos=n/count*i;
        bool on=double(i+.35)/count<=f;
        int color=i>=count-2?0xff7049:(i>=count-5?0xffcf58:c);
        NSRect seg=vertical?NSMakeRect(r.origin.x,NSMaxY(r)-pos-n/count,r.size.width,n/count-1.4)
            :NSMakeRect(r.origin.x+pos,r.origin.y,n/count-1.4,r.size.height);
        solid(seg,on?color:blend(tint.first,0xffffff,.14));
    }
}
void meter(Frame value,NSRect r,int color,bool vertical) {
    cutout(r,4);
    r=grow(r,-5);
    for (int i=0;i<2;++i) {
        auto bar=r;
        if (vertical) {bar.size.width=r.size.width*.5-1.2; bar.origin.x+=i*(bar.size.width+2.4);}
        else {bar.size.height=r.size.height*.5-1.2; bar.origin.y+=i*(bar.size.height+2.4);}
        ledBar(bar,clamp01(1+asDb(i?value.r:value.l)/48),color,vertical);
    }
}
namespace {
constexpr NSRect presetBox{368,16,333,45};
Layout createLayout(int lane) {
    Layout out{{Kind::Header,Back,{368,16,42,45},"Previous preset"},
        {Kind::Header,Presets,{410,16,249,45},"Presets"},
        {Kind::Header,Next,{659,16,42,45},"Next preset"},
        {Kind::Header,A,{732,21,36,35},"Compare A"},
        {Kind::Header,B,{770,21,36,35},"Compare B"},
        {Kind::Header,Copy,{812,21,55,35},"Copy settings to the other slot"},
        {Kind::Header,Menu,{893,21,42,35},"Settings and preset files"},
        {Kind::Header,Power,{956,12,53,53},"Bypass"}};
    appendLayout(out,lane);
    return out;
}
void titleMark() {
    glyph({28,19,38,38},panel::graphite,panel::orange);
    auto* name=[@(title) lowercaseString];
    text(name,{80,9,254,35},panel::type(31,true),panel::graphite,-1.25,NSTextAlignmentLeft);
    text(@"iteration 06  /  transition wash",{81,44,278,16},mono(10.8,NSFontWeightMedium),panel::fog,-.11,NSTextAlignmentLeft);
    panel::vent({305,26},7);
}
void shell() {
    panel::surface({0,0,width,height});
    titleMark();
    panelArt();
}
void topBar(const Snapshot& s,const Motion& m) {
    inset(presetBox,7);
    for (int i=0;i<2;++i) {
        double x=i?679:390;
        if (m.hover==i*2) box({x-17,21,34,35},3,accent,.2);
        path({{x+(i?-2:2),33},{x+(i?3:-3),38.5},{x+(i?-2:2),44}},accent,2.3);
        line({i?659.:410.,26},{i?659.:410.,51},tint.light,1,.26);
    }
    bool known=m.patch>=0 && m.patch<int(factory().size());
    auto* name=m.custom?m.custom:(known?format(factory()[m.patch].name):@"User preset");
    auto* prefix=known?[NSString stringWithFormat:@"%02d",m.patch+1]:@"—";
    text(prefix,{418,18,33,40},mono(14),accent);
    if (m.modified) name=[name stringByAppendingString:@" •"];
    if (name.length>21) name=[[name substringToIndex:20] stringByAppendingString:@"…"];
    auto* titleFont=panel::type(name.length>16?13:15.3,true);
    while(name.length>2 && [name sizeWithAttributes:@{NSFontAttributeName:titleFont}].width>173)
        name=[[name substringToIndex:name.length-2] stringByAppendingString:@"…"];
    text(name,{459,18,174,40},titleFont,screenWhite,-.12,NSTextAlignmentLeft);
    triangle({640,39},5,m.hover==1?0xffffff:tint.light,0);
    for (int i=3;i<=6;++i) {
        auto& p=layout(m.lane)[i];
        bool chosen=(i==3 && !m.slotB)||(i==4 && m.slotB);
        keycap(p.r,m.down==i||chosen,m.hover==i,chosen?0xff7847:0,4);
        if (i==6) {
            for (int j=-1;j<=1;++j) line({906,37.+j*5},{922,37.+j*5},tint.ink,1.9);
        } else {
            auto* word=i==3?@"A":(i==4?@"B":(m.slotB?@"B → A":@"A → B"));
            label(word,NSOffsetRect(p.r,0,chosen?0:-.8),tint.ink,i==5?12:14,0);
        }
    }
    panel::pilot({982,38.5},s.bypass,m.hover==7,0xff7245);
}
} // namespace
const Layout& layout(int lane) {
    static const Layout all[]{createLayout(0),createLayout(1),createLayout(2)};
    return all[std::clamp(lane,0,2)];
}
NSString* Part::name() const {
    if (*label) return @(label);
    return normal()?format(spec()[id].label):@"";
}
NSRect valueBox(const Part& p) {
    double w=p.r.size.width;
    if(p.id==Rise)return {NSMidX(p.r)-64,370,128,23};
    return {p.r.origin.x,NSMidY(p.r)+p.scale+12,w,22};
}
int hit(NSPoint pt,int lane) {
    auto& parts=layout(lane);
    for (int i=int(parts.size())-1;i>=0;--i)
        if (NSPointInRect(pt,parts[i].r)) return i;
    return -1;
}
int parameterAt(NSPoint pt,int lane) {
    int index=hit(pt,lane);
    if (index<0) return -1;
    auto& p=layout(lane)[index];
    if (p.id==Power) return N;
    if (p.kind==Kind::Canvas) return graphParameter(pt,lane);
    return p.normal()?p.id:-1;
}

namespace {
int capColor(const Part& p) {
    const int id=p.id;
    if (id==Rise) return panel::ochre;
    if (id==Floor) return panel::mint;
    if (id==Mix) return panel::orange;
    return panel::dark;
}
void drawKnob(const Part& p,const Snapshot& s,NSImage* dial,bool over,bool down) {
    NSPoint c=center(p.r); double r=p.scale;
    auto& desc=spec()[p.id];
    float v=s.values[p.id];
    double u=desc.toUnit(v),a=angle(u),a0=angle(desc.low==-desc.high?.5:0);
    bool active=p.enable<0 || s.values[p.enable]>.5;
    const bool display=p.label[0]=='-';
    const bool inverse=display && r>90;
    int fontColor=inverse?0xf9faf6:active?tint.ink:0x656962;
    int face=capColor(p);
    if(!display)text(p.name().lowercaseString,{p.r.origin.x,c.y-r-35,p.r.size.width,18},
        panel::type(r<28?12.5:13.6,true),fontColor,-.24);
    const int ticks=r>42?30:10;
    int track=inverse?0xc7cbc6:0x373a36;
    int pointer=face==panel::dark?0xfcfcf7:panel::graphite;
    if(!inverse) {
        for(int i=0;i<=ticks;++i) {
            double rad=angle(double(i)/ticks);bool main=i%(ticks/2)==0;
            line(radial(c,r+7,rad),radial(c,r+(main?12.5:9),rad),track,main?1.6:1.08,main?.96:.72);
        }
        arc(c,r+4,angle(0),angle(1),track,1.18,.18);
        arc(c,r+4,std::min(a,a0),std::max(a,a0),active?panel::graphite:0x767870,2.2,.94);
    }else{
        for(int i=0;i<=30;i++) {
            double rad=angle(double(i)/30);
            line(radial(c,r+5,rad),radial(c,r+(i%5==0?12:8),rad),track,1.34);
        }
    }
    if (over||down) ring(c,r+1,panel::orange,2.4);
    if(face==panel::dark) blit(dial,circle(c,r*64/49));
    else panel::wheel(c,r,face);
    panel::needle(c,r,a,pointer);
    if(!active)dot(c,r,panel::paper,.50);
    auto value=valueBox(p);
    if(p.id==Rise) {
        box(grow(value,2),4,panel::lcd);
        text(@"RISE",{value.origin.x+5,value.origin.y,47,23},mono(11.6),accent,1);
        value={NSMidX(value)-11,value.origin.y,68,23};
    }
    if(over||down) {
        box(grow(value,-1),4,inverse?panel::chalk:tint.ink);
        fontColor=inverse?tint.ink:panel::chalk;
    }
    text(number(p.id,v),value,mono(r>=40?15:12.6,NSFontWeightSemibold),fontColor,-.28);
}
void drawSwitch(const Part& p,const Snapshot& s,bool over,bool down) {
    bool on=s.values[p.id]>.5f;
    auto r=p.r;
    int c=p.color?p.color:int(accent);
    if (p.kind==Kind::Lamp) {
        lamp(center(r),r.size.height*.18,c,on);
        if (over) ring(center(r),r.size.height*.35,c,1.2);
        return;
    }
    keycap(r,down||on,over,on?c:0);
    double y=NSMidY(r)-(on?0:.9);
    lamp({r.origin.x+15,y},3.8,c,on);
    r.origin.x+=12; r.size.width-=12;
    label(p.name().uppercaseString,NSOffsetRect(r,0,on?0:-1),tint.ink,11.3,1);
}
void drawSelect(const Part& p,const Snapshot& s,bool over,bool down) {
    auto r=p.r;
    int color=p.color?p.color:int(accent);
    cutout(r,5);
    auto* value=number(p.id,s.values[p.id]);
    if (over || down) outline(grow(r,-1),4,color,1.4,.9);
    if (*p.label && *p.label!='-') {
        auto left=NSInsetRect(r,10,1);
        label(@(p.label).uppercaseString,left,tint.light,10.8,1,NSTextAlignmentLeft);
        left.size.width-=19;
        text(value,left,mono(13),screenWhite,0,NSTextAlignmentRight);
    } else {
        auto body=r;
        body.size.width-=14;
        text(value,body,mono(r.size.height>38?17:13.2),screenWhite,0);
    }
    triangle({NSMaxX(r)-14,NSMidY(r)+.5},4.6,color,0);
}
void drawSlider(const Part& p,const Snapshot& s,bool over,bool down) {
    NSRect r=p.r;
    float v=s.values[p.id];
    int c=p.color?p.color:int(accent);
    double y=NSMaxY(r)-11;
    double x0=r.origin.x+4,x1=NSMaxX(r)-4;
    double u=spec()[p.id].toUnit(v);
    NSRect lab{r.origin.x,r.origin.y,r.size.width,18};
    text(p.name().lowercaseString,lab,panel::type(12,true),tint.ink,-.22,NSTextAlignmentLeft);
    text(number(p.id,v),lab,mono(12.4),tint.ink,-.3,NSTextAlignmentRight);
    line({x0,y+1},{x1,y+1},0xffffff,4,.78);
    line({x0,y},{x1,y},tint.ink,4.2);
    double x=x0+u*(x1-x0);
    if (x>x0+.3)line({x0,y},{x,y},c,2.2);
    NSRect grip{x-5.6,y-8.7,11.2,17.4};
    panel::pad(grip,down,over,over||down?panel::orange:panel::dark,1.1);
    line({x,y-5.5},{x,y+4.5},0xfffef9,1.4);

}
}
Face::Face() {
    plate=render({width,height},2,^{shell();});
    dial=render({128,128},4,^{panel::wheel({64,64},49,panel::dark);});
}
void Face::controls(const Snapshot& s,const Motion& m) {
    topBar(s,m);
    const auto& items=layout(m.lane);
    for (int i=8;i<int(items.size());++i) {
        auto& p=items[i];
        bool over=m.hover==i,down=m.down==i;
        switch (p.kind) {
            case Kind::Knob: drawKnob(p,s,dial,over,down); break;
            case Kind::Select: drawSelect(p,s,over,down); break;
            case Kind::Slider: drawSlider(p,s,over,down); break;
            case Kind::Lamp:
            case Kind::Switch: drawSwitch(p,s,over,down); break;
            case Kind::Tab:
            case Kind::Custom: partArt(p,s,m,over,down); break;
            default: break;
        }
    }
}
void Face::paint(const Snapshot& s,const Motion& m,NSRect) {
    NSRect full{0,0,width,height};
    blit(plate,full);
    liveArt(s,m);
    if (!labels || last.values!=s.values || last.bypass!=s.bypass || previous.lane!=m.lane ||
        previous.modified!=m.modified || previous.patch!=m.patch || previous.slotB!=m.slotB ||
        previous.custom!=m.custom || previous.hover!=m.hover || previous.down!=m.down) {
        labels=render({width,height},2,^{this->controls(s,m);});
        last=s; previous=m;
    }
    blit(labels,full);
    if (s.bypass) {
        box({3,74,width-6,height-79},5,tint.ink,.29);
        badge(@"BYPASSED",{477,60,86,19},0xad4228);
    }
}
void paintIcon(NSRect r) {
    CGContextSaveGState(context());
    CGContextTranslateCTM(context(),r.origin.x,r.origin.y);
    CGContextScaleCTM(context(),r.size.width/256,r.size.height/256);
    depth(-5,7,panel::graphite,.32);
    panel::cap({22,21,212,212},47,0xfbfbf6,0xbcbeb8);
    CGContextSetShadowWithColor(context(),CGSizeZero,0,nil);
    panel::cap({24,22,208,205},46,0xefefea,0xd5d5d0);
    box({49,46,158,134},17,panel::lcd);
    glyph({79,62,99,99},accent,panel::chalk);
    dot({65,201},7,panel::orange); dot({88,201},7,panel::dark);
    panel::vent({164,195},6);
    CGContextRestoreGState(context());
}
} // namespace fd::ui
