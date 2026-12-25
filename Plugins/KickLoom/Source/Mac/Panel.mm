#import "Art.h"
#import "AudioFiles.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
using namespace fd;
using namespace fd::ui;
namespace {
NSPoint local(NSPoint p,NSSize size) {
    return {p.x*width/std::max(1.,size.width),p.y*height/std::max(1.,size.height)};
}
bool same(const State& a,const State& b) {
    for (int i=0;i<N;++i) if (std::abs(a[i]-b[i])>2.e-6*std::max(1.f,spec()[i].high)) return false;
    return true;
}
struct Slot {
    State value=initial(),base=initial();
    int patch=0;
    __strong NSString* name=nil;
};
void addItem(NSMenu* menu,NSString* title,id target,SEL act,NSInteger tag=0,bool checked=false) {
    NSMenuItem* item=[menu addItemWithTitle:title action:act keyEquivalent:@""];
    item.target=target; item.tag=tag;
    if (checked) item.state=NSControlStateValueOn;
}
NSString* help(const Part& p) {
    if (p.kind==Kind::Knob || p.kind==Kind::Slider)
        return [NSString stringWithFormat:@"%@ · Drag to adjust, Shift for precision, click the number to type or double-click to reset.",format(spec()[p.id].label)];
    if (p.kind==Kind::Lamp || p.kind==Kind::Switch) return format(spec()[p.id].label);
    if (p.kind==Kind::Tab) return [NSString stringWithFormat:@"Edit %@. Click the indicator to enable or disable this lane.",p.name()];
    if (p.id==Capture) return @"Capture up to 15 seconds from the current track, or choose a demo in the app.";
    if (p.id==All) return @"Select the first 550 milliseconds.";
    if (p.id==Detect) return @"Find the first onset and select the beginning of the sound.";
    if (p.id==Both) return @"Audition four hits at the current tempo.";
    if (p.id==Wave || p.id==Drag) return @"Drag a new WAV to Live. Dragged files stay in your Music folder.";
    return p.name();
}
NSError* patchError() {
    return [NSError errorWithDomain:@"local.iteration.kickloom" code:1
            userInfo:@{NSLocalizedDescriptionKey:@"Choose a valid Kick Loom preset file."}];
}
}
@interface FDPanel () <NSTextFieldDelegate,NSDraggingSource>
-(NSRect)scaledRect:(NSRect)r;
-(void)press:(int)index;
-(void)adjust:(int)index by:(double)delta;
-(Snapshot)snapshot;
-(void)endGesture;
-(void)showEntry:(int)index;
@end
@interface FDItem : NSAccessibilityElement
@property(nonatomic,weak) FDPanel* panel;
@property(nonatomic) int index;
@end
@implementation FDItem
- (NSRect)accessibilityFrame {
    FDPanel* v=_panel;
    if (!v.window) return NSZeroRect;
    auto r=[v scaledRect:layout(v.lane)[_index].r];
    return [v.window convertRectToScreen:[v convertRect:r toView:nil]];
}
- (id)accessibilityValue {
    if (!_panel) return nil;
    auto s=[_panel snapshot]; auto& p=layout(_panel.lane)[_index];
    if (p.id==Power) return @(s.bypass);
    if (p.kind==Kind::Tab) return @(p.index==_panel.lane);
    return p.normal()?@(s.values[p.id]):nil;
}
- (NSString*)accessibilityValueDescription {
    auto& p=layout(_panel.lane)[_index];
    if (p.id==Power) return [_panel snapshot].bypass?@"Bypassed":@"Active";
    return p.normal()?number(p.id,[_panel snapshot].values[p.id]):p.name();
}
- (id)accessibilityMinValue {
    auto& p=layout(_panel.lane)[_index]; return p.normal()?@(spec()[p.id].low):@(0);
}
- (id)accessibilityMaxValue {
    auto& p=layout(_panel.lane)[_index]; return p.normal()?@(spec()[p.id].high):@(1);
}
- (BOOL)accessibilityPerformPress { [_panel press:_index]; return YES; }
- (BOOL)accessibilityPerformIncrement { [_panel adjust:_index by:.01]; return YES; }
- (BOOL)accessibilityPerformDecrement { [_panel adjust:_index by:-.01]; return YES; }
@end

