#include "public.sdk/source/vst/vstsinglecomponenteffect.h"
#include "public.sdk/source/main/pluginfactory.h"
#include "base/source/fstreamer.h"
#include "pluginterfaces/base/ustring.h"
#include "pluginterfaces/vst/ivstplugview.h"
#include "pluginterfaces/vst/ivstparameterchanges.h"
#include "pluginterfaces/vst/ivstprocesscontext.h"
#include "Panel.h"
#include <cstring>
#include <type_traits>

namespace {
using namespace Steinberg;
using namespace Steinberg::Vst;
using namespace warp::ui;

double canonical(ParamID id, double v) noexcept {
    if (id==warp::mode) return warp::normalizeMode(warp::normalizedMode(v));
    if (id==warp::bypass) return v>=.5;
    return std::isfinite(v) ? std::clamp(v,0.,1.) : 0.;
}

// VST3 automation is a sequence of piecewise linear segments. A discrete
// change takes effect at its sample offset. No event buffers are copied.
struct Lane {
    IParamValueQueue* queue=nullptr;
    int32 idx=0,size=0,prev=-1,next=0;
    double value=0,destination=0,step=0;
    void advance() noexcept {
        while (idx<size) {
            if (queue->getPoint(idx++,next,destination)!=kResultOk || !std::isfinite(destination))
                continue;
            next=std::max(0,next);
            destination=std::clamp(destination,0.,1.);
            step=next>prev ? (destination-value)/(double(next)-prev) : 0;
            return;
        }
        queue=nullptr;
    }
    void attach(IParamValueQueue* q) noexcept { queue=q; size=q->getPointCount(); advance(); }
    double at(int32 sample,bool continuous=false) noexcept {
        while (queue && next<=sample) {
            prev=next;
            value=destination;
            advance();
        }
        return queue && continuous ? value+(double(sample)-prev)*step : value;
    }
};

class Effect : public SingleComponentEffect {
public:
    static FUnknown* make(void*) { return static_cast<IComponent*>(new Effect); }
    tresult PLUGIN_API initialize(FUnknown* origin) override {
        auto result=SingleComponentEffect::initialize(origin);
        if (result!=kResultOk) return result;
        addAudioInput(STR16("Input"),SpeakerArr::kStereo);
        addAudioOutput(STR16("Output"),SpeakerArr::kStereo);
        auto* amount=new RangeParameter(STR16("Build"),warp::build,STR16("%"),0.,100.,0.);
        amount->setPrecision(1);
        parameters.addParameter(amount);
        auto* list=new StringListParameter(STR16("Mode"),warp::mode);
        for (const auto& p:warp::programs) {
            String128 name{};
            UString(name,128).fromAscii(p.name);
            list->appendString(name);
        }
        parameters.addParameter(list);
        parameters.addParameter(STR16("Bypass"),nullptr,1,0.,
            ParameterInfo::kCanAutomate|ParameterInfo::kIsBypass,warp::bypass);
        processContextRequirements.needTempo().needProjectTimeMusic().needTransportState();
        return kResultOk;
    }
    tresult PLUGIN_API setBusArrangements(SpeakerArrangement* in,int32 ni,
                                          SpeakerArrangement* out,int32 no) override {
        if (!in || !out || ni!=1 || no!=1 || *in!=*out ||
            (*in!=SpeakerArr::kMono && *in!=SpeakerArr::kStereo)) return kResultFalse;
        return SingleComponentEffect::setBusArrangements(in,ni,out,no);
    }
    tresult PLUGIN_API canProcessSampleSize(int32 size) override {
        return size==kSample32 || size==kSample64 ? kResultTrue : kResultFalse;
    }
    tresult PLUGIN_API setupProcessing(ProcessSetup& setup) override {
        if (!(setup.sampleRate>=8000 && setup.sampleRate<=768000)) return kResultFalse;
        auto result=SingleComponentEffect::setupProcessing(setup);
        if (result!=kResultOk) return result;
        try { fx.prepare(setup.sampleRate); } catch (...) { return kOutOfMemory; }
        return kResultOk;
    }
    tresult PLUGIN_API setActive(TBool) override { fx.reset(); return kResultOk; }
    tresult PLUGIN_API setProcessing(TBool active) override {
        if (!active) fx.reset();
        return kResultOk;
    }
    uint32 PLUGIN_API getTailSamples() override {
        return uint32((fx.sampleRate()>0?fx.sampleRate():48000)*warp::tailSeconds);
    }

