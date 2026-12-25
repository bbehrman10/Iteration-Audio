#import "Deck.h"
#include <cstdio>

using namespace warp::demo;
using namespace warp::ui;

namespace {
void click(NSView* view, NSPoint pt,NSEventModifierFlags flags=0) {
    auto mouse=[&](NSEventType type) {
        return [NSEvent mouseEventWithType:type location:[view convertPoint:pt toView:nil] modifierFlags:flags
            timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:view.window.windowNumber context:nil
            eventNumber:1 clickCount:1 pressure:1];
    };
    [view mouseDown:mouse(NSEventTypeLeftMouseDown)];
    [view mouseUp:mouse(NSEventTypeLeftMouseUp)];
}
bool gestures(BBWarp12Station* station) {
    auto failed=[](int line) { fprintf(stderr,"Gesture test failed on line %d\n",line); return false; };
    auto* panel=station.panel;
    auto* win=station.window;
    if (![win makeFirstResponder:panel]) return failed(__LINE__);
    auto press=[&](unsigned short code, NSEventModifierFlags mods=0) {
        [panel keyDown:[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint
            modifierFlags:mods timestamp:NSProcessInfo.processInfo.systemUptime
            windowNumber:win.windowNumber context:nil characters:@"" charactersIgnoringModifiers:@""
            isARepeat:NO keyCode:code]];
    };
    press(123);
    if ([station plan].preset.program!=11) return failed(__LINE__);
    press(124); press(126); press(126,NSEventModifierFlagShift);
    if (std::abs([station plan].preset.amount-.011)>.00001 || [station plan].preset.program) return failed(__LINE__);
    press(125);
    if (std::abs([station plan].preset.amount-.001)>.00001) return failed(__LINE__);
    click(panel,{NSMidX(readout),NSMidY(readout)});
    auto* field=(NSTextField*)panel.subviews.lastObject;
    if (![field isKindOfClass:NSTextField.class] || !field.currentEditor) {
        NSLog(@"Panel %@, editor %@, first responder %@",NSStringFromRect(panel.bounds),field,win.firstResponder);
        return failed(__LINE__);
    }
    field.currentEditor.string=@"72,5%";
    [win makeFirstResponder:panel];
    if (panel.subviews.count || std::abs([station plan].preset.amount-.725)>.00001) return failed(__LINE__);
    press(53);
    if ([station plan].preset.amount!=0) return failed(__LINE__);
    click(station,{NSMidX(wave),height+NSMidY(wave)});
    if ([station status].start!=.5 || [station status].progress!=.5) return failed(__LINE__);
    auto* controls=station.accessibilityChildren;
    if (controls.count!=10 || ![controls[5] accessibilityPerformIncrement]) return failed(__LINE__);
    if (std::abs([station status].start-.5625)>.00001) return failed(__LINE__);
    click(station,{NSMidX(wave)+14,height+NSMidY(wave)},NSEventModifierFlagShift);
    if ([station status].start!=.5) return failed(__LINE__);
    if (![controls[2] accessibilityPerformPress] || [station status].start!=0) return failed(__LINE__);
    for (int i=0;i<6;++i) press(124);
    [panel mouseExited:[NSEvent new]];
    return [station plan].preset.program==6;
}
bool waitForClip(BBWarp12Station* view) {
    auto* limit=[NSDate dateWithTimeIntervalSinceNow:10];
    while ([view status].loading && limit.timeIntervalSinceNow>0) {
        @autoreleasepool {
            [NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:.02]];
        }
    }
    return ![view status].loading;
}
NSTextField* findInput(NSView* view) {
    if ([view isKindOfClass:NSTextField.class] && [(NSTextField*)view isEditable]) return (NSTextField*)view;
    for (NSView* v in view.subviews) if (auto* child=findInput(v)) return child;
    return nil;
}
bool timing(BBWarp12Station* view,NSString* dir) {
    double v=0;
    if (!parseTime(@"1:30,250",v) || v!=90.25 || parseTime(@"0:68",v) ||
        parseTime(@"125a",v) || parseTime(@"-8",v)) return false;
    auto* bars=[NSMenuItem new]; bars.tag=2;
    [view chooseLength:bars];
    [view dropTime:nil];
    auto* sheet=view.window.attachedSheet;
    auto* field=findInput(sheet.contentView);
    if (!field) return false;
    field.stringValue=@"0:05.500";
    if (field.currentEditor) field.currentEditor.string=field.stringValue;
    [view.window endSheet:sheet returnCode:NSAlertFirstButtonReturn];
    auto* limit=[NSDate dateWithTimeIntervalSinceNow:2];
    while ([view plan].cue==0 && limit.timeIntervalSinceNow>0) {
        [NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:.02]];
    }
    auto plan=[view plan];
    if (plan.cue!=84000 || plan.riseFrames()!=180000 || !plan.fits()) return false;
    plan.kind=Plan::wholeFile;
    auto url=[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:@"Whole.wav"]];
    NSError* err=nil;
    if (!exportPlan(plan,url,&err)) return false;
    auto rendered=openClip(url,128,&err);
    if (!rendered || rendered->frames.size()!=plan.length()) return false;
    double difference=0;
    for (size_t i=0;i<plan.length();++i) {
        auto a=rendered->frames[i],b=plan.audio->frames[i];
        if (i<84000 || i>=264000) {
            if (a.l!=b.l || a.r!=b.r) return false;
        } else difference+=(a-b).power();
    }
    auto* original=[NSMenuItem new]; original.tag=4;
    [view chooseLength:original]; [view stop:nil];
    return difference>10;
}
}

