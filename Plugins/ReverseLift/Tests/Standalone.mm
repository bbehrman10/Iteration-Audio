#import "Art.h"
#import "AudioFiles.h"
#import <AVFAudio/AVFAudio.h>
#include <cassert>
using namespace fd;
using namespace fd::ui;
AVAudioEngine* playerEngine(std::shared_ptr<Recorder> io);
int smoke(NSString* dir) {
    auto io=std::make_shared<Recorder>();
    io->prepare(48000);
    Bridge b;
    Controls params;
    b.read=[&]{return Snapshot{params.read(),params.bypass.load(),{}};};
    b.write=[&](int i,float f){params.set(i,f);};
    b.recorder=io;
    auto* panel=[[FDPanel alloc] initWithBridge:std::move(b)];
    auto* win=[[NSWindow alloc] initWithContentRect:{0,0,width,height}
        styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    win.releasedWhenClosed=NO; win.contentView=panel;
    [panel loadSound:[NSBundle.mainBundle URLForResource:@"Keys" withExtension:@"wav"]];
    double deadline=NSProcessInfo.processInfo.systemUptime+10;
    while (![panel renderReady] && NSProcessInfo.processInfo.systemUptime<deadline) {
        [panel refresh]; [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.008]];
    }
    assert([panel renderReady]);
    auto result=[panel rendered]; assert(result.swell->frames.size()==96000);
    NSError* error=nil;
    auto* engine=playerEngine(io);
    auto* fmt=[[AVAudioFormat alloc] initStandardFormatWithSampleRate:48000 channels:2];
    assert([engine enableManualRenderingMode:AVAudioEngineManualRenderingModeOffline format:fmt
        maximumFrameCount:512 error:&error]);
    assert([engine startAndReturnError:&error]);
    auto* buffer=[[AVAudioPCMBuffer alloc] initWithPCMFormat:fmt frameCapacity:512];
    [panel playBoth:nil];
    double energy=0;
    for (int i=0;i<275;++i) {
        assert([engine renderOffline:512 toBuffer:buffer error:&error]==AVAudioEngineManualRenderingStatusSuccess);
        for (unsigned j=0;j<buffer.frameLength;++j) {
            float x=buffer.floatChannelData[0][j];
            assert(std::isfinite(x));
            energy+=x*x;
        }
    }
    assert(energy>1 && !io->busy());
    [engine stop]; [panel refresh];
    NSImage* shot=render({width,height},1,^{
        [panel displayRectIgnoringOpacity:panel.bounds inContext:NSGraphicsContext.currentContext];
    });
    savePNG(shot,[dir stringByAppendingPathComponent:@"Standalone.png"]);
    [panel disconnect]; [win close];
    puts("Reverse Lift app • file decoding, offline render, preview audio and screenshot passed");
    return 0;
}
