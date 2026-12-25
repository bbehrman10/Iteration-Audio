// Local plug-in host. Loads the finished bundles without scanning any other
// plug-ins, creating an audio device, or modifying a session.
#import <AppKit/AppKit.h>
#import <AudioToolbox/AudioToolbox.h>
#import <AudioToolbox/AUCocoaUIView.h>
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
#include <cassert>
#include <cstdio>

using namespace warp::ui;
namespace {
void check(OSStatus code) {
    if (code) { std::fprintf(stderr,"AU error %d\n",int(code)); std::abort(); }
}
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
struct Source {
    static constexpr int n=512;
    float l[n]{},r[n]{};
    void fill(unsigned offset) {
        for (int i=0;i<n;++i) {
            unsigned a=(i+offset)*747796405u+2891336453u;
            unsigned b=((a>>((a>>28)+4))^a)*277803737u;
            l[i]=float(int32_t(b))/2147483648.f*.21f;
            r[i]=float(int32_t(b*237749u))/2147483648.f*.24f;
        }
    }
    static OSStatus feed(void* ptr,AudioUnitRenderActionFlags*,const AudioTimeStamp*,UInt32,
                         UInt32 count,AudioBufferList* io) {
        auto& src=*static_cast<Source*>(ptr);
        assert(count<=n && io->mNumberBuffers==2);
        for (int i=0;i<2;++i) {
            auto& b=io->mBuffers[i]; auto* from=i==0?src.l:src.r;
            if (!b.mData) b.mData=from;
            else memcpy(b.mData,from,count*sizeof(float));
            b.mDataByteSize=count*sizeof(float);
        }
        return noErr;
    }
    static OSStatus tempo(void*,Float64* pos,Float64* bpm) {
        if (pos) *pos=0;
        if (bpm) *bpm=174;
        return noErr;
    }
};
constexpr int n=Source::n;
struct Stereo {
    UInt32 count=2;
    AudioBuffer channel[2]{};
    float left[n]{},right[n]{};
    void ready() {
        channel[0]={1,n*sizeof(float),left}; channel[1]={1,n*sizeof(float),right};
    }
    AudioBufferList* list() { return reinterpret_cast<AudioBufferList*>(this); }
};
template<class Read>
void testGestures(NSView* v,Read read) {
    assert(v && v.window);
    assert(v.accessibilityChildren.count>=14);
    for (int i=0;i<12;++i) {
        click(v,NSMakePoint(NSMidX(key(i)),NSMidY(key(i))));
        assert(read().program==i);
    }
    click(v,pivot,0,2); assert(read().amount==0);
    click(v,pivot,-92.5); assert(std::abs(read().amount-.5)<1e-5);
    click(v,power); assert(read().mutedFX);
    click(v,power); assert(!read().mutedFX);
    click(v,{NSMidX(key(6)),NSMidY(key(6))});
    assert(read().program==6);
    [v.accessibilityChildren[12] accessibilityPerformIncrement];
    assert(std::abs(read().amount-.51)<.00001);
}
void audioUnit(NSString* component,NSString* folder) {
    auto* bundle=[NSBundle bundleWithPath:component];
    assert(bundle && [bundle load]);
    AudioComponentDescription desc{'aufx','Wb12','Fldk',0,0};
    auto core=CFBundleGetBundleWithIdentifier((__bridge CFStringRef)bundle.bundleIdentifier);
    assert(core);
    auto* f=CFBundleGetFunctionPointerForName(core,CFSTR("W12EffectFactory"));
    assert(f);
    auto ac=AudioComponentRegister(&desc,CFSTR("Flight Deck: Warp 12"),65537,
        reinterpret_cast<AudioComponentFactoryFunction>(f));
    assert(ac);
    AudioUnit unit=nullptr;
    check(AudioComponentInstanceNew(ac,&unit));
    auto get=[&](AudioUnitPropertyID prop,auto& o) {
        UInt32 size=sizeof(o);
        check(AudioUnitGetProperty(unit,prop,kAudioUnitScope_Global,0,&o,&size));
    };
    auto set=[&](AudioUnitPropertyID prop,auto& o) {
        check(AudioUnitSetProperty(unit,prop,kAudioUnitScope_Global,0,&o,sizeof(o)));
    };
    for (unsigned i=0;i<2;++i) {
        AudioUnitParameterInfo info{};
        UInt32 size=sizeof(info);
        check(AudioUnitGetProperty(unit,kAudioUnitProperty_ParameterInfo,kAudioUnitScope_Global,i,&info,&size));
        assert(info.maxValue==(i==0?100:11));
    }
    Source src;
    AudioStreamBasicDescription fmt{48000,kAudioFormatLinearPCM,
        UInt32(kAudioFormatFlagsNativeFloatPacked)|UInt32(kAudioFormatFlagIsNonInterleaved),4,1,4,2,32,0};
    for (auto scope:{kAudioUnitScope_Input,kAudioUnitScope_Output})
        check(AudioUnitSetProperty(unit,kAudioUnitProperty_StreamFormat,scope,0,&fmt,sizeof(fmt)));
    AURenderCallbackStruct input{Source::feed,&src};
    check(AudioUnitSetProperty(unit,kAudioUnitProperty_SetRenderCallback,kAudioUnitScope_Input,0,&input,sizeof(input)));
    HostCallbackInfo tempo{}; tempo.beatAndTempoProc=Source::tempo;
    set(kAudioUnitProperty_HostCallbacks,tempo);
    check(AudioUnitInitialize(unit));
    for (int i=0;i<warp::numModes;++i) {
        float f=float(i);
        AudioUnitParameterStringFromValue label{1,&f,nullptr};
        get(kAudioUnitProperty_ParameterStringFromValue,label);
        assert(label.outString && [(__bridge NSString*)label.outString isEqualToString:@(warp::programs[i].name)]);
        AudioUnitParameterValueFromString number{1,label.outString,-1};
        get(kAudioUnitProperty_ParameterValueFromString,number);
        assert(number.outValue==i);
        CFRelease(label.outString);
    }
    auto read=[&] {
        float x=-1,mode=-1; UInt32 bypass=0;
        check(AudioUnitGetParameter(unit,0,kAudioUnitScope_Global,0,&x));
        check(AudioUnitGetParameter(unit,1,kAudioUnitScope_Global,0,&mode));
        get(kAudioUnitProperty_BypassEffect,bypass);
        return warp::Settings{x*.01f,int(std::round(mode)),bypass!=0};
    };
    AudioUnitCocoaViewInfo info{};
    get(kAudioUnitProperty_CocoaUI,info);
    Class cls=NSClassFromString((__bridge NSString*)info.mCocoaAUViewClass[0]);
    assert(cls);
    CFRelease(info.mCocoaAUViewClass[0]); CFRelease(info.mCocoaAUViewBundleLocation);
    id<AUCocoaUIBase> factory=[[cls alloc] init];
    auto* panel=[factory uiViewForAudioUnit:unit withSize:NSMakeSize(width,height)];
    auto* win=makeWindow();
    [win.contentView addSubview:panel];
    testGestures(panel,read);
    capture(panel,[folder stringByAppendingPathComponent:@"AudioUnit.png"]);
    CFPropertyListRef state=nullptr;
    get(kAudioUnitProperty_ClassInfo,state);
    check(AudioUnitSetParameter(unit,0,kAudioUnitScope_Global,0,0,0));
    assert(read().amount==0);
    set(kAudioUnitProperty_ClassInfo,state);
    CFRelease(state);
    assert(std::abs(read().amount-.51f)<1e-5f);
    check(AudioUnitSetParameter(unit,0,kAudioUnitScope_Global,0,0,0));
    Stereo out;
    warp::Processor expected; expected.prepare(48000);
    for (int block=0;block<128;++block) {
        src.fill(block*n);
        float x=block==0 || block==127 ? 0 : 1;
        if (block==110 || block==111) {
            UInt32 pass=block==110;
            set(kAudioUnitProperty_BypassEffect,pass);
            assert(read().mutedFX==bool(pass));
        }
        if (block==123) {
            check(AudioUnitSetParameter(unit,0,kAudioUnitScope_Global,0,0,175));
            check(AudioUnitSetParameter(unit,0,kAudioUnitScope_Global,0,100,301));
        }
        if (block==1 || block==127) {
            AudioUnitParameterEvent e{};
            e.parameter=0; e.scope=kAudioUnitScope_Global;
            if (block==1) {
                e.eventType=kParameterEvent_Ramped;
                e.eventValues.ramp={0,n,0,100};
            } else {
                e.eventType=kParameterEvent_Immediate;
                e.eventValues.immediate={107,0};
            }
            check(AudioUnitScheduleParameters(unit,&e,1));
        }
        out.ready(); AudioUnitRenderActionFlags flags=0;
        AudioTimeStamp stamp{}; stamp.mFlags=kAudioTimeStampSampleTimeValid; stamp.mSampleTime=n*block;
        check(AudioUnitRender(unit,&flags,&stamp,0,n,out.list()));
        assert(!(flags&kAudioUnitRenderAction_OutputIsSilence));
        expected.begin(174,0);
        for (int i=0;i<n;++i) {
            if (block==1) x=float(i)/n;
            if (block==123) x=i<175 || i>=301?1:0;
            if (block==127) x=i<107?1:0;
            auto y=expected.tick({src.l[i],src.r[i]},{x,6,block==110});
            auto a=static_cast<float*>(out.channel[0].mData)[i];
            auto b=static_cast<float*>(out.channel[1].mData)[i];
            if (std::abs(a-y.l)>1e-5 || std::abs(b-y.r)>1e-5) {
                fprintf(stderr,"AU mismatch %d/%d: %g vs %g; x = %g\n",block,i,a,y.l,x); abort();
            }
        }
    }
    assert(read().amount==0);
    [panel removeFromSuperview]; panel=nil;
    [win close];
    check(AudioUnitUninitialize(unit));
    check(AudioComponentInstanceDispose(unit));
    puts("AU   • panel, ramp, scheduled and direct offset cuts, bypass, clock, audio and preset recall passed");
}
void vst(NSString* bundle,NSString* folder) {
    using namespace Steinberg;
    using namespace Steinberg::Vst;
    std::string error;
    auto module=VST3::Hosting::Module::create(bundle.fileSystemRepresentation,error);
    if (!module) { std::fprintf(stderr,"%s\n",error.c_str()); abort(); }
    const auto& factory=module->getFactory();
    auto classes=factory.classInfos();
    assert(classes.size()==1 && classes[0].name()=="Warp 12");
    auto component=factory.createInstance<IComponent>(classes[0].ID());
    assert(component && component->initialize(nullptr)==kResultTrue);
    FUnknownPtr<IAudioProcessor> fx(component);
    FUnknownPtr<IEditController> editor(component);
    assert(fx && editor && editor->getParameterCount()==3);
    assert(fx->getLatencySamples()==0);
    SpeakerArrangement layout=SpeakerArr::kStereo;
    assert(fx->setBusArrangements(&layout,1,&layout,1)==kResultTrue);
    ProcessSetup setup{kRealtime,kSample32,n,48000};
    assert(fx->setupProcessing(setup)==kResultTrue);
    assert(component->setActive(true)==kResultTrue);
    assert(fx->setProcessing(true)==kResultTrue);
    auto read=[&] {
        return warp::Settings{warp::unit(editor->getParamNormalized(0)),
            warp::normalizedMode(editor->getParamNormalized(1)),editor->getParamNormalized(2)>=.5};
    };
    {
        auto view=owned(editor->createView(ViewType::kEditor));
        assert(view);
        ViewRect rect;
        assert(view->getSize(&rect)==kResultOk && rect.getWidth()==width && rect.getHeight()==height);
        FUnknownPtr<IParameterFinder> finder(view);
        ParamID param=UINT32_MAX;
        assert(finder && finder->findParameter(480,454,param)==kResultTrue && param==0);
        assert(finder->findParameter(68,422,param)==kResultTrue && param==1);
        auto* win=makeWindow();
        assert(view->attached((__bridge void*)win.contentView,kPlatformTypeNSView)==kResultOk);
        NSView* panel=win.contentView.subviews.lastObject;
        testGestures(panel,read);
        capture(panel,[folder stringByAppendingPathComponent:@"VST3.png"]);
        rect={0,0,720,536};
        assert(view->checkSizeConstraint(&rect)==kResultTrue && rect.getHeight()==438);
        assert(view->onSize(&rect)==kResultTrue);
        assert(panel.frame.size.width==720 && panel.frame.size.height==438);
        capture(panel,[folder stringByAppendingPathComponent:@"VST3-Small.png"]);
        assert(view->removed()==kResultTrue && win.contentView.subviews.count==0);
        [win close];
    }
    MemoryStream state;
    assert(component->getState(&state)==kResultTrue);
    editor->setParamNormalized(0,0); editor->setParamNormalized(1,0);
    state.seek(0,IBStream::kIBSeekSet,nullptr);
    assert(component->setState(&state)==kResultTrue);
    assert(std::abs(read().amount-.51)<1e-5 && read().program==6);
    MemoryStream incomplete;
    assert(component->setState(&incomplete)!=kResultOk);
    assert(std::abs(read().amount-.51)<1e-5 && read().program==6);
    editor->setParamNormalized(0,0);

    Source src; Stereo out;
    float* input[2]={src.l,src.r};
    float* output[2]={out.left,out.right};
    AudioBusBuffers in{},o{}; in.numChannels=o.numChannels=2;
    in.channelBuffers32=input; o.channelBuffers32=output;
    ProcessContext context{};
    context.sampleRate=48000;
    context.tempo=174;
    context.state=ProcessContext::kTempoValid|ProcessContext::kProjectTimeMusicValid|ProcessContext::kPlaying;
    ProcessData data;
    data.processMode=kRealtime; data.symbolicSampleSize=kSample32;
    data.numInputs=data.numOutputs=1; data.inputs=&in; data.outputs=&o;
    data.processContext=&context; data.numSamples=n;
    warp::Processor expected; expected.prepare(48000);
    for (int block=0;block<128;++block) {
        src.fill(block*n);
        context.projectTimeSamples=block*n;
        context.projectTimeMusic=block*n*174./(48000.*60.);
        ParameterChanges automation(1);
        if (block==1 || block==127) {
            int32 idx=0;
            auto* queue=automation.addParameterData(0,idx);
            if (block==1) queue->addPoint(n-1,1,idx);
            else { queue->addPoint(106,1,idx); queue->addPoint(107,0,idx); }
        }
        data.inputParameterChanges=&automation;
        assert(fx->process(data)==kResultOk && o.silenceFlags==0);
        expected.begin(174,context.projectTimeMusic);
        for (int i=0;i<n;++i) {
            float x=block==0?0:block==1?float(i+1)/n:block==127 && i>=107?0:1;
            auto y=expected.tick({src.l[i],src.r[i]},{x,6,false});
            assert(std::abs(out.left[i]-y.l)<1e-5 && std::abs(out.right[i]-y.r)<1e-5);
            if (!x) assert(out.left[i]==src.l[i] && out.right[i]==src.r[i]);
        }
    }
    assert(read().amount==0);
    assert(fx->setProcessing(false)==kResultTrue && component->setActive(false)==kResultTrue);
    // A host may use a common source/destination buffer, retain doubles down
    // to their bottom mantissa bits and audition live with transport stopped.
    for (int nc:{1,2}) {
        layout=nc==1?SpeakerArr::kMono:SpeakerArr::kStereo;
        assert(fx->setBusArrangements(&layout,1,&layout,1)==kResultTrue);
        setup.symbolicSampleSize=kSample64;
        assert(fx->setupProcessing(setup)==kResultTrue);
        assert(component->setActive(true)==kResultTrue && fx->setProcessing(true)==kResultTrue);
        expected.reset();
        double a[n],b[n],left[n],right[n];
        double* inplace[]={a,b};
        in.channelBuffers64=o.channelBuffers64=inplace; in.numChannels=o.numChannels=nc;
        data.symbolicSampleSize=kSample64;
        data.inputParameterChanges=nullptr;
        context.state=ProcessContext::kTempoValid|ProcessContext::kProjectTimeMusicValid;
        context.projectTimeMusic=22;
        editor->setParamNormalized(1,warp::normalizeMode(8));
        for (int block=0;block<68;++block) {
            bool bypass=block==66;
            auto amount=block==0 || block==67?0.:.95;
            editor->setParamNormalized(0,amount);
            editor->setParamNormalized(2,bypass);
            for (int i=0;i<n;++i) {
                left[i]=a[i]=(i-257)*.000564724726727;
                right[i]=b[i]=nc==1?a[i]:(158-i)*.000387389473397;
            }
            assert(fx->process(data)==kResultOk);
            expected.begin(174);
            for (int i=0;i<n;++i) {
                auto r=expected.tick({float(left[i]),float(right[i])},{float(amount),8,bypass});
                if (!amount || bypass) {
                    assert(a[i]==left[i] && (nc==1 || b[i]==right[i]));
                } else {
                    assert(a[i]==(nc==1?.5f*(r.l+r.r):r.l));
                    if (nc==2) assert(b[i]==r.r);
                }
            }
        }
        assert(fx->setProcessing(false)==kResultTrue && component->setActive(false)==kResultTrue);
    }
    assert(component->terminate()==kResultTrue);
    puts("VST3 • panel, resize, automation, clock, mono/stereo double in-place, bypass and state recall passed");
}
}
int main(int argc,const char** argv) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        assert(argc==3);
        NSString* src=@(argv[1]), *dst=@(argv[2]);
        audioUnit([src stringByAppendingPathComponent:@"Warp 12.component"],dst);
        vst([src stringByAppendingPathComponent:@"Warp 12.vst3"],dst);
    }
}
