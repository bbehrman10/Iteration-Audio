#import "Art.h"
#include <algorithm>
#include <memory>

using namespace warp::ui;
namespace {
constexpr int amountControl=warp::numModes;
constexpr int powerControl=amountControl+1;
constexpr int digitsControl=powerControl+1;
NSPoint local(NSPoint p, NSSize sz) {
    return NSMakePoint(p.x*width/std::max(1.,sz.width),p.y*height/std::max(1.,sz.height));
}
int hit(NSPoint pt) {
    if (NSPointInRect(pt,readout)) return digitsControl;
    if (std::hypot(pt.x-pivot.x,pt.y-pivot.y)<=102.) return amountControl;
    if (NSPointInRect(pt,powerBox)) return powerControl;
    for (int i=0;i<warp::numModes;++i) if (NSPointInRect(pt,key(i))) return i;
    return -1;
}
NSRect controlRect(int control) {
    if (control==amountControl) return circle(pivot,97);
    if (control==powerControl) return powerBox;
    if (control==digitsControl) return readout;
    return key(control);
}
NSString* tip(int i) {
    if (i==amountControl) return @"Build • Drag up or down, hold Shift for fine control, double-click to reset";
    if (i==digitsControl) return @"Type a Build percentage";
    if (i==powerControl) return @"Bypass the effect";
    if (i<0) return nil;
    const auto& p=warp::programs[i];
    return [NSString stringWithFormat:@"%s  ·  %s  ·  %s",p.name,p.character,p.division];
}
}
int warp::ui::parameterAtPoint(NSPoint p,NSSize s) noexcept {
    int id=hit(local(p,s));
    if (id<0) return -1;
    if (id==powerControl) return warp::bypass;
    return id>=amountControl?warp::build:warp::mode;
}

@interface W12Panel () <NSTextFieldDelegate>
- (void)press:(NSInteger)index;
- (void)adjust:(double)delta;
- (warp::ui::Snapshot)snapshot;
- (NSRect)scaledRect:(NSRect)r;
@end

@interface W12Accessible : NSAccessibilityElement
@property(nonatomic,weak) W12Panel* panel;
@property(nonatomic) NSInteger index;
@end

@implementation W12Accessible
- (NSRect)accessibilityFrame {
    W12Panel* p=_panel;
    if (!p.window) return NSZeroRect;
    NSRect r=[p scaledRect:controlRect(int(_index))];
    return [p.window convertRectToScreen:[p convertRect:r toView:nil]];
}
- (id)accessibilityValue {
    if (!_panel) return nil;
    auto v=[_panel snapshot].values;
    if (_index==amountControl) return @(v.amount*100.);
    if (_index==powerControl) return @(!v.mutedFX);
    return @(v.program==_index);
}
- (NSString*)accessibilityValueDescription {
    if (!_panel) return nil;
    auto v=[_panel snapshot].values;
    if (_index==amountControl) return [NSString stringWithFormat:@"%.1f percent",100*v.amount];
    if (_index==powerControl) return v.mutedFX?@"Bypassed":@"Enabled";
    return v.program==_index?@"Selected":@"";
}
- (id)accessibilityMinValue { return @(0); }
- (id)accessibilityMaxValue { return @(_index==amountControl?100:1); }
- (BOOL)accessibilityPerformPress { [_panel press:_index]; return YES; }
- (BOOL)accessibilityPerformIncrement { [_panel adjust:.01]; return YES; }
- (BOOL)accessibilityPerformDecrement { [_panel adjust:-.01]; return YES; }
@end

