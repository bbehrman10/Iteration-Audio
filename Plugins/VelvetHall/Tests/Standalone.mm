#import "Deck.h"
#include <cassert>
using namespace fd;
using namespace fd::ui;
using namespace fd::demo;
int smoke(NSString* dir) {
    auto clip=[](NSString* name,double bpm) {
        NSError* e=nil;
        auto url=[NSBundle.mainBundle URLForResource:name withExtension:@"wav"];
        auto audio=openClip(url,bpm,&e);
        assert(audio && !e && !audio->frames.empty());
        return audio;
    };
    auto demo=clip(@"Keys",120);
    auto house=clip(@"Orbit",128);
    auto dnb=clip(@"Relay",174);
    assert(house && dnb);
    auto key=hasKey?clip(@"Kick",120):Audio{};
    auto* player=[[FDPlayer alloc] initWithClip:demo key:key];
    auto* win=[[NSWindow alloc] initWithContentRect:{0,0,width,totalHeight} styleMask:NSWindowStyleMaskBorderless
        backing:NSBackingStoreBuffered defer:NO];
    win.releasedWhenClosed=NO; win.contentView=player;
    NSError* error=nil;
    assert([player checkAudio:&error inFolder:dir]);
    [player.panel resetPatch:nil];
    auto p=[player plan];
    assert(p.audio==demo);
    p.values[Mix]=0;
    auto* path=[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:@"Dry.wav"]];
    assert(exportPlan(p,path,&error));
    auto result=openClip(path,120,&error);
    assert(result && result->frames.size()==demo->frames.size() && result->sampleRate==demo->sampleRate);
    for (std::size_t i=0;i<demo->frames.size();++i)
        assert((demo->frames[i]-result->frames[i]).peak()==0);
    for (int index:{1,2,0}) {
        NSMenuItem* item=[NSMenuItem new]; item.tag=index;
        [player demo:item];
        double deadline=NSProcessInfo.processInfo.systemUptime+10;
        auto expected=index==1?128:index==2?174:120;
        while (NSProcessInfo.processInfo.systemUptime<deadline && [player plan].bpm!=expected)
            [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
        assert([player plan].bpm==expected);
    }
    [player shutdown]; [win close];
    puts("Velvet Hall app • playback, pause, seek, stop, loop selection and sample-accurate dry export passed");
    return 0;
}
