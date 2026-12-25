#pragma once
#import "Panel.h"
#include <array>
#include <cmath>

namespace warp::ui {
constexpr double pi = 3.14159265358979323846;
constexpr NSRect screen{30,73,900,300};
constexpr NSRect readout{422,534,116,36};
constexpr NSPoint pivot{480,454};
constexpr NSPoint power{895,33};
constexpr NSRect powerBox{873,11,44,44};
inline NSRect key(int i) {
    return {35.0+(i>=6?567.:0.)+(i%3)*110.,404.+(i%6/3)*71.,103.,62.};
}
inline NSRect circle(NSPoint pt,double radius) {
    return NSMakeRect(pt.x-radius,pt.y-radius,2*radius,2*radius);
}
inline NSRect grow(NSRect r,double d) { return NSInsetRect(r,-d,-d); }
inline NSPoint radial(NSPoint pt,double radius,double a) {
    return {pt.x+radius*std::cos(a),pt.y+radius*std::sin(a)};
}
inline double angle(double value) { return pi*(.75+value*1.5); }
inline NSColor* ink(int c,CGFloat opacity=1) {
    return [NSColor colorWithSRGBRed:((c>>16)&255)/255.0 green:((c>>8)&255)/255.0
                                blue:(c&255)/255.0 alpha:opacity];
}
inline CGContextRef context() { return NSGraphicsContext.currentContext.CGContext; }

void solid(NSRect r, int hex, double alpha=1);
void box(NSRect r,double radius,int hex,double alpha=1);
void outline(NSRect r,double radius,int hex,double line=1,double alpha=1);
void wash(NSRect r,double radius,int top,int bottom);
void line(NSPoint a,NSPoint b,int hex,double w=1,double opacity=1);
void dot(NSPoint p,double r,int hex,double alpha=1);
void path(std::initializer_list<NSPoint> points,int hex,double width,double opacity=1);
void polygon(std::initializer_list<NSPoint> points,int hex,double opacity=1);
void text(NSString* str, NSRect bounds, NSFont* font, int color, CGFloat kern=0,
          NSTextAlignment alignment=NSTextAlignmentCenter, CGFloat opacity=1);
NSFont* mono(double size, CGFloat weight=NSFontWeightSemibold);
NSFont* sans(double size, CGFloat weight=NSFontWeightSemibold);
NSImage* render(NSSize size, CGFloat scale, void (^draw)(void));
void blit(NSImage* image,NSRect bounds);
void savePNG(NSImage* image,NSString* path);
void paintLogo(NSRect frame);
void paintIcon(NSRect bounds);

struct Motion {
    double distance=0, time=0;
    float speed=0;
    bool paused=false;
    int hover=-1, down=-1;
    bool overKnob=false, overPower=false, dragging=false;
};
class Face {
    __strong NSImage* chassis=nil;
    __strong NSImage* darkKnob=nil;
    __strong NSImage* keys[2][warp::numModes]{};
    __strong NSImage* instrument=nil;
    __strong NSImage* lcd=nil;
    int lastMode=-1, lastNumber=-1;
    bool lastPower=false, lastSync=false;
    float lastTempo=-1;
public:
    explicit Face(NSImage* sky);
    void paint(const Snapshot& snap,const Motion& motion,NSRect dirty);
};

} // namespace warp::ui