    ParamValue PLUGIN_API getParamNormalized(ParamID id) override {
        return id<warp::count ? values[id].load(std::memory_order_relaxed) : 0.;
    }
    tresult PLUGIN_API setParamNormalized(ParamID id,ParamValue v) override {
        if (id>=warp::count || !std::isfinite(v)) return kInvalidArgument;
        v=canonical(id,v);
        values[id].store(v,std::memory_order_relaxed);
        return SingleComponentEffect::setParamNormalized(id,v);
    }
    tresult PLUGIN_API getState(IBStream* stream) override {
        if (!stream) return kInvalidArgument;
        IBStreamer blob(stream,kLittleEndian);
        if (!blob.writeInt32(0x57313201)) return kResultFalse;
        for (auto& p:values) if (!blob.writeDouble(p.load())) return kResultFalse;
        return kResultOk;
    }
    tresult PLUGIN_API setState(IBStream* stream) override {
        if (!stream) return kInvalidArgument;
        IBStreamer blob(stream,kLittleEndian);
        int32 tag=0;
        std::array<double,warp::count> saved{};
        if (!blob.readInt32(tag) || tag!=0x57313201) return kResultFalse;
        for (auto& p:saved) if (!blob.readDouble(p) || !std::isfinite(p)) return kResultFalse;
        for (ParamID i=0;i<warp::count;++i) setParamNormalized(i,saved[i]);
        resetOnRender.store(true);
        return kResultOk;
    }
    tresult PLUGIN_API setComponentState(IBStream* stream) override { return setState(stream); }

    using Lanes=std::array<Lane,warp::count>;
    template<typename T>
    void render(ProcessData& data,T** input,T** output,Lanes& lanes) noexcept {
        const auto nc=data.outputs[0].numChannels;
        auto& bus=data.outputs[0];
        const int32 channels=data.numInputs>0 && data.inputs?data.inputs[0].numChannels:0;
        const uint64 quiet=channels>0 ? data.inputs[0].silenceFlags : 3;
        const T* left=input && channels>=1 && !(quiet&1)?input[0]:nullptr;
        const T* right=input && channels>=2 && !(quiet&2)?input[1]:nullptr;
        bus.silenceFlags=(1u<<nc)-1;
        for (int32 i=0;i<data.numSamples;++i) {
            const T a=left && std::isfinite(left[i])?left[i]:0;
            const T b=channels==1?a:right && std::isfinite(right[i])?right[i]:0;
            warp::Settings s{warp::unit(lanes[0].at(i,true)),warp::normalizedMode(lanes[1].at(i)),
                              lanes[2].at(i)>=.5};
            const bool off=s.mutedFX || s.amount==0;
            auto r=fx.tick({float(a),float(b)},s);
            // The 64-bit path must also null exactly at zero.
            const T l=off?a:T(nc==1?.5f*(r.l+r.r):r.l);
            if (output[0]) output[0][i]=l;
            if (l!=0) bus.silenceFlags&=~uint64(1);
            if (nc==2) {
                const T v=off?b:T(r.r);
                if (output[1]) output[1][i]=v;
                if (v!=0) bus.silenceFlags&=~uint64(2);
            }
        }
    }
    tresult PLUGIN_API process(ProcessData& data) override {
        warp::QuietFloats quiet;
        Lanes lanes;
        for (int i=0;i<warp::count;++i) lanes[i].value=values[i].load(std::memory_order_relaxed);
        if (auto* moves=data.inputParameterChanges) {
            auto n=moves->getParameterCount();
            for (int32 i=0;i<n;++i)
                if (auto* lane=moves->getParameterData(i); lane && lane->getParameterId()<warp::count)
                    lanes[lane->getParameterId()].attach(lane);
        }
        if (resetOnRender.exchange(false)) fx.reset();
        if (data.numSamples>0 && data.numOutputs>0 && data.outputs) {
            double bpm=0,beat=NAN;
            if (const auto* c=data.processContext) {
                if (c->state&ProcessContext::kTempoValid) bpm=c->tempo;
                if ((c->state&ProcessContext::kPlaying) && (c->state&ProcessContext::kProjectTimeMusicValid))
                    beat=c->projectTimeMusic;
            }
            if (fx.sampleRate()==0) return kNotInitialized;
            fx.begin(bpm,beat);
            auto* in=data.numInputs>0 && data.inputs ? data.inputs : nullptr;
            auto& out=data.outputs[0];
            if (out.numChannels>0 && out.numChannels<=2 && out.channelBuffers32) {
                if (data.symbolicSampleSize==kSample64)
                    render(data,in?in->channelBuffers64:nullptr,out.channelBuffers64,lanes);
                else render(data,in?in->channelBuffers32:nullptr,out.channelBuffers32,lanes);
            }
            fx.end();
        }
        for (int i=0;i<warp::count;++i) if (lanes[i].size)
            values[i].store(canonical(i,lanes[i].at(INT32_MAX)),std::memory_order_relaxed);
        return kResultOk;
    }
    IPlugView* PLUGIN_API createView(FIDString name) override;
    Snapshot snapshot() {
        return {{warp::unit(getParamNormalized(warp::build)),warp::normalizedMode(getParamNormalized(warp::mode)),
                 getParamNormalized(warp::bypass)>=.5},fx.meters().read()};
    }
    double zoom=1;
private:
    warp::Processor fx;
    static_assert(std::atomic<double>::is_always_lock_free);
    std::array<std::atomic<double>,warp::count> values{};
    std::atomic<bool> resetOnRender{false};
};

class Editor final : public EditorView, public IParameterFinder {
    Effect& plugin;
    __strong W12Panel* panel=nil;
public:
    explicit Editor(Effect& e) : EditorView(&e), plugin(e) {
        rect={0,0,int32(std::round(width*e.zoom)),int32(std::round(height*e.zoom))};
    }
    ~Editor() override { detach(); }
    OBJ_METHODS(Editor,EditorView)
    DEFINE_INTERFACES
        DEF_INTERFACE(IParameterFinder)
    END_DEFINE_INTERFACES(EditorView)
    REFCOUNT_METHODS(EditorView)