int smoke(NSString* dir) {
    NSError* e=nil;
    auto* bundle=NSBundle.mainBundle;
    auto sky=loadSky(bundle);
    auto audio=openClip([bundle URLForResource:@"Orbit" withExtension:@"wav"],0,&e);
    auto b=openClip([bundle URLForResource:@"Relay" withExtension:@"wav"],0,&e);
    if (!audio || !b || audio->tempo!=128 || b->tempo!=174 || !sky) {
        NSLog(@"Resources or tempo detection failed %@",e); return 1;
    }
    auto* view=[[BBWarp12Station alloc] initWithClip:audio sky:sky];
    auto* w=[[NSWindow alloc] initWithContentRect:view.bounds styleMask:NSWindowStyleMaskTitled
            backing:NSBackingStoreBuffered defer:NO];
    w.contentView=view; w.releasedWhenClosed=NO;
    [view layoutSubtreeIfNeeded]; [w makeKeyWindow];
    auto* img=render({width,totalHeight},1,^{
        [view displayRectIgnoringOpacity:view.bounds inContext:NSGraphicsContext.currentContext];
    });
    savePNG(img,[dir stringByAppendingPathComponent:@"Standalone.png"]);
    if (!gestures(view)) { NSLog(@"Editor or cue gesture failed"); return 6; }
    BOOL valid=[view checkAudio:&e inFolder:dir];
    if (!valid) { NSLog(@"Audio graph test failed %@",e); return 2; }
    if (!timing(view,dir)) { NSLog(@"Drop time or whole-file export failed"); return 10; }
    auto plan=[view plan]; plan.preset.program=6; plan.bars=4;
    auto* testURL=[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:@"Auto.wav"]];
    if (!exportPlan(plan,testURL,&e)) { NSLog(@"WAV export failed %@",e); return 3; }
    auto rendered=openClip(testURL,128,&e);
    if (!rendered || rendered->frames.size()!=plan.length()) return 4;
    for (size_t i=plan.barFrames(4);i<plan.length();++i) {
        auto a=rendered->frames[i], dry=audio->frames[i%audio->frames.size()];
        if (a.l!=dry.l || a.r!=dry.r) return 5;
    }
    auto* demo=[NSMenuItem new];
    demo.tag=1; [view demo:demo];
    if (!waitForClip(view) || [view plan].bars!=8 || [view plan].bpm!=174 ||
        [view plan].audio->frames.size()!=b->frames.size()) return 7;
    [view loadURL:testURL];
    if (!waitForClip(view) || [view plan].audio->frames.size()!=rendered->frames.size()) return 8;
    [view.panel refresh];
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.78]];
    [view.panel refresh]; view.panel.needsDisplay=NO;
    for (int i=0;i<12;++i) [view.panel refresh];
    if (view.panel.needsDisplay) { NSLog(@"Idle view is still repainting"); return 9; }
    [view shutdown]; [w close];
    puts("Standalone • keys, numeric input, cue, accessibility, import, tempo, play, pause, early and timed drops, idle window and WAV passed");
    return 0;
}