@implementation FDPanel {
    Bridge host;
    Session studio;
    NSURL* originalURL;
    dispatch_queue_t worker;
    std::shared_ptr<std::atomic<unsigned>> version;
    unsigned openID;
    int edge;
    unsigned recallVersion;
    bool initializing;
    std::size_t startPoint;
    double lastDuration;
    State lastControls;
    bool scheduled,dragFired;
    double scheduleAt,clearAt;
    NSPoint pressedAt;
    std::unique_ptr<Face> face;
    Snapshot snap;
    Motion motion;
    Slot slots[2];
    std::array<bool,N+1> touched;
    NSTimer* timer;
    NSTrackingArea* tracking;
    NSTextField* entry;
    NSArray* elements;
    NSPoint lastPoint;
    double dragAmount,lastAudio,previousTime;
    int fieldIndex,focused;
    bool first;
}
- (instancetype)initWithBridge:(Bridge)bridge {
    self=[super initWithFrame:{0,0,width,height}];
    if (self) {
        host=std::move(bridge);
        face=std::make_unique<Face>();
        worker=dispatch_queue_create("local.iteration.kickloom.wav",DISPATCH_QUEUE_SERIAL);
        version=std::make_shared<std::atomic<unsigned>>(0);
        if (!host.recorder) host.recorder=std::make_shared<Recorder>();
        studio.plugin=host.plugin;
        motion.studio=&studio;
        [self registerForDraggedTypes:@[NSPasteboardTypeFileURL]];
        self.focusRingType=NSFocusRingTypeNone;
        self.wantsLayer=YES;
        self.layerContentsRedrawPolicy=NSViewLayerContentsRedrawDuringViewResize;
        motion.paused=[NSWorkspace sharedWorkspace].accessibilityDisplayShouldReduceMotion;
        self.accessibilityRole=NSAccessibilityGroupRole;
        self.accessibilityLabel=@"Kick Loom";
        self.accessibilityElement=YES;
        fieldIndex=focused=-1; first=true;
        initializing=true;
        [self buildAccessibility];
        [self refresh];
        if (!studio.source) [self restoreSource];
        initializing=false;
    }
    return self;
}
- (void)buildAccessibility {
    auto& parts=layout(motion.lane);
    NSMutableArray* items=[NSMutableArray array];
    for (int i=0;i<int(parts.size());++i) {
        auto& p=parts[i];
        FDItem* item=[[FDItem alloc] init];
        item.panel=self; item.index=i; item.accessibilityParent=self;
        item.accessibilityRole=(p.kind==Kind::Slider || p.kind==Kind::Knob)?NSAccessibilitySliderRole:
            p.kind==Kind::Select?NSAccessibilityPopUpButtonRole:p.kind==Kind::Tab?NSAccessibilityRadioButtonRole:
            p.kind==Kind::Lamp||p.kind==Kind::Switch||p.id==Power?NSAccessibilityCheckBoxRole:NSAccessibilityButtonRole;
        item.accessibilityLabel=p.normal()?format(spec()[p.id].label):p.name();
        item.accessibilityHelp=help(p);
        [items addObject:item];
    }
    elements=[items copy];
}
- (BOOL)isFlipped { return YES; }
- (BOOL)isOpaque { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent*)event { return YES; }
- (NSArray*)accessibilityChildren { return entry?[elements arrayByAddingObject:entry]:elements; }
- (Snapshot)snapshot { return snap; }
- (int)lane { return motion.lane; }
- (void)dealloc { [timer invalidate]; }
- (void)disconnect {
    [self endGesture]; [timer invalidate]; timer=nil;
    entry.delegate=nil; [entry removeFromSuperview]; entry=nil;
    if (version) ++*version;
    ++openID;
    if (host.recorder) { host.recorder->cancel(); host.recorder->preview({}); }
    host={};
}
- (void)viewWillMoveToWindow:(NSWindow*)next {
    [timer invalidate]; timer=nil;
    if (!next) [self endGesture];
    [super viewWillMoveToWindow:next];
}
- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    if (!self.window || timer || !host.read) return;
    __weak FDPanel* weakSelf=self;
    timer=[NSTimer timerWithTimeInterval:1./30. repeats:YES block:^(NSTimer*){
        FDPanel* panel=weakSelf;
        if (panel.window && !panel.hiddenOrHasHiddenAncestor &&
            (panel.window.occlusionState&NSWindowOcclusionStateVisible)) [panel refresh];
    }];
    timer.tolerance=.003;
    [NSRunLoop.mainRunLoop addTimer:timer forMode:NSRunLoopCommonModes];
    [self refresh];
}
- (NSRect)scaledRect:(NSRect)r {
    auto size=self.bounds.size;
    return {r.origin.x*size.width/width,r.origin.y*size.height/height,
            NSWidth(r)*size.width/width,NSHeight(r)*size.height/height};
}
- (void)refresh {
    if (!host.read) return;
    double now=NSProcessInfo.processInfo.systemUptime;
    auto next=host.read(); sanitize(next.values);
    double dt=std::clamp(now-previousTime,0.,.15);
    previousTime=now;
    bool fresh=next.meters.serial!=snap.meters.serial;
    if (fresh) lastAudio=now;
    if (now-lastAudio>.10) {
        float fall=float(std::exp(-dt/.18));
        next.meters.after=snap.meters.after*fall;
        next.meters.before=snap.meters.before*fall;
    }
    if (motion.paused && !first) {
        next.meters.phase=snap.meters.phase; next.meters.progress=snap.meters.progress;
        next.meters.marks=snap.meters.marks;
    }
    bool changed=first || snap.bypass!=next.bypass || snap.values!=next.values;
    auto& a=slots[motion.slotB];
    a.value=next.values;
    if (changed) {
        int patch=matchPreset(a.value);
        if (patch>=0 && !a.name) { a.patch=patch; a.base=factory()[patch].values; }
        else if (first && patch<0) { a.patch=-1; a.base=a.value; }
        if (first) slots[1]=a;
    }
    motion.patch=a.patch; motion.custom=a.name;
    motion.modified=!same(a.value,a.base);
    if (fresh) motion.time+=dt;
    if (changed || fresh || std::abs(snap.meters.before.peak()-next.meters.before.peak())>.0001f ||
        std::abs(snap.meters.after.peak()-next.meters.after.peak())>.0001f) self.needsDisplay=YES;
    snap=next; first=false;
    [self follow:now];
}
- (void)drawRect:(NSRect)dirty {
    auto sz=self.bounds.size;
    if (!face || sz.width<1 || sz.height<1) return;
    CGContextSaveGState(context());
    CGContextScaleCTM(context(),sz.width/width,sz.height/height);
    NSPoint pt=local(dirty.origin,sz);
    face->paint(snap,motion,{pt.x,pt.y,NSWidth(dirty)*width/sz.width,NSHeight(dirty)*height/sz.height});
    CGContextRestoreGState(context());
}
- (void)resetCursorRects {
    [super resetCursorRects];
    for (auto& p:layout(motion.lane)) {
        auto* cursor=p.kind==Kind::Knob?NSCursor.resizeUpDownCursor:
            p.kind==Kind::Slider?NSCursor.resizeLeftRightCursor:p.kind==Kind::Canvas?NSCursor.crosshairCursor:NSCursor.pointingHandCursor;
        [self addCursorRect:[self scaledRect:p.r] cursor:cursor];
        if (p.kind==Kind::Knob) [self addCursorRect:[self scaledRect:valueBox(p)] cursor:NSCursor.IBeamCursor];
    }
}
- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (tracking) [self removeTrackingArea:tracking];
    tracking=[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingMouseEnteredAndExited|NSTrackingMouseMoved|NSTrackingActiveInActiveApp|NSTrackingInVisibleRect
        owner:self userInfo:nil];
    [self addTrackingArea:tracking];
    [self removeAllToolTips];
    int idx=0;
    for (auto& p:layout(motion.lane)) {
        ++idx;
        [self addToolTipRect:[self scaledRect:p.r] owner:self userData:reinterpret_cast<void*>(intptr_t(idx))];
    }
}
- (NSString*)view:(NSView*)v stringForToolTip:(NSToolTipTag)tag point:(NSPoint)pt userData:(void*)data {
    auto& parts=layout(motion.lane);
    int i=int(reinterpret_cast<intptr_t>(data))-1;
    return i>=0 && i<int(parts.size())?help(parts[i]):nil;
}

