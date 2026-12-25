// Local plug-in host. Loads the finished bundles without scanning any other
// plug-ins, creating an audio device, or modifying a session.
#import <AppKit/AppKit.h>
#import <AudioToolbox/AudioToolbox.h>

#include "public.sdk/source/vst/hosting/module.h"
#include "public.sdk/source/vst/hosting/parameterchanges.h"
#include "public.sdk/source/common/memorystream.h"
#include "pluginterfaces/base/funknown.h"
#include "pluginterfaces/gui/iplugview.h"
#include "pluginterfaces/vst/ivsteditcontroller.h"
#include "pluginterfaces/vst/ivstplugview.h"
#include "pluginterfaces/vst/ivstprocesscontext.h"
#include "pluginterfaces/vst/ivstaudioprocessor.h"
#include "Art.h"
#include "AudioFiles.h"
#include <cassert>
#include <cstdio>

using namespace fd;
using namespace fd::ui;
namespace {
NSWindow* makeWindow() {
    auto* window=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,width,height)
        styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed=NO;
    return window;
}
void click(NSView* view, NSPoint start, double drag=0, int clicks=1) {
    auto event=[&](NSEventType type,CGFloat y) {
        auto p=[view convertPoint:NSMakePoint(start.x,start.y+y) toView:nil];
        return [NSEvent mouseEventWithType:type location:p modifierFlags:0
            timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:view.window.windowNumber
            context:nil eventNumber:1 clickCount:clicks pressure:1];
    };
    [view mouseDown:event(NSEventTypeLeftMouseDown,0)];
    if (drag) [view mouseDragged:event(NSEventTypeLeftMouseDragged,drag)];
    [view mouseUp:event(NSEventTypeLeftMouseUp,drag)];
}
void capture(NSView* view,NSString* dest) {
    [view mouseExited:[NSEvent new]];
    [view displayIfNeeded];
    auto* img=render(view.bounds.size,1,^{
        [view displayRectIgnoringOpacity:view.bounds inContext:NSGraphicsContext.currentContext];
    });
    savePNG(img,dest);
}
bool ready(FDPanel* panel) {
    double deadline=NSProcessInfo.processInfo.systemUptime+10.;
    while (![panel renderReady] && NSProcessInfo.processInfo.systemUptime<deadline) {
        [panel refresh];
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.008]];
    }
    return [panel renderReady];
}

