#include <AudioUnitSDK/AUEffectBase.h>
#include <AudioUnitSDK/AUPlugInDispatch.h>
#import <AudioToolbox/AUCocoaUIView.h>
#import <AudioToolbox/AudioUnitUtilities.h>
#include "Panel.h"
#include <bit>
#include <map>
#include <mutex>

@interface FDAUFactory : NSObject<AUCocoaUIBase>
@end

namespace {
using namespace fd;
constexpr AudioUnitPropertyID meterProperty=0x6974724d;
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
            if (e.scope!=globalScope || e.element!=0 || e.parameter>=N)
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
            change.from=spec()[e.parameter].limit(change.from);
            change.to=spec()[e.parameter].limit(change.to);
            if (spec()[e.parameter].stepped) change.length=0;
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
    std::array<std::atomic<uint64_t>,128> slots{};
    static_assert(std::atomic<uint64_t>::is_always_lock_free);
    OSStatus push(UInt32 id,Float32 value,UInt32 offset) noexcept {
        if (offset>0xffffff || id>255) return kAudio_ParamError;
        const auto packed=(uint64_t(offset)<<40)|(uint64_t(id)<<32)|std::bit_cast<UInt32>(value);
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
            e.parameter=(packed>>32)&255;
            e.scope=globalScope;
            e.eventType=kParameterEvent_Immediate;
            e.eventValues.immediate={UInt32(packed>>40),std::bit_cast<Float32>(UInt32(packed))};
            events.add(&e,1);
        }
    }
};