- (NSPoint)location:(NSEvent*)e {
    return local([self convertPoint:e.locationInWindow fromView:nil],self.bounds.size);
}
- (void)over:(NSPoint)p {
    int hover=hit(p,motion.lane);
    if (motion.hover!=hover || (hover>=0 && layout(motion.lane)[hover].kind==Kind::Canvas))
        self.needsDisplay=YES;
    motion.cursor=p; motion.hover=hover;
}
- (void)mouseMoved:(NSEvent*)e { [self over:[self location:e]]; }
- (void)mouseEntered:(NSEvent*)e { [self mouseMoved:e]; }
- (void)mouseExited:(NSEvent*)e { [self over:{-1,-1}]; }
- (void)write:(int)p value:(float)value {
    if (!host.write || p<0 || p>N) return;
    if (!touched[p] && host.begin) host.begin(p);
    touched[p]=true;
    host.write(p,p==N?float(value>=.5f):spec()[p].limit(value));
}
- (void)endGesture {
    for (int i=0;i<=N;++i) if (touched[i]) {
        if (host.end) host.end(i); touched[i]=false;
    }
    motion.down=-1;
}
- (void)send:(int)p value:(float)value {
    if (p==BPM) [self write:Clock value:0];
    [self write:p value:value]; [self endGesture]; [self refresh];
}
- (void)replace:(const State&)proposed dragging:(bool)dragging {
    for (int i=0;i<N;++i)
        if (proposed[i]!=snap.values[i]) [self write:i value:proposed[i]];
    if (!dragging) [self endGesture];
    [self refresh]; self.needsDisplay=YES;
}
- (void)adjust:(int)i by:(double)delta {
    if (i<0 || !layout(motion.lane)[i].normal()) return;
    int id=layout(motion.lane)[i].id;
    auto& p=spec()[id];
    float v=snap.values[id];
    [self send:id value:p.stepped?v+(delta>0?1:-1):p.fromUnit(p.toUnit(v)+delta)];
}
- (void)press:(int)idx {
    if (idx<0 || idx>=int(layout(motion.lane).size())) return;
    auto& p=layout(motion.lane)[idx];
    focused=idx;
    switch (p.id) {
        case Back: [self previous:nil]; return;
        case Next: [self next:nil]; return;
        case Presets: [self choosePreset:nil]; return;
        case A: case B: if ((p.id==B)!=motion.slotB) [self swapSlot:nil]; return;
        case Copy: [self copySlot:nil]; return;
        case Menu: [self showMenu:nil]; return;
        case Power: [self bypassEffect:nil]; return;
        default: break;
    }
    if (p.kind==Kind::Custom) { [self activate:p.id]; return; }
    if (p.kind==Kind::Switch || p.kind==Kind::Lamp) { [self send:p.id value:1-snap.values[p.id]]; return; }
    if (p.kind==Kind::Select) {
        auto* menu=[[NSMenu alloc] initWithTitle:p.name()];
        auto& v=spec()[p.id];
        for (int i=0;i<int(v.items.size());++i)
            addItem(menu,format(v.items[i]),self,@selector(chooseOption:),i,int(snap.values[p.id])==i);
        auto r=[self scaledRect:p.r];
        [menu popUpMenuPositioningItem:nil atLocation:{NSMinX(r),NSMaxY(r)} inView:self];
        [self endGesture]; self.needsDisplay=YES; return;
    }
    if (p.kind==Kind::Knob || p.kind==Kind::Slider) { [self showEntry:idx]; return; }
    State result=snap.values;
    int old=motion.lane;
    action(p,motion.lane,result);
    if (old!=motion.lane) {
        [self buildAccessibility]; [self.window invalidateCursorRectsForView:self];
        NSAccessibilityPostNotification(self,NSAccessibilityLayoutChangedNotification);
    }
    [self replace:result dragging:false];
}
- (void)chooseOption:(NSMenuItem*)sender {
    if (focused<0) return;
    auto& p=layout(motion.lane)[focused];
    if (p.kind==Kind::Select) [self send:p.id value:float(sender.tag)];
}
- (void)mouseDown:(NSEvent*)e {
    [self.window makeFirstResponder:self];
    [self endGesture]; [self refresh];
    NSPoint pt=[self location:e]; [self over:pt];
    if (e.modifierFlags&NSEventModifierFlagControl) { [self rightMouseDown:e]; return; }
    focused=motion.hover;
    if (focused<0) return;
    auto& p=layout(motion.lane)[focused];
    lastPoint=pt; motion.down=focused; dragFired=false;
    pressedAt=pt;
    if (p.kind==Kind::Canvas) {
        State state=snap.values;
        brush(state,motion.lane,pt,pt); [self replace:state dragging:true];
    } else if (p.id==Source) {
        [self startRange:pt];
    } else if (p.id==Wave || p.id==Drag) {
        if (![self renderReady]) [self noOutput];
    } else if (p.kind==Kind::Custom) {
        [self endGesture]; [self activate:p.id];
    } else if (p.kind==Kind::Knob || p.kind==Kind::Slider) {
        bool slider=p.kind==Kind::Slider;
        if ((e.modifierFlags&NSEventModifierFlagOption) || e.clickCount>=2) {
            [self send:p.id value:spec()[p.id].initial]; return;
        }
        if ((!slider && NSPointInRect(pt,valueBox(p))) || (slider && pt.y<p.r.origin.y+19)) {
            [self endGesture]; [self showEntry:focused]; return;
        }
        if (p.id==BPM) [self write:Clock value:0];
        dragAmount=spec()[p.id].toUnit(snap.values[p.id]);
        if (slider && !(e.modifierFlags&NSEventModifierFlagShift)) {
            dragAmount=clamp01((pt.x-p.r.origin.x-4)/(p.r.size.width-8));
            [self write:p.id value:spec()[p.id].fromUnit(dragAmount)]; [self refresh];
        }
    } else [self press:focused];
    self.needsDisplay=YES;
}
- (void)mouseDragged:(NSEvent*)e {
    if (motion.down<0) return;
    auto pt=[self location:e]; [self over:pt];
    auto& p=layout(motion.lane)[motion.down];
    if (p.kind==Kind::Canvas) {
        State state=snap.values;
        brush(state,motion.lane,lastPoint,pt); [self replace:state dragging:true];
    }
    if (p.id==Source) [self adjustRange:pt];
    if ((p.id==Wave || p.id==Drag) && !dragFired && std::hypot(pt.x-pressedAt.x,pt.y-pressedAt.y)>4) {
        dragFired=true; [self dragAudio:e];
    }
    if (p.kind==Kind::Knob || p.kind==Kind::Slider) {
        double delta=p.kind==Kind::Slider?(pt.x-lastPoint.x)/(p.r.size.width-8):
            (lastPoint.y-pt.y+.32*(pt.x-lastPoint.x))/178.;
        double scale=(e.modifierFlags&NSEventModifierFlagShift)?.1:1;
        dragAmount=std::clamp(dragAmount+delta*scale,0.,1.);
        [self write:p.id value:spec()[p.id].fromUnit(dragAmount)];
        [self refresh];
    }
    lastPoint=pt;
}
- (void)mouseUp:(NSEvent*)e {
    if (motion.down>=0 && layout(0)[motion.down].id==Drag && !dragFired && [self renderReady])
        [self status:@"Drag this button onto an audio track, or use Save WAV."];
    [self endGesture]; [self over:[self location:e]];
    self.needsDisplay=YES;
}
- (void)scrollWheel:(NSEvent*)e {
    int i=hit([self location:e],motion.lane);
    if (i<0 || !layout(motion.lane)[i].normal()) { [super scrollWheel:e]; return; }
    if (motion.down>=0 || e.momentumPhase!=NSEventPhaseNone || e.scrollingDeltaY==0) return;
    auto& part=layout(motion.lane)[i];
    if (part.kind!=Kind::Knob && part.kind!=Kind::Slider) return;
    double step=e.hasPreciseScrollingDeltas?.0025:.025;
    [self adjust:i by:e.scrollingDeltaY*step*((e.modifierFlags&NSEventModifierFlagShift)?.1:1)];
}
- (void)keyDown:(NSEvent*)e {
    bool fine=e.modifierFlags&NSEventModifierFlagShift;
    switch (e.keyCode) {
        case 126: [self adjust:focused by:fine?.001:.01]; break;
        case 125: [self adjust:focused by:fine?-.001:-.01]; break;
        case 123: [self previous:nil]; break;
        case 124: [self next:nil]; break;
        case 36: [self press:focused]; break;
        default: [super keyDown:e]; break;
    }
}
- (void)showEntry:(int)i {
    if (entry || i<0) return;
    auto& p=layout(motion.lane)[i];
    if (!p.normal()) return;
    NSRect r=p.kind==Kind::Knob?valueBox(p):NSMakeRect(p.r.origin.x,p.r.origin.y,p.r.size.width,21);
    entry=[[NSTextField alloc] initWithFrame:[self scaledRect:r]];
    entry.focusRingType=NSFocusRingTypeNone;
    entry.alignment=NSTextAlignmentCenter;
    entry.bordered=NO; entry.backgroundColor=ink(tint.ink); entry.textColor=ink(accent);
    entry.font=mono(14*self.bounds.size.width/width,NSFontWeightBold);
    entry.delegate=self; fieldIndex=p.id;
    entry.stringValue=format(spec()[p.id].display(snap.values[p.id],false));
    entry.accessibilityLabel=format(spec()[p.id].label);
    [self addSubview:entry]; [entry selectText:nil];
}
- (void)controlTextDidEndEditing:(NSNotification*)n {
    if (!entry) return;
    float v=0;
    if ([n.userInfo[@"NSTextMovement"] integerValue]!=NSCancelTextMovement &&
        spec()[fieldIndex].parse(entry.stringValue.UTF8String,v))
        [self send:fieldIndex value:v];
    entry.delegate=nil; [entry removeFromSuperview]; entry=nil; fieldIndex=-1;
    [self.window makeFirstResponder:self];
}

