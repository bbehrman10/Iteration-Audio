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

using namespace fd;
using namespace fd::ui;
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
void fillKey(Source& key,int block) {
    for (int i=0;i<n;++i)
        key.l[i]=key.r[i]=(block%47==1 && i<338)?.7f:0.f;
}
void closeTo(const State& s,const State& v) {
    for (int i=0;i<N;++i)
        assert(std::abs(s[i]-v[i])<.00001f*std::max(1.f,spec()[i].high));
}
template<class Read>
void testGestures(NSView* v,Read read,NSString* folder) {
    assert(v && v.window && v.accessibilityChildren.count>=14);
    FDPanel* panel=(FDPanel*)v;
    for (int i=0;i<int(fd::factory().size());++i) {
        [panel applyFactory:i]; closeTo(read().values,fd::factory()[i].values);
    }
    [panel resetPatch:nil]; closeTo(read().values,initial());
    click(v,{678,39}); assert(matchPreset(read().values)==1);
    click(v,{392,39}); assert(matchPreset(read().values)==0);
    [panel applyFactory:3]; click(v,{836,37}); [panel applyFactory:6];
    click(v,{786,38}); assert(matchPreset(read().values)==3);
    click(v,{750,38}); assert(matchPreset(read().values)==6);
    click(v,{982,39}); assert(read().bypass);
    click(v,{982,39}); assert(!read().bypass);
    [panel resetPatch:nil];
    auto& parts=fd::ui::layout(0);
    NSURL* file=[NSURL fileURLWithPath:[folder stringByAppendingPathComponent:@"Patch.json"]];
    NSError* error=nil;
    for (int i=0;i<int(parts.size());++i) if (parts[i].kind==Kind::Knob && parts[i].id==Mix) {
        auto p=center(parts[i].r); click(v,p,38);
        auto value=read().values;
        assert(value[Mix]<initial()[Mix]);
        assert([panel writePatchTo:file error:&error]);
        click(v,p,0,2); closeTo(read().values,initial());
        assert([panel readPatchAt:file error:&error]); closeTo(read().values,value);
        [v.accessibilityChildren[i] accessibilityPerformIncrement];
        assert(read().values[Mix]>value[Mix]);
    }
#if FD_HAS_KEY
    click(v,{209,114}); assert(panel.lane==1);
    click(v,{390,248},48); assert(read().values[FilterOn]==1);
    assert(std::abs(read().values[point(1,8)]-100*(344-296)/193.f)<.01);
    click(v,{158,112}); assert(!read().values[FilterOn]);
    click(v,{411,113}); assert(panel.lane==3);
    click(v,{390,248},48); assert(read().values[StutterOn]==1);
    assert(std::abs(read().values[point(3,8)]-100*(344-296)/193.f)<.01);
    [panel applyFactory:14]; closeTo(read().values,fd::factory()[14].values);
    NSMutableArray* prior=[NSMutableArray array];
    for (int j=0;j<LegacyCount;++j) [prior addObject:@(fd::factory()[5].values[j])];
    NSData* old=[NSJSONSerialization dataWithJSONObject:@{@"effect":@"CurvePilot",@"version":@1,@"parameters":prior} options:0 error:&error];
    assert([old writeToURL:file atomically:YES]);
    assert([panel readPatchAt:file error:&error]); closeTo(read().values,fd::factory()[5].values);
    click(v,{70,112}); assert(panel.lane==0);
#endif
    for (auto& p:parts) if (p.kind==Kind::Switch || (p.kind==Kind::Custom && p.normal())) {
        float val=read().values[p.id];
        click(v,center(p.r)); assert(read().values[p.id]!=val);
        click(v,center(p.r)); assert(read().values[p.id]==val);
    }
    [panel resetPatch:nil];
    [panel refresh];
}
void audioUnit(NSString* component,NSString* folder) {
    auto* bundle=[NSBundle bundleWithPath:component];
    assert(bundle && [bundle load]);
    AudioComponentDescription desc{'aufx','Cp17','Itrn',0,0};
    auto core=CFBundleGetBundleWithIdentifier((__bridge CFStringRef)bundle.bundleIdentifier);
    assert(core);
    auto* f=CFBundleGetFunctionPointerForName(core,CFSTR("CurvePilotEffectFactory"));
    assert(f);
    auto ac=AudioComponentRegister(&desc,CFSTR("Iteration: Curve Pilot"),65792,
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
    for (unsigned i=0;i<N;++i) {
        AudioUnitParameterInfo info{};
        UInt32 size=sizeof(info);
        check(AudioUnitGetProperty(unit,kAudioUnitProperty_ParameterInfo,kAudioUnitScope_Global,i,&info,&size));
        assert(info.maxValue==spec()[i].high && info.minValue==spec()[i].low);
        if (info.flags&kAudioUnitParameterFlag_CFNameRelease) CFRelease(info.cfNameString);
    }
    Source src,key;
    AudioStreamBasicDescription fmt{48000,kAudioFormatLinearPCM,
        UInt32(kAudioFormatFlagsNativeFloatPacked)|UInt32(kAudioFormatFlagIsNonInterleaved),4,1,4,2,32,0};
    for (auto scope:{kAudioUnitScope_Input,kAudioUnitScope_Output})
        check(AudioUnitSetProperty(unit,kAudioUnitProperty_StreamFormat,scope,0,&fmt,sizeof(fmt)));
    AURenderCallbackStruct input{Source::feed,&src};
    check(AudioUnitSetProperty(unit,kAudioUnitProperty_SetRenderCallback,kAudioUnitScope_Input,0,&input,sizeof(input)));
    if constexpr (hasKey) {
        check(AudioUnitSetProperty(unit,kAudioUnitProperty_StreamFormat,kAudioUnitScope_Input,1,&fmt,sizeof(fmt)));
        AURenderCallbackStruct aux{Source::feed,&key};
        check(AudioUnitSetProperty(unit,kAudioUnitProperty_SetRenderCallback,kAudioUnitScope_Input,1,&aux,sizeof(aux)));
    }
    HostCallbackInfo tempo{}; tempo.beatAndTempoProc=Source::tempo;
    set(kAudioUnitProperty_HostCallbacks,tempo);
    check(AudioUnitInitialize(unit));
    Float64 delay=0; get(kAudioUnitProperty_Latency,delay);
    assert(int(std::round(delay*48000))==latencyFor(48000));
    for (unsigned i=0;i<N;++i) {
        float f=spec()[i].initial;
        AudioUnitParameterStringFromValue label{i,&f,nullptr};
        get(kAudioUnitProperty_ParameterStringFromValue,label);
        assert(label.outString && [(__bridge NSString*)label.outString isEqualToString:number(i,f)]);
        AudioUnitParameterValueFromString parsed{i,label.outString,-1};
        get(kAudioUnitProperty_ParameterValueFromString,parsed);
        assert(std::abs(parsed.outValue-f)<.05f);
        CFRelease(label.outString);
    }
    auto read=[&] {
        Snapshot snapshot;
        UInt32 pass=0;
        for (int i=0;i<N;++i) check(AudioUnitGetParameter(unit,i,kAudioUnitScope_Global,0,&snapshot.values[i]));
        get(kAudioUnitProperty_BypassEffect,pass);
        snapshot.bypass=pass;
        return snapshot;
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
    testGestures(panel,read,folder);
    capture(panel,[folder stringByAppendingPathComponent:@"AudioUnit.png"]);
    CFPropertyListRef state=nullptr;
    get(kAudioUnitProperty_ClassInfo,state);
    check(AudioUnitSetParameter(unit,0,kAudioUnitScope_Global,0,0,0));
    assert(read().values[Mix]==0);
    set(kAudioUnitProperty_ClassInfo,state);
    CFRelease(state);
    closeTo(read().values,initial());
    check(AudioUnitSetParameter(unit,0,kAudioUnitScope_Global,0,0,0));
#if FD_HAS_KEY
    check(AudioUnitSetParameter(unit,Trigger,kAudioUnitScope_Global,0,2,0));
#endif
    State model=read().values;
    Stereo out;
    Engine expected; expected.prepare(48000);
    for (int block=0;block<128;++block) {
        src.fill(block*n); fillKey(key,block);
        float x=block==0 || block==127 ? 0 : 1;
        if (block==110 || block==111) {
            UInt32 pass=block==110;
            set(kAudioUnitProperty_BypassEffect,pass);
            assert(read().bypass==bool(pass));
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
        expected.begin({174,0,hasKey});
        for (int i=0;i<n;++i) {
            if (block==1) x=float(i)/n;
            if (block==123) x=i<175 || i>=301?1:0;
            if (block==127) x=i<107?1:0;
            model[Mix]=x*100;
            auto y=expected.tick({src.l[i],src.r[i]},model,block==110,{key.l[i],key.r[i]});
            auto a=static_cast<float*>(out.channel[0].mData)[i];
            auto b=static_cast<float*>(out.channel[1].mData)[i];
            if (std::abs(a-y.l)>1e-5 || std::abs(b-y.r)>1e-5) {
                fprintf(stderr,"AU mismatch %d/%d: %g vs %g; x = %g\n",block,i,a,y.l,x); abort();
            }
        }
    }
    assert(read().values[Mix]==0);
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
    assert(classes.size()==1 && classes[0].name()=="Curve Pilot" && classes[0].vendor()=="Iteration");
    auto component=factory.createInstance<IComponent>(classes[0].ID());
    assert(component && component->initialize(nullptr)==kResultTrue);
    FUnknownPtr<IAudioProcessor> fx(component);
    FUnknownPtr<IEditController> editor(component);
    assert(fx && editor && editor->getParameterCount()==N+1);
    SpeakerArrangement buses[]{SpeakerArr::kStereo,SpeakerArr::kStereo};
    assert(component->getBusCount(kAudio,kInput)==1+int(hasKey));
    if constexpr (hasKey) assert(component->activateBus(kAudio,kInput,1,true)==kResultTrue);
    assert(fx->setBusArrangements(buses,1+int(hasKey),buses,1)==kResultTrue);
    ProcessSetup setup{kRealtime,kSample32,n,48000};
    assert(fx->setupProcessing(setup)==kResultTrue);
    assert(component->setActive(true)==kResultTrue);
    assert(fx->setProcessing(true)==kResultTrue);
    assert(fx->getLatencySamples()==uint32(latencyFor(48000)));
    auto read=[&] {
        Snapshot snap;
        for (int i=0;i<N;++i) snap.values[i]=spec()[i].fromUnit(editor->getParamNormalized(hostID(i)));
        snap.bypass=editor->getParamNormalized(hostID(N))>=.5;
        return snap;
    };
    {
        auto view=owned(editor->createView(ViewType::kEditor));
        assert(view);
        ViewRect rect;
        assert(view->getSize(&rect)==kResultOk && rect.getWidth()==width && rect.getHeight()==height);
        FUnknownPtr<IParameterFinder> finder(view);
        ParamID param=UINT32_MAX;
        assert(finder);
        for (auto& p:fd::ui::layout(0)) if (p.kind==Kind::Knob) {
            assert(finder->findParameter(NSMidX(p.r),NSMidY(p.r),param)==kResultTrue && param==ParamID(hostID(p.id)));
        }
        auto* win=makeWindow();
        assert(view->attached((__bridge void*)win.contentView,kPlatformTypeNSView)==kResultOk);
        NSView* panel=win.contentView.subviews.lastObject;
        testGestures(panel,read,folder);
        capture(panel,[folder stringByAppendingPathComponent:@"VST3.png"]);
        rect={0,0,720,536};
        assert(view->checkSizeConstraint(&rect)==kResultTrue && rect.getHeight()==440);
        assert(view->onSize(&rect)==kResultTrue);
        assert(panel.frame.size.width==720 && panel.frame.size.height==440);
        capture(panel,[folder stringByAppendingPathComponent:@"VST3-Small.png"]);
        assert(view->removed()==kResultTrue && win.contentView.subviews.count==0);
        [win close];
    }
    for (int j=0;j<=N;++j) {
        ParameterInfo info{};
        assert(editor->getParameterInfo(j,info)==kResultOk && info.id==ParamID(j));
        assert(bool(info.flags&ParameterInfo::kIsBypass)==(j==72));
    }
    MemoryStream old;
    int32 hdr[]{int32(signature),1,72}, priorBypass=1;
    auto prior=fd::factory()[8].values;
    assert(old.write(hdr,sizeof hdr,nullptr)==kResultOk);
    assert(old.write(prior.data(),72*sizeof(float),nullptr)==kResultOk);
    assert(old.write(&priorBypass,sizeof priorBypass,nullptr)==kResultOk);
    editor->setParamNormalized(hostID(StutterOn),1.);
    old.seek(0,IBStream::kIBSeekSet,nullptr);
    assert(component->setState(&old)==kResultTrue && read().bypass);
    closeTo(read().values,prior);
    editor->setParamNormalized(72,0.);
    for (int i=0;i<N;++i) editor->setParamNormalized(hostID(i),spec()[i].toUnit(initial()[i]));
    MemoryStream state;
    assert(component->getState(&state)==kResultTrue);
    editor->setParamNormalized(0,0); editor->setParamNormalized(1,0);
    state.seek(0,IBStream::kIBSeekSet,nullptr);
    assert(component->setState(&state)==kResultTrue);
    closeTo(read().values,initial());
    MemoryStream incomplete;
    assert(component->setState(&incomplete)!=kResultOk);
    closeTo(read().values,initial());
    editor->setParamNormalized(0,0);

#if FD_HAS_KEY
    editor->setParamNormalized(Trigger,1.);
#endif
    auto model=read().values;
    Source src,key; Stereo out;
    float* input[2]={src.l,src.r};
    float* output[2]={out.left,out.right};
    AudioBusBuffers in{},o{}; in.numChannels=o.numChannels=2;
    in.channelBuffers32=input; o.channelBuffers32=output;
    float* second[]{key.l,key.r};
    AudioBusBuffers both[]{in,{}};
    both[1].numChannels=2; both[1].channelBuffers32=second;
    ProcessContext context{};
    context.sampleRate=48000;
    context.tempo=174;
    context.state=ProcessContext::kTempoValid|ProcessContext::kProjectTimeMusicValid|ProcessContext::kPlaying;
    ProcessData data;
    data.processMode=kRealtime; data.symbolicSampleSize=kSample32;
    data.numInputs=1+int(hasKey); data.numOutputs=1; data.inputs=both; data.outputs=&o;
    data.processContext=&context; data.numSamples=n;
    Engine expected; expected.prepare(48000);
    for (int block=0;block<128;++block) {
        src.fill(block*n); fillKey(key,block);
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
        expected.begin({174,context.projectTimeMusic,hasKey});
        for (int i=0;i<n;++i) {
            float x=block==0?0:block==1?float(i+1)/n:block==127 && i>=107?0:1;
            model[Mix]=x*100;
            auto y=expected.tick({src.l[i],src.r[i]},model,false,{key.l[i],key.r[i]});
            assert(std::abs(out.left[i]-y.l)<1e-5 && std::abs(out.right[i]-y.r)<1e-5);
            if (!x && !latencyFor(48000)) assert(out.left[i]==src.l[i] && out.right[i]==src.r[i]);
        }
    }
    assert(read().values[Mix]==0);
    assert(fx->setProcessing(false)==kResultTrue && component->setActive(false)==kResultTrue);
    // A host may use a common source/destination buffer, retain doubles down
    // to their bottom mantissa bits and audition live with transport stopped.
    for (int nc:{1,2}) {
        SpeakerArrangement arrangement=nc==1?SpeakerArr::kMono:SpeakerArr::kStereo;
        if constexpr (hasKey) component->activateBus(kAudio,kInput,1,false);
        assert(fx->setBusArrangements(&arrangement,1,&arrangement,1)==kResultTrue);
        setup.symbolicSampleSize=kSample64;
        assert(fx->setupProcessing(setup)==kResultTrue);
        assert(component->setActive(true)==kResultTrue && fx->setProcessing(true)==kResultTrue);
        expected.reset();
        double a[n],b[n],left[n],right[n];
        double* inplace[]={a,b};
        in.channelBuffers64=o.channelBuffers64=inplace; in.numChannels=o.numChannels=nc;
        data.inputs=&in; data.numInputs=1; data.symbolicSampleSize=kSample64;
        data.inputParameterChanges=nullptr;
        context.state=ProcessContext::kTempoValid|ProcessContext::kProjectTimeMusicValid;
        context.projectTimeMusic=22;
        for (int i=0;i<N;++i) editor->setParamNormalized(hostID(i),spec()[i].toUnit(initial()[i]));
        model=read().values;
        for (int block=0;block<68;++block) {
            bool bypass=block==66;
            auto amount=block==0 || block==67?0.:.95;
            editor->setParamNormalized(0,amount);
            editor->setParamNormalized(hostID(N),bypass);
            for (int i=0;i<n;++i) {
                left[i]=a[i]=(i-257)*.000564724726727;
                right[i]=b[i]=nc==1?a[i]:(158-i)*.000387389473397;
            }
            assert(fx->process(data)==kResultOk);
            expected.begin({174});
            for (int i=0;i<n;++i) {
                model[Mix]=spec()[Mix].fromUnit(amount);
                auto r=expected.tick({float(left[i]),float(right[i])},model,bypass);
                if (!amount || bypass) {
                    int index=(i+n-latencyFor(48000))%n;
                    bool blank=block==0 && i<latencyFor(48000);
                    assert(a[i]==(blank?0:left[index]) && (nc==1 || b[i]==(blank?0:right[index])));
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
        assert(argc==3 || argc==4);
        NSString* src=@(argv[1]), *dst=@(argv[2]);
        audioUnit([src stringByAppendingPathComponent:@"Curve Pilot.component"],dst);
        if (argc==4) src=@(argv[3]);
        vst([src stringByAppendingPathComponent:@"Curve Pilot.vst3"],dst);
    }
}