// In-process AUv2 Cocoa editors look up the take in this module. No
// processor pointers cross an Audio Unit property or enter saved state.
std::mutex printerLock;
std::map<AudioComponentInstance,std::weak_ptr<Printer>> printers;
class EchoRelayEffect final : public ausdk::AUEffectBase {
    using Base=ausdk::AUEffectBase;
    Engine processor;
    AudioComponentInstance instanceKey;
    const AudioBufferList* key=nullptr;
    bool connected=false;
    Automation events;
    OffsetChanges offsets;
    std::atomic<bool> flush{false};
    std::atomic<bool> disabled{false};
public:
    explicit EchoRelayEffect(AudioComponentInstance instance) : Base(instance,true) {
        instanceKey=instance;
        CreateElements();
        if constexpr (hasKey) {
            SetNumberOfElements(kAudioUnitScope_Input,2);
            Input(0).SetName(CFSTR("Main"));
            Input(1).SetName(CFSTR("Sidechain"));
        }
        Globals()->UseIndexedParameters(N);
        for (int i=0;i<N;++i) SetParameter(i,spec()[i].initial);
        const std::lock_guard guard(printerLock);
        printers[instanceKey]=processor.printer;
    }
    ~EchoRelayEffect() override {
        const std::lock_guard guard(printerLock);
        printers.erase(instanceKey);
    }
    OSStatus Initialize() override {
        auto r=Base::Initialize();
        if (r!=noErr) return r;
        if (GetSampleRate()<8000 || GetSampleRate()>384000 ||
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
    Float64 GetTailTime() noexcept AUSDK_RTSAFE override { return tailSeconds; }
    Float64 GetLatency() noexcept AUSDK_RTSAFE override {
        auto sr=GetSampleRate();
        return sr>0?latencyFor(sr)/sr:0;
    }
    OSStatus GetParameterInfo(AudioUnitScope scope,AudioUnitParameterID id,
                              AudioUnitParameterInfo& info) override {
        if (scope!=globalScope || id>=N) return kAudioUnitErr_InvalidParameter;
        const auto& p=spec()[id];
        info={};
        info.flags=kAudioUnitParameterFlag_IsReadable|kAudioUnitParameterFlag_IsWritable|
                   kAudioUnitParameterFlag_HasCFNameString|kAudioUnitParameterFlag_CFNameRelease;
        info.minValue=p.low; info.maxValue=p.high; info.defaultValue=p.initial;
        info.cfNameString=CFStringCreateWithCString(nullptr,p.label.c_str(),kCFStringEncodingUTF8);
        info.unit=kAudioUnitParameterUnit_Generic;
        if (p.toggle()) info.unit=kAudioUnitParameterUnit_Boolean;
        else if (!p.items.empty()) {
            info.unit=kAudioUnitParameterUnit_Indexed;
            info.flags|=kAudioUnitParameterFlag_ValuesHaveStrings;
        } else if (p.unit=="%") info.unit=kAudioUnitParameterUnit_Percent;
        else if (p.unit=="Hz") info.unit=kAudioUnitParameterUnit_Hertz;
        else if (p.unit=="dB") info.unit=kAudioUnitParameterUnit_Decibels;
        else if (p.unit=="ms") info.unit=kAudioUnitParameterUnit_Milliseconds;
        else if (p.unit=="st") info.unit=kAudioUnitParameterUnit_RelativeSemiTones;
        else if (p.unit=="ct") info.unit=kAudioUnitParameterUnit_Cents;
        else if (p.unit=="s") info.unit=kAudioUnitParameterUnit_Seconds;
        if (!p.stepped) info.flags|=kAudioUnitParameterFlag_CanRamp;
        if (p.exponential) info.flags|=kAudioUnitParameterFlag_DisplayLogarithmic;
        return noErr;
    }
    OSStatus GetParameterValueStrings(AudioUnitScope scope, AudioUnitParameterID id,
                                       CFArrayRef* strings) override {
        if (scope!=globalScope || id>=N || spec()[id].items.empty()) return kAudioUnitErr_InvalidParameter;
        if (strings) {
            auto& labels=spec()[id].items;
            NSMutableArray* items=[NSMutableArray arrayWithCapacity:labels.size()];
            for (auto& label:labels) [items addObject:@(label.c_str())];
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
            bytes=id==meterProperty?sizeof(Meters):sizeof(AudioUnitCocoaViewInfo);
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
                if (q.inParamID>=N) return kAudioUnitErr_InvalidParameter;
                auto text=spec()[q.inParamID].display(q.inValue?*q.inValue:GetParameter(q.inParamID));
                q.outString=CFStringCreateWithCString(nullptr,text.c_str(),kCFStringEncodingUTF8);
                return noErr;
            }
            if (id==kAudioUnitProperty_ParameterValueFromString) {
                auto& q=*static_cast<AudioUnitParameterValueFromString*>(out);
                if (q.inParamID>=N || !q.inString) return kAudioUnitErr_InvalidParameter;
                auto* str=(__bridge NSString*)q.inString;
                auto* utf=str.UTF8String;
                if (!utf || !spec()[q.inParamID].parse(utf,q.outValue)) return kAudioUnitErr_InvalidPropertyValue;
                return noErr;
            }
            if (id==kAudioUnitProperty_CocoaUI) {
                auto& info=*static_cast<AudioUnitCocoaViewInfo*>(out);
                auto* bundle=[NSBundle bundleForClass:FDAUFactory.class];
                info.mCocoaAUViewBundleLocation=(__bridge_retained CFURLRef)bundle.bundleURL;
                info.mCocoaAUViewClass[0]=(__bridge_retained CFStringRef)NSStringFromClass(FDAUFactory.class);
                return noErr;
            }
            if (id==meterProperty) {
                *static_cast<Meters*>(out)=processor.meters();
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
        if (scope!=globalScope || element!=0 || id>=N || !std::isfinite(value))
            return kAudioUnitErr_InvalidParameter;
        value=spec()[id].limit(value);
        if (offset) return offsets.push(id,value,offset);
        return Base::SetParameter(id,scope,element,value,0);
    }
    OSStatus ScheduleParameter(const AudioUnitParameterEvent* changes, UInt32 count)
        noexcept AUSDK_RTSAFE override { return events.add(changes,count); }
    OSStatus Render(AudioUnitRenderActionFlags& flags,const AudioTimeStamp& time,
                    UInt32 n) noexcept AUSDK_RTSAFE override {
        key=nullptr;
        if constexpr (hasKey) {
            auto* aux=&Input(1);
            connected=aux->IsActive();
            auto sideFlags=flags;
            if (connected && aux->PullInput(sideFlags,time,1,n)==noErr &&
                !(sideFlags&kAudioUnitRenderAction_OutputIsSilence)) {
                auto buffers=aux->GetBufferListOrError();
                if (buffers) key=&*buffers;
            }
        }
        auto result=Base::Render(flags,time,n);
        key=nullptr;
        return result;
    }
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
        NoDenormals guard;
        if (flush.exchange(false)) processor.reset();
        Float64 beat=NAN,tempo=0;
        if (CallHostBeatAndTempo(&beat,&tempo)!=noErr) { beat=NAN; tempo=0; }
        Boolean playing=true;
        if (std::isfinite(beat) && CallHostTransportState(&playing,nullptr,nullptr,nullptr,nullptr,nullptr)==noErr
            && !playing) beat=NAN;
        processor.begin({tempo,beat,connected});
        offsets.consume(events);
        auto* kl=key && key->mNumberBuffers?static_cast<const float*>(key->mBuffers[0].mData):nullptr;
        auto* kr=key && key->mNumberBuffers>=2?static_cast<const float*>(key->mBuffers[1].mData):kl;
        State s;
        for (int j=0;j<N;++j) s[j]=spec()[j].limit(GetParameter(j));
        bool pass=disabled.load(),silent=true;
        std::array<Event,N> ramps{};
        std::array<int,N> touched{};
        std::array<bool,N> changed{};
        UInt32 index=0;
        int moving=0;
        auto interpolate=[&](int j,UInt32 i) {
            auto& e=ramps[j];
            auto delta=int64_t(i)-e.start;
            s[j]=delta>=e.length?e.to:float(e.from+(e.to-e.from)*(double(delta)/e.length));
        };
        for (UInt32 i=0;i<n;++i) {
            while (index<events.size && events.queue[index].start<=i) {
                const auto& e=events.queue[index++];
                if (!changed[e.param]) touched[moving++]=int(e.param);
                changed[e.param]=true; ramps[e.param]=e;
            }
            for (int u=0;u<moving;++u) interpolate(touched[u],i);
            Frame k{kl?kl[i]:0,kr?kr[i]:0};
            auto y=processor.tick(quiet?Frame{}:Frame{l[i],r[i]},s,pass,k);
            a[i]=stereo?y.l:y.mono();
            if (stereo) b[i]=y.r;
            silent=silent && a[i]==0 && (!stereo || b[i]==0);
        }
        for (int u=0;u<moving;++u) {
            auto j=touched[u];
            interpolate(j,n);
            SetParameter(j,s[j]);
        }
        // Carry future events and unfinished ramps across variable block sizes.
        UInt32 keep=0;
        for (UInt32 j=0;j<events.size;++j) {
            auto e=events.queue[j];
            if (j>=index || (ramps[e.param].start==e.start && e.start+e.length>n)) {
                e.start-=n;
                events.queue[keep++]=e;
            }
        }
        events.size=keep;
        processor.finish();
        if (silent) flags|=kAudioUnitRenderAction_OutputIsSilence;
        else flags&=~kAudioUnitRenderAction_OutputIsSilence;
        return noErr;
    }
};
} // namespace
AUSDK_COMPONENT_ENTRY(ausdk::AUBaseFactory,EchoRelayEffect)

namespace {
void sendGesture(AudioUnit unit,int p, AudioUnitEventType type) {
    if (p==N) return;
    AudioUnitEvent e{};
    e.mEventType=type;
    e.mArgument.mParameter={unit,AudioUnitParameterID(p),globalScope,0};
    AUEventListenerNotify(nullptr,nullptr,&e);
}
}
@implementation FDAUFactory
- (unsigned)interfaceVersion { return 0; }
- (NSString*)description { return @"Echo Relay"; }
- (NSView*)uiViewForAudioUnit:(AudioUnit)au withSize:(NSSize)preferred {
    using namespace fd;
    using namespace fd::ui;
    if (!au) return nil;
    Bridge bridge;
    bridge.take=[au]()->std::shared_ptr<Printer> {
        const std::lock_guard guard(printerLock);
        auto it=printers.find(au);
        return it==printers.end()?nullptr:it->second.lock();
    };
    bridge.read=[au]{
        Snapshot s;
        for (int i=0;i<N;++i) AudioUnitGetParameter(au,i,globalScope,0,&s.values[i]);
        UInt32 disabled=0,size=sizeof(disabled);
        AudioUnitGetProperty(au,kAudioUnitProperty_BypassEffect,globalScope,0,&disabled,&size);
        s.bypass=disabled!=0;
        size=sizeof(s.meters);
        AudioUnitGetProperty(au,meterProperty,globalScope,0,&s.meters,&size);
        return s;
    };
    bridge.begin=[au](int p){ sendGesture(au,p,kAudioUnitEvent_BeginParameterChangeGesture); };
    bridge.end=[au](int p){ sendGesture(au,p,kAudioUnitEvent_EndParameterChangeGesture); };
    bridge.write=[au](int p,float v){
        if (p==N) {
            UInt32 off=v>=.5;
            AudioUnitSetProperty(au,kAudioUnitProperty_BypassEffect,globalScope,0,&off,sizeof(off));
            AudioUnitEvent event{};
            event.mEventType=kAudioUnitEvent_PropertyChange;
            event.mArgument.mProperty={au,kAudioUnitProperty_BypassEffect,globalScope,0};
            AUEventListenerNotify(nullptr,nullptr,&event);
            return;
        }
        AudioUnitParameter param{au,AudioUnitParameterID(p),globalScope,0};
        AUParameterSet(nullptr,nullptr,&param,v,0);
    };
    return [[FDPanel alloc] initWithBridge:std::move(bridge)];
}
@end