- (void)bypassEffect:(id)sender { [self send:N value:float(!snap.bypass)]; }
- (void)toggleMotion:(id)sender { motion.paused=!motion.paused; self.needsDisplay=YES; }
- (void)resetPatch:(id)sender { [self applyFactory:0]; }
- (void)previous:(id)sender { [self applyFactory:motion.patch<=0?int(factory().size())-1:motion.patch-1]; }
- (void)next:(id)sender { [self applyFactory:(motion.patch+1)%int(factory().size())]; }
- (void)applyFactory:(int)index {
    if (index<0 || index>=int(factory().size())) return;
    auto v=factory()[index].values;
    slots[motion.slotB]={v,v,index,nil};
    [self replace:v dragging:false];
}
- (void)copySlot:(id)sender {
    [self refresh];
    slots[!motion.slotB]=slots[motion.slotB];
    self.needsDisplay=YES;
}
- (void)swapSlot:(id)sender {
    [self refresh]; motion.slotB=!motion.slotB;
    auto v=slots[motion.slotB].value;
    [self replace:v dragging:false];
}
- (void)menuPatch:(NSMenuItem*)item { [self applyFactory:int(item.tag)]; }
- (void)choosePreset:(id)sender {
    [self endGesture];
    auto* menu=[[NSMenu alloc] initWithTitle:@"Factory presets"];
    int i=0;
    for (auto& p:factory()) {
        NSString* name=[NSString stringWithFormat:@"%02d    %s",i+1,p.name.c_str()];
        addItem(menu,name,self,@selector(menuPatch:),i,motion.patch==i && !motion.modified); ++i;
    }
    [menu addItem:NSMenuItem.separatorItem];
    addItem(menu,@"Open preset…",self,@selector(loadPatch:));
    addItem(menu,@"Save preset…",self,@selector(savePatch:));
    auto r=[self scaledRect:layout(motion.lane)[1].r];
    [menu popUpMenuPositioningItem:nil atLocation:{NSMinX(r),NSMaxY(r)} inView:self];
    self.needsDisplay=YES;
}
- (BOOL)writePatchTo:(NSURL*)url error:(NSError**)error {
    [self refresh];
    NSMutableArray* values=[NSMutableArray arrayWithCapacity:N];
    for (float v:snap.values) [values addObject:@(v)];
    NSDictionary* file=@{@"effect":@"KickLoom",@"version":@1,@"parameters":values};
    auto* data=[NSJSONSerialization dataWithJSONObject:file options:NSJSONWritingPrettyPrinted error:error];
    return data && [data writeToURL:url options:NSDataWritingAtomic error:error];
}
- (BOOL)readPatchAt:(NSURL*)url error:(NSError**)error {
    auto fail=[&]()->BOOL { if (error) *error=patchError(); return NO; };
    NSNumber* size=nil;
    if (![url getResourceValue:&size forKey:NSURLFileSizeKey error:error] || size.unsignedLongLongValue>1024*1024) return fail();
    NSData* data=[NSData dataWithContentsOfURL:url options:0 error:error];
    if (!data) return NO;
    NSDictionary* file=[NSJSONSerialization JSONObjectWithData:data options:0 error:error];
    if (![file isKindOfClass:NSDictionary.class] || ![file[@"effect"] isEqual:@"KickLoom"] ||
        ![file[@"version"] isEqual:@1] || ![file[@"parameters"] isKindOfClass:NSArray.class]) return fail();
    NSArray* values=file[@"parameters"];
    if (values.count!=N) return fail();
    State v;
    for (int i=0;i<N;++i) {
        if (![values[i] isKindOfClass:NSNumber.class]) return fail();
        v[i]=[values[i] floatValue];
        if (!std::isfinite(v[i]) || spec()[i].limit(v[i])!=v[i]) return fail();
    }
    slots[motion.slotB]={v,v,-1,url.URLByDeletingPathExtension.lastPathComponent};
    [self replace:v dragging:false];
    return YES;
}
- (void)loadPatch:(id)sender {
    auto* dlg=[NSOpenPanel openPanel]; dlg.allowedContentTypes=@[UTTypeJSON];
    dlg.allowsMultipleSelection=NO;
    if ([dlg runModal]!=NSModalResponseOK) return;
    NSError* error=nil;
    if (![self readPatchAt:dlg.URL error:&error] && error) [self presentError:error];
}
- (void)savePatch:(id)sender {
    auto* dlg=[NSSavePanel savePanel]; dlg.allowedContentTypes=@[UTTypeJSON];
    dlg.nameFieldStringValue=@"Kick Loom preset.json"; dlg.canCreateDirectories=YES;
    if ([dlg runModal]!=NSModalResponseOK) return;
    NSError* error=nil;
    if (![self writePatchTo:dlg.URL error:&error] && error) [self presentError:error];
}
- (void)resizePanel:(NSMenuItem*)item { if (host.resize) host.resize(item.tag*.01); }
- (void)showMenu:(NSEvent*)event {
    [self endGesture];
    auto* menu=[[NSMenu alloc] initWithTitle:@"Kick Loom"];
    addItem(menu,@"Open preset…",self,@selector(loadPatch:));
    addItem(menu,@"Save preset…",self,@selector(savePatch:));
    addItem(menu,@"Reset to first preset",self,@selector(resetPatch:));
    [menu addItem:NSMenuItem.separatorItem];
    addItem(menu,@"Compare A / B",self,@selector(swapSlot:));
    addItem(menu,motion.slotB?@"Copy B to A":@"Copy A to B",self,@selector(copySlot:));
    addItem(menu,@"Bypass",self,@selector(bypassEffect:),0,snap.bypass);
    addItem(menu,@"Animate display",self,@selector(toggleMotion:),0,!motion.paused);
    if (host.resize) {
        [menu addItem:NSMenuItem.separatorItem];
        for (int pct:{70,80,90,100,110,125,150})
            addItem(menu,[NSString stringWithFormat:@"%d%%",pct],self,@selector(resizePanel:),pct,
                std::abs(NSWidth(self.bounds)-width*pct*.01)<1);
    }
    if (event) [NSMenu popUpContextMenu:menu withEvent:event forView:self];
    else {
        auto r=[self scaledRect:layout(motion.lane)[6].r];
        [menu popUpMenuPositioningItem:nil atLocation:{NSMinX(r),NSMaxY(r)} inView:self];
    }
    self.needsDisplay=YES;
}
- (void)rightMouseDown:(NSEvent*)event { [self showMenu:event]; }

