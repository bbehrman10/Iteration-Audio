#import "Deck.h"
#include <cstdio>
#include <cstring>

using namespace warp::demo;
using namespace warp::ui;

@interface BBWarp12Delegate : NSObject<NSApplicationDelegate,NSWindowDelegate>
@end

@implementation BBWarp12Delegate {
    NSWindow* window;
    BBWarp12Station* station;
    NSURL* pendingFile;
}
- (void)constructMenus {
    NSMenu* bar=[NSMenu new];
    auto sub=[&](NSString* label) {
        auto* item=[[NSMenuItem alloc] initWithTitle:label action:nil keyEquivalent:@""];
        [bar addItem:item];
        item.submenu=[[NSMenu alloc] initWithTitle:label];
        return item.submenu;
    };
    auto add=[](NSMenu* m,NSString* title, SEL method, NSString* key, id target) {
        auto* item=[m addItemWithTitle:title action:method keyEquivalent:key];
        item.target=target;
        return item;
    };
    NSMenu* app=sub(@"Warp 12");
    add(app,@"About Warp 12",@selector(orderFrontStandardAboutPanel:),@"",NSApp);
    [app addItem:NSMenuItem.separatorItem];
    add(app,@"Hide Warp 12",@selector(hide:),@"h",NSApp);
    add(app,@"Quit Warp 12",@selector(terminate:),@"q",NSApp);
    auto* file=sub(@"File");
    add(file,@"Open Audio…",@selector(open:),@"o",station);
    add(file,@"Export WAV…",@selector(save:),@"e",station);
    [file addItem:NSMenuItem.separatorItem];
    add(file,@"Orbit  ·  House  ·  128 BPM",@selector(demo:),@"1",station).tag=0;
    add(file,@"Relay  ·  Drum & Bass  ·  174 BPM",@selector(demo:),@"2",station).tag=1;
    [file addItem:NSMenuItem.separatorItem];
    add(file,@"Close",@selector(performClose:),@"w",window);
    auto* edit=sub(@"Edit");
    add(edit,@"Undo",@selector(undo:),@"z",nil);
    add(edit,@"Cut",@selector(cut:),@"x",nil);
    add(edit,@"Copy",@selector(copy:),@"c",nil);
    add(edit,@"Paste",@selector(paste:),@"v",nil);
    add(edit,@"Select All",@selector(selectAll:),@"a",nil);
    auto* play=sub(@"Playback");
    add(play,@"Play / Pause",@selector(toggle:),@" ",station).keyEquivalentModifierMask=0;
    add(play,@"Stop and Rewind",@selector(stop:),@"r",station);
    add(play,@"Auto Build / Drop",@selector(build:),@"b",station).keyEquivalentModifierMask=0;
    add(play,@"Set Build Start…",@selector(cueTime:),@"k",station);
    add(play,@"Set Drop Time…",@selector(dropTime:),@"d",station);
    [play addItem:NSMenuItem.separatorItem];
    add(play,@"Previous Mode",@selector(previousMode:),@"[",station.panel);
    add(play,@"Next Mode",@selector(nextMode:),@"]",station.panel);
    add(play,@"Bypass",@selector(toggleBypass:),@"b",station.panel);
    add(play,@"Reset Build",@selector(resetBuild:),@"0",station.panel);
    auto* view=sub(@"View");
    add(view,@"Toggle Starfield Motion",@selector(toggleMotion:),@"m",station.panel).keyEquivalentModifierMask=
        NSEventModifierFlagCommand|NSEventModifierFlagShift;
    add(view,@"Actual Size",@selector(actualSize:),@"=",self);
    add(view,@"Minimize",@selector(performMiniaturize:),@"m",window);
    auto* help=sub(@"Help");
    add(help,@"How to Use Warp 12",@selector(guide:),@"?",self);
    NSApp.mainMenu=bar;
}
- (void)guide:(id)sender {
    NSAlert* a=[NSAlert new];
    a.messageText=@"Make a build";
    a.informativeText=@"Press Space to hear the loop. Choose a mode and drag the dial up. Shift-drag for fine changes, click the number to type a value, or double-click the dial to return to dry.\n\nDrop audio here, check the tempo and choose a length. Click the waveform to set the start, Shift-click to snap to a bar, or press ⌘D to place the drop precisely. Press B for Auto Build and again for an early drop.\n\nExport saves a new stereo WAV. Choose Whole file to keep everything outside the build dry. In a DAW, automate Build up to the drop and back to 0%.";
    [a addButtonWithTitle:@"Done"];
    [a beginSheetModalForWindow:window completionHandler:nil];
}
- (void)actualSize:(id)sender { [window setContentSize:NSMakeSize(width,totalHeight)]; }
- (void)applicationDidFinishLaunching:(NSNotification*)note {
    NSError* error=nil;
    Audio clip=openClip([NSBundle.mainBundle URLForResource:@"Orbit" withExtension:@"wav"],128,&error);
    auto* sky=loadSky(NSBundle.mainBundle);
    if (!clip || !sky) {
        auto* alert=[NSAlert new]; alert.messageText=@"Warp 12 couldn't load its resources.";
        alert.informativeText=error?error.localizedDescription:@"Rebuild the app with its bundled artwork.";
        [alert runModal]; [NSApp terminate:nil]; return;
    }
    station=[[BBWarp12Station alloc] initWithClip:clip sky:sky];
    NSRect visible=NSScreen.mainScreen.visibleFrame;
    double ratio=std::min({1.,(visible.size.width-50)/width,(visible.size.height-65)/totalHeight});
    window=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,width*ratio,totalHeight*ratio)
        styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable|NSWindowStyleMaskResizable
        backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed=NO;
    window.title=@"Warp 12";
    window.backgroundColor=ink(0x192237);
    window.delegate=self;
    window.contentView=station;
    window.contentMinSize=NSMakeSize(640,totalHeight*2./3);
    window.contentMaxSize=NSMakeSize(width*1.8,totalHeight*1.8);
    window.contentAspectRatio=NSMakeSize(width,totalHeight);
    [window center];
    [self constructMenus];
    [window makeFirstResponder:station.panel];
    [window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
    if (pendingFile) { [station loadURL:pendingFile]; pendingFile=nil; }
}
- (void)application:(NSApplication*)app openURLs:(NSArray<NSURL*>*)urls {
    if (station) [station loadURL:urls.firstObject];
    else pendingFile=urls.firstObject;
}
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication*)app { return YES; }
- (void)applicationWillTerminate:(NSNotification*)note { [station shutdown]; }
@end

int smoke(NSString* dir);
int main(int argc,const char** argv) {
    @autoreleasepool {
        auto* app=[NSApplication sharedApplication];
        if (argc==3 && !std::strcmp(argv[1],"--smoke")) return smoke(@(argv[2]));
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];
        __attribute__((objc_precise_lifetime)) BBWarp12Delegate* delegate=[[BBWarp12Delegate alloc] init];
        app.delegate=delegate;
        [app run];
        (void)delegate;
    }
}
