#import "Deck.h"
#import <AVFoundation/AVFoundation.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

using namespace fd;
using namespace fd::demo;
using namespace fd::ui;

namespace {
constexpr double tempos[]{120,128,174,120};
NSString* titleFor(int i) {
    return @[@"Keys  ·  Piano",@"Orbit  ·  House",@"Relay  ·  Drum & bass",@"Studio kick"][i];
}
NSURL* resource(int i) {
    return [NSBundle.mainBundle URLForResource:@[@"Keys",@"Orbit",@"Relay",@"Kick"][i] withExtension:@"wav"];
}
NSString* help(int i) {
    return @[@"Play or pause (Space)",@"Stop and rewind",@"Choose a loop",@"Open your own audio file (⌘O)",
        @"Click or drag to cue. Hold Shift to snap to a beat.",@"Set tempo without changing playback speed",
        hasKey?@"Choose a sidechain source":@"Toggle dry and processed playback",@"Export a stereo WAV (⌘E)"][i];
}
int zoneAt(NSPoint point) {
    for (int i=0;i<int(zones.size());++i) if (NSPointInRect(point,zones[i])) return i;
    return -1;
}
void menuEntry(NSMenu* menu,NSString* name,id obj,SEL selector,int tag=0,bool selected=false) {
    auto* it=[menu addItemWithTitle:name action:selector keyEquivalent:@""];
    it.target=obj; it.tag=tag; it.state=selected;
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

@interface FDPlayer ()
- (NSRect)scaled:(NSRect)r;
- (void)activate:(int)index;
- (void)seek:(double)x;
- (Status)status;
- (void)setZoom:(double)z;
- (void)update;
@end
@interface FDControl : NSAccessibilityElement
@property(nonatomic,weak) FDPlayer* player;
@property(nonatomic) int index;
@end
@implementation FDControl
- (NSRect)accessibilityFrame {
    FDPlayer* v=_player;
    if (!v.window) return NSZeroRect;
    return [v.window convertRectToScreen:[v convertRect:[v scaled:zones[_index]] toView:nil]];
}
- (BOOL)accessibilityPerformPress { [_player activate:_index]; return YES; }
- (id)accessibilityValue {
    if (_index!=Wave || !_player) return nil;
    auto t=[_player status];
    return @(t.at.frame*100./t.audio->frames.size());
}
- (void)setAccessibilityValue:(id)value { if (_index==Wave) [_player seek:[value doubleValue]*.01]; }
- (id)accessibilityMinValue {return @0;}
- (id)accessibilityMaxValue {return @100;}
- (BOOL)accessibilityPerformIncrement { [self setAccessibilityValue:@([self.accessibilityValue doubleValue]+1.)]; return YES; }
- (BOOL)accessibilityPerformDecrement { [self setAccessibilityValue:@([self.accessibilityValue doubleValue]-1.)]; return YES; }
@end
@implementation FDPlayer {
    std::shared_ptr<Playback> deck;
    AVAudioEngine* engine;
    FDPanel* panel;
    NSURL* sourceURL;
    NSURL* keyURL;
    NSString* name;
    NSString* keyName;
    NSTimer* timer;
    NSTrackingArea* tracking;
    NSArray* elements;
    int hover,demoIndex,idleTicks;
    unsigned ticket;
    bool stopped,dropping,scrub,loading,saving,saved;
    double savedUntil;
    Playhead previous;
}
- (instancetype)initWithClip:(Audio)audio key:(Audio)key {
    self=[super initWithFrame:{0,0,width,totalHeight}];
    if (!self) return nil;
    deck=std::make_shared<Playback>(Plan{audio,key,initial(),audio->tempo,hasKey});
    name=titleFor(0); keyName=hasKey?titleFor(3):nil;
    sourceURL=resource(0); keyURL=hasKey?resource(3):nil;
    hover=-1;
    __weak FDPlayer* weak=self;
    Bridge bridge;
    bridge.read=[weak]() -> Snapshot {
        FDPlayer* player=weak; if (!player) return {};
        return player->deck->snapshot();
    };
    bridge.take=[weak]()->std::shared_ptr<Printer> {
        FDPlayer* player=weak; return player && player->deck?player->deck->take():nullptr;
    };
    bridge.write=[weak](int i,float v){
        FDPlayer* player=weak;
        if (player) { player->deck->params.set(i,v); [player update]; }
    };
    bridge.resize=[weak](double z){[weak setZoom:z];};
    panel=[[FDPanel alloc] initWithBridge:std::move(bridge)];
    self.wantsLayer=YES;
    [self addSubview:panel]; self.accessibilityRole=NSAccessibilityGroupRole;
    self.accessibilityLabel=@"Echo Relay player"; self.accessibilityElement=YES;
    NSMutableArray* items=[NSMutableArray arrayWithObject:panel];
    for (int i=0;i<int(zones.size());++i) {
        auto* part=[FDControl new];
        part.player=self; part.index=i; part.accessibilityParent=self;
        part.accessibilityLabel=help(i);
        part.accessibilityRole=i==Wave?NSAccessibilitySliderRole:i==Choose?NSAccessibilityPopUpButtonRole:NSAccessibilityButtonRole;
        [items addObject:part];
    }
    elements=[items copy];
    [self registerForDraggedTypes:@[NSPasteboardTypeFileURL]];
    timer=[NSTimer timerWithTimeInterval:1./30 repeats:YES block:^(NSTimer*){[weak refresh];}];
    timer.tolerance=.004; [NSRunLoop.mainRunLoop addTimer:timer forMode:NSRunLoopCommonModes];
    return self;
}
- (void)shutdown {
    stopped=true; ++ticket; [timer invalidate]; timer=nil; [engine stop]; [panel disconnect];
}
- (void)dealloc { [timer invalidate]; [engine stop]; }
- (FDPanel*)panel {return panel;}
- (NSArray*)accessibilityChildren {return elements;}
- (BOOL)isFlipped {return YES;}
- (BOOL)isOpaque {return YES;}
- (BOOL)acceptsFirstMouse:(NSEvent*)e {return YES;}
- (void)layout {
    [super layout];
    panel.frame={0,0,NSWidth(self.bounds),NSHeight(self.bounds)*height/totalHeight};
}
- (void)setZoom:(double)z {
    [self.window setContentSize:{width*z,totalHeight*z}];
}
- (NSRect)scaled:(NSRect)r {
    double x=NSWidth(self.bounds)/width,y=NSHeight(self.bounds)/totalHeight;
    return {NSMinX(r)*x,(NSMinY(r)+height)*y,NSWidth(r)*x,NSHeight(r)*y};
}
- (Plan)plan {
    return {deck->clip,deck->key.sample,deck->params.read(),deck->tempo.load(),deck->key.follow,deck->params.bypass.load()};
}
- (Status)status {
    bool armed=false;
#if FD_HAS_KEY
    armed=deck->params.fields[Trigger].load()==2;
#endif
    return {deck->clip,deck->position(),name,keyName,deck->tempo.load(),hover,deck->params.bypass.load(),
        dropping,loading,saving,saved,armed};
}
- (void)update { [self setNeedsDisplayInRect:[self scaled:{0,0,width,stripHeight}]]; }
- (void)drawRect:(NSRect)dirty {
    CGContextSaveGState(context());
    CGContextScaleCTM(context(),NSWidth(self.bounds)/width,NSHeight(self.bounds)/totalHeight);
    CGContextTranslateCTM(context(),0,height);
    paintTransport([self status]);
    CGContextRestoreGState(context());
}
- (void)refresh {
    if (stopped) return;
    auto current=deck->position();
    bool update=current.frame!=previous.frame || current.playing!=previous.playing;
    previous=current;
    if (current.playing) idleTicks=0;
    else if (++idleTicks==17 && engine.isRunning && !engine.isInManualRenderingMode) [engine pause];
    if (saved && NSProcessInfo.processInfo.systemUptime>savedUntil) {saved=false; update=true;}
    if (update) [self update];
}
- (BOOL)startDevice {
    idleTicks=0;
    if (engine.isRunning) return YES;
    NSError* error=nil;
    @try {
        if (!engine) engine=makeEngine(deck);
        [engine prepare];
        if ([engine startAndReturnError:&error]) return YES;
    } @catch (NSException* exception) {
        error=[NSError errorWithDomain:@"local.iteration.echorelay.output" code:1 userInfo:
            @{NSLocalizedDescriptionKey:exception.reason?exception.reason:@"No stereo output is available."}];
    }
    engine=nil; showError(self.window,@"Couldn’t start audio",error); return NO;
}
- (void)toggle:(id)sender {
    if (deck->position().playing && engine.isRunning) deck->command(Playback::pause);
    else if ([self startDevice]) deck->command(Playback::play);
}
- (void)stop:(id)sender {
    deck->command(Playback::stop);
    if (!engine.isRunning) deck->render(nullptr,nullptr,0);
    [self update];
}
- (void)seek:(double)x {
    deck->command(Playback::seek,std::size_t(clamp01(x)*deck->clip->frames.size()));
    if (!engine.isRunning) deck->render(nullptr,nullptr,0);
    [self update];
}

- (void)import:(NSURL*)url demo:(int)index asKey:(BOOL)side {
    if (!url || stopped) return;
    auto request=++ticket;
    loading=true; [self update];
    __weak FDPlayer* weak=self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        @autoreleasepool {
            NSError* error=nil;
            auto audio=openClip(url,index>=0?tempos[index]:0,&error);
            dispatch_async(dispatch_get_main_queue(),^{
                FDPlayer* obj=weak;
                if (!obj || obj->stopped || obj->ticket!=request) return;
                obj->loading=false; [obj update];
                if (!audio) {showError(obj.window,@"Couldn’t load audio",error); return;}
                auto next=[obj plan];
                auto old=obj->deck->position();
                auto* label=index>=0?titleFor(index):url.URLByDeletingPathExtension.lastPathComponent;
                if (side) {
                    next.key=audio; next.follow=index==3;
#if FD_HAS_KEY
                    next.values[Trigger]=2;
#endif
                } else { next.audio=audio; next.bpm=audio->tempo; }
                std::shared_ptr<Playback> player;
                try { player=std::make_shared<Playback>(next); }
                catch (...) { showError(obj.window,@"Couldn’t allocate audio buffers",nil); return; }
                [obj->engine stop]; obj->engine=nil;
                obj->deck=std::move(player);
                if (side) {
                    obj->keyURL=url; obj->keyName=label;
                    obj->deck->command(Playback::seek,old.frame);
                    obj->deck->render(nullptr,nullptr,0);
                } else { obj->sourceURL=url; obj->name=label; obj->demoIndex=index; }
                if (old.playing) [obj toggle:nil];
                [obj->panel refresh]; [obj update];
            });
        }
    });
}
- (void)loadURL:(NSURL*)url { [self import:url demo:-1 asKey:NO]; }
- (void)chooseFile:(BOOL)side {
    auto dlg=[NSOpenPanel openPanel]; dlg.allowedContentTypes=@[UTTypeAudio];
    dlg.title=side?@"Choose a sidechain source":@"Choose audio";
    dlg.allowsMultipleSelection=NO;
    if ([dlg runModal]==NSModalResponseOK) [self import:dlg.URL demo:-1 asKey:side];
}
- (void)open:(id)sender { [self chooseFile:NO]; }
- (void)demo:(NSMenuItem*)item {
    if (item.tag>=0 && item.tag<3) [self import:resource(int(item.tag)) demo:int(item.tag) asKey:NO];
}
- (void)pickKey:(NSMenuItem*)item {
#if FD_HAS_KEY
    if (item.tag==2) [self chooseFile:YES];
    else if (item.tag==1) [self import:resource(3) demo:3 asKey:YES];
    else {
        deck->params.set(Trigger,item.tag==0?0:2);
        [panel refresh]; [self update];
    }
#endif
}
- (void)chooser:(BOOL)side {
    auto* menu=[[NSMenu alloc] initWithTitle:side?@"Choose sidechain":@"Open loop"];
    if (side) {
        menuEntry(menu,@"Clock trigger",self,@selector(pickKey:),0);
        menuEntry(menu,@"Activate current key",self,@selector(pickKey:),3);
        menuEntry(menu,@"Studio kick at session tempo",self,@selector(pickKey:),1,deck->key.follow);
        menuEntry(menu,@"Load sidechain file…",self,@selector(pickKey:),2);
    } else {
        for (int i=0;i<3;++i) menuEntry(menu,titleFor(i),self,@selector(demo:),i,i==demoIndex);
        [menu addItem:NSMenuItem.separatorItem];
        menuEntry(menu,@"Open audio…",self,@selector(open:));
    }
    auto zone=[self scaled:zones[side?Extra:Choose]];
    [menu popUpMenuPositioningItem:nil atLocation:{NSMinX(zone),NSMaxY(zone)} inView:self];
}
- (void)extra:(id)sender {
    if constexpr (hasKey) [self chooser:YES]; else [panel bypassEffect:nil];
}
- (void)editTempo:(id)sender {
    auto* dialog=[NSAlert new];
    dialog.messageText=@"Session tempo";
    dialog.informativeText=@"Enter 20 to 400 BPM. The source keeps its original speed.";
    auto* field=[[NSTextField alloc] initWithFrame:{0,0,220,25}];
    field.stringValue=[NSString stringWithFormat:@"%g",deck->tempo.load()];
    dialog.accessoryView=field;
    [dialog addButtonWithTitle:@"Set tempo"]; [dialog addButtonWithTitle:@"Cancel"];
    dialog.window.initialFirstResponder=field;
    if ([dialog runModal]==NSAlertFirstButtonReturn) {
        double n=[field.stringValue stringByReplacingOccurrencesOfString:@"," withString:@"."].doubleValue;
        if (std::isfinite(n) && n>=20 && n<=400) {deck->tempo=n; [self update];}
    }
}
- (void)save:(id)sender {
    if (saving || loading) return;
    auto* dlg=[NSSavePanel savePanel];
    dlg.allowedContentTypes=@[UTTypeWAV]; dlg.canCreateDirectories=YES;
    auto* base=sourceURL.URLByDeletingPathExtension.lastPathComponent;
    dlg.nameFieldStringValue=[NSString stringWithFormat:@"%@ - Echo Relay.wav",base];
    NSPopUpButton* tail=nil;
    if constexpr (tailSeconds>0) {
        tail=[[NSPopUpButton alloc] initWithFrame:NSMakeRect(0,0,218,27) pullsDown:NO];
        [tail addItemsWithTitles:@[@"Source length",@"Add 1 second of tail",@"Add 3 seconds of tail",
            @"Add 6 seconds of tail",@"Add 12 seconds of tail",@"Add 30 seconds of tail",
            @"Add 60 seconds of tail",@"Add 90 seconds of tail"]];
        [tail selectItemAtIndex:tailSeconds>=1?3:0]; dlg.accessoryView=tail;
    }
    if ([dlg runModal]!=NSModalResponseOK) return;
    auto* url=dlg.URL;
    if (sameFile(sourceURL,url)||sameFile(keyURL,url)) {
        showError(self.window,@"Choose a new filename to keep the original audio.",nil); return;
    }
    auto p=[self plan];
    constexpr int extra[]{0,1,3,6,12,30,60,90};
    p.extraSeconds=extra[std::clamp(int(tail.indexOfSelectedItem),0,7)];
    p.tail=p.extraSeconds>0;
    saving=true; [self update];
    __weak FDPlayer* weak=self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        @autoreleasepool {
            NSError* err=nil;
            bool ok=exportPlan(p,url,&err);
            dispatch_async(dispatch_get_main_queue(),^{
                FDPlayer* obj=weak;
                if (!obj || obj->stopped) return;
                obj->saving=false; obj->saved=ok;
                obj->savedUntil=NSProcessInfo.processInfo.systemUptime+2;
                [obj update];
                if (!ok) showError(obj.window,@"Couldn’t write the WAV",err);
            });
        }
    });
}
- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)info {
    dropping=[info.draggingPasteboard canReadObjectForClasses:@[NSURL.class]
        options:@{NSPasteboardURLReadingFileURLsOnlyKey:@YES}];
    [self update];
    return dropping?NSDragOperationCopy:NSDragOperationNone;
}
- (void)draggingExited:(id<NSDraggingInfo>)info { dropping=false; [self update]; }
- (BOOL)performDragOperation:(id<NSDraggingInfo>)info {
    NSURL* url=[info.draggingPasteboard readObjectsForClasses:@[NSURL.class]
        options:@{NSPasteboardURLReadingFileURLsOnlyKey:@YES}].firstObject;
    dropping=false; [self update]; if (!url) return NO;
    auto p=[self convertPoint:info.draggingLocation fromView:nil];
    [self import:url demo:-1 asKey:hasKey && NSPointInRect(p,[self scaled:zones[Extra]])];
    return YES;
}
- (NSPoint)point:(NSEvent*)e {
    auto p=[self convertPoint:e.locationInWindow fromView:nil];
    return {p.x*width/NSWidth(self.bounds),p.y*totalHeight/NSHeight(self.bounds)-height};
}
- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (tracking) [self removeTrackingArea:tracking];
    tracking=[[NSTrackingArea alloc] initWithRect:[self scaled:{0,0,width,stripHeight}]
        options:NSTrackingMouseEnteredAndExited|NSTrackingMouseMoved|NSTrackingActiveInActiveApp owner:self userInfo:nil];
    [self addTrackingArea:tracking]; [self removeAllToolTips];
    for (int i=0;i<int(zones.size());++i)
        [self addToolTipRect:[self scaled:zones[i]] owner:self userData:reinterpret_cast<void*>(intptr_t(i+1))];
}
- (NSString*)view:(NSView*)v stringForToolTip:(NSToolTipTag)tag point:(NSPoint)p userData:(void*)data {
    return help(int(reinterpret_cast<intptr_t>(data))-1);
}
- (void)resetCursorRects {
    [super resetCursorRects];
    for (auto r:zones) [self addCursorRect:[self scaled:r] cursor:NSCursor.pointingHandCursor];
}
- (void)mouseMoved:(NSEvent*)e { int i=zoneAt([self point:e]); if (hover!=i) {hover=i; [self update];} }
- (void)mouseEntered:(NSEvent*)e { [self mouseMoved:e]; }
- (void)mouseExited:(NSEvent*)e { hover=-1; [self update]; }
- (void)activate:(int)i {
    switch (i) {
        case Play: [self toggle:nil]; break;
        case Stop: [self stop:nil]; break;
        case Choose: [self chooser:NO]; break;
        case Load: [self open:nil]; break;
        case Tempo: [self editTempo:nil]; break;
        case Extra: [self extra:nil]; break;
        case Save: [self save:nil]; break;
    }
}
- (void)scrubAt:(NSEvent*)e {
    auto p=[self point:e]; auto r=zones[Wave];
    double x=(p.x-NSMinX(r))/NSWidth(r);
    double beats=deck->clip->frames.size()*deck->tempo.load()/(60*deck->clip->sampleRate);
    if (e.modifierFlags&NSEventModifierFlagShift) x=std::round(x*beats)/beats;
    [self seek:x];
}
- (void)mouseDown:(NSEvent*)e {
    [self.window makeFirstResponder:panel];
    int i=zoneAt([self point:e]); scrub=i==Wave;
    if (scrub) [self scrubAt:e]; else [self activate:i];
}
- (void)mouseDragged:(NSEvent*)e {if (scrub) [self scrubAt:e];}
- (void)mouseUp:(NSEvent*)e {scrub=false;}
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
    [self seek:.5];
    if (!step() || deck->position().playing || deck->position().frame!=deck->clip->frames.size()/2) return NO;
    [self toggle:nil];
    for (int i=0;i<60;++i) if (!step()) return NO;
    [panel refresh];
    [self layoutSubtreeIfNeeded];
    auto* shot=render(self.bounds.size,1,^{
        [self displayRectIgnoringOpacity:self.bounds inContext:NSGraphicsContext.currentContext];
    });
    savePNG(shot,[folder stringByAppendingPathComponent:@"Standalone.png"]);
    [panel applyFactory:5];
    [panel bypassEffect:nil];
    if (!step() || !deck->params.bypass.load()) return NO;
    [panel bypassEffect:nil];
    [self stop:nil];
    if (!step() || deck->position().frame || deck->position().playing) return NO;
    [engine stop]; engine=nil;
    return power>1;
}
@end