- (void)status:(NSString*)text {
    studio.status=text;
    clearAt=NSProcessInfo.processInfo.systemUptime+4.0;
    self.needsDisplay=YES;
}
- (BOOL)renderReady {
    return studio.source && studio.result.hit && studio.result.peak>0 && !studio.processing &&
        !studio.loading && !studio.armed;
}
- (Result)rendered { return studio.result; }
- (void)noOutput {
    [self status:studio.armed?@"Finish the capture first.":studio.processing?@"Rendering the new clip…":
        studio.source?@"Select a section with sound.":@"Open a file or capture a sound first."];
}
- (void)schedule:(double)delay {
    if (!studio.source || !host.recorder) return;
    studio.region=clampTo(studio.region,studio.source->frames.size());
    studio.region.last=std::min(studio.region.last,studio.region.first+std::size_t(studio.source->sampleRate*.55));
    bool audioChanged=host.recorder->source!=studio.source || host.recorder->region!=studio.region;
    host.recorder->source=studio.source;
    host.recorder->region=studio.region;
    host.recorder->name=studio.name;
    host.recorder->remember(studio.source,studio.region,false);
    if (audioChanged && !initializing && host.dirty) host.dirty();
    ++*version;
    lastControls=snap.values;
    lastDuration=duration(snap.values,studio.hostBpm);
    scheduled=true;
    scheduleAt=NSProcessInfo.processInfo.systemUptime+delay;
    studio.processing=true; studio.status=nil;
    self.needsDisplay=YES;
    if (delay<=0) [self startRender];
}
- (void)startRender {
    scheduled=false;
    auto serial=version;
    unsigned target=serial->load();
    Audio raw=studio.source;
    auto range=studio.region; auto controls=lastControls;
    double bpm=studio.hostBpm;
    __weak FDPanel* weak=self;
    dispatch_async(worker,^{
        @autoreleasepool {
            if (serial->load()!=target) return;
            Result result;
            try {
                result=generate(raw,range,controls,bpm,[serial,target]{return serial->load()!=target;});
            } catch (...) { result={}; }
            if (serial->load()!=target) return;
            dispatch_async(dispatch_get_main_queue(),^{
                FDPanel* panel=weak;
                if (!panel || serial->load()!=target) return;
                panel->studio.result=result;
                panel->studio.processing=false;
                if (!result.hit) [panel status:@"Try a shorter section."];
                else if (!result.peak) [panel status:@"Raise a layer or select a louder attack."];
                panel.needsDisplay=YES;
            });
        }
    });
}
- (void)restoreSource {
    auto& io=*host.recorder;
    auto saved=io.recall();
    bool changed=recallVersion!=saved.revision;
    recallVersion=saved.revision;
    if (changed) {
        ++openID; [self stopPreview:nil]; io.cancel();
        studio.loading=studio.armed=false;
        originalURL=nil; io.filePath.clear();
    }
    studio.source=saved.source?saved.source:starter();
    studio.region=saved.source?saved.range:onset(*studio.source);
    studio.name=studio.source==starter()?"Studio kick":(changed||io.name.empty()?"Saved hit":io.name);
    if (!changed && !io.filePath.empty()) originalURL=[NSURL fileURLWithPath:format(io.filePath)];
    bool old=initializing; initializing=true;
    [self schedule:0];
    initializing=old;
}
- (void)follow:(double)now {
    if (!host.recorder) return;
    auto& io=*host.recorder;
    bool redraw=false;
    if (recallVersion!=io.revision.load()) [self restoreSource];
    if (studio.status && now>clearAt) {studio.status=nil; redraw=true;}
    if (studio.armed) {
        studio.taken=io.seconds();
        if (io.full()) [self toggleCapture:nil];
        redraw=true;
    }
    if (studio.player && !io.busy()) {studio.player=0; redraw=true;}
    double bpm=io.tempo.load();
    if (studio.hostBpm!=bpm) { studio.hostBpm=bpm; redraw=true; }
    if (studio.source) {
        bool change=std::abs(lastDuration-duration(snap.values,bpm))>.0001;
        for (int i=0;i<N;++i)
            if (i!=Clock && i!=BPM && lastControls[i]!=snap.values[i]) change=true;
        if (change) [self schedule:.085];
        if (scheduled && now>=scheduleAt) [self startRender];
    }
    if (redraw) self.needsDisplay=YES;
}
- (void)setAudio:(Audio)audio named:(NSString*)name {
    if (!audio || audio->frames.empty() || !host.recorder) return;
    [self stopPreview:nil]; host.recorder->cancel();
    studio.armed=false; studio.loading=false;
    studio.source=std::move(audio);
    studio.region=onset(*studio.source);
    studio.name=name.length?name.UTF8String:"Recording";
    studio.result={}; originalURL=nil;
    host.recorder->filePath.clear();
    if (!host.plugin && host.write && studio.source->tempo>=40 && studio.source->tempo<=300) {
        host.write(BPM,float(studio.source->tempo));
        snap.values[BPM]=float(studio.source->tempo);
    }
    [self schedule:0];
}
- (void)loadSound:(NSURL*)url {
    if (!url.fileURL || !host.recorder) return;
    [self stopPreview:nil]; host.recorder->cancel();
    studio.armed=false; studio.loading=true;
    self.needsDisplay=YES;
    auto token=++openID;
    __weak FDPanel* weak=self;
    dispatch_async(worker,^{
        @autoreleasepool {
            NSError* error=nil;
            double hint=[url.lastPathComponent isEqual:@"Keys.wav"]||[url.lastPathComponent isEqual:@"Kick.wav"]?120:0;
            auto raw=demo::openClip(url,hint,&error);
            dispatch_async(dispatch_get_main_queue(),^{
                FDPanel* panel=weak;
                if (!panel || token!=panel->openID) return;
                panel->studio.loading=false;
                if (raw) {
                    [panel setAudio:raw named:url.lastPathComponent.stringByDeletingPathExtension];
                    panel->originalURL=url;
                    panel->host.recorder->filePath=std::string(url.fileSystemRepresentation);
                } else if (error) [panel presentError:error];
                panel.needsDisplay=YES;
            });
        }
    });
}
- (void)openSound:(id)sender {
    auto dlg=[NSOpenPanel openPanel]; dlg.allowedContentTypes=@[UTTypeAudio];
    dlg.allowsMultipleSelection=NO;
    if ([dlg runModal]==NSModalResponseOK) [self loadSound:dlg.URL];
}
- (void)toggleCapture:(id)sender {
    if (!host.recorder || studio.loading) return;
    if (!host.plugin) {
        NSMenu* menu=[[NSMenu alloc] initWithTitle:@"Choose a demo"];
        addItem(menu,@"Studio kick",self,@selector(demo:),2);
        addItem(menu,@"Piano attack",self,@selector(demo:),0);
        addItem(menu,@"Kick drum",self,@selector(demo:),1);
        auto anchor=[self scaledRect:{107,315,101,39}];
        [menu popUpMenuPositioningItem:nil atLocation:{NSMinX(anchor),NSMaxY(anchor)} inView:self];
        return;
    }
    if (studio.armed) {
        auto audio=host.recorder->finish();
        studio.armed=false;
        if (audio) {
            [self setAudio:audio named:@"Track capture"];
            host.recorder->filePath.clear();
        } else [self status:@"No audio yet. Play a sound on this track."];
    } else if (snap.bypass) {
        [self status:@"Enable Kick Loom to capture."];
    } else {
        [self stopPreview:nil];
        host.recorder->start(); studio.armed=true; studio.taken=0;
    }
    self.needsDisplay=YES;
}
- (void)demo:(NSMenuItem*)sender {
    if (sender.tag==2) { [self setAudio:starter() named:@"Studio kick"]; return; }
    [self loadSound:[NSBundle.mainBundle URLForResource:sender.tag?@"Kick":@"Keys" withExtension:@"wav"]];
}
- (void)stopPreview:(id)sender {
    if (host.recorder && studio.player) host.recorder->preview({});
    studio.player=0;
    self.needsDisplay=YES;
}
- (void)audition:(int)which {
    if (studio.player==which && host.recorder->busy()) { [self stopPreview:nil]; return; }
    if (snap.bypass) { [self status:@"Enable Kick Loom to preview."]; return; }
    if (studio.armed || studio.loading || !studio.source || (which!=Raw && ![self renderReady])) { [self noOutput]; return; }
    double bpm=snap.values[Clock] && studio.hostBpm>0?studio.hostBpm:snap.values[BPM];
    auto clip=which==Raw?crop(studio.source,studio.region):which==Wet?studio.result.hit:previewFour(studio.result.hit,bpm);
    if (host.startAudio && !host.startAudio()) { [self status:@"No playback device available."]; return; }
    if (host.recorder && host.recorder->preview(clip)) studio.player=which;
    if (host.plugin) [self status:@"Preview replaces track output while playing."];
    self.needsDisplay=YES;
}
- (void)playWet:(id)sender { [self audition:Wet]; }
- (void)playBoth:(id)sender { [self audition:Both]; }
- (void)activate:(int)tool {
    switch (tool) {
        case Load: [self openSound:nil]; break;
        case Capture: [self toggleCapture:nil]; break;
        case Wet: case Raw: case Both: [self audition:tool]; break;
        case EnvA: case EnvB:
            motion.lane=tool==EnvB;
            [self buildAccessibility]; break;
        case ResetShape: {
            State v=snap.values;
            for(int i=0;i<13;++i) v[point(motion.lane,i)]=motion.lane?bend[i]:amp[i];
            [self replace:v dragging:false]; break;
        }
        case Match: {
            auto& r=studio.result;
            if (studio.processing || studio.armed || !r.measured || r.confidence<.52f) {
                [self status:@"Select a kick with a clearer bass tail."]; break;
            }
            auto n=note(r.measured);
            State v=snap.values;
            v[Root]=spec()[Root].limit(float(std::round(n)-lowestNote));
            v[Cents]=spec()[Cents].limit(float(std::round((n-std::round(n))*1000.)*.1));
            [self replace:v dragging:false]; break;
        }
        case Detect: case All:
            if (studio.source && !studio.armed) {
                studio.region=tool==Detect?onset(*studio.source):
                    Section{0,std::min(studio.source->frames.size(),std::size_t(.55*studio.source->sampleRate))};
                [self schedule:0];
            } else [self noOutput];
            break;
        case Save: [self saveSound:nil]; break;
        case Drag: [self saveSound:nil]; break;
        case Clock:
            if (host.plugin) [self send:Clock value:1-snap.values[Clock]];
            else if (studio.source) [self send:BPM value:float(studio.source->tempo)];
            break;
    }
    self.needsDisplay=YES;
}
- (std::size_t)indexAt:(NSPoint)pt {
    return std::size_t(std::clamp((pt.x-selection.origin.x)/selection.size.width,0.,1.)*
                       studio.source->frames.size());
}
- (void)startRange:(NSPoint)pt {
    if (!studio.source) { [self endGesture]; [self openSound:nil]; return; }
    if (studio.armed || studio.loading) return;
    auto n=studio.source->frames.size();
    startPoint=std::min(n-1,[self indexAt:pt]);
    double scale=selection.size.width/n;
    double a=std::abs(pt.x-selection.origin.x-studio.region.first*scale);
    double b=std::abs(pt.x-selection.origin.x-studio.region.last*scale);
    edge=(a<8 || b<8)?(a<b?-1:1):0;
    if (!edge) {
        auto d=std::size_t(.425*studio.source->sampleRate);
        studio.region={startPoint,std::min(n,startPoint+d)};
        [self schedule:.08];
    }
}
- (void)adjustRange:(NSPoint)pt {
    if (!studio.source || studio.armed || studio.loading) return;
    auto n=studio.source->frames.size();
    auto max=std::size_t(.55*studio.source->sampleRate);
    std::size_t minimum=std::min(n,std::size_t(.01*studio.source->sampleRate));
    auto index=[self indexAt:pt]; auto r=studio.region;
    if (edge<0) {
        r.first=std::min(index,r.last-std::min(minimum,r.last));
        if (r.size()>max) r.first=r.last-max;
    } else if (edge>0) {
        r.last=std::min(n,std::clamp(index,r.first+minimum,r.first+max));
    } else {
        r.first=std::min(startPoint,index);
        r.last=std::min(n,std::max({startPoint,index,r.first+minimum}));
        if (r.size()>max) { if (index<startPoint) r.first=r.last-max; else r.last=r.first+max; }
    }
    studio.region=clampTo(r,n);
    [self schedule:.085];
}

