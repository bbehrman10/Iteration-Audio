#import "Deck.h"
#import <AVFoundation/AVFoundation.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

using namespace warp::demo;
using namespace warp::ui;

namespace {
constexpr std::array<NSRect,9> controls{playButton,stopButton,picker,openButton,wave,speedBox,lengthBox,runButton,exportButton};
NSString* help(int i) {
    return @[@"Play or pause the loop (Space)",@"Stop and return to the start",
        @"Choose a demo or open an audio file",@"Open audio… (⌘O)",
        @"Click to cue, Shift-click to snap to a bar or right-click to set an exact start or drop time",
        @"Set the echo and build tempo. The source audio plays at its original speed.",
        @"Length of the build in 4/4 bars",@"Sweep to 100%, then play one dry bar (B)",@"Export a stereo WAV… (⌘E)"][i];
}
int buttonAt(NSPoint p) {
    for (int i=0;i<int(controls.size());++i)
        if (NSPointInRect(p,grow(controls[i],1))) return i;
    return -1;
}
NSURL* resource(NSInteger idx) {
    return [NSBundle.mainBundle URLForResource:idx==1?@"Relay":@"Orbit" withExtension:@"wav"];
}
NSString* clipName(NSInteger idx) {
    return idx==1?@"Relay  ·  Drum & bass":@"Orbit  ·  House";
}
void showError(NSWindow* parent,NSString* title,NSError* error) {
    auto* a=[[NSAlert alloc] init];
    a.messageText=title;
    a.informativeText=error.localizedDescription?error.localizedDescription:@"Check the file and audio device, then try again.";
    [a addButtonWithTitle:@"OK"];
    if (parent) [a beginSheetModalForWindow:parent completionHandler:nil];
    else [a runModal];
}
AVAudioEngine* makeEngine(const std::shared_ptr<Playback>& session) {
    auto engine=[[AVAudioEngine alloc] init];
    auto fmt=[[AVAudioFormat alloc] initStandardFormatWithSampleRate:session->clip->sampleRate channels:2];
    auto retained=session;
    auto node=[[AVAudioSourceNode alloc] initWithFormat:fmt renderBlock:
        ^OSStatus(BOOL* silence,const AudioTimeStamp*,AVAudioFrameCount n,AudioBufferList* buffers) {
            if (buffers->mNumberBuffers!=2) return kAudioUnitErr_FormatNotSupported;
            auto l=static_cast<float*>(buffers->mBuffers[0].mData);
            auto r=static_cast<float*>(buffers->mBuffers[1].mData);
            if (!l || !r) return kAudio_ParamError;
            retained->render(l,r,int(n));
            if (silence) *silence=NO;
            return noErr;
        }];
    [engine attachNode:node];
    [engine connect:node to:engine.mainMixerNode format:fmt];
    return engine;
}
}

@interface BBWarp12Station ()
- (NSRect)inStation:(NSRect)r;
- (void)activateControl:(int)control;
- (void)seekTo:(double)x;
@end

@interface BBWarp12TransportItem : NSAccessibilityElement
@property(nonatomic,weak) BBWarp12Station* station;
@property(nonatomic) int index;
@end

