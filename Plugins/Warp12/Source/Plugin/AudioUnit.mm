#include <AudioUnitSDK/AUEffectBase.h>
#include <AudioUnitSDK/AUPlugInDispatch.h>
#import <AudioToolbox/AUCocoaUIView.h>
#import <AudioToolbox/AudioUnitUtilities.h>
#include "Panel.h"
#include <bit>

@interface BBWarp12CocoaFactory : NSObject<AUCocoaUIBase>
@end

namespace {
constexpr AudioUnitPropertyID meterProperty=0x7731326d; // w12m
constexpr AudioUnitScope globalScope=kAudioUnitScope_Global;

struct Event {
    int64_t start=0;
    UInt32 param=0, length=0;
    float from=0, to=0;
};

// Scheduling is on the render thread per the AudioUnitScheduleParameters
// contract. Avoid the base SDK's dynamically growing vector for automation.
struct Automation {
    std::array<Event,4096> queue{};
    UInt32 size=0;
    OSStatus add(const AudioUnitParameterEvent* changes,UInt32 count) noexcept {
        if (count>queue.size()-size || (!changes && count)) return kAudio_ParamError;
        for (UInt32 n=0;n<count;++n) {
            auto& e=changes[n];
            if (e.scope!=globalScope || e.element!=0 || e.parameter>warp::mode)
                return kAudioUnitErr_InvalidParameter;
            Event change{};
            change.param=e.parameter;
            if (e.eventType==kParameterEvent_Ramped) {
                auto r=e.eventValues.ramp;
                change.start=r.startBufferOffset;
                change.from=r.startValue;
                change.to=r.endValue;
                change.length=r.durationInFrames;
            } else if (e.eventType==kParameterEvent_Immediate) {
                change.start=e.eventValues.immediate.bufferOffset;
                change.from=change.to=e.eventValues.immediate.value;
            } else return kAudioUnitErr_InvalidParameter;
            if (!std::isfinite(change.from+change.to)) return kAudioUnitErr_InvalidParameter;
            // Most hosts supply events in order. Keep coincident updates stable.
            UInt32 at=size;
            while (at>0 && queue[at-1].start>change.start) { queue[at]=queue[at-1]; --at; }
            queue[at]=change;
            ++size;
        }
        return noErr;
    }
};

// AudioUnitSetParameter can come from a different thread. Most writes have
// offset zero and go straight to the SDK's indexed parameters. For the legacy
// nonzero form, hand off the value and its offset as one indivisible word.
struct OffsetChanges {
    std::array<std::atomic<uint64_t>,64> slots{};
    static_assert(std::atomic<uint64_t>::is_always_lock_free);
    OSStatus push(UInt32 id,Float32 value,UInt32 offset) noexcept {
        if (offset>INT32_MAX) return kAudio_ParamError;
        const auto packed=(uint64_t(offset)<<33)|(uint64_t(id)<<32)|std::bit_cast<UInt32>(value);
        for (auto& slot:slots) {
            uint64_t empty=0;
            if (slot.compare_exchange_strong(empty,packed)) return noErr;
        }
        return kAudioUnitErr_TooManyFramesToProcess;
    }
    void clear() noexcept { for (auto& slot:slots) slot=0; }
    void consume(Automation& events) noexcept {
        for (auto& slot:slots) {
            if (!slot.load(std::memory_order_relaxed) || events.size==events.queue.size()) continue;
            auto packed=slot.exchange(0);
            if (packed==0) continue;
            AudioUnitParameterEvent e{};
            e.parameter=(packed>>32)&1;
            e.scope=globalScope;
            e.eventType=kParameterEvent_Immediate;
            e.eventValues.immediate={UInt32(packed>>33),std::bit_cast<Float32>(UInt32(packed))};
            events.add(&e,1);
        }
    }
};

class W12Effect final : public ausdk::AUEffectBase {
    using Base=ausdk::AUEffectBase;
    warp::Processor processor;
    Automation events;
    OffsetChanges offsets;
    std::atomic<bool> flush{false};
    std::atomic<bool> disabled{false};
public:
    explicit W12Effect(AudioComponentInstance instance) : Base(instance,true) {
        CreateElements();
        Globals()->UseIndexedParameters(2);
        SetParameter(warp::build,0);
        SetParameter(warp::mode,0);
    }
    OSStatus Initialize() override {
        auto r=Base::Initialize();
        if (r!=noErr) return r;
        if (GetSampleRate()<8000 || GetSampleRate()>768000 ||
            GetInput0().GetStreamFormat().mSampleRate!=GetSampleRate()) return kAudioUnitErr_FormatNotSupported;
        processor.prepare(GetSampleRate());
        return noErr;
    }
    OSStatus Reset(AudioUnitScope scope,AudioUnitElement element) override {
        events.size=0; offsets.clear();
        processor.reset();
        return Base::Reset(scope,element);
    }
    UInt32 SupportedNumChannels(const AUChannelInfo** out) override {
        static constexpr AUChannelInfo configs[]{{1,1},{2,2}};
        if (out) *out=configs;
        return 2;
    }
    bool SupportsTail() noexcept AUSDK_RTSAFE override { return true; }
    Float64 GetTailTime() noexcept AUSDK_RTSAFE override { return warp::tailSeconds; }
    OSStatus GetParameterInfo(AudioUnitScope scope,AudioUnitParameterID id,
                              AudioUnitParameterInfo& info) override {
        if (scope!=globalScope || id>warp::mode) return kAudioUnitErr_InvalidParameter;
        info={};
        info.flags=kAudioUnitParameterFlag_IsReadable|kAudioUnitParameterFlag_IsWritable|
                   kAudioUnitParameterFlag_HasCFNameString;
        info.minValue=info.defaultValue=0;
        if (id==warp::build) {
            info.cfNameString=CFSTR("Build");
            info.maxValue=100;
            info.unit=kAudioUnitParameterUnit_Percent;
            info.flags|=kAudioUnitParameterFlag_CanRamp;
        } else {
            info.cfNameString=CFSTR("Mode");
            info.unit=kAudioUnitParameterUnit_Indexed;
            info.maxValue=warp::numModes-1;
            info.flags|=kAudioUnitParameterFlag_ValuesHaveStrings;
        }
        return noErr;
    }
    OSStatus GetParameterValueStrings(AudioUnitScope scope, AudioUnitParameterID id,
                                       CFArrayRef* strings) override {
        if (scope!=globalScope || id!=warp::mode) return kAudioUnitErr_InvalidParameter;
        if (strings) {
            NSMutableArray* items=[NSMutableArray arrayWithCapacity:warp::numModes];
            for (auto& p:warp::programs) [items addObject:@(p.name)];
            *strings=(__bridge_retained CFArrayRef)[items copy];
        }
        return noErr;
    }
    OSStatus GetPropertyInfo(AudioUnitPropertyID id,AudioUnitScope scope,AudioUnitElement element,
                             UInt32& bytes,bool& writable) override {
        if (scope==globalScope && !element && (id==kAudioUnitProperty_ParameterStringFromValue ||
                                               id==kAudioUnitProperty_ParameterValueFromString)) {
            bytes=id==kAudioUnitProperty_ParameterStringFromValue?sizeof(AudioUnitParameterStringFromValue):
                                                                  sizeof(AudioUnitParameterValueFromString);
            writable=false;
            return noErr;
        }
        if (scope==globalScope && element==0 && (id==kAudioUnitProperty_CocoaUI || id==meterProperty)) {
            bytes=id==meterProperty?sizeof(warp::Display):sizeof(AudioUnitCocoaViewInfo);
            writable=false;
            return noErr;
        }
        return Base::GetPropertyInfo(id,scope,element,bytes,writable);
    }
    OSStatus GetProperty(AudioUnitPropertyID id,AudioUnitScope scope,AudioUnitElement element,
                         void* out) override {
        if (scope==globalScope && element==0) {
            if (id==kAudioUnitProperty_ParameterStringFromValue) {
                auto& q=*static_cast<AudioUnitParameterStringFromValue*>(out);
                if (q.inParamID>warp::mode) return kAudioUnitErr_InvalidParameter;
                const float value=q.inValue?*q.inValue:GetParameter(q.inParamID);
                if (q.inParamID==warp::mode) {
                    const auto& p=warp::programs[warp::normalizedMode(value/(warp::numModes-1))];
                    q.outString=CFStringCreateWithCString(nullptr,p.name,kCFStringEncodingUTF8);
                } else {
                    q.outString=CFStringCreateWithFormat(nullptr,nullptr,CFSTR("%.1f%%"),double(value));
                }
                return noErr;
            }
            if (id==kAudioUnitProperty_ParameterValueFromString) {
                auto& q=*static_cast<AudioUnitParameterValueFromString*>(out);
                if (q.inParamID>warp::mode || !q.inString) return kAudioUnitErr_InvalidParameter;
                auto* str=[(__bridge NSString*)q.inString stringByTrimmingCharactersInSet:
                           NSCharacterSet.whitespaceAndNewlineCharacterSet];
                if (q.inParamID==warp::mode) {
                    for (int i=0;i<warp::numModes;++i) {
                        if ([str caseInsensitiveCompare:@(warp::programs[i].name)]==NSOrderedSame) {
                            q.outValue=float(i);
                            return noErr;
                        }
                    }
                }
                auto* scanner=[NSScanner scannerWithString:[str stringByReplacingOccurrencesOfString:@"%" withString:@""]];
                float number=0;
                if (![scanner scanFloat:&number] || !scanner.isAtEnd || !std::isfinite(number))
                    return kAudioUnitErr_InvalidPropertyValue;
                q.outValue=q.inParamID==warp::mode?std::round(std::clamp(number,0.f,float(warp::numModes-1))):
                                                 std::clamp(number,0.f,100.f);
                return noErr;
            }
            if (id==kAudioUnitProperty_CocoaUI) {
                auto& info=*static_cast<AudioUnitCocoaViewInfo*>(out);
                auto* bundle=[NSBundle bundleForClass:BBWarp12CocoaFactory.class];
                info.mCocoaAUViewBundleLocation=(__bridge_retained CFURLRef)bundle.bundleURL;
                info.mCocoaAUViewClass[0]=(__bridge_retained CFStringRef)NSStringFromClass(BBWarp12CocoaFactory.class);
                return noErr;
            }
            if (id==meterProperty) {
                *static_cast<warp::Display*>(out)=processor.meters().read();
                return noErr;
            }
            if (id==kAudioUnitProperty_BypassEffect) {
                *static_cast<UInt32*>(out)=disabled.load();
                return noErr;
            }
        }
        return Base::GetProperty(id,scope,element,out);
    }
    OSStatus SetProperty(AudioUnitPropertyID id,AudioUnitScope scope,AudioUnitElement element,
                         const void* data,UInt32 size) override {
        if (scope==globalScope && !element && id==kAudioUnitProperty_BypassEffect) {
            if (size!=sizeof(UInt32) || !data) return kAudioUnitErr_InvalidPropertyValue;
            disabled.store(*static_cast<const UInt32*>(data)!=0);
            return noErr;
        }
        return Base::SetProperty(id,scope,element,data,size);
    }
    OSStatus RestoreState(CFPropertyListRef data) override {
        auto r=Base::RestoreState(data);
        if (!r) flush.store(true);
        return r;
    }
    using Base::SetParameter;
    OSStatus SetParameter(AudioUnitParameterID id,AudioUnitScope scope,AudioUnitElement element,
                          AudioUnitParameterValue value,UInt32 offset) noexcept AUSDK_RTSAFE override {
        if (scope!=globalScope || element!=0 || id>warp::mode || !std::isfinite(value))
            return kAudioUnitErr_InvalidParameter;
        value=id==warp::mode?std::round(std::clamp(value,0.f,float(warp::numModes-1))):
                             std::clamp(value,0.f,100.f);
        if (offset) return offsets.push(id,value,offset);
        return Base::SetParameter(id,scope,element,value,0);
    }
    OSStatus ScheduleParameter(const AudioUnitParameterEvent* changes, UInt32 count)
        noexcept AUSDK_RTSAFE override { return events.add(changes,count); }
    OSStatus ProcessBufferLists(AudioUnitRenderActionFlags& flags,const AudioBufferList& input,
                                AudioBufferList& output,UInt32 n) noexcept AUSDK_RTSAFE override {
        if (input.mNumberBuffers!=output.mNumberBuffers || output.mNumberBuffers<1 ||
            output.mNumberBuffers>2) return kAudioUnitErr_FormatNotSupported;
        const bool stereo=output.mNumberBuffers==2;
        const bool quiet=(flags&kAudioUnitRenderAction_OutputIsSilence)!=0;
        auto* l=static_cast<const float*>(input.mBuffers[0].mData);
        auto* r=stereo?static_cast<const float*>(input.mBuffers[1].mData):l;
        auto* a=static_cast<float*>(output.mBuffers[0].mData);
        auto* b=stereo?static_cast<float*>(output.mBuffers[1].mData):nullptr;
        if (!a || (stereo && !b) || (!quiet && (!l || !r))) return kAudio_ParamError;
        warp::QuietFloats guard;
        if (flush.exchange(false)) processor.reset();
        Float64 beat=NAN,tempo=0;
        if (CallHostBeatAndTempo(&beat,&tempo)!=noErr) { beat=NAN; tempo=0; }
        Boolean playing=true;
        if (std::isfinite(beat) && CallHostTransportState(&playing,nullptr,nullptr,nullptr,nullptr,nullptr)==noErr
            && !playing) beat=NAN;
        processor.begin(tempo,beat);
        offsets.consume(events);
        float value=GetParameter(warp::build), m=GetParameter(warp::mode);
        bool pass=disabled.load();
        bool silent=true,changed[2]{};
        UInt32 index=0;
        Event ramp{};
        for (UInt32 i=0;i<n;++i) {
            while (index<events.size && events.queue[index].start<=i) {
                const auto& e=events.queue[index++];
                changed[e.param]=true;
                if (e.param==warp::mode) m=e.to;
                else { ramp=e; value=e.to; }
            }
            if (ramp.length) {
                double pos=double(i-ramp.start)/ramp.length;
                value=pos<1?float(ramp.from+(ramp.to-ramp.from)*pos):ramp.to;
            }
            warp::Settings s{warp::unit(value*.01),warp::normalizedMode(m/(warp::numModes-1)),pass};
            auto y=processor.tick(quiet?warp::Frame{}:warp::Frame{l[i],r[i]},s);
            a[i]=stereo?y.l:.5f*(y.l+y.r);
            if (stereo) b[i]=y.r;
            silent=silent && a[i]==0 && (!stereo || b[i]==0);
        }
        if (changed[0]) {
            if (ramp.length && n>=ramp.start+ramp.length) value=ramp.to;
            SetParameter(warp::build,value);
        }
        if (changed[1]) SetParameter(warp::mode,m);
        events.size=0;
        processor.end();
        if (silent) flags|=kAudioUnitRenderAction_OutputIsSilence;
        else flags&=~kAudioUnitRenderAction_OutputIsSilence;
        return noErr;
    }
};
} // namespace
AUSDK_COMPONENT_ENTRY(ausdk::AUBaseFactory,W12Effect)