- (NSString*)destinationName {
    NSString* base=studio.name.empty()?@"Recording":format(studio.name);
    base=[[base componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/:\\\n\r"]] componentsJoinedByString:@"-"];
    if (base.length>40) base=[base substringWithRange:[base rangeOfComposedCharacterSequencesForRange:NSMakeRange(0,40)]];
    if ([base hasPrefix:@"."]) base=[@"Clip " stringByAppendingString:base];
    auto hz=fundamental(snap.values);
    return [NSString stringWithFormat:@"%@ - Kick Loom %s %.1f Hz - %@",base,pitchClass(hz),hz,number(Layer,snap.values[Layer])];
}
- (BOOL)writeAudio:(NSURL*)url error:(NSError**)error {
    if (![self renderReady]) { [self noOutput]; return NO; }
    if (demo::sameFile(url,originalURL)) {
        if (error) *error=[NSError errorWithDomain:@"local.iteration.kickloom" code:2 userInfo:
            @{NSLocalizedDescriptionKey:@"Choose a different filename to keep your source safe."}];
        return NO;
    }
    auto result=studio.result.hit;
    return demo::exportPlan({result},url,error);
}
- (void)saveSound:(id)sender {
    if (![self renderReady]) { [self noOutput]; return; }
    auto* save=[NSSavePanel savePanel];
    save.allowedContentTypes=@[UTTypeWAV];
    save.nameFieldStringValue=[[self destinationName] stringByAppendingPathExtension:@"wav"];
    save.canCreateDirectories=YES;
    if ([save runModal]!=NSModalResponseOK) return;
    NSError* err=nil;
    if ([self writeAudio:save.URL error:&err]) [self status:@"Saved a new WAV."];
    else if (err) [self presentError:err];
}
- (NSURL*)writeDragFileIn:(NSURL*)folder error:(NSError**)error {
    if (![self renderReady] || !folder) return nil;
    if (![NSFileManager.defaultManager createDirectoryAtURL:folder withIntermediateDirectories:YES
                                             attributes:nil error:error]) return nil;
    auto* leaf=[NSString stringWithFormat:@"%@ - %@.wav",[self destinationName],[NSUUID.UUID.UUIDString substringToIndex:8]];
    auto* url=[folder URLByAppendingPathComponent:leaf];
    if ([NSFileManager.defaultManager fileExistsAtPath:url.path]) return nil;
    return [self writeAudio:url error:error]?url:nil;
}
- (void)dragAudio:(NSEvent*)event {
    [self endGesture];
    if (![self renderReady]) { [self noOutput]; return; }
    NSError* error=nil;
    NSURL* music=[NSFileManager.defaultManager URLsForDirectory:NSMusicDirectory inDomains:NSUserDomainMask].firstObject;
    NSURL* folder=[music URLByAppendingPathComponent:@"Iteration/Kick Loom" isDirectory:YES];
    auto* url=[self writeDragFileIn:folder error:&error];
    if (!url) { if (error) [self presentError:error]; return; }
    NSDraggingItem* item=[[NSDraggingItem alloc] initWithPasteboardWriter:url];
    auto pos=[self convertPoint:event.locationInWindow fromView:nil];
    auto* image=render({158,34},2,^{
        box({0,0,158,34},6,tint.ink,.97);
        glyph({7,5,24,24},accent,0xffa67a);
        label(@"KICK LOOM.WAV",{32,0,122,34},0xffffff,10.4,.7);
    });
    [item setDraggingFrame:{pos.x-22,pos.y-17,158,34} contents:image];
    [self beginDraggingSessionWithItems:@[item] event:event source:self];
    [self status:@"Saved in Music / Iteration / Kick Loom"];
}
- (NSDragOperation)draggingSession:(NSDraggingSession*)s sourceOperationMaskForDraggingContext:(NSDraggingContext)c {
    return NSDragOperationCopy;
}
- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)info {
    if (info.draggingSource==self) return NSDragOperationNone;
    studio.dropping=[info.draggingPasteboard canReadObjectForClasses:@[NSURL.class]
        options:@{NSPasteboardURLReadingFileURLsOnlyKey:@YES}];
    self.needsDisplay=YES;
    return studio.dropping?NSDragOperationCopy:NSDragOperationNone;
}
- (void)draggingExited:(id<NSDraggingInfo>)info {
    studio.dropping=false; self.needsDisplay=YES;
}
- (BOOL)performDragOperation:(id<NSDraggingInfo>)info {
    studio.dropping=false; self.needsDisplay=YES;
    NSURL* url=[info.draggingPasteboard readObjectsForClasses:@[NSURL.class]
        options:@{NSPasteboardURLReadingFileURLsOnlyKey:@YES}].firstObject;
    if (!url) return NO;
    [self loadSound:url]; return YES;
}
@end