@implementation W12Panel {
    Bridge host;
    std::unique_ptr<Face> face;
    Snapshot snapshot;
    Motion motion;
    NSTimer* timer;
    NSTrackingArea* tracking;
    NSTextField* entry;
    NSArray* elements;
    double previousTime;
    double lastAudio;
    double lastDraw;
    double movementUntil;
    double dragValue;
    NSPoint lastDrag;
    bool reduced;
}
- (instancetype)initWithBridge:(Bridge)bridge sky:(NSImage*)sky {
    self=[super initWithFrame:NSMakeRect(0,0,width,height)];
    if (self) {
        host=std::move(bridge);
        face=std::make_unique<Face>(sky);
        self.focusRingType=NSFocusRingTypeNone;
        self.wantsLayer=YES;
        self.layerContentsRedrawPolicy=NSViewLayerContentsRedrawDuringViewResize;
        reduced=[NSWorkspace sharedWorkspace].accessibilityDisplayShouldReduceMotion;
        motion.paused=reduced;
        self.accessibilityRole=NSAccessibilityGroupRole;
        self.accessibilityLabel=@"Warp 12";
        [self setAccessibilityElement:YES];
        NSMutableArray* items=[NSMutableArray array];
        for (int idx=0;idx<=powerControl;++idx) {
            W12Accessible* item=[[W12Accessible alloc] init];
            item.panel=self; item.index=idx;
            item.accessibilityParent=self;
            item.accessibilityRole=idx==amountControl?NSAccessibilitySliderRole:
                idx==powerControl?NSAccessibilityCheckBoxRole:NSAccessibilityRadioButtonRole;
            item.accessibilityLabel=idx==amountControl?@"Build":idx==powerControl?@"Effect enabled":
                @(warp::programs[idx].name);
            item.accessibilityHelp=tip(idx);
            [items addObject:item];
        }
        elements=[items copy];
        [self refresh];
    }
    return self;
}
- (BOOL)isFlipped { return YES; }
- (BOOL)isOpaque { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent*)event { return YES; }
- (NSArray*)accessibilityChildren { return entry?[elements arrayByAddingObject:entry]:elements; }
- (Snapshot)snapshot { return snapshot; }
- (void)dealloc { [timer invalidate]; }
- (void)disconnect {
    if (motion.dragging && host.end) host.end(warp::build);
    motion.dragging=false;
    [timer invalidate]; timer=nil;
    [entry removeFromSuperview]; entry=nil;
    host={};
}
- (void)viewWillMoveToWindow:(NSWindow*)next {
    [timer invalidate]; timer=nil;
    if (!next && motion.dragging) {
        if (host.end) host.end(warp::build);
        motion.dragging=false;
    }
    [super viewWillMoveToWindow:next];
}
- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    if (!self.window || timer || !host.read) return;
    __weak W12Panel* weakSelf=self;
    timer=[NSTimer timerWithTimeInterval:1./30. repeats:YES block:^(NSTimer* _Nonnull){
        W12Panel* strong=weakSelf;
        if (strong && strong.window && !strong.hiddenOrHasHiddenAncestor &&
            (strong.window.occlusionState&NSWindowOcclusionStateVisible))
            [strong refresh];
    }];
    timer.tolerance=.003;
    [NSRunLoop.mainRunLoop addTimer:timer forMode:NSRunLoopCommonModes];
    [self refresh];
}
- (NSRect)scaledRect:(NSRect)r {
    const auto sz=self.bounds.size;
    return NSMakeRect(NSMinX(r)*sz.width/width,NSMinY(r)*sz.height/height,
                      NSWidth(r)*sz.width/width,NSHeight(r)*sz.height/height);
}
- (void)refresh {
    if (!host.read) return;
    const double now=NSProcessInfo.processInfo.systemUptime;
    const double dt=std::clamp(now-previousTime,0.,.09);
    previousTime=now;
    auto next=host.read();
    next.values.program=warp::modeIndex(next.values.program);
    next.values.amount=warp::unit(next.values.amount);
    if (snapshot.meters.tick!=next.meters.tick) lastAudio=now;
    if (now-lastAudio>.09) {
        const auto k=float(std::exp(-dt/.19));
        next.meters.left=snapshot.meters.left*k;
        next.meters.right=snapshot.meters.right*k;
        next.meters.cutoff=0;
    }
    const auto& s=next.values;
    const auto& old=snapshot.values;
    const bool selectionChanged=old.program!=s.program || old.mutedFX!=s.mutedFX;
    const bool changed=selectionChanged || old.amount!=s.amount;
    float velocity=s.mutedFX?0:s.amount;
    if (changed || motion.dragging) movementUntil=now+.65;
    const bool live=now-lastAudio<.12 && std::max(next.meters.left,next.meters.right)>.0005;
    const bool animate=!motion.paused && (now<movementUntil || (live && !s.mutedFX));
    if (animate) {
        motion.speed+=float(1-std::exp(-dt*14))*(velocity-motion.speed);
        motion.distance+=dt*(.063+motion.speed*(.48+motion.speed*1.7));
        motion.time+=dt;
    } else motion.speed=velocity;
    auto diff=[](float a,float b){return std::abs(a-b)>.0002f;};
    const bool lastSyncChange=snapshot.meters.sync!=next.meters.sync ||
                              diff(snapshot.meters.bpm,next.meters.bpm);
    bool update=diff(snapshot.meters.left,next.meters.left) ||
                diff(snapshot.meters.right,next.meters.right) ||
                diff(snapshot.meters.cutoff,next.meters.cutoff) ||
                lastSyncChange;
    snapshot=next;
    if (selectionChanged) { self.needsDisplay=YES; return; }
    if (changed) {
        [self setNeedsDisplayInRect:[self scaledRect:{366,345,228,232}]];
        [self setNeedsDisplayInRect:[self scaledRect:{600,14,223,40}]];
    }
    if (update || (animate && (changed || motion.speed>.01 || now-lastDraw>=.083))) {
        lastDraw=now;
        auto region=animate?NSMakeRect(330,73,522,286):NSMakeRect(694,158,155,116);
        if (lastSyncChange) region=screen;
        [self setNeedsDisplayInRect:[self scaledRect:region]];
    }
}
- (void)drawRect:(NSRect)dirty {
    auto sz=self.bounds.size;
    if (!face || sz.width<1 || sz.height<1) return;
    CGContextSaveGState(context());
    CGContextScaleCTM(context(),sz.width/width,sz.height/height);
    NSPoint pt=local(dirty.origin,sz);
    face->paint(snapshot,motion,{pt.x,pt.y,dirty.size.width*width/sz.width,dirty.size.height*height/sz.height});
    CGContextRestoreGState(context());
}
- (void)resetCursorRects {
    [super resetCursorRects];
    for (int i=0;i<=digitsControl;++i)
        [self addCursorRect:[self scaledRect:controlRect(i)]
                     cursor:i==amountControl?NSCursor.resizeUpDownCursor:
                            i==digitsControl?NSCursor.IBeamCursor:NSCursor.pointingHandCursor];
}
- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (tracking) [self removeTrackingArea:tracking];
    tracking=[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingMouseEnteredAndExited|NSTrackingMouseMoved|NSTrackingActiveInActiveApp|NSTrackingInVisibleRect
        owner:self userInfo:nil];
    [self addTrackingArea:tracking];
    [self removeAllToolTips];
    for (int i=0;i<=digitsControl;++i)
        [self addToolTipRect:[self scaledRect:controlRect(i)] owner:self userData:reinterpret_cast<void*>(intptr_t(i+1))];
}
- (NSString*)view:(NSView*)v stringForToolTip:(NSToolTipTag)tag point:(NSPoint)pt userData:(void*)data {
    return tip(int(reinterpret_cast<intptr_t>(data))-1);
}
- (NSPoint)location:(NSEvent*)e {
    return local([self convertPoint:e.locationInWindow fromView:nil],self.bounds.size);
}
- (void)over:(int)i {
    if (motion.hover==i) return;
    motion.hover=i;
    motion.overKnob=i==amountControl;
    motion.overPower=i==powerControl;
    self.needsDisplay=YES;
}
- (void)mouseMoved:(NSEvent*)e { [self over:hit([self location:e])]; }
- (void)mouseEntered:(NSEvent*)e { [self mouseMoved:e]; }
- (void)mouseExited:(NSEvent*)e { [self over:-1]; }
- (void)send:(warp::Parameter)param value:(double)value {
    if (!host.set) return;
    if (host.begin) host.begin(param);
    host.set(param,std::clamp(value,0.,1.));
    if (host.end) host.end(param);
    [self refresh];
}
- (void)press:(NSInteger)index {
    if (index==powerControl) [self toggleBypass:nil];
    else if (index==amountControl || index==digitsControl) [self showEntry:nil];
    else if (index>=0 && index<warp::numModes)
        [self send:warp::mode value:warp::normalizeMode(int(index))];
}
- (void)adjust:(double)delta { [self send:warp::build value:snapshot.values.amount+delta]; }
- (void)mouseDown:(NSEvent*)e {
    [self.window makeFirstResponder:self];
    NSPoint p=[self location:e]; int i=hit(p);
    [self over:i];
    if ((e.modifierFlags&NSEventModifierFlagControl)!=0) { [self rightMouseDown:e]; return; }
    if (i==amountControl) {
        if (e.clickCount>=2 || (e.modifierFlags&NSEventModifierFlagOption)) {
            [self resetBuild:nil]; return;
        }
        motion.dragging=true;
        lastDrag=p; dragValue=snapshot.values.amount;
        if (host.begin) host.begin(warp::build);
    } else if (i>=0) {
        motion.down=i;
        [self press:i];
    }
    self.needsDisplay=YES;
}
- (void)mouseDragged:(NSEvent*)e {
    if (!motion.dragging || !host.set) return;
    auto p=[self location:e];
    auto fine=(e.modifierFlags&NSEventModifierFlagShift)!=0;
    dragValue=std::clamp(dragValue+(lastDrag.y-p.y+.38*(p.x-lastDrag.x))/(fine?1850.:185.),0.,1.);
    host.set(warp::build,dragValue);
    lastDrag=p;
    [self refresh];
}
- (void)mouseUp:(NSEvent*)e {
    if (motion.dragging && host.end) host.end(warp::build);
    motion.dragging=false; motion.down=-1;
    [self over:hit([self location:e])];
    self.needsDisplay=YES;
}
- (void)scrollWheel:(NSEvent*)e {
    int i=hit([self location:e]);
    if (i!=amountControl && i!=digitsControl) { [super scrollWheel:e]; return; }
    if (e.momentumPhase!=NSEventPhaseNone || motion.dragging || e.scrollingDeltaY==0) return;
    const double step=e.hasPreciseScrollingDeltas?.0025:.025;
    [self adjust:e.scrollingDeltaY*step*((e.modifierFlags&NSEventModifierFlagShift)?.1:1)];
}
- (void)keyDown:(NSEvent*)e {
    bool fine=e.modifierFlags&NSEventModifierFlagShift;
    switch (e.keyCode) {
        case 126: [self adjust:fine?.001:.01]; break;
        case 125: [self adjust:fine?-.001:-.01]; break;
        case 123: [self previousMode:nil]; break;
        case 124: [self nextMode:nil]; break;
        case 53: [self resetBuild:nil]; break;
        case 36: [self showEntry:nil]; break;
        default: [super keyDown:e]; break;
    }
}
- (void)showEntry:(id)sender {
    if (entry) return;
    entry=[[NSTextField alloc] initWithFrame:[self scaledRect:NSInsetRect(readout,3,3)]];
    entry.focusRingType=NSFocusRingTypeNone;
    entry.alignment=NSTextAlignmentCenter;
    entry.bordered=NO;
    entry.backgroundColor=ink(0x0f1a30);
    entry.textColor=ink(0xffce56);
    entry.font=mono(21*self.bounds.size.width/width,NSFontWeightBold);
    entry.delegate=self;
    entry.stringValue=[NSString stringWithFormat:@"%.1f",snapshot.values.amount*100];
    entry.accessibilityLabel=@"Build percentage";
    [self addSubview:entry];
    // selectText: focuses the field itself. Asking for focus twice can end
    // the brand new edit session and dismiss the field on the same click.
    [entry selectText:nil];
}
- (void)controlTextDidEndEditing:(NSNotification*)n {
    if (!entry) return;
    NSString* value=[entry.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    value=[value stringByReplacingOccurrencesOfString:@"," withString:@"."];
    value=[value stringByReplacingOccurrencesOfString:@"%" withString:@""];
    double v=0; auto* scanner=[NSScanner scannerWithString:value];
    if ([n.userInfo[@"NSTextMovement"] integerValue]!=NSCancelTextMovement &&
        [scanner scanDouble:&v] && scanner.isAtEnd && std::isfinite(v))
        [self send:warp::build value:v*.01];
    [entry removeFromSuperview]; entry=nil;
    [self.window makeFirstResponder:self];
}
- (void)toggleMotion:(id)sender { motion.paused=!motion.paused; self.needsDisplay=YES; }
- (void)resetBuild:(id)sender { [self send:warp::build value:0]; }
- (void)toggleBypass:(id)sender { [self send:warp::bypass value:!snapshot.values.mutedFX]; }
- (void)nextMode:(id)sender { [self press:(snapshot.values.program+1)%warp::numModes]; }
- (void)previousMode:(id)sender { [self press:(snapshot.values.program+warp::numModes-1)%warp::numModes]; }
- (void)resizePanel:(NSMenuItem*)sender { if (host.resize) host.resize(sender.tag*.01); }
- (void)rightMouseDown:(NSEvent*)event {
    NSMenu* menu=[[NSMenu alloc] initWithTitle:@"Warp 12"];
    auto item=[&](NSString* name,SEL action) {
        NSMenuItem* it=[menu addItemWithTitle:name action:action keyEquivalent:@""];
        it.target=self;
        return it;
    };
    item(@"Enter Build…",@selector(showEntry:));
    item(@"Reset Build to 0%",@selector(resetBuild:));
    item(@"Bypass",@selector(toggleBypass:)).state=snapshot.values.mutedFX;
    [menu addItem:NSMenuItem.separatorItem];
    item(@"Animate starfield",@selector(toggleMotion:)).state=!motion.paused;
    if (host.resize) {
        [menu addItem:NSMenuItem.separatorItem];
        for (int p:{75,90,100,125,150}) {
            auto* it=item([NSString stringWithFormat:@"%d%%",p],@selector(resizePanel:));
            it.tag=p; it.state=std::abs(NSWidth(self.bounds)-width*p*.01)<1;
        }
    }
    [NSMenu popUpContextMenu:menu withEvent:event forView:self];
}
@end
