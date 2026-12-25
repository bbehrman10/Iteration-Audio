#pragma once
#import "Panel.h"
#include <array>
#include <cmath>

namespace fd::ui {
constexpr double pi = 3.14159265358979323846;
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

NSBezierPath* roundBox(NSRect r,double rad);
void stroke(NSBezierPath* p,int hex,double width,double opacity=1);
void shade(NSBezierPath* p,int top,int bottom,double degrees=90);
void depth(double y,double blur,int color,double strength);
void oval(NSPoint pt,double r,int top,int bottom,double angle=90);
void ring(NSPoint p,double r,int hex,double w=1,double alpha=1);
void arc(NSPoint pt,double r,double a,double b,int hex,double w,double opacity=1);
double hash(uint32_t i);
int blend(int a,int b,double t);
void screw(NSPoint p,double a);
void corner(NSPoint p,double dx,double dy,int color,double alpha=.8);
void inset(NSRect r,double radius=8);
void separator(double x,double y,double dx,double dy);
void badge(NSString* title,NSRect r,int c);
void lamp(NSPoint c,double radius,int color,bool lit);
void triangle(NSPoint p,double size,int color,int direction);
void label(NSString* str,NSRect r,int c,double sz=11.5,double tracking=1.1,NSTextAlignment alignment=NSTextAlignmentCenter);
inline NSPoint center(NSRect r){return {NSMidX(r),NSMidY(r)};}
inline NSString* format(const std::string& s) { return @(s.c_str()); }
inline NSString* number(int i,float v) { return format(spec()[i].display(v)); }
struct Finish {
    int top,bottom,edge,ink,dim,print,first,last,light,secondary;
    bool ivory;
};
extern const Finish tint;
inline constexpr int screenWhite=0xf4f8ff;
enum class Kind { Knob,Slider,Select,Switch,Lamp,Tab,Canvas,Custom,Header };
enum Command { Back=-1, Presets=-2, Next=-3, A=-4, B=-5, Copy=-6, Menu=-7, Power=-8, Drawing=-9 };
struct Part {
    Kind kind;
    int id;
    NSRect r;
    const char* label="";
    int index=0,color=0;
    double scale=0;
    int enable=-1;
    NSString* name() const;
    bool normal() const { return id>=0 && id<N; }
};
using Layout=std::vector<Part>;
inline Part knob(int id,double cx,double cy,double radius,const char* name="",int c=0,int on=-1) {
    return {Kind::Knob,id,{cx-radius-15,cy-radius-38,2*radius+30,2*radius+76},name,0,c,radius,on};
}
inline Part select(int id,NSRect bounds,const char* label="",int color=0) {
    return {Kind::Select,id,bounds,label,0,color};
}
inline Part slider(int id,NSRect bounds,const char* label="",int color=0) {
    return {Kind::Slider,id,bounds,label,0,color};
}
enum Tool { Load=-20, Capture=-21, Detect=-22, Raw=-23, Source=-24,
            Wet=-25, Both=-26, Drag=-27, Save=-28, Wave=-29, All=-30, Link=-31, Match=-32, EnvA=-33, EnvB=-34, ResetShape=-35 };
constexpr NSRect selection{42,134,345,104};
constexpr NSRect outputPlot{449,141,540,116};
struct Session {
    Audio source;
    Section region{};
    Result result;
    std::string name;
    bool loading=false,processing=false,armed=false,plugin=false,dropping=false;
    double taken=0,hostBpm=0;
    int player=0;
    __strong NSString* status=nil;
};
struct Motion {
    Session* studio=nullptr;
    int lane=0,hover=-1,down=-1,patch=0;
    bool slotB=false,paused=false,modified=false;
    double time=0;
    NSPoint cursor{-1,-1};
    __strong NSString* custom=nil;
};
const Layout& layout(int lane);
int hit(NSPoint point,int lane);
NSRect valueBox(const Part&);
void appendLayout(Layout& out,int lane);
void panelArt();
void liveArt(const Snapshot& s,const Motion& m);
void partArt(const Part& p,const Snapshot& s,const Motion& m,bool hover,bool down);
void action(const Part& p,int& lane,State& state);
int graphParameter(NSPoint pt,int lane);
void brush(State& state,int lane,NSPoint from,NSPoint to);
void glyph(NSRect bounds,int color,int second);
void paintIcon(NSRect bounds);
void meter(Frame value,NSRect r,int color,bool vertical=true);
void ledBar(NSRect r,double level,int color,bool vertical=false);
void keycap(NSRect r,bool pressed,bool hover,int fill=0,double radius=5);
void cutout(NSRect r,double radius=5);
class Face {
    __strong NSImage* plate=nil;
    __strong NSImage* dial=nil;
    __strong NSImage* labels=nil;
    Snapshot last;
    Motion previous;
    void controls(const Snapshot&,const Motion&);
public:
    Face();
    void paint(const Snapshot& s,const Motion& m,NSRect dirty);
};
} // namespace fd::ui