@implementation BBWarp12TransportItem
- (NSRect)accessibilityFrame {
    BBWarp12Station* s=_station;
    if (!s.window) return NSZeroRect;
    return [s.window convertRectToScreen:[s convertRect:[s inStation:controls[_index]] toView:nil]];
}
- (NSString*)accessibilityLabel {
    if (!_station) return nil;
    auto v=[_station status];
    switch (_index) {
        case 0: return v.position.playing?@"Pause":@"Play";
        case 1: return @"Stop and rewind";
        case 2: return v.loading?@"Reading audio":v.name;
        case 3: return @"Open audio";
        case 4: return @"Starting point";
        case 5: return [NSString stringWithFormat:@"Tempo, %.1f BPM",v.bpm];
        case 6: return [NSString stringWithFormat:@"Build length, %d bars",v.bars];
        case 7: return v.position.automatic && v.position.playing && !v.position.afterDrop?@"Drop now":@"Auto Build";
        default: return v.saving?@"Saving":v.saved?@"Saved":@"Export WAV";
    }
}
- (BOOL)isAccessibilityEnabled {
    if (!_station) return NO;
    auto v=[_station status];
    if (_index==5 || _index==6) return !v.position.automatic;
    if (_index==2 || _index==3 || _index==7) return !v.loading;
    return _index!=8 || (!v.saving && !v.loading);
}
- (BOOL)accessibilityPerformPress {
    if (![self isAccessibilityEnabled] || _index==4) return NO;
    [_station activateControl:_index]; return YES;
}
- (id)accessibilityMinValue { return _index==4?@0:nil; }
- (id)accessibilityMaxValue { return _index==4?@100:nil; }
- (id)accessibilityValue { return _station && _index==4?@([_station status].start*100):nil; }
- (void)setAccessibilityValue:(id)value {
    if (_index==4 && [value respondsToSelector:@selector(doubleValue)] && std::isfinite([value doubleValue]))
        [_station seekTo:[value doubleValue]/100.];
}
- (BOOL)moveCue:(double)beats {
    if (!_station || _index!=4) return NO;
    auto v=[_station status];
    [_station seekTo:v.start+beats*60./v.bpm*v.clip->sampleRate/v.clip->frames.size()];
    return YES;
}
- (BOOL)accessibilityPerformIncrement { return [self moveCue:1]; }
- (BOOL)accessibilityPerformDecrement { return [self moveCue:-1]; }
@end

