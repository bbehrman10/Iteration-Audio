#pragma once
#import "Art.h"
#import "AudioFiles.h"
namespace fd::ui {
constexpr double stripHeight=84,totalHeight=height+stripHeight;
enum TransportControl { Play,Stop,Choose,Load,Wave,Tempo,Extra,Save };
constexpr std::array<NSRect,8> zones{{
    {23,16,50,51},{79,16,43,51},{146,14,356,23},{504,13,40,26},
    {147,39,393,28},{565,16,94,51},{675,16,172,51},{863,16,151,51}
}};
struct Status {
    fd::demo::Audio audio;
    fd::demo::Playhead at;
    __strong NSString* name=nil;
    __strong NSString* key=nil;
    double bpm=120;
    int hover=-1;
    bool disabled=false,dropping=false,loading=false,exporting=false,saved=false,armed=false;
};
void paintTransport(const Status& status);
}
@interface FDPlayer : NSView
- (instancetype)initWithClip:(fd::demo::Audio)audio key:(fd::demo::Audio)key;
- (void)shutdown;
- (void)toggle:(id)sender;
- (void)stop:(id)sender;
- (void)open:(id)sender;
- (void)loadURL:(NSURL*)url;
- (void)save:(id)sender;
- (void)demo:(NSMenuItem*)item;
- (void)extra:(id)sender;
- (BOOL)checkAudio:(NSError**)error inFolder:(NSString*)folder;
- (fd::demo::Plan)plan;
@property(readonly) FDPanel* panel;
@end
