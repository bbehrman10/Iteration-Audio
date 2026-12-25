#import "Deck.h"
#include <cstdio>
#include <cstring>

using namespace fd::demo;
using namespace fd::ui;

@interface FDDelegate : NSObject<NSApplicationDelegate,NSWindowDelegate>
@end

@implementation FDDelegate {
    NSWindow* window;
    FDPlayer* station;
    NSURL* pendingFile;
}
- (void)constructMenus {
    NSMenu* main=[NSMenu new];
    auto group=[main](NSString* title) {
        auto* item=[main addItemWithTitle:title action:nullptr keyEquivalent:@""];
        item.submenu=[[NSMenu alloc] initWithTitle:title]; return item.submenu;
    };
    auto add=[](NSMenu* menu,NSString* name,SEL action,NSString* key,id target) {
        NSMenuItem* it=[menu addItemWithTitle:name action:action keyEquivalent:key];
        it.target=target; return it;
    };
    auto* app=group(@"Curve Pilot");
    add(app,@"About Curve Pilot",@selector(orderFrontStandardAboutPanel:),@"",NSApp);
    add(app,@"Hide Curve Pilot",@selector(hide:),@"h",NSApp);
    add(app,@"Quit Curve Pilot",@selector(terminate:),@"q",NSApp);
    auto* file=group(@"File");
    add(file,@"Open audio…",@selector(open:),@"o",station);
    add(file,@"Save WAV…",@selector(save:),@"e",station);
    [file addItem:NSMenuItem.separatorItem];
    add(file,@"Open preset…",@selector(loadPatch:),@"",station.panel);
    add(file,@"Save preset…",@selector(savePatch:),@"s",station.panel);
    add(file,@"Close",@selector(performClose:),@"w",window);
    auto* edit=group(@"Edit");
    add(edit,@"Cut",@selector(cut:),@"x",nil);
    add(edit,@"Copy",@selector(copy:),@"c",nil);
    add(edit,@"Paste",@selector(paste:),@"v",nil);
    add(edit,@"Select All",@selector(selectAll:),@"a",nil);
    auto* play=group(@"Playback");
    add(play,@"Play or pause",@selector(toggle:),@" ",station).keyEquivalentModifierMask=0;
    add(play,@"Stop",@selector(stop:),@".",station);
    add(play,fd::hasKey?@"Choose key…":@"Bypass",@selector(extra:),@"k",station);
    int demoIndex=0;
    for (NSString* demo in @[@"Keys  ·  Piano",@"Orbit  ·  House",@"Relay  ·  Drum & bass"])
        add(play,demo,@selector(demo:),@"",station).tag=demoIndex++;
    auto* view=group(@"View");
    add(view,@"Actual Size",@selector(actualSize:),@"0",self);
    add(view,@"Compare A / B",@selector(swapSlot:),@"b",station.panel);
    NSApp.mainMenu=main;
}
- (void)actualSize:(id)sender { [window setContentSize:NSMakeSize(width,totalHeight)]; }
- (void)applicationDidFinishLaunching:(NSNotification*)note {
    NSError* error=nil;
    Audio clip=openClip([NSBundle.mainBundle URLForResource:@"Keys" withExtension:@"wav"],120,&error);
    Audio key;
    if constexpr (fd::hasKey) key=openClip([NSBundle.mainBundle URLForResource:@"Kick" withExtension:@"wav"],120,&error);
    if (!clip || (fd::hasKey && !key)) {
        auto* alert=[NSAlert new]; alert.messageText=@"Curve Pilot couldn't load its resources.";
        alert.informativeText=error?error.localizedDescription:@"Rebuild the app with its bundled WAVs.";
        [alert runModal]; [NSApp terminate:nil]; return;
    }
    station=[[FDPlayer alloc] initWithClip:clip key:key];
    NSRect visible=NSScreen.mainScreen.visibleFrame;
    double ratio=std::min({1.,(visible.size.width-50)/width,(visible.size.height-65)/totalHeight});
    window=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,width*ratio,totalHeight*ratio)
        styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable|NSWindowStyleMaskResizable
        backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed=NO;
    window.title=@"Curve Pilot";
    window.backgroundColor=ink(0x192237);
    window.delegate=self;
    window.contentView=station;
    window.contentMinSize=NSMakeSize(width*.65,totalHeight*.65);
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
        __attribute__((objc_precise_lifetime)) FDDelegate* delegate=[[FDDelegate alloc] init];
        app.delegate=delegate;
        [app run];
        (void)delegate;
    }
}
