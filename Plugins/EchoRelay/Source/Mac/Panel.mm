#import "Art.h"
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
    return p.name();
}
NSError* patchError() {
    return [NSError errorWithDomain:@"local.iteration.echorelay" code:1
            userInfo:@{NSLocalizedDescriptionKey:@"Choose a valid Echo Relay preset file."}];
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
    std::unique_ptr<Face> face;
    Snapshot snap;
    Motion motion;
    std::shared_ptr<Printer> take;
    bool fired;
    NSPoint startDrag;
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
        self.focusRingType=NSFocusRingTypeNone;
        self.wantsLayer=YES;
        self.layerContentsRedrawPolicy=NSViewLayerContentsRedrawDuringViewResize;
        motion.paused=[NSWorkspace sharedWorkspace].accessibilityDisplayShouldReduceMotion;
        self.accessibilityRole=NSAccessibilityGroupRole;
        self.accessibilityLabel=@"Echo Relay";
        self.accessibilityElement=YES;
        fieldIndex=focused=-1; first=true;
        [self buildAccessibility];
        [self refresh];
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
- (void)dealloc { if (take) take->stop(); [timer invalidate]; }
- (void)disconnect {
    [self endGesture]; [timer invalidate]; timer=nil;
    entry.delegate=nil; [entry removeFromSuperview]; entry=nil;
    if (take) take->stop();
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
    if (!take && host.take) take=host.take();
    if (take) {
        if (take->active() && host.take && take!=host.take()) take->stop();
        motion.recording=take->active();
        motion.seconds=take->frames()/std::max(1.,take->sampleRate());
        motion.ready=!motion.recording && take->frames()>0;
    }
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
        case RecordWet: [self recordWet]; return;
        case DragWet: [self saveWet]; return;
        case Back: [self previous:nil]; return;
        case Next: [self next:nil]; return;
        case Presets: [self choosePreset:nil]; return;
        case A: case B: if ((p.id==B)!=motion.slotB) [self swapSlot:nil]; return;
        case Copy: [self copySlot:nil]; return;
        case Menu: [self showMenu:nil]; return;
        case Power: [self bypassEffect:nil]; return;
        default: break;
    }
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
- (void)paintFrom:(NSPoint)a to:(NSPoint)b {
    auto state=snap.values;
    brush(state,motion.lane,a,b);
    [self replace:state dragging:true];
}
- (void)recordWet {
    if (take && take->active()) {
        take->stop();
        motion.status=nil;
    } else {
        auto newTake=host.take?host.take():nullptr;
        if (newTake && newTake->start()) {
            take=newTake; motion.status=nil;
        } else motion.status=@"Start audio to enable recording";
    }
    [self endGesture]; [self refresh]; self.needsDisplay=YES;
}
- (BOOL)writeTakeTo:(NSURL*)url error:(NSError**)error {
    if (!url || !take || take->active() || !take->frames()) return NO;
    static_assert(sizeof(Frame)==8 && std::endian::native==std::endian::little);
    UInt32 hz=UInt32(std::round(take->sampleRate())),total=UInt32(take->frames());
    UInt32 bytes=total*8;
    // IEEE float WAV. Include the fact chunk for non-integer PCM readers.
    UInt32 header[]{0x46464952,bytes+48,0x45564157,0x20746d66,16,0x00020003,
                    hz,8*hz,0x00200008,0x74636166,4,total,0x61746164,bytes};
    NSMutableData* data=[NSMutableData dataWithBytes:header length:sizeof(header)];
    [data appendBytes:take->data() length:bytes];
    return [data writeToURL:url options:NSDataWritingAtomic error:error];
}
- (void)saveWet {
    if (!motion.ready) { motion.status=@"Use Rec wet first"; self.needsDisplay=YES; return; }
    auto* dlg=[NSSavePanel savePanel];
    dlg.allowedContentTypes=@[UTTypeWAV]; dlg.nameFieldStringValue=@"Echo Relay.wav";
    if ([dlg runModal]!=NSModalResponseOK) return;
    NSError* error=nil;
    if (![self writeTakeTo:dlg.URL error:&error] && error) [self presentError:error];
    else motion.status=@"WAV saved";
    self.needsDisplay=YES;
}
- (void)dragWet:(NSEvent*)event {
    if (!motion.ready) { motion.status=@"Use Rec wet first"; self.needsDisplay=YES; return; }
    auto* fm=NSFileManager.defaultManager;
    NSURL* music=[fm URLsForDirectory:NSMusicDirectory inDomains:NSUserDomainMask].firstObject;
    if (!music) return;
    NSURL* folder=[music URLByAppendingPathComponent:@"Iteration/Echo Relay" isDirectory:YES];
    NSError* err=nil;
    auto* name=[NSString stringWithFormat:@"Echo Relay - %@.wav",[NSUUID.UUID.UUIDString substringToIndex:12]];
    auto* url=[folder URLByAppendingPathComponent:name];
    if (![fm createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:&err] ||
        [fm fileExistsAtPath:url.path] || ![self writeTakeTo:url error:&err]) {
        if (err) [self presentError:err]; return;
    }
    auto* item=[[NSDraggingItem alloc] initWithPasteboardWriter:url];
    auto pos=[self convertPoint:event.locationInWindow fromView:nil];
    auto* image=render({158,34},2,^{
        box({0,0,158,34},6,tint.ink,.97); glyph({7,5,24,24},accent,0xffad78);
        label(@"ECHO RELAY.WAV",{32,0,122,34},0xffffff,10.4,.7);
    });
    [item setDraggingFrame:{pos.x-22,pos.y-17,158,34} contents:image];
    [self endGesture];
    [self beginDraggingSessionWithItems:@[item] event:event source:self];
    motion.status=@"Music / Iteration / Echo Relay";
    self.needsDisplay=YES;
}
- (NSDragOperation)draggingSession:(NSDraggingSession*)s sourceOperationMaskForDraggingContext:(NSDraggingContext)c {
    return NSDragOperationCopy;
}
- (void)mouseDown:(NSEvent*)e {
    [self.window makeFirstResponder:self];
    [self endGesture]; [self refresh];
    NSPoint pt=[self location:e]; [self over:pt];
    if (e.modifierFlags&NSEventModifierFlagControl) { [self rightMouseDown:e]; return; }
    focused=motion.hover;
    if (focused<0) return;
    auto& p=layout(motion.lane)[focused];
    lastPoint=startDrag=pt; motion.down=focused; fired=false;
    if (p.id==DragWet) {self.needsDisplay=YES; return;}
    if (p.kind==Kind::Canvas) {
        [self paintFrom:pt to:pt];
    } else if (p.kind==Kind::Knob || p.kind==Kind::Slider) {
        bool slider=p.kind==Kind::Slider;
        if ((e.modifierFlags&NSEventModifierFlagOption) || e.clickCount>=2) {
            [self send:p.id value:spec()[p.id].initial]; return;
        }
        if ((!slider && NSPointInRect(pt,valueBox(p))) || (slider && pt.y<p.r.origin.y+19)) {
            [self endGesture]; [self showEntry:focused]; return;
        }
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
    if (p.id==DragWet && !fired && std::hypot(pt.x-startDrag.x,pt.y-startDrag.y)>4) {
        fired=true; [self dragWet:e]; return;
    }
    if (p.kind==Kind::Canvas) [self paintFrom:lastPoint to:pt];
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
    bool save=motion.down>=0 && layout(motion.lane)[motion.down].id==DragWet && !fired;
    [self endGesture];
    if (save) [self saveWet]; [self over:[self location:e]];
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
    NSDictionary* file=@{@"effect":@"EchoRelay",@"version":@1,@"parameters":values};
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
    if (![file isKindOfClass:NSDictionary.class] || ![file[@"effect"] isEqual:@"EchoRelay"] ||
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
    dlg.nameFieldStringValue=@"Echo Relay preset.json"; dlg.canCreateDirectories=YES;
    if ([dlg runModal]!=NSModalResponseOK) return;
    NSError* error=nil;
    if (![self writePatchTo:dlg.URL error:&error] && error) [self presentError:error];
}
- (void)resizePanel:(NSMenuItem*)item { if (host.resize) host.resize(item.tag*.01); }
- (void)showMenu:(NSEvent*)event {
    [self endGesture];
    auto* menu=[[NSMenu alloc] initWithTitle:@"Echo Relay"];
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
@end