void verify(NSString* path,NSString* folder) {
    using namespace Steinberg;
    using namespace Steinberg::Vst;
    std::string error;
    auto module=VST3::Hosting::Module::create(path.fileSystemRepresentation,error);
    if (!module) {fprintf(stderr,"%s\n",error.c_str()); abort();}
    auto classes=module->getFactory().classInfos();
    assert(classes.size()==1 && classes[0].name()=="Kick Loom" && classes[0].vendor()=="Iteration");
    auto component=module->getFactory().createInstance<IComponent>(classes[0].ID());
    assert(component && component->initialize(nullptr)==kResultTrue);
    FUnknownPtr<IAudioProcessor> fx(component);
    FUnknownPtr<IEditController> editor(component);
    assert(fx && editor && editor->getParameterCount()==N+1 && fx->getLatencySamples()==0);
    SpeakerArrangement stereo=SpeakerArr::kStereo;
    assert(fx->setBusArrangements(&stereo,1,&stereo,1)==kResultTrue);
    constexpr int n=320;
    ProcessSetup setup{kRealtime,kSample32,n,48000};
    assert(fx->setupProcessing(setup)==kResultTrue);
    assert(component->setActive(true)==kResultTrue && fx->setProcessing(true)==kResultTrue);
    float l[n]{},r[n]{},a[n]{},b[n]{};
    float* inputs[]{l,r},*outputs[]{a,b};
    AudioBusBuffers in{},out{};
    in.numChannels=out.numChannels=2; in.channelBuffers32=inputs; out.channelBuffers32=outputs;
    ProcessContext ctx{}; ctx.sampleRate=48000; ctx.tempo=128;
    ctx.state=ProcessContext::kTempoValid|ProcessContext::kPlaying;
    ProcessData data; data.symbolicSampleSize=kSample32;
    data.numInputs=data.numOutputs=1; data.inputs=&in; data.outputs=&out;
    data.processContext=&ctx; data.numSamples=n;
    auto process=[&](bool dry) {
        assert(fx->process(data)==kResultOk);
        if (dry) for (int i=0;i<n;++i) assert(l[i]==a[i] && r[i]==b[i]);
    };
    auto* window=makeWindow();
    auto view=owned(editor->createView(ViewType::kEditor));
    assert(view && view->attached((__bridge void*)window.contentView,kPlatformTypeNSView)==kResultOk);
    FDPanel* panel=(FDPanel*)window.contentView.subviews.lastObject;
    assert(panel && panel.accessibilityChildren.count>19);
    process(true); [panel refresh];
    assert(ready(panel));
    capture(panel,[folder stringByAppendingPathComponent:@"Starter.png"]);
    click(panel,{580,112}); assert(panel.lane==1);
    click(panel,{615,194},28); assert(ready(panel));
    assert(std::abs(editor->getParamNormalized(point(1,4))-(257-222)/116.)<.0001);
    click(panel,{483,111}); assert(panel.lane==0);
    click(panel,{607,161},45); assert(ready(panel));
    assert(std::abs(editor->getParamNormalized(point(0,4))-(257-206)/116.)<.0001);
    [panel applyFactory:0];
    click(panel,{165,340}); process(true); process(true); // skip preceding silence
    NSError* err=nil;
    auto* file=[NSURL fileURLWithPath:@"Resources/Kick.wav"];
    auto raw=demo::openClip(file,120,&err);
    assert(raw);
    for (int block=0;block<180;++block) {
        for (int i=0;i<n;++i) {l[i]=raw->frames[n*block+i].l; r[i]=raw->frames[n*block+i].r;}
        process(true);
    }
    [panel refresh]; click(panel,{165,340});
    assert(ready(panel));
    auto result=[panel rendered];
    assert(result.hit && result.hit->frames.size()==19776 && result.peak>.2f);
    capture(panel,[folder stringByAppendingPathComponent:@"VST3.png"]);
    auto* destination=[NSURL fileURLWithPath:folder];
    auto* drag=[panel writeDragFileIn:destination error:&err];
    assert(drag && !err);
    auto bounced=demo::openClip(drag,128,&err);
    assert(bounced && bounced->frames.size()==19776);
    for (int i=0;i<19776;++i) {
        auto x=result.hit->frames[i],y=bounced->frames[i];
        assert(x.l==y.l && x.r==y.r);
    }
    click(panel,{560,338});
    for (int k=0;k<6;++k) {
        process(false);
        for (int i=0;i<n;++i) {
            auto x=bounced->frames[k*n+i];
            assert(std::abs(a[i]-x.l)<.000001 && std::abs(b[i]-x.r)<.000001);
        }
    }
    click(panel,{560,338}); process(true);
    click(panel,{68,547},-37); assert(editor->getParamNormalized(Click)>.71);
    assert(ready(panel)); auto keep=[panel rendered].hit;
    auto saved=editor->getParamNormalized(Click);
    MemoryStream state;
    assert(component->getState(&state)==kResultTrue);
    editor->setParamNormalized(Click,0);
    [panel setAudio:starter() named:@"Other"];
    assert(ready(panel));
    state.seek(0,IBStream::kIBSeekSet,nullptr);
    assert(component->setState(&state)==kResultTrue && std::abs(editor->getParamNormalized(Click)-saved)<.000001);
    process(true);
    assert(view->removed()==kResultTrue);
    assert(view->attached((__bridge void*)window.contentView,kPlatformTypeNSView)==kResultOk);
    panel=(FDPanel*)window.contentView.subviews.lastObject;
    assert(ready(panel)); // captured source survives an editor close
    auto savedKick=[panel rendered].hit;
    assert(savedKick && savedKick->frames.size()==keep->frames.size());
    for (size_t j=0;j<keep->frames.size();++j)
        assert((keep->frames[j]-savedKick->frames[j]).peak()<.000001);
    MemoryStream incomplete;
    assert(component->setState(&incomplete)!=kResultOk);
    editor->setParamNormalized(Layer,1);
    [panel refresh]; assert(ready(panel));
    auto* isolated=[panel writeDragFileIn:destination error:&err];
    auto stem=demo::openClip(isolated,128,&err);
    assert(stem && stem->frames.size()==19776 && stem->frames[9000].peak()>.001f);
    [panel loadSound:file];
    assert(ready(panel)); click(panel,{246,339}); assert(ready(panel));
    assert([panel rendered].hit->frames.size()==19776);
    [panel setAudio:starter() named:@"Tuning"];
    assert(ready(panel));
    editor->setParamNormalized(Root,.1); [panel refresh]; assert(ready(panel));
    click(panel,{345,333}); assert(ready(panel));
    assert(std::abs(editor->getParamNormalized(Root)-8./27.)<.0001);
    [panel applyFactory:0]; assert(ready(panel));
    [panel playBoth:nil];
    auto phrase=previewFour([panel rendered].hit,128);
    for (int k=0;k<250;++k) {
        process(false);
        for (int j=0;j<n;++j) assert(std::abs(a[j]-phrase->frames[k*n+j].l)<1e-6);
    }
    [panel stopPreview:nil]; process(true);
    click(panel,{982,38}); process(true);
    assert(view->removed()==kResultTrue); panel=nil; [window close];
    assert(fx->setProcessing(false)==kResultTrue && component->setActive(false)==kResultTrue);
    assert(component->terminate()==kResultTrue);
    puts("VST3 • transparent path, capture, tuning, curves, four beats, file import, saved attack, state, editor reopen and WAV exports passed");
}
}
int main(int argc,const char** argv) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        assert(argc==3 || argc==4);
        NSString* base=argc==4?@(argv[3]):@(argv[1]);
        verify([base stringByAppendingPathComponent:@"Kick Loom.vst3"],@(argv[2]));
    }
}
