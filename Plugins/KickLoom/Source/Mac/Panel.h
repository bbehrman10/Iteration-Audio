#pragma once
#include "Engine.h"
#import <AppKit/AppKit.h>
#include <functional>

namespace fd::ui {
constexpr int width=1040, height=650;
struct Bridge {
    std::shared_ptr<Recorder> recorder;
    std::function<bool()> startAudio;
    std::function<void()> dirty;
    bool plugin=false;
    std::function<Snapshot()> read;
    std::function<void(int)> begin,end;
    std::function<void(int,float)> write;
    std::function<void(double)> resize;
};
int parameterAt(NSPoint logical,int lane);
}
@interface FDPanel : NSView
- (instancetype)initWithBridge:(fd::ui::Bridge)bridge;
- (void)disconnect;
- (void)refresh;
- (void)previous:(id)sender;
- (void)next:(id)sender;
- (void)bypassEffect:(id)sender;
- (void)swapSlot:(id)sender;
- (void)copySlot:(id)sender;
- (void)resetPatch:(id)sender;
- (void)toggleMotion:(id)sender;
- (void)applyFactory:(int)index;
- (void)loadPatch:(id)sender;
- (void)savePatch:(id)sender;
- (BOOL)writePatchTo:(NSURL*)url error:(NSError**)error;
- (BOOL)readPatchAt:(NSURL*)url error:(NSError**)error;
- (void)loadSound:(NSURL*)url;
- (void)openSound:(id)sender;
- (void)saveSound:(id)sender;
- (void)playBoth:(id)sender;
- (void)playWet:(id)sender;
- (void)toggleCapture:(id)sender;
- (void)stopPreview:(id)sender;
- (void)setAudio:(fd::Audio)audio named:(NSString*)name;
- (BOOL)renderReady;
- (NSURL*)writeDragFileIn:(NSURL*)folder error:(NSError**)error;
- (fd::Result)rendered;
@property(readonly) int lane;
@end
