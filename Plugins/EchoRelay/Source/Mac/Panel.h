#pragma once
#include "Engine.h"
#import <AppKit/AppKit.h>
#include <functional>

namespace fd::ui {
constexpr int width=1040, height=636;
struct Bridge {
    std::function<Snapshot()> read;
    std::function<std::shared_ptr<Printer>()> take;
    std::function<void(int)> begin,end;
    std::function<void(int,float)> write;
    std::function<void(double)> resize;
};
int parameterAt(NSPoint logical,int lane);
}
@interface FDPanel : NSView
- (instancetype)initWithBridge:(fd::ui::Bridge)bridge;
- (void)disconnect;
- (BOOL)writeTakeTo:(NSURL*)url error:(NSError**)error;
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
@property(readonly) int lane;
@end
