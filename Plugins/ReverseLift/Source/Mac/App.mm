#import "Art.h"
#import "AudioFiles.h"
#import <AVFAudio/AVFAudio.h>
using namespace fd;
using namespace fd::ui;

AVAudioEngine* playerEngine(std::shared_ptr<Recorder> io) {
    auto engine=[AVAudioEngine new];
    auto fmt=[[AVAudioFormat alloc] initStandardFormatWithSampleRate:48000 channels:2];
    auto node=[[AVAudioSourceNode alloc] initWithFormat:fmt renderBlock:
        ^OSStatus(BOOL* silence,const AudioTimeStamp*,AVAudioFrameCount count,AudioBufferList* out) {
            if (out->mNumberBuffers!=2) return kAudioUnitErr_FormatNotSupported;
            auto l=static_cast<float*>(out->mBuffers[0].mData);
            auto r=static_cast<float*>(out->mBuffers[1].mData);
            if (!l || !r) return kAudio_ParamError;
            bool empty=true;
            for (unsigned i=0;i<count;++i) {
                Frame f{};
                if (io->tick({},f,false)) empty=false;
                l[i]=std::clamp(f.l,-1.f,1.f); r[i]=std::clamp(f.r,-1.f,1.f);
            }
            if (silence) *silence=empty;
            return noErr;
        }];
    [engine attachNode:node];
    [engine connect:node to:engine.mainMixerNode format:fmt];
    return engine;
}
@interface FDDelegate : NSObject<NSApplicationDelegate,NSWindowDelegate>
@end
@implementation FDDelegate {
    Controls params;
    std::shared_ptr<Recorder> recorder;
    AVAudioEngine* audio;
    NSWindow* window;
    FDPanel* panel;
    NSTimer* suspend;
    NSURL* pending;
}
- (BOOL)start {
    if (audio.isRunning) return YES;
    @try {
        if (!audio) audio=playerEngine(recorder);
        NSError* err=nil;
        [audio prepare];
        if ([audio startAndReturnError:&err]) return YES;
        if (err) [window presentError:err];
    } @catch (NSException* e) { NSLog(@"%@",e.reason); }
    audio=nil;
    return NO;
}
- (void)setZoom:(double)scale { [window setContentSize:{width*scale,height*scale}]; }
- (void)actualSize:(id)sender { [self setZoom:1]; }
- (void)menu {
    NSMenu* main=[NSMenu new];
    auto group=[main](NSString* title) {
        auto* item=[main addItemWithTitle:title action:nullptr keyEquivalent:@""];
        item.submenu=[[NSMenu alloc] initWithTitle:title]; return item.submenu;
    };
    auto add=[](NSMenu* menu,NSString* name,SEL action,NSString* key,id target) {
        NSMenuItem* it=[menu addItemWithTitle:name action:action keyEquivalent:key];
        it.target=target; return it;
    };
    auto* app=group(@"Reverse Lift");
    add(app,@"About Reverse Lift",@selector(orderFrontStandardAboutPanel:),@"",NSApp);
    add(app,@"Hide Reverse Lift",@selector(hide:),@"h",NSApp);
    add(app,@"Quit Reverse Lift",@selector(terminate:),@"q",NSApp);
    auto* file=group(@"File");
    add(file,@"Open audio…",@selector(openSound:),@"o",panel);
    add(file,@"Save WAV…",@selector(saveSound:),@"e",panel);
    [file addItem:NSMenuItem.separatorItem];
    add(file,@"Open preset…",@selector(loadPatch:),@"",panel);
    add(file,@"Save preset…",@selector(savePatch:),@"s",panel);
    add(file,@"Close",@selector(performClose:),@"w",window);
    auto* edit=group(@"Edit");
    add(edit,@"Cut",@selector(cut:),@"x",nil);
    add(edit,@"Copy",@selector(copy:),@"c",nil);
    add(edit,@"Paste",@selector(paste:),@"v",nil);
    add(edit,@"Select All",@selector(selectAll:),@"a",nil);
    auto* play=group(@"Preview");
    add(play,@"Swell and source",@selector(playBoth:),@" ",panel).keyEquivalentModifierMask=0;
    add(play,@"Swell only",@selector(playWet:),@"r",panel);
    add(play,@"Stop",@selector(stopPreview:),@".",panel);
    auto* view=group(@"View");
    add(view,@"Actual Size",@selector(actualSize:),@"0",self);
    add(view,@"Compare A / B",@selector(swapSlot:),@"b",panel);
    NSApp.mainMenu=main;
}
- (void)applicationDidFinishLaunching:(NSNotification*)note {
    recorder=std::make_shared<Recorder>(); recorder->prepare(48000);
    __weak FDDelegate* weak=self;
    Bridge bridge;
    bridge.recorder=recorder;
    bridge.read=[weak]() -> Snapshot {
        FDDelegate* obj=weak; if (!obj) return {};
        return {obj->params.read(),obj->params.bypass.load(),{}};
    };
    bridge.write=[weak](int i,float v) {
        FDDelegate* obj=weak; if (!obj) return;
        obj->params.set(i,v);
        if (i==N && v>=.5) [obj->panel stopPreview:nil];
    };
    bridge.startAudio=[weak]{ return bool([weak start]); };
    bridge.resize=[weak](double z){ [weak setZoom:z]; };
    panel=[[FDPanel alloc] initWithBridge:std::move(bridge)];
    auto r=NSScreen.mainScreen.visibleFrame;
    double z=std::min({1.,(NSWidth(r)-40)/width,(NSHeight(r)-65)/height});
    window=[[NSWindow alloc] initWithContentRect:{0,0,width*z,height*z}
        styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable|NSWindowStyleMaskResizable
        backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed=NO;
    window.title=@"Reverse Lift";
    window.contentView=panel;
    window.contentMinSize={width*.65,height*.65}; window.contentMaxSize={width*1.8,height*1.8};
    window.contentAspectRatio={width,height};
    window.delegate=self;
    [window center]; [self menu];
    [window makeFirstResponder:panel];
    [window makeKeyAndOrderFront:nil]; [NSApp activateIgnoringOtherApps:YES];
    [panel loadSound:pending?pending:[NSBundle.mainBundle URLForResource:@"Keys" withExtension:@"wav"]];
    pending=nil;
    suspend=[NSTimer scheduledTimerWithTimeInterval:.65 repeats:YES block:^(NSTimer*){
        FDDelegate* obj=weak;
        if (obj && obj->audio.isRunning && !obj->recorder->busy()) [obj->audio pause];
    }];
}
- (void)application:(NSApplication*)app openURLs:(NSArray<NSURL*>*)urls {
    if (panel) [panel loadSound:urls.firstObject]; else pending=urls.firstObject;
}
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication*)app {return YES;}
- (void)applicationWillTerminate:(NSNotification*)note {
    [suspend invalidate]; [audio stop]; [panel disconnect];
}
@end
int smoke(NSString* dest);
int main(int argc,char** argv) {
    @autoreleasepool {
        auto app=[NSApplication sharedApplication];
        if (argc==3 && !strcmp(argv[1],"--smoke")) return smoke(@(argv[2]));
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];
        __attribute__((objc_precise_lifetime)) FDDelegate* delegate=[FDDelegate new];
        app.delegate=delegate;
        [app run]; (void)delegate;
    }
}
