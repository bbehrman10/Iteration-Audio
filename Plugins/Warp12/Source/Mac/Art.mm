#import "Art.h"
#include <cstdint>
#include "Surface.h"

namespace warp::ui {
namespace {
constexpr int navy=0x222521, cyan=0x8cf1dc, gold=0xff9444;
NSBezierPath* roundBox(NSRect r,double rad) {
    return [NSBezierPath bezierPathWithRoundedRect:r xRadius:rad yRadius:rad];
}
void stroke(NSBezierPath* p,int hex,double w,double a=1) {
    [ink(hex,a) setStroke];
    p.lineWidth=w;
    [p stroke];
}
void shade(NSBezierPath* path,int top,int bottom,double deg=90) {
    NSGradient* grad=[[NSGradient alloc] initWithStartingColor:ink(top) endingColor:ink(bottom)];
    [grad drawInBezierPath:path angle:deg];
}
void depth(double y,double blur,int color,double strength) {
    auto ctx=context();
    CGContextSetShadowWithColor(ctx,CGSizeMake(0,y),blur,ink(color,strength).CGColor);
}

void ring(NSPoint p,double r,int hex,double w=1,double alpha=1) {
    stroke([NSBezierPath bezierPathWithOvalInRect:circle(p,r)],hex,w,alpha);
}
void arc(NSPoint pt,double r,double a,double b,int hex,double w,double opacity=1) {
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
}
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
NSImage* loadSky(NSBundle* bundle) {
    NSURL* source=[bundle URLForResource:@"Horizon" withExtension:@"png"];
    return source?[[NSImage alloc] initWithContentsOfURL:source]:nil;
}

void orbitMark(NSRect r,int edge,int hot) {
    auto g=context();CGContextSaveGState(g);
    CGContextTranslateCTM(g,NSMidX(r),NSMidY(r));
    CGContextScaleCTM(g,r.size.width/44.,r.size.height/44.);
    ring({0,0},13.25,edge,3.7);
    auto* loop=[NSBezierPath bezierPathWithOvalInRect:{-22,-6,44,12}];
    CGContextRotateCTM(g,-.51);stroke(loop,edge,2.4);
    dot({16.7,-4.85},4.8,hot);
    CGContextRestoreGState(g);
}
void paintLogo(NSRect r) {
    orbitMark({r.origin.x,r.origin.y,36,36},navy,panel::orange);
    r.origin.x+=50;r.origin.y-=3;
    text(@"warp 12",r,panel::type(31,true),navy,-1.25,NSTextAlignmentLeft);
}
namespace {
void casework(NSImage* background) {
    panel::surface({0,0,width,height});
    orbitMark({29,14,40,40},navy,panel::orange);
    text(@"warp 12",{80,4,202,36},panel::type(31,true),navy,-1.25,NSTextAlignmentLeft);
    text(@"iteration 01  /  build-up processor",{81,39,273,15},mono(10.8,NSFontWeightMedium),panel::fog,-.11,NSTextAlignmentLeft);
    panel::vent({324,20},7);

    box(grow(NSOffsetRect(screen,0,1),5),10,0xffffff,.8);
    box(grow(screen,5),10,0x62645f);
    box(grow(screen,4.2),9,panel::lcd);
    // An inset circular flight window leaves the meter legends on solid black.
    CGContextSaveGState(context());
    NSPoint lens{480,216};
    [[NSBezierPath bezierPathWithOvalInRect:circle(lens,135)] addClip];
    solid(screen,0x020525);
    if(background)blit(background,screen);
    CGContextRestoreGState(context());
    ring(lens,135.6,0x69706c,1.1,.88);
    for (int j=0;j<36;++j) {
        double a=j*pi/18;
        line(radial(lens,139,a),radial(lens,j%3==0?144:141,a),0x969c99,1,.7);
    }
    dot(pivot,105,0xc6c7c1);
    dot(pivot,103,0xe2e2dd);
    for(int j=0;j<=20;++j){
        auto a=angle(j/20.);bool major=j%5==0;
        line(radial(pivot,90,a),radial(pivot,major?98.:93.,a),navy,major?1.92:1.2,major?.94:.68);
    }
    arc(pivot,84,angle(0),angle(1),navy,2,.31);
    for(auto x:{36.,603.}){
        for(int i=0;i<3;++i)line({x+110*i,558},{x+100+110*i,558},0x8e908b,.69);
    }
}
void emblem(int i,NSPoint p,int c) {
    CGContextSaveGState(context());
    CGContextTranslateCTM(context(),p.x,p.y);
    constexpr double th=1.95;
    switch (i) {
        case 0: // spreading rays
            for (int j=0;j<3;++j) {
                double h=3.3+j*3;
                for (double sign:{-1.,1.}) {
                    double x=(4+j*5)*sign;
                    line({x,-h},{x,h},c,2.25);
                }
            }
            break;
        case 1:
            for (int j=0;j<12;++j) {
                double a=pi*j/6;
                line(radial({0,0},3,a),radial({0,0},j%3==0?10.5:8,a),c,j%3==0?2.3:1.8);
            }
            break;
        case 2:
            ring({0,0},8.8,c,th);
            CGContextRotateCTM(context(),-.43);
            stroke([NSBezierPath bezierPathWithOvalInRect:NSMakeRect(-15.7,-3.3,31.4,6.6)],c,th);
            break;
        case 3:
            for (int k=0;k<3;++k) ring({0,0},2.+3.9*k,c,2.0);
            break;
        case 4:
            path({{-12,-7},{-4,-7},{3,0},{11,0}},c,th);
            path({{7,-4},{11,0},{7,4}},c,th);
            path({{12,8},{4,8},{-3,1},{-11,1}},c,th);
            path({{-7,-3},{-11,1},{-7,5}},c,th);
            break;
        case 5:
            for (int k=0;k<3;++k) {
                double d=2.4+k*3.8;
                outline({-d*1.33,-d,d*2.66,d*2},k+1,c,1.8);
            }
            break;
        case 6:
            for (int k=0;k<3;++k) {
                double y=k*5.8;
                path({{-10,y-4},{0,y-9.5},{10,y-4}},c,2.3);
            }
            break;
        case 7: {
            auto* infinity=[NSBezierPath bezierPath];
            [infinity moveToPoint:NSMakePoint(0,0)];
            [infinity curveToPoint:NSMakePoint(14,0) controlPoint1:NSMakePoint(7,-10) controlPoint2:NSMakePoint(14,-8)];
            [infinity curveToPoint:NSMakePoint(0,0) controlPoint1:NSMakePoint(14,8) controlPoint2:NSMakePoint(7,10)];
            [infinity curveToPoint:NSMakePoint(-14,0) controlPoint1:NSMakePoint(-7,-10) controlPoint2:NSMakePoint(-14,-8)];
            [infinity curveToPoint:NSMakePoint(0,0) controlPoint1:NSMakePoint(-14,8) controlPoint2:NSMakePoint(-7,10)];
            stroke(infinity,c,2.4);
            break;
        }
        case 8:
            path({{-15,1},{-8,1},{-4,-9},{2,9},{6,-3},{9,1},{15,1}},c,2.2);
            break;
        case 9:
            polygon({{0,-11},{2.6,-2.8},{12,0},{2.6,2.5},{0,11},{-2.5,2.5},{-12,0},{-2.5,-2.8}},c);
            line({-13,-6},{-9,-6},c,1.7);line({-11,-8},{-11,-4},c,1.7);
            break;
        case 10:
            for (double s:{-1.,1.}) for (int k=0;k<2;++k) {
                double x=s*(1.9+k*6.2);
                path({{x+s*5.5,-7.4},{x,0},{x+s*5.5,7.4}},c,2.3);
            }
            break;
        case 11:
            polygon({{1,-10},{10,-10},{3,-2},{9,-2},{-5,11},{-2,2},{-9,2}},c);
            break;
    }
    CGContextRestoreGState(context());
}

void keycap(int i,bool lit) {
    NSRect r={4,4,103,62};
    panel::pad(r,lit,false,lit?0xff713c:panel::chalk,6);
    double y=r.origin.y+(lit?2:-.25);
    auto* n=[NSString stringWithFormat:@"%02d",i+1];
    text(n,{11,y+5,21,17},mono(9.8,NSFontWeightMedium),lit?navy:0x737670,0,NSTextAlignmentLeft);
    emblem(i,{NSMidX(r),y+20},navy);
    text([@(programs[i].name) lowercaseString],{9,y+32,93,21},panel::type(14.5,true),navy,-.25);
}
void dial(NSPoint p,double r) {
    panel::wheel(p,r,panel::orange);
}
void displayNumber(int n,bool off) {
    NSRect r={1.5,1.5,113,32};
    box(r,5,panel::lcd);
    auto* str=off?@"bypass":[NSString stringWithFormat:@"%d%%",n];
    if(off)text(str,r,mono(15),0xb5b7b0);
    else {
        text(@"BUILD",{7,2,49,31},mono(11.3),0xff8a50,.3);
        text(str,{54,2,54,31},mono(17),panel::chalk,-.5);
    }
}
void powerSwitch(bool off,bool hover) {
    panel::pilot(power,off,hover,0xff7245);
}
void reticle() {
    NSPoint v{480,191};
    ring(v,11,0xf5f6ef,1.2,.78);
    dot(v,2.3,gold);
    for(double side:{-1.,1.}) {
        line({480+side*17,v.y},{480+side*35,v.y},0xfffef6,1.2,.88);
        line({480,v.y+side*17},{480,v.y+side*24},0xfffef6,1.2,.88);
    }
}
void hud(const Snapshot& state) {
    const auto& p=programs[state.values.program];
    const bool off=state.values.mutedFX;
    constexpr double x=122,y=108;

    auto left=[&](NSString* str,double top,CGFloat size,int c,double kern=0) {
        text(str,{x,top,180,18},mono(size,NSFontWeightBold),c,kern,NSTextAlignmentLeft);
    };

    left(@"MODE",y,11,cyan,1.8);
    left(off?@"BYPASS":@(p.name),y+22,20,off?0x879dbc:0xfcfcff,1.);
    const auto sub=off?@"Original audio":@(p.character);
    text(sub,{x,y+43,204,16},sans(12.8,NSFontWeightMedium),0xd9dfd9,.2,NSTextAlignmentLeft);
    line({x,177},{x+133,177},cyan,.85,.53);
    left(state.meters.sync?@"TEMPO":@"LOCAL",y+77,11,cyan,1.);
    auto bpm=[NSString stringWithFormat:@"%.1f",state.meters.bpm];
    if ([bpm hasSuffix:@".0"]) bpm=[bpm substringToIndex:bpm.length-2];
    text([bpm stringByAppendingString:@" BPM"],{x+41,y+77,96,18},mono(12.3),0xf1f8ff,0,NSTextAlignmentRight);
    left(@"ECHO",y+96,11,cyan,1.);
    text(@(p.division),{x+41,y+96,96,18},mono(12.3),0xf1f8ff,0,NSTextAlignmentRight);
    const double r=839;

    text(@"OUTPUT",{r-139,y,140,18},mono(11,NSFontWeightBold),cyan,1.7,NSTextAlignmentLeft);
    text(@"dB",{r-22,y,22,18},mono(10),cyan,.5,NSTextAlignmentRight);
    for (int i=0;i<2;++i) {
        text(i==0?@"L":@"R",{r-139,135.+16*i,10,12},mono(11.5),0xe7f7ff,0,NSTextAlignmentLeft);
        for (int j=0;j<24;++j)
            solid({r-121+5.1*j,136.+i*16,3.7,10},0x393f3d);
    }
    line({r-139,177},{r,177},cyan,.85,.53);
    text(@"HIGH PASS",{r-139,185,100,18},mono(11,NSFontWeightBold),cyan,.8,NSTextAlignmentLeft);
    // Small display tick marks for the sweeper.
    for (int j=0;j<27;++j) {
        double start=r-138+5.27*j;
        solid({start,208,1.4,(j%5)==0?7.:4.},0x696f6b);
    }
}
void bars(const Snapshot& state) {
    constexpr double r=839;
    for (int i=0;i<2;++i) {
        double amplitude=i==0?state.meters.left:state.meters.right;
        double v=20*std::log10(std::max(1e-6,amplitude));
        int n=std::clamp(int((v+48.)/2+.5),0,24);
        for (int j=0;j<n;++j)
            solid({r-121+5.1*j,136.+i*16,3.7,10},j<19?0x7ce5c7:j<23?gold:0xff6739);
    }
    bool off=state.values.mutedFX || state.values.amount<=0;
    double f=state.meters.cutoff;
    if (!off && f<=0) {
        float a=state.values.amount;
        f=14*std::pow(programs[state.values.program].patch.cutoff/14.,a*(1.135-.135*a));
    }
    auto* str=off?@"OFF":f<999.5?[NSString stringWithFormat:@"%.0f Hz",f]:
                                [NSString stringWithFormat:@"%.2fk",f*.001];
    text(str,{r-86,185,86,18},mono(12.3),off?0xaeb4af:0xeef8ff,0,NSTextAlignmentRight);
    if (!off) {
        double dx=std::clamp(std::log(f/14.)/std::log(1600./14.),0.,1.);
        for (int j=0;j<=26*dx;++j)
            solid({r-138+5.27*j,208,1.4,(j%5)==0?7.:4.},gold);
    }
}
void stars(const Motion& motion) {
    auto ctx=context();
    CGContextSaveGState(ctx);
    CGContextTranslateCTM(ctx,screen.origin.x,screen.origin.y);
    const double speed=motion.speed;
    [[NSBezierPath bezierPathWithOvalInRect:circle({450,143},134.8)] addClip];
    CGContextSetLineCap(ctx,kCGLineCapRound);
    constexpr int total=350;
    // Group strokes by hue and brightness. A full-speed frame takes at
    // most 20 draw calls even with a glow behind every trace.
    constexpr int steps=5;
    std::array<CGMutablePathRef,4*steps> trails{};
    for (auto& ray:trails) ray=CGPathCreateMutable();
    for (int i=0;i<total;++i) {
        double seed=hash(i+9)+motion.distance*(.61+.72*hash(i+511));
        double u=seed-std::floor(seed);
        double theta=hash(i+1601)*2*pi;
        double dx=std::cos(theta),dy=std::sin(theta)*.62;
        const double tail=28+32*u/(1.076-u);
        double intensity=hash(i+201);
        const double span=1.14+(.3+.75*intensity)*(.009+speed*speed*.73+speed*.16)*tail;
        double head=tail+span;
        if (std::abs(dy*tail)>127 || std::abs(dx*tail)>437) continue;
        double opacity=(.27+.7*intensity)*std::min(1.,u*5.)*std::min(1.,(1-u)*23.);
        opacity*=.68+.28*speed+.14*std::sin(motion.time*1.8+i);
        // Stagger the ends of the trails at the edges of the instruments.
        const double boundary=dx<0?162:204;
        if (std::abs(dx)*head>boundary-42.) {
            const double limit=boundary/std::abs(dx);
            const double edgeY=118+dy*limit;
            if (edgeY>16 && edgeY<161) {
                double stop=limit-42.*hash(i+777);
                opacity*=std::clamp((stop-tail)*.022,0.,1.);
                if (opacity<.055) continue;
                head=std::min(head,stop);
            }
        }
        double a=450+dx*tail,b=118+dy*tail,c=450+dx*head,d=118+dy*head;
        const int shade=std::clamp(int(opacity*steps),0,steps-1);
        auto add=[&](int hue) {
            auto bucket=trails[hue*steps+shade];
            CGPathMoveToPoint(bucket,nullptr,a,b);
            CGPathAddLineToPoint(bucket,nullptr,c,d);
        };
        if (span>5) add(0);
        add(i%11==0?3:i%4==0?2:1);
    }
    constexpr double shades[][4]={{.09,.43,1,.21},{.68,.73,1,1},{.45,.95,1,1},{1,.71,.21,1}};
    for (int i=0;i<int(trails.size());++i) {
        auto bucket=trails[i];
        if (!CGPathIsEmpty(bucket)) {
            const auto& rgb=shades[i/steps];
            const double level=(i%steps+.5)/steps;
            CGContextSetRGBStrokeColor(ctx,rgb[0],rgb[1],rgb[2],level*rgb[3]);
            CGContextSetLineWidth(ctx,i<steps?3.8:(.68+.84*level));
            CGContextAddPath(ctx,bucket);
            CGContextStrokePath(ctx);
        }
        CGPathRelease(bucket);
    }
    CGContextRestoreGState(ctx);
}

} // namespace

Face::Face(NSImage* sky) {
    chassis=render({width,height},2,^{ casework(sky); });
    darkKnob=render({182,182},2,^{ dial({91,91},76); });
    for (int lit=0;lit<=1;++lit)
        for (int i=0;i<numModes;++i)
            keys[lit][i]=render({111,70},2,^{ keycap(i,lit); });
}
void Face::paint(const Snapshot& snap,const Motion& motion,NSRect dirty) {
    blit(chassis,{0,0,width,height});
    if(NSIntersectsRect(dirty,{600,14,223,40})) {
        int lit=snap.values.mutedFX?0:int(std::round(12*snap.values.amount));
        for(int i=0;i<12;i++) {
            double h=4.+i*1.95;
            box({607.+i*18.,34.-h*.5,7,h},2.1,i<lit?(i>=9?panel::orange:navy):0xbfc0bb);
        }
    }
    bool changed=lastMode!=snap.values.program || snap.values.mutedFX!=lastPower;
    if (changed || lastTempo!=snap.meters.bpm || lastSync!=snap.meters.sync) {
        lastMode=snap.values.program;
        lastTempo=snap.meters.bpm;
        lastSync=snap.meters.sync;
        instrument=render({784,222},2,^{
            CGContextTranslateCTM(context(),-88,-89);
            reticle(); CGContextTranslateCTM(context(),0,54); hud(snap);
        });
    }
    if (NSIntersectsRect(dirty,screen)) {
        stars(motion);
        blit(instrument,{88,89,784,222});
        CGContextSaveGState(context());
        CGContextTranslateCTM(context(),0,54);
        bars(snap);CGContextRestoreGState(context());
        if (snap.values.mutedFX) box(screen,6,0x11172e,.27);
    }
    if (NSIntersectsRect(dirty,powerBox)) powerSwitch(snap.values.mutedFX,motion.overPower);
    for (int i=0;i<numModes;++i) {
        auto r=key(i);
        bool selected=snap.values.program==i;
        if (!NSIntersectsRect(grow(r,4),dirty)) continue;
        blit(keys[selected][i],grow(r,4));
        if (motion.hover==i && !selected) box(grow(r,-2.7),5,0xffffff,.28);
        if (motion.down==i) box(grow(r,-2.7),5,navy,.10);
    }
    if (!NSIntersectsRect(dirty,{365,343,230,238})) return;
    double x=snap.values.amount;
    if (x>0&&!snap.values.mutedFX)arc(pivot,84,angle(0),angle(x),panel::graphite,3.5);
    blit(darkKnob,circle(pivot,91));
    panel::needle(pivot,76,angle(x),panel::graphite);
    if (motion.overKnob || motion.dragging)ring(pivot,78.3,navy,1.45,motion.dragging?1:.55);
    int n=int(std::round(100*x));
    if (n!=lastNumber || lastPower!=snap.values.mutedFX) {
        bool off=snap.values.mutedFX;
        lcd=render(readout.size,2,^{displayNumber(n,off);});
        lastNumber=n; lastPower=off;
    }
    blit(lcd,readout);
}
void paintIcon(NSRect bounds) {
    auto ctx=context();CGContextSaveGState(ctx);
    CGContextTranslateCTM(ctx,bounds.origin.x,bounds.origin.y);
    CGContextScaleCTM(ctx,bounds.size.width/256,bounds.size.height/256);
    depth(-5,7,panel::graphite,.32);
    panel::cap({22,21,212,212},47,0xfbfbf6,0xbcbeb8);
    CGContextSetShadowWithColor(ctx,CGSizeZero,0,nil);
    panel::cap({24,22,208,205},46,0xefefea,0xd5d5d0);
    box({49,46,158,134},17,panel::lcd);
    orbitMark({76,59,106,106},panel::chalk,panel::orange);
    dot({65,201},7,panel::orange); dot({88,201},7,panel::dark);
    panel::vent({164,195},6);CGContextRestoreGState(ctx);
}
} // namespace warp::ui
