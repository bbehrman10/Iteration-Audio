#pragma once
#import <AppKit/AppKit.h>
#include "Processor.h"
#include <functional>

// Different Objective-C runtime names allow both plug-in formats to be
// instantiated together in one process without colliding.
#if defined(W12_VST)
#define W12Panel BBWarp12VSTPanel
#define W12Accessible BBWarp12VSTAccessible
#elif defined(W12_AU)
#define W12Panel BBWarp12AUPanel
#define W12Accessible BBWarp12AUAccessible
#else
#define W12Panel BBWarp12Panel
#define W12Accessible BBWarp12Accessible
#endif

namespace warp::ui {
constexpr int width = 960, height = 584;
struct Snapshot {
    Settings values;
    Display meters;
};
struct Bridge {
    std::function<Snapshot()> read;
    std::function<void(Parameter)> begin;
    std::function<void(Parameter,double)> set; // normalized for every parameter
    std::function<void(Parameter)> end;
    std::function<void(double)> resize;
};
int parameterAtPoint(NSPoint point,NSSize size) noexcept;
NSImage* loadSky(NSBundle* bundle);
} // namespace warp::ui

@interface W12Panel : NSView
- (instancetype)initWithBridge:(warp::ui::Bridge)bridge sky:(NSImage*)sky;
- (void)disconnect;
- (void)refresh;
- (void)toggleMotion:(id)sender;
- (void)resetBuild:(id)sender;
- (void)nextMode:(id)sender;
- (void)previousMode:(id)sender;
- (void)toggleBypass:(id)sender;
@end
