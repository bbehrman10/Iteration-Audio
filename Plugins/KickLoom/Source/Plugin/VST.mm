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
using namespace fd;
using namespace fd::ui;

class Control final : public Parameter {
    const Param& p;
public:
    explicit Control(int i):Parameter(STR16(""),i),p(spec()[i]) {
        UString(info.title,128).fromAscii(p.label.c_str());
        UString(info.shortTitle,128).fromAscii(p.label.c_str());
        UString(info.units,128).fromAscii(p.unit.c_str());
        info.stepCount=p.steps();
        if (p.items.size()>2) info.flags|=ParameterInfo::kIsList;
        info.defaultNormalizedValue=valueNormalized=p.toUnit(p.initial);
    }
    void toString(double value,String128 out) const override {
        auto name=p.display(p.fromUnit(value),false);
        UString(out,128).fromAscii(name.c_str());
    }
    bool fromString(const TChar* text,double& v) const override {
        if (!text) return false;
        char raw[128]{}; UString(const_cast<TChar*>(text),128).toAscii(raw,127);
        float x=0; if (!p.parse(raw,x)) return false;
        v=p.toUnit(x); return true;
    }
    double toPlain(double x) const override { return p.fromUnit(x); }
    double toNormalized(double x) const override { return p.toUnit(float(x)); }
};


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

class Device final : public SingleComponentEffect {
    Controls params;
    std::atomic<bool> reload{false};
    bool ready=false;
    void reset() noexcept { io->reset(); }
public:
    std::shared_ptr<Recorder> io=std::make_shared<Recorder>();
    double zoom=1;
    static FUnknown* make(void*) { return static_cast<IComponent*>(new Device); }
    tresult PLUGIN_API initialize(FUnknown* origin) override {
        auto rc=SingleComponentEffect::initialize(origin);
        if (rc!=kResultOk) return rc;
        addAudioInput(STR16("Input"),SpeakerArr::kStereo);
        addAudioOutput(STR16("Output"),SpeakerArr::kStereo);
        for (int i=0;i<N;++i) parameters.addParameter(new Control(i));
        parameters.addParameter(STR16("Bypass"),nullptr,1,0.,
            ParameterInfo::kCanAutomate|ParameterInfo::kIsBypass,N);
        processContextRequirements.needTempo().needProjectTimeMusic().needTransportState();
        return kResultOk;
    }
    tresult PLUGIN_API setBusArrangements(SpeakerArrangement* in,int32 ni,
                                           SpeakerArrangement* out,int32 no) override {
        auto supported=[](SpeakerArrangement a){return a==SpeakerArr::kStereo || a==SpeakerArr::kMono;};
        if (!in || !out || no!=1 || ni<1 || ni>1+int(hasKey) || !supported(*in) || *in!=*out)
            return kResultFalse;
        return SingleComponentEffect::setBusArrangements(in,ni,out,no);
    }
    tresult PLUGIN_API canProcessSampleSize(int32 v) override {
        return v==kSample32 || v==kSample64?kResultTrue:kResultFalse;
    }
    tresult PLUGIN_API setupProcessing(ProcessSetup& setup) override {
        if (!(setup.sampleRate>=8000 && setup.sampleRate<=384000)) return kResultFalse;
        auto rc=SingleComponentEffect::setupProcessing(setup); if (rc!=kResultOk) return rc;
        try {
            io->prepare(setup.sampleRate);
            ready=true;
        } catch (...) { return kOutOfMemory; }
        return kResultOk;
    }
    tresult PLUGIN_API setActive(TBool) override { reset(); return kResultOk; }
    tresult PLUGIN_API setProcessing(TBool on) override { if (!on) reset(); return kResultOk; }
    uint32 PLUGIN_API getLatencySamples() override {return 0;}
    uint32 PLUGIN_API getTailSamples() override {return 0;}
    ParamValue PLUGIN_API getParamNormalized(ParamID id) override {
        if (id==N) return params.bypass.load()?1.:0.;
        return id<N?spec()[id].toUnit(params.fields[id].load()):0;
    }
    tresult PLUGIN_API setParamNormalized(ParamID id,ParamValue v) override {
        if (id>N || !std::isfinite(v)) return kInvalidArgument;
        params.set(int(id),id==N?float(v>=.5):spec()[id].fromUnit(v));
        return SingleComponentEffect::setParamNormalized(id,getParamNormalized(id));
    }
    tresult PLUGIN_API getState(IBStream* stream) override {
        if (!stream) return kInvalidArgument;
        IBStreamer file(stream,kLittleEndian);
        if (!file.writeInt32(int32(signature)) || !file.writeInt32(1) || !file.writeInt32(N)) return kResultFalse;
        for (float f:params.read()) if (!file.writeFloat(f)) return kResultFalse;
        if (!file.writeInt32(params.bypass.load())) return kResultFalse;
        // Persist only the selected sample needed to recreate the edited hit,
        // never a path or the rest of a take. Apple silicon and x86 are LE.
        auto stored=io->recall();
        auto clip=stored.source;
        if (!clip || clip->frames.empty() || (clip==starter() && stored.range==onset(*clip)))
            return file.writeInt32(0)?kResultOk:kResultFalse;
        auto r=clampTo(stored.range,clip->frames.size());
        int32 n=int32(std::min(r.size(),std::size_t(clip->sampleRate*.55)));
        TSize bytes=TSize(n)*sizeof(Frame);
        static_assert(sizeof(Frame)==8 && std::endian::native==std::endian::little);
        return file.writeInt32(n) && file.writeDouble(clip->sampleRate) &&
            file.writeRaw(clip->frames.data()+r.first,bytes)==bytes?kResultOk:kResultFalse;
    }
    tresult PLUGIN_API setState(IBStream* stream) override {
        if (!stream) return kInvalidArgument;
        IBStreamer file(stream,kLittleEndian);
        int32 tag,version,count,off; State state{};
        if (!file.readInt32(tag) || uint32(tag)!=signature || !file.readInt32(version) || version!=1 ||
            !file.readInt32(count) || count!=N) return kResultFalse;
        for (auto& f:state) if (!file.readFloat(f) || !std::isfinite(f)) return kResultFalse;
        if (!file.readInt32(off) || off<0 || off>1) return kResultFalse;
        int32 n=0;
        if (!file.readInt32(n) || n<0 || n>211200) return kResultFalse;
        fd::Audio source;
        Section range{};
        if (n>0) {
            double rate=0;
            if (!file.readDouble(rate) || !(rate>=8000 && rate<=384000) || n>rate*.55) return kResultFalse;
            auto clip=std::make_shared<Clip>(); clip->sampleRate=rate;
            try { clip->frames.resize(n); } catch (...) {return kOutOfMemory;}
            TSize bytes=TSize(n)*sizeof(Frame);
            if (file.readRaw(clip->frames.data(),bytes)!=bytes) return kResultFalse;
            for (auto x:clip->frames) if (!std::isfinite(x.l+x.r)) return kResultFalse;
            clip->scan(); source=clip; range={0,std::size_t(n)};
        }
        io->remember(source,range,true);
        for (int i=0;i<N;++i) setParamNormalized(i,spec()[i].toUnit(state[i]));
        setParamNormalized(N,off);
        reload=true; return kResultOk;
    }
    tresult PLUGIN_API setComponentState(IBStream* stream) override { return setState(stream); }

