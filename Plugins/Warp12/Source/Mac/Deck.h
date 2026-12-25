#pragma once
#import "Art.h"
#import "AudioFiles.h"

namespace warp::demo {
constexpr int deckHeight=90;
constexpr int totalHeight=ui::height+deckHeight;
constexpr NSRect playButton{27,22,48,46};
constexpr NSRect stopButton{79,22,42,46};
constexpr NSRect clipBox{138,14,326,62};
constexpr NSRect picker{140,14,278,30};
constexpr NSRect openButton{423,16,39,28};
constexpr NSRect wave{151,45,300,23};
constexpr NSRect speedBox{476,22,80,46};
constexpr NSRect lengthBox{575,22,85,46};
constexpr NSRect runButton{663,22,142,46};
constexpr NSRect exportButton{820,22,112,46};
struct Transport {
    Position position;
    double bpm=128;
    int bars=4;
    double start=0,progress=0;
    int hover=-1;
    bool loading=false,saving=false,dragActive=false,saved=false;
    NSString* name=nil;
    Audio clip;
    double drop=0;
};
void paintTransport(const Transport& s);
NSString* clockTime(double seconds);
bool parseTime(NSString* text,double& seconds);
}

@interface BBWarp12Station : NSView<NSDraggingDestination>
- (instancetype)initWithClip:(warp::demo::Audio)audio sky:(NSImage*)sky;
@property(readonly) W12Panel* panel;
- (void)open:(id)sender;
- (void)loadURL:(NSURL*)url;
- (void)demo:(id)sender;
- (void)toggle:(id)sender;
- (void)stop:(id)sender;
- (void)build:(id)sender;
- (void)cueTime:(id)sender;
- (void)dropTime:(id)sender;
- (void)chooseLength:(NSMenuItem*)sender;
- (void)save:(id)sender;
- (void)shutdown;
- (void)refresh;
- (warp::demo::Transport)status;
- (warp::demo::Plan)plan;
- (BOOL)checkAudio:(NSError**)error inFolder:(NSString*)folder;
@end