    tresult PLUGIN_API isPlatformTypeSupported(FIDString type) override {
        return type && std::strcmp(type,kPlatformTypeNSView)==0?kResultTrue:kResultFalse;
    }
    tresult PLUGIN_API attached(void* parent,FIDString type) override {
        if (!parent || panel || isPlatformTypeSupported(type)!=kResultTrue) return kResultFalse;
        @autoreleasepool {
            Bridge b;
            b.read=[this]{ return plugin.snapshot(); };
            b.begin=[this](warp::Parameter p){ plugin.beginEdit(p); };
            b.set=[this](warp::Parameter p,double v) {
                plugin.setParamNormalized(p,v);
                plugin.performEdit(p,v);
            };
            b.end=[this](warp::Parameter p){ plugin.endEdit(p); };
            b.resize=[this](double z) {
                if (!plugFrame) return;
                ViewRect target{0,0,int32(std::round(width*z)),int32(std::round(height*z))};
                plugFrame->resizeView(this,&target);
            };
            panel=[[W12Panel alloc] initWithBridge:std::move(b)
                                        sky:loadSky([NSBundle bundleForClass:W12Panel.class])];
            panel.frame=NSMakeRect(0,0,rect.getWidth(),rect.getHeight());
            [(__bridge NSView*)parent addSubview:panel];
        }
        return EditorView::attached(parent,type);
    }
    void detach() {
        if (panel) { [panel disconnect]; [panel removeFromSuperview]; panel=nil; }
    }
    tresult PLUGIN_API removed() override { detach(); return EditorView::removed(); }
    tresult PLUGIN_API canResize() override { return kResultTrue; }
    tresult PLUGIN_API checkSizeConstraint(ViewRect* r) override {
        if (!r) return kInvalidArgument;
        auto w=std::clamp(r->getWidth(),int32(640),int32(1728));
        r->right=r->left+w;
        r->bottom=r->top+int32(std::round(w*double(height)/width));
        return kResultTrue;
    }
    tresult PLUGIN_API onSize(ViewRect* r) override {
        if (!r) return kInvalidArgument;
        plugin.zoom=std::clamp(double(r->getWidth())/width,.6667,1.8);
        if (panel) panel.frame=NSMakeRect(0,0,r->getWidth(),r->getHeight());
        return EditorView::onSize(r);
    }
    tresult PLUGIN_API findParameter(int32 x,int32 y,ParamID& result) override {
        int idx=parameterAtPoint(NSMakePoint(x,y),NSMakeSize(rect.getWidth(),rect.getHeight()));
        if (idx<0) return kResultFalse;
        result=ParamID(idx);
        return kResultTrue;
    }
};

IPlugView* Effect::createView(FIDString name) {
    if (!name || std::strcmp(name,ViewType::kEditor)) return nullptr;
    return new Editor(*this);
}
} // namespace

BEGIN_FACTORY("Flight Deck","","",PFactoryInfo::kUnicode)
DEF_CLASS2(INLINE_UID(0xA3802CE1,0x7F4A4D35,0xB41150E8,0x76025812),
           PClassInfo::kManyInstances,kVstAudioEffectClass,"Warp 12",0,
           "Fx|Delay|Reverb|Modulation","1.2.0",kVstVersionString,Effect::make)
END_FACTORY