    struct Moves {
        std::array<Lane,N+1> list{};
        std::array<int,N+1> active{};
        int count=0;
        State state{};
        bool bypass=false;
        void apply(int offset) noexcept {
            for (int j=0;j<count;++j) {
                auto i=active[j]; auto& q=list[i];
                if (i==N) bypass=q.at(offset)>=.5;
                else {
                    const auto& p=spec()[i];
                    state[i]=p.fromUnit(q.at(offset,!p.stepped));
                }
            }
        }
    };
    template<typename T> static T** dataOf(AudioBusBuffers* bus) noexcept {
        if (!bus) return nullptr;
        if constexpr(std::is_same_v<T,double>) return bus->channelBuffers64;
        else return bus->channelBuffers32;
    }
    template<typename T> void render(ProcessData& data,Moves& controls) noexcept {
        auto* main=data.numInputs && data.inputs?data.inputs:nullptr;
        auto& bus=data.outputs[0]; auto** out=dataOf<T>(&bus); auto nc=bus.numChannels;
        if (!out || nc<1 || nc>2) return;
        auto channel=[](AudioBusBuffers* src,int c)->const T*{
            if (!src || src->numChannels<1) return nullptr;
            int which=src->numChannels>1?c:0;
            auto** channels=dataOf<T>(src);
            return !channels || ((src->silenceFlags>>which)&1)?nullptr:channels[which];
        };
        auto* a=channel(main,0); auto* b=channel(main,1);
        bus.silenceFlags=(1u<<nc)-1;
        auto* c=data.processContext;
        if (c && (c->state&ProcessContext::kTempoValid) && std::isfinite(c->tempo) && c->tempo>0)
            io->tempo.store(c->tempo,std::memory_order_relaxed);
        for (int i=0;i<data.numSamples;++i) {
            controls.apply(i);
            auto sample=[i](const T* p)->T { return p && std::isfinite(p[i])?p[i]:T(0); };
            auto l=sample(a),r=sample(b);
            Frame preview;
            bool audition=io->tick({float(l),float(r)},preview,controls.bypass);
            T ol=audition?T(nc==1?preview.mono():preview.l):l;
            T ore=audition?T(preview.r):r;
            if (out[0]) out[0][i]=ol;
            if (ol!=0) bus.silenceFlags&=~uint64(1);
            if (nc==2) {
                if (out[1]) out[1][i]=ore;
                if (ore!=0) bus.silenceFlags&=~uint64(2);
            }
        }
    }
    tresult PLUGIN_API process(ProcessData& data) override {
        NoDenormals guard;
        Moves moves;
        moves.state=params.read(); moves.bypass=params.bypass.load();
        if (auto* updates=data.inputParameterChanges) {
            auto n=updates->getParameterCount();
            for (int j=0;j<n;++j) {
                auto* q=updates->getParameterData(j);
                if (!q || q->getParameterId()>N) continue;
                auto id=q->getParameterId();
                if (moves.list[id].size || q->getPointCount()<1) continue;
                moves.active[moves.count++]=int(id);
                moves.list[id].value=id==N?double(moves.bypass):spec()[id].toUnit(moves.state[id]);
                moves.list[id].attach(q);
            }
        }
        if (reload.exchange(false)) reset();
        if (data.numSamples>0 && data.numOutputs && data.outputs) {
            if (!ready) return kNotInitialized;
            if (data.symbolicSampleSize==kSample64) render<double>(data,moves);
            else render<float>(data,moves);
        }
        moves.apply(INT32_MAX);
        for (int j=0;j<moves.count;++j) {
            int i=moves.active[j]; params.set(i,i==N?float(moves.bypass):moves.state[i]);
        }
        return kResultOk;
    }
    Snapshot snapshot() const { return {params.read(),params.bypass.load(),{}}; }
    IPlugView* PLUGIN_API createView(FIDString name) override;
};

