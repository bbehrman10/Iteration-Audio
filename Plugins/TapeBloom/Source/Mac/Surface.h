// Common hardware drawing vocabulary for the ten instruments.
// Draw in top-left logical points. The caller supplies the current AppKit context.
#pragma once
#import <AppKit/AppKit.h>
#include <algorithm>
#include <cmath>

namespace panel {
constexpr int paper=0xe4e3de, graphite=0x202321, fog=0x5e605d, orange=0xff5b22;
constexpr int chalk=0xf4f3ee, lcd=0x131615, blue=0x439fe3, mint=0x54b794, ochre=0xf7c34c,
              lilac=0xad92ee, rose=0xec8194, dark=0x333533, moss=0xafd65c;
inline int shade(int a,int b,double t) {
    int out=0;
    for(int bits:{0,8,16}) out|=int(std::round(((a>>bits)&255)*(1-t)+((b>>bits)&255)*t))<<bits;
    return out;
}
inline NSColor* pigment(int c,double alpha=1.) {
    return [NSColor colorWithSRGBRed:((c>>16)&255)/255. green:((c>>8)&255)/255. blue:(c&255)/255. alpha:alpha];
}
inline NSFont* type(double size,bool bold=false) {
    NSFont* f=[NSFont fontWithName:bold?@"HelveticaNeue-Bold":@"HelveticaNeue-Medium" size:size];
    return f ? f : [NSFont systemFontOfSize:size weight:bold?NSFontWeightBold:NSFontWeightMedium];
}
inline NSRect circleAt(NSPoint p,double r){return NSMakeRect(p.x-r,p.y-r,2*r,2*r);}
inline void cap(NSRect bounds,double radius,int shade1,int shade2) {
    auto shape=[NSBezierPath bezierPathWithRoundedRect:bounds xRadius:radius yRadius:radius];
    auto grad=[[NSGradient alloc] initWithStartingColor:pigment(shade1) endingColor:pigment(shade2)];
    [grad drawInBezierPath:shape angle:83];
}
inline void pad(NSRect r,bool down,bool hover,int body,double radius) {
    auto g=NSGraphicsContext.currentContext.CGContext;
    CGContextSaveGState(g);
    if(!body)body=chalk;
    if(hover&&!down)body=shade(body,0xffffff,.22);
    CGFloat R=std::min({radius+1.5,r.size.height*.28,r.size.width*.28});
    CGFloat lift=down?.7:std::clamp(r.size.height*.084,2.,4.25);
    // An enclosure lip, a vertical skirt, then the nearly flat key top.
    cap(NSOffsetRect(r,0,.8),R,0x777a76,0xf8f8f3);
    auto well=NSInsetRect(r,.4,.4);
    cap(well,R,0x5a5a55,0x8b8981);
    auto face=NSInsetRect(well,.7,.7);
    CGContextSaveGState(g);
    if(!down)CGContextSetShadowWithColor(g,{.38,-1.2},1.8,pigment(0x141510,.18).CGColor);
    cap(face,R-1,shade(body,graphite,.21),shade(body,graphite,.34));
    CGContextRestoreGState(g);
    face.size.height-=lift;
    face.origin.y+=down?.5:0;
    cap(face,R-1,shade(body,0xffffff,.22),shade(body,graphite,down?.10:.043));
    cap(NSInsetRect(face,.86,.86),R-1.6,body,shade(body,0x101010,down?.06:.026));
    if(hover){
        auto ring=[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(well,.2,.2) xRadius:R yRadius:R];
        [pigment(graphite,.72) setStroke]; ring.lineWidth=1.35; [ring stroke];
    }
    CGContextRestoreGState(g);
}
inline void wheel(NSPoint p,double r,int color) {
    auto g=NSGraphicsContext.currentContext.CGContext;
    auto disc=[&](double y,double radius,int c) {
        CGContextSetFillColorWithColor(g,pigment(c).CGColor);
        CGContextFillEllipseInRect(g,circleAt({p.x,p.y+y*r},radius*r));
    };
    auto slope=[&](double y,double radius,int a,int b) {
        auto path=[NSBezierPath bezierPathWithOvalInRect:circleAt({p.x,p.y+y*r},radius*r)];
        auto grad=[[NSGradient alloc] initWithStartingColor:pigment(a) endingColor:pigment(b)];
        [grad drawInBezierPath:path angle:67];
    };
    // The indicator rotates independently of the fixed, upper-left light.
    CGContextSaveGState(g);
    CGContextSetShadowWithColor(g,{r*.043,-r*.082},r*.135,pigment(0x0c100f,.34).CGColor);
    disc(.038,.954,0x262925);
    CGContextRestoreGState(g);
    slope(.045,.95,shade(color,0x151615,.22),shade(color,0x101110,.43));
    constexpr double tau=6.283185307179586;
    for(int i=0;i<64;++i) {
        double a=tau*i/64;
        if(std::sin(a)<-.06)continue;
        double x=p.x+r*.923*std::cos(a),y=p.y+r*.924*std::sin(a);
        CGContextSetStrokeColorWithColor(g,pigment(0x090908,.32).CGColor);
        CGContextSetLineWidth(g,r*.016);
        CGContextMoveToPoint(g,x,y-r*.063);CGContextAddLineToPoint(g,x,y+r*.048);CGContextStrokePath(g);
    }
    slope(-.052,.948,shade(color,0xffffff,.28),shade(color,0x0e1110,.08));
    slope(-.067,.918,shade(color,0xffffff,.12),shade(color,0x141614,.04));
    slope(-.073,.88,shade(color,0xffffff,.032),shade(color,0x141414,.038));
}
inline void needle(NSPoint p,double r,double a,int color) {
    auto g=NSGraphicsContext.currentContext.CGContext;
    CGContextSaveGState(g);
    CGContextTranslateCTM(g,p.x,p.y-r*.065);
    CGContextRotateCTM(g,a);
    CGFloat w=std::max(1.8,r*.081);
    auto mark=[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(r*.21,-w*.5,r*.68,w) xRadius:w*.36 yRadius:w*.36];
    [pigment(color) setFill];[mark fill];CGContextRestoreGState(g);
}
inline void surface(NSRect bounds) {
    // A deep folded edge and a warm, matte face. No animated material noise.
    cap(bounds,9,0xabaea9,0x838580);
    auto top=NSInsetRect(bounds,.8,.8);top.size.height-=2.2;
    cap(top,8.5,0xffffff,0xcecec8);
    cap(NSInsetRect(top,1.25,1.25),7.6,0xe9e9e5,0xd9d9d4);
}
inline void pilot(NSPoint p,bool off,bool hover,int active=orange) {
    auto g=NSGraphicsContext.currentContext.CGContext;
    CGContextSaveGState(g);
    CGContextTranslateCTM(g,p.x,p.y);
    CGContextSetShadowWithColor(g,{.55,-1.4},1.5,pigment(0x262622,.21).CGColor);
    cap({-19.,-19.,38,38},19,0x757570,0x888982);
    CGContextSetShadowWithColor(g,CGSizeZero,0,nil);
    cap({-18.4,-18.6,36.8,35.9},18,hover?0x555854:0x424440,0x252723);
    CGContextSetStrokeColorWithColor(g,pigment(off?0xacada8:active).CGColor);
    CGContextSetLineWidth(g,2.35);
    CGContextSetLineCap(g,kCGLineCapRound);
    CGContextBeginPath(g);
    CGContextAddArc(g,0,-.25,8.1,-.95,4.09,0);
    CGContextStrokePath(g);
    CGContextMoveToPoint(g,0,-10.5);CGContextAddLineToPoint(g,0,-2.0);CGContextStrokePath(g);
    CGContextRestoreGState(g);
}
inline void vent(NSPoint p,int count) {
    auto g=NSGraphicsContext.currentContext.CGContext;
    for(int i=0;i<count;++i)for(int j=0;j<3;++j) {
        NSRect dot={p.x+i*5.5,p.y+j*5.1,2.0,2.0};
        CGContextSetFillColorWithColor(g,pigment(0xffffff,.8).CGColor); CGContextFillEllipseInRect(g,NSOffsetRect(dot,0,.67));
        CGContextSetFillColorWithColor(g,pigment(0x2c302e,.8).CGColor);CGContextFillEllipseInRect(g,dot);
    }
}
} // namespace panel