// The custom instrument panel is shared with the two formats. All file and
// device ownership stays in the standalone station.
@implementation BBWarp12Station {
    W12Panel* panel;
    std::shared_ptr<Playback> deck;
    AVAudioEngine* engine;
    NSTimer* meterTimer;
    NSTrackingArea* hoverArea;
    NSArray* accessible;
    NSInteger demoIndex;
    NSInteger hover;
    NSURL* currentURL;
    NSString* name;
    std::uint64_t cue;
    int bars;
    bool importing, exporting, dropping, stopped;
    Position lastStatus;
    unsigned idleTicks;
    double savedUntil;
}
- (instancetype)initWithClip:(Audio)audio sky:(NSImage*)sky {
    self=[super initWithFrame:NSMakeRect(0,0,width,totalHeight)];
    if (!self) return nil;
    deck=std::make_shared<Playback>(audio);
    currentURL=resource(0);
    name=clipName(0); demoIndex=0;
    bars=4; hover=-1;
    __weak BBWarp12Station* weakSelf=self;
    Bridge bridge;
    bridge.read=[weakSelf]() -> Snapshot {
        BBWarp12Station* station=weakSelf;
        if (!station) return {};
        auto& d=*station->deck;
        return {{d.position().value,d.program.load(),d.bypass.load()},d.display()};
    };
    bridge.set=[weakSelf](warp::Parameter p,double v) {
        BBWarp12Station* station=weakSelf;
        if (!station) return;
        auto& d=*station->deck;
        switch (p) {
            case warp::build:
                d.setAmount(float(v));
                if (!station->engine.isRunning) d.render(nullptr,nullptr,0);
                break;
            case warp::mode: d.program=warp::normalizedMode(v); break;
            case warp::bypass: d.bypass=(v>=.5); break;
            default: return;
        }
        [station refresh];
    };
    bridge.resize=[weakSelf](double zoom) { [weakSelf setZoom:zoom]; };
    self.wantsLayer=YES;
    panel=[[W12Panel alloc] initWithBridge:std::move(bridge) sky:sky];
    [self addSubview:panel];
    self.accessibilityRole=NSAccessibilityGroupRole;
    self.accessibilityLabel=@"Warp 12 player";
    [self setAccessibilityElement:YES];
    auto* items=[NSMutableArray arrayWithObject:panel];
    for (int i=0;i<int(controls.size());++i) {
        auto* item=[BBWarp12TransportItem new];
        item.station=self; item.index=i;
        item.accessibilityParent=self;
        item.accessibilityRole=i==4?NSAccessibilitySliderRole:
                               (i==2 || i==6)?NSAccessibilityPopUpButtonRole:NSAccessibilityButtonRole;
        item.accessibilityHelp=help(i);
        [items addObject:item];
    }
    accessible=[items copy];
    [self registerForDraggedTypes:@[NSPasteboardTypeFileURL]];
    meterTimer=[NSTimer timerWithTimeInterval:1./30 repeats:YES block:^(NSTimer* _Nonnull) {
        [weakSelf refresh];
    }];
    [NSRunLoop.mainRunLoop addTimer:meterTimer forMode:NSRunLoopCommonModes];
    return self;
}
- (void)dealloc { [meterTimer invalidate]; [engine stop]; }
- (W12Panel*)panel { return panel; }
- (NSArray*)accessibilityChildren { return accessible; }
- (BOOL)isOpaque { return YES; }
- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent*)event { return YES; }
- (void)layout {
    [super layout];
    panel.frame=NSMakeRect(0,0,self.bounds.size.width,self.bounds.size.height*height/totalHeight);
}
- (void)setZoom:(double)z {
    if (!self.window) return;
    auto frame=self.window.screen.visibleFrame;
    z=std::min({z,frame.size.width/width,(frame.size.height-38)/totalHeight});
    [self.window setContentSize:NSMakeSize(std::round(z*width),std::round(z*totalHeight))];
}
- (void)shutdown {
    [meterTimer invalidate]; meterTimer=nil;
    [panel disconnect]; stopped=true;
    [engine stop]; engine=nil;
}
- (Transport)status {
    auto p=deck->position();
    const double n=deck->clip->frames.size();
    return {p,deck->tempo.load(),bars,cue/n,p.frame/n,int(hover),
            importing,exporting,dropping,savedUntil!=0,name,deck->clip,(cue+[self plan].riseFrames())/n};
}
- (Plan)plan {
    auto p=deck->position();
    return {deck->clip,cue,deck->tempo.load(),bars,{p.value,deck->program.load(),deck->bypass.load()}};
}
- (NSRect)inStation:(NSRect)r {
    const double w=NSWidth(self.bounds)/width, h=NSHeight(self.bounds)/totalHeight;
    return NSMakeRect(NSMinX(r)*w,(height+NSMinY(r))*h,NSWidth(r)*w,NSHeight(r)*h);
}
- (void)updateStrip { [self setNeedsDisplayInRect:[self inStation:{0,0,width,deckHeight}]]; }
- (void)drawRect:(NSRect)r {
    auto size=self.bounds.size;
    CGContextSaveGState(context());
    CGContextScaleCTM(context(),size.width/width,size.height/totalHeight);
    solid({0,0,width,totalHeight},0x1c233e);
    CGContextTranslateCTM(context(),0,height);
    paintTransport([self status]);
    CGContextRestoreGState(context());
}
- (void)refresh {
    if (savedUntil && savedUntil<NSProcessInfo.processInfo.systemUptime) {
        savedUntil=0;
        [self updateStrip];
    }
    auto p=deck->position();
    if (p.playing!=lastStatus.playing || p.automatic!=lastStatus.automatic || p.frame!=lastStatus.frame ||
        p.afterDrop!=lastStatus.afterDrop) [self updateStrip];
    lastStatus=p;
    if (p.playing) idleTicks=0;
    else if (engine.isRunning && ++idleTicks>=15) [engine pause];
}
- (BOOL)startDevice {
    if (engine.isRunning) return YES;
    idleTicks=0;
    NSError* error=nil;
    @try {
        if (!engine) engine=makeEngine(deck);
        [engine prepare];
        if ([engine startAndReturnError:&error]) return YES;
    } @catch (NSException* exception) {
        error=[NSError errorWithDomain:@"local.flightdeck.warp12.output" code:1 userInfo:
            @{NSLocalizedDescriptionKey:exception.reason?exception.reason:@"No stereo output is available."}];
    }
    engine=nil;
    showError(self.window,@"Couldn't start audio",error);
    return NO;
}
- (void)toggle:(id)sender {
    if (deck->position().playing && engine.isRunning) deck->command(Playback::pause);
    else if ([self startDevice]) deck->command(Playback::play);
}
- (void)stop:(id)sender {
    cue=0;
    deck->command(Playback::stop,0);
    if (!engine.isRunning) deck->render(nullptr,nullptr,0);
    [self refresh];
    [self updateStrip];
}
- (void)build:(id)sender {
    if (importing) return;
    auto p=deck->position();
    if (p.automatic && !p.afterDrop && p.playing) {
        deck->command(Playback::drop);
        return;
    }
    deck->bypass=false;
    if ([self startDevice]) deck->command(Playback::launch,cue,bars);
}
- (void)cueFrame:(std::uint64_t)frame {
    cue=std::min<std::uint64_t>(deck->clip->frames.size()-1,frame);
    deck->command(Playback::seek,cue);
    if (!engine.isRunning) deck->render(nullptr,nullptr,0);
    [panel refresh];
    [self updateStrip];
}
- (void)seekTo:(double)x {
    [self cueFrame:std::llround(std::clamp(x,0.,1.)*deck->clip->frames.size())];
}
- (void)cueTime:(id)sender { [self editTime:NO]; }
- (void)dropTime:(id)sender { [self editTime:YES]; }
- (void)editTime:(BOOL)drop {
    if (importing) return;
    auto plan=[self plan];
    auto rate=plan.audio->sampleRate;
    auto count=plan.audio->frames.size();
    std::uint64_t minimum=drop?plan.riseFrames():0;
    if (minimum>count) {
        auto* alert=[NSAlert new];
        alert.messageText=@"This build is longer than the audio";
        alert.informativeText=@"Choose fewer bars to place a drop inside this file. Auto Build can also loop the source.";
        [alert addButtonWithTitle:@"OK"];
        [alert beginSheetModalForWindow:self.window completionHandler:nil];
        return;
    }
    auto* ask=[NSAlert new];
    ask.messageText=drop?@"Set drop time":@"Set build start";
    ask.informativeText=[NSString stringWithFormat:
        @"Enter seconds or minutes and seconds (1:30.250).%@\n\nAvailable range   %@ – %@",
        drop?[NSString stringWithFormat:@" The build will start %d %@ earlier.",bars,bars==1?@"bar":@"bars"]:@"",
        clockTime(minimum/rate),clockTime(count/rate)];
    auto* field=[[NSTextField alloc] initWithFrame:NSMakeRect(0,0,180,26)];
    std::uint64_t original=std::min<std::uint64_t>(cue+minimum,count);
    NSString* initial=clockTime(original/rate);
    field.stringValue=initial;
    field.accessibilityLabel=drop?@"Drop time":@"Build start";
    ask.accessoryView=field;
    [ask addButtonWithTitle:drop?@"Set Drop":@"Set Start"];
    [ask addButtonWithTitle:@"Cancel"];
    ask.window.initialFirstResponder=field;
    [ask beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse response) {
        if (response!=NSAlertFirstButtonReturn || self->stopped || self->deck->clip!=plan.audio) return;
        double seconds=0;
        if (parseTime(field.stringValue,seconds)) {
            auto frame=[field.stringValue isEqualToString:initial]?original:std::uint64_t(std::llround(seconds*rate));
            if (frame>=minimum && frame<=count) {
                [self cueFrame:frame-minimum]; return;
            }
        }
        [self editTime:drop];
    }];
}
- (void)open:(id)sender {
    if (importing) return;
    NSOpenPanel* picker=[NSOpenPanel openPanel];
    picker.allowedContentTypes=@[UTTypeAudio];
    picker.allowsMultipleSelection=NO;
    picker.canChooseDirectories=NO;
    [picker beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse r) {
        if (r==NSModalResponseOK) [self loadURL:picker.URL];
    }];
}
- (void)demo:(NSMenuItem*)sender {
    NSInteger idx=sender.tag;
    if (idx<0 || idx>1 || importing) return;
    [self loadURL:resource(idx) demo:idx];
}
- (void)loadURL:(NSURL*)url { [self loadURL:url demo:-1]; }
- (void)loadURL:(NSURL*)url demo:(NSInteger)idx {
    if (importing || stopped) return;
    importing=true; [self updateStrip];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        NSError* error=nil;
        auto audio=openClip(url,idx<0?0:idx==1?174:128,&error);
        dispatch_async(dispatch_get_main_queue(),^{
            self->importing=false;
            if (self->stopped) return;
            if (audio) {
                bool resume=self->deck->position().playing;
                [self->engine stop]; self->engine=nil;
                auto next=std::make_shared<Playback>(audio);
                next->program=self->deck->program.load();
                next->bypass=self->deck->bypass.load();
                next->setAmount(self->deck->position().automatic?0:self->deck->position().value);
                self->deck=next; self->currentURL=url; self->demoIndex=idx;
                self->name=idx<0?url.lastPathComponent.stringByDeletingPathExtension:clipName(idx);
                self->cue=0;
                if (idx>=0) self->bars=idx==1?8:4;
                if (resume) [self toggle:nil];
            } else showError(self.window,@"Couldn't open this audio file",error);
            [self updateStrip]; [self->panel refresh];
        });
    });
}
- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)sender {
    if (importing || ![sender.draggingPasteboard canReadObjectForClasses:@[NSURL.class]
        options:@{NSPasteboardURLReadingFileURLsOnlyKey:@YES}]) return NSDragOperationNone;
    dropping=true; [self updateStrip];
    return NSDragOperationCopy;
}
- (void)draggingExited:(id<NSDraggingInfo>)s { dropping=false; [self updateStrip]; }
- (BOOL)performDragOperation:(id<NSDraggingInfo>)sender {
    dropping=false; [self updateStrip];
    auto urls=[sender.draggingPasteboard readObjectsForClasses:@[NSURL.class]
        options:@{NSPasteboardURLReadingFileURLsOnlyKey:@YES}];
    if (urls.count==0) return NO;
    [self loadURL:(NSURL*)urls.firstObject];
    return YES;
}
- (void)chooseLength:(NSMenuItem*)sender {
    bars=int(sender.tag); [self updateStrip];
}
- (void)popup:(BOOL)isLength {
    auto* menu=[[NSMenu alloc] initWithTitle:@""];
    auto item=[&](NSString* n,SEL action,int tag,bool on=false) {
        auto* m=[menu addItemWithTitle:n action:action keyEquivalent:@""];
        m.target=self; m.tag=tag; m.state=on;
    };
    if (isLength) {
        for (int len:{1,2,4,8,16,32})
            item([NSString stringWithFormat:@"%d %@",len,len==1?@"bar":@"bars"],@selector(chooseLength:),len,len==bars);
    } else {
        for (int i=0;i<2;++i) item(clipName(i),@selector(demo:),i,demoIndex==i);
        [menu addItem:NSMenuItem.separatorItem];
        item(@"Open audio…",@selector(open:),-1);
    }
    NSRect r=[self inStation:isLength?lengthBox:picker];
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(NSMinX(r),NSMinY(r)) inView:self];
}
- (void)changeTempo {
    auto* ask=[[NSAlert alloc] init];
    ask.messageText=@"Tempo";
    ask.informativeText=@"Set the build and echo tempo from 20 to 400 BPM. Playback speed stays the same.";
    auto* field=[[NSTextField alloc] initWithFrame:NSMakeRect(0,0,165,26)];
    field.stringValue=[NSString stringWithFormat:@"%.1f",deck->tempo.load()];
    ask.accessoryView=field;
    [ask addButtonWithTitle:@"Set BPM"];
    [ask addButtonWithTitle:@"Cancel"];
    [ask.window setInitialFirstResponder:field];
    [ask beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse response) {
        if (response!=NSAlertFirstButtonReturn) return;
        auto* ns=[NSScanner scannerWithString:[field.stringValue stringByReplacingOccurrencesOfString:@"," withString:@"."]];
        double bpm=0;
        if ([ns scanDouble:&bpm] && ns.isAtEnd && bpm>=20 && bpm<=400) {
            self->deck->tempo=std::round(bpm*10.)/10.;
            [self updateStrip]; [self->panel refresh];
        } else [self changeTempo];
    }];
}
- (void)save:(id)sender {
    if (exporting || importing || !deck) return;
    NSSavePanel* picker=NSSavePanel.savePanel;
    picker.allowedContentTypes=@[UTTypeWAV];
    picker.canCreateDirectories=YES;
    picker.title=@"Export WAV";
    picker.prompt=@"Export";
    Plan settings=[self plan];
    auto program=warp::programs[settings.preset.program];
    picker.nameFieldStringValue=[NSString stringWithFormat:@"%@ - %s.wav",
        demoIndex<0?currentURL.lastPathComponent.stringByDeletingPathExtension:
            demoIndex==0?@"Orbit":@"Relay",program.name];
    auto* selector=[[NSPopUpButton alloc] initWithFrame:NSMakeRect(0,0,350,30) pullsDown:NO];
    [selector addItemsWithTitles:@[
        [NSString stringWithFormat:@"%d-bar build + 1 dry bar",bars],
        [NSString stringWithFormat:@"%d-bar build only",bars],
        [NSString stringWithFormat:@"Current setting (%.1f%%) from cue to end",settings.preset.amount*100],
        settings.fits()?@"Whole file, dry outside the build":@"Whole file (build exceeds file length)"]];
    selector.autoenablesItems=NO;
    [selector itemAtIndex:Plan::wholeFile].enabled=settings.fits();
    selector.accessibilityLabel=@"Export range";
    picker.accessoryView=selector;
    double rate=settings.audio->sampleRate;
    picker.message=[NSString stringWithFormat:@"%s  ·  %.1f BPM  ·  %.0f Hz stereo  ·  32-bit float\nStart %@    →    Drop %@%@",
                    program.name,settings.bpm,rate,clockTime(cue/rate),clockTime((cue+settings.riseFrames())/rate),
                    settings.fits()?@"":@" (loops)"];
    auto* source=currentURL;
    [picker beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse response){
        if (response!=NSModalResponseOK || self->stopped) return;
        NSURL* target=picker.URL;
        if (sameFile(source,target) || sameFile(resource(0),target) || sameFile(resource(1),target)) {
            showError(self.window,@"Choose a different name",[NSError errorWithDomain:@"local.flightdeck.warp12"
                code:2 userInfo:@{NSLocalizedDescriptionKey:@"Export to a new file to keep your source audio intact."}]);
            return;
        }
        auto choice=settings;
        choice.kind=Plan::Kind(selector.indexOfSelectedItem);
        if (choice.kind!=Plan::fixed) choice.preset.mutedFX=false;
        self->savedUntil=0;
        self->exporting=true; [self updateStrip];
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
            NSError* err=nil;
            bool ok=exportPlan(choice,target,&err);
            dispatch_async(dispatch_get_main_queue(),^{
                self->exporting=false;
                if (self->stopped) return;
                if (!ok) showError(self.window,@"Couldn't export audio",err);
                else {
                    [self.window setRepresentedURL:target];
                    self->savedUntil=NSProcessInfo.processInfo.systemUptime+2.;
                }
                [self updateStrip];
            });
        });
    }];
}
- (NSPoint)localPoint:(NSEvent*)event {
    auto p=[self convertPoint:event.locationInWindow fromView:nil];
    return NSMakePoint(p.x*width/NSWidth(self.bounds),p.y*totalHeight/NSHeight(self.bounds)-height);
}
- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (hoverArea) [self removeTrackingArea:hoverArea];
    hoverArea=[[NSTrackingArea alloc] initWithRect:[self inStation:{0,0,width,deckHeight}]
        options:NSTrackingMouseEnteredAndExited|NSTrackingMouseMoved|NSTrackingActiveInActiveApp
        owner:self userInfo:nil];
    [self addTrackingArea:hoverArea];
    [self removeAllToolTips];
    for (int i=0;i<int(controls.size());++i)
        [self addToolTipRect:[self inStation:controls[i]] owner:self userData:reinterpret_cast<void*>(intptr_t(i+1))];
}
- (NSString*)view:(NSView*)v stringForToolTip:(NSToolTipTag)t point:(NSPoint)p userData:(void*)data {
    return help(int(reinterpret_cast<intptr_t>(data))-1);
}
- (void)resetCursorRects {
    [super resetCursorRects];
    for (auto c:controls) [self addCursorRect:[self inStation:c] cursor:NSCursor.pointingHandCursor];
}
- (void)mouseMoved:(NSEvent*)e {
    auto next=buttonAt([self localPoint:e]);
    if (next!=hover) { hover=next; [self updateStrip]; }
}
- (void)mouseEntered:(NSEvent*)e { [self mouseMoved:e]; }
- (void)mouseExited:(NSEvent*)e { hover=-1; [self updateStrip]; }
- (void)rightMouseDown:(NSEvent*)event {
    if (buttonAt([self localPoint:event])!=4) return;
    auto* menu=[NSMenu new];
    [menu addItemWithTitle:@"Set Build Start…" action:@selector(cueTime:) keyEquivalent:@""].target=self;
    [menu addItemWithTitle:@"Set Drop Time…" action:@selector(dropTime:) keyEquivalent:@""].target=self;
    [NSMenu popUpContextMenu:menu withEvent:event forView:self];
}
- (void)mouseDown:(NSEvent*)event {
    [self.window makeFirstResponder:panel];
    auto pt=[self localPoint:event];
    auto control=buttonAt(pt);
    if (control==4) {
        double x=std::clamp((pt.x-NSMinX(wave))/NSWidth(wave),0.,1.);
        if (event.modifierFlags&NSEventModifierFlagControl) [self rightMouseDown:event];
        else if (event.modifierFlags&NSEventModifierFlagShift) {
            const auto plan=[self plan];
            const double count=plan.audio->frames.size();
            int bar=int(std::round(x*count*plan.bpm/(240.*plan.audio->sampleRate)));
            if (bar>0 && plan.barFrames(bar)>=count) --bar;
            [self cueFrame:plan.barFrames(bar)];
        } else [self seekTo:x];
    }
    else [self activateControl:control];
}
- (void)activateControl:(int)control {
    switch (control) {
        case 0: [self toggle:nil]; break;
        case 1: [self stop:nil]; break;
        case 2: [self popup:NO]; break;
        case 3: [self open:nil]; break;
        case 5: if (!deck->position().automatic) [self changeTempo]; break;
        case 6: if (!deck->position().automatic) [self popup:YES]; break;
        case 7: [self build:nil]; break;
        case 8: [self save:nil]; break;
        default: break;
    }
}
- (void)scrollWheel:(NSEvent*)event {
    if (buttonAt([self localPoint:event])!=5 || deck->position().automatic || event.momentumPhase!=NSEventPhaseNone)
        return;
    double factor=(event.modifierFlags&NSEventModifierFlagShift) || event.hasPreciseScrollingDeltas?.1:1.;
    deck->tempo=std::clamp(std::round((deck->tempo.load()+factor*event.scrollingDeltaY)*10.)/10.,20.,400.);
    [self updateStrip];
}
- (BOOL)checkAudio:(NSError**)error inFolder:(NSString*)folder {
    // Run the station's own controls against the real AVAudioSourceNode
    // in manual mode. No output device or changes to system volume.
    engine=makeEngine(deck);
    auto fmt=[[AVAudioFormat alloc] initStandardFormatWithSampleRate:deck->clip->sampleRate channels:2];
    if (![engine enableManualRenderingMode:AVAudioEngineManualRenderingModeOffline format:fmt
                         maximumFrameCount:1024 error:error]) return NO;
    if (![engine startAndReturnError:error]) return NO;
    auto* buffer=[[AVAudioPCMBuffer alloc] initWithPCMFormat:fmt frameCapacity:1024];
    double power=0;
    auto step=[&]() -> bool {
        auto result=[engine renderOffline:1024 toBuffer:buffer error:error];
        if (result!=AVAudioEngineManualRenderingStatusSuccess) return false;
        for (UInt32 j=0;j<buffer.frameLength;++j) {
            const auto channels=buffer.floatChannelData;
            float a=channels[0][j], b=channels[1][j];
            if (!std::isfinite(a+b)) return false;
            power+=a*a+b*b;
        }
        return true;
    };
    [self toggle:nil];
    if (!step() || !deck->position().playing) return NO;
    [self toggle:nil];
    if (!step() || deck->position().playing) return NO;
    auto paused=deck->position().frame;
    if (!step() || deck->position().frame!=paused) return NO;
    [self build:nil];
    if (!step() || !deck->position().automatic) return NO;
    [self build:nil];
    if (!step() || deck->position().automatic || deck->position().value!=0) return NO;
    [self stop:nil];
    if (!step() || deck->position().frame!=0 || deck->position().playing) return NO;
    [self build:nil];
    bool rose=false,returned=false,captured=false;
    for (int i=0;i<500;++i) {
        if (!step()) return NO;
        auto pos=deck->position();
        if (!captured && pos.value>.73f) {
            [panel refresh];
            auto* shot=render(self.bounds.size,2,^{
                [self displayRectIgnoringOpacity:self.bounds inContext:NSGraphicsContext.currentContext];
            });
            savePNG(shot,[folder stringByAppendingPathComponent:@"Auto-Build.png"]);
            captured=true;
        }
        rose|=pos.value>.90f;
        returned|=pos.afterDrop && pos.value==0;
    }
    [engine stop]; engine=nil;
    return rose && returned && captured && power>1 && !deck->position().playing;
}
@end