namespace {
void sendGesture(AudioUnit unit,warp::Parameter p, AudioUnitEventType type) {
    if (p==warp::bypass) return;
    AudioUnitEvent e{};
    e.mEventType=type;
    e.mArgument.mParameter={unit,AudioUnitParameterID(p),globalScope,0};
    AUEventListenerNotify(nullptr,nullptr,&e);
}
}
@implementation BBWarp12CocoaFactory
- (unsigned)interfaceVersion { return 0; }
- (NSString*)description { return @"Warp 12"; }
- (NSView*)uiViewForAudioUnit:(AudioUnit)au withSize:(NSSize)preferred {
    using namespace warp::ui;
    if (!au) return nil;
    Bridge bridge;
    bridge.read=[au]{
        Snapshot s;
        float amount=0,mode=0;
        AudioUnitGetParameter(au,warp::build,globalScope,0,&amount);
        AudioUnitGetParameter(au,warp::mode,globalScope,0,&mode);
        UInt32 disabled=0,size=sizeof(disabled);
        AudioUnitGetProperty(au,kAudioUnitProperty_BypassEffect,globalScope,0,&disabled,&size);
        s.values={warp::unit(amount*.01),warp::normalizedMode(mode/(warp::numModes-1)),disabled!=0};
        size=sizeof(s.meters);
        AudioUnitGetProperty(au,meterProperty,globalScope,0,&s.meters,&size);
        return s;
    };
    bridge.begin=[au](warp::Parameter p){ sendGesture(au,p,kAudioUnitEvent_BeginParameterChangeGesture); };
    bridge.end=[au](warp::Parameter p){ sendGesture(au,p,kAudioUnitEvent_EndParameterChangeGesture); };
    bridge.set=[au](warp::Parameter p,double v){
        if (p==warp::bypass) {
            UInt32 off=v>=.5;
            AudioUnitSetProperty(au,kAudioUnitProperty_BypassEffect,globalScope,0,&off,sizeof(off));
            AudioUnitEvent event{};
            event.mEventType=kAudioUnitEvent_PropertyChange;
            event.mArgument.mProperty={au,kAudioUnitProperty_BypassEffect,globalScope,0};
            AUEventListenerNotify(nullptr,nullptr,&event);
            return;
        }
        AudioUnitParameter param{au,AudioUnitParameterID(p),globalScope,0};
        AUParameterSet(nullptr,nullptr,&param,p==warp::mode?float(warp::normalizedMode(v)):float(v*100.),0);
    };
    return [[W12Panel alloc] initWithBridge:std::move(bridge) sky:loadSky([NSBundle bundleForClass:self.class])];
}
@end