class Editor final : public EditorView, public IParameterFinder {
    Device& plugin;
    __strong FDPanel* panel=nil;
public:
    explicit Editor(Device& e) : EditorView(&e), plugin(e) {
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
            b.recorder=plugin.io; b.plugin=true;
            b.dirty=[this] {plugin.setDirty(true);};
            b.read=[this]{ return plugin.snapshot(); };
            b.begin=[this](int p){ plugin.beginEdit(p); };
            b.write=[this](int p,float v) {
                double u=p==N?double(v>=.5f):spec()[p].toUnit(v);
                plugin.setParamNormalized(p,u);
                plugin.performEdit(p,u);
            };
            b.end=[this](int p){ plugin.endEdit(p); };
            b.resize=[this](double z) {
                if (!plugFrame) return;
                ViewRect target{0,0,int32(std::round(width*z)),int32(std::round(height*z))};
                plugFrame->resizeView(this,&target);
            };
            panel=[[FDPanel alloc] initWithBridge:std::move(b)];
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
        int idx=parameterAt({double(x)*width/rect.getWidth(),double(y)*height/rect.getHeight()},panel?panel.lane:0);
        if (idx<0) return kResultFalse;
        result=ParamID(idx);
        return kResultTrue;
    }
};

IPlugView* Device::createView(FIDString name) {
    if (!name || std::strcmp(name,ViewType::kEditor)) return nullptr;
    return new Editor(*this);
}
} // namespace

BEGIN_FACTORY("Iteration","","",PFactoryInfo::kUnicode)
DEF_CLASS2(INLINE_UID(0x92DD9389,0x2EE846A7,0x95DCB1B5,0x9143EA35),
           PClassInfo::kManyInstances,kVstAudioEffectClass,"Kick Loom",0,
           "Fx|Tools","1.2.0",kVstVersionString,Device::make)
END_FACTORY
