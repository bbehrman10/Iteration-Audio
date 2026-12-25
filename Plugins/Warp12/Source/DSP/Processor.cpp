#include "Processor.h"
#include "Network.h"
#if defined(__x86_64__)
#include <xmmintrin.h>
#endif

namespace warp {

QuietFloats::QuietFloats() noexcept {
#if defined(__aarch64__)
    asm volatile ("mrs %0, fpcr" : "=r" (saved));
    auto next = saved | (std::uint64_t(1)<<24);
    asm volatile ("msr fpcr, %0" : : "r" (next));
#elif defined(__x86_64__)
    saved = _mm_getcsr();
    _mm_setcsr(unsigned(saved) | 0x8040);
#endif
}
QuietFloats::~QuietFloats() {
#if defined(__aarch64__)
    asm volatile ("msr fpcr, %0" : : "r" (saved));
#elif defined(__x86_64__)
    _mm_setcsr(unsigned(saved));
#endif
}

using namespace network;
namespace {
inline float clean(float x) noexcept { return std::isfinite(x) ? x : 0; }
inline float protect(float x) noexcept {
    // A soft peak knee on the active signal. Never in the dry path.
    float d=std::abs(x)-.82f;
    if (d<=0) return x;
    return std::copysign(.82f+.17f*std::tanh(d/.17f),x);
}
inline Frame color(Frame x, float amount) noexcept {
    const auto shape=[=](float a) {
        float k=amount*amount;
        return a*(1+.31f*amount)/(1+k*std::abs(a));
    };
    return {shape(x.l),shape(x.r)};
}

// Stereo-linked broad-band tracking with reduced sensitivity to sub-bass.
// A restricted correction window preserves intentional rhythm and tails.
struct Level {
    OnePole in, out;
    float inEnergy=0,outEnergy=0, smooth=1, want=1;
    float high=0, average=0, glide=0;
    void configure(float fs) noexcept {
        high=pole(122,fs); average=timePole(.209f,fs); glide=timePole(.088f,fs);
    }
    void reset() noexcept { in=out={}; inEnergy=outEnergy=0; smooth=want=1; }
    float tick(Frame src, Frame mixed, float amount, bool update) noexcept {
        Frame a=src-in.low(src,high)*.78f, b=mixed-out.low(mixed,high)*.78f;
        inEnergy+=average*(a.power()-inEnergy);
        outEnergy+=average*(b.power()-outEnergy);
        if (update) {
            const float match=std::sqrt((inEnergy+1e-7f)/(outEnergy+1e-7f));
            want=std::clamp(match*(1.f+(.197f-.111f*amount)*amount),1.f-.55f*amount,1.f+1.75f*amount);
        }
        smooth+=glide*(want-smooth);
        return smooth;
    }
};
} // namespace

class Processor::Core {
public:
    float rate=0;
    Display display;
    Frame peaks;
    double phase=0, increment=0;
    Clock clock;
    Line<Frame> delay, jet;
    GrainPair pitch;
    Hall room;
    Level level;
    Frame wetReturn;
    SVF mainHP, focusLP, hpA, hpB, feedbackHP, fieldHP;
    Coeff sweep, focus, highA, highB, repeatHP, diffuseHP, resample;
    OnePole dark, flangeTone;
    float damp=0, jetPole=0, step=0, x=0, fade=1, fadeStep=0;
    float decay=0, pDelta=0, sustain=0, cutoff=0, pan=0, pulse=1;
    float ll=0, lr=0, speedL=0, speedR=0, panDelta=0, pulseDelta=0;
    int which=-1, control=0;
    Patch start{}, patch{};
    bool active=false;

    void prepare(double sr) {
        rate=std::isfinite(sr) ? float(std::clamp(sr,8000.,768000.)) : 48000.f;
        step=timePole(.004f,rate);
        fadeStep=1.f/(.041f*rate);
        decay=std::exp(-1/(.235f*rate));
        repeatHP=Coeff::make(210,.707f,rate);
        jetPole=pole(11100,rate);
        delay.size(int(rate*6)+4);
        jet.size(int(rate*.016f));
        pitch.prepare(rate);
        room.prepare(rate);
        level.configure(rate);
        clock.prepare(rate);
        reset();
    }
    void reset() noexcept {
        display={}; peaks={}; phase=0; increment=defaultBpm/(60*rate);
        clock.sync(rate,defaultBpm);
        invalidate();
    }
    void invalidate() noexcept {
        active=false; which=-1; control=0;
        delay.reset(); jet.reset(); room.reset(); pitch.reset(); level.reset();
        mainHP=focusLP=hpA=hpB=feedbackHP=fieldHP={};
        dark=flangeTone={};
        wetReturn={}; x=0; cutoff=0;
        clock.snap();
    }
    void begin(double bpm,double beat) noexcept {
        display.sync=std::isfinite(bpm) && bpm>0;
        bpm=display.sync ? std::clamp(bpm,20.,999.) : defaultBpm;
        display.bpm=float(bpm);
        increment=bpm/(60.*rate);
        if (std::isfinite(beat)) phase=beat-std::floor(beat/8.)*8.;
        clock.sync(rate,bpm);
    }
    static constexpr int quantum=16;
    void update(bool first) noexcept {
        auto& tgt=programs[which].patch;
        if (fade<1) {
            fade=std::min(1.f,fade+quantum*fadeStep);
            patch=Patch::mix(start,tgt,fade);
        }
        const auto& p=patch;
        const float z=x*(1.90f-.90f*x);
        cutoff=14.f*std::exp(std::log(p.cutoff/14.f)*(.85f*x+.15f*z));
        sweep=Coeff::make(cutoff,blend(.707f,p.q,z),rate);
        focus=Coeff::make(blend(.46f*rate, std::max(2500.f,p.cutoff*1.7f), p.focus*z*z),.72f,rate);
        // A fourth-order Butterworth pair protects *all* time-based sends.
        const float edge=std::max(200.f,cutoff*.87f);
        highA=Coeff::make(edge,.5411961f,rate);
        highB=Coeff::make(edge,1.306563f,rate);
        diffuseHP=Coeff::make(std::max(155.f,cutoff*.72f),.77f,rate);
        damp=pole(p.brightness,rate);
        room.set(blend(.85f,p.seconds,z),p.brightness,.38f+.62f*z);
        float semis=p.semitones*blend(1.f,x,p.climb);
        pDelta=std::exp2(semis/12.f)-1;
        resample=Coeff::make(rate*.425f/std::max(1.f,1+pDelta),.704f,rate);
        sustain=blend(.13f,p.feedback,z);
        const float angle=float(phase)*pi;
        const float turn=std::sin(angle);
        float swing=.5f+.5f*std::cos(angle*4.f);
        if (p.roll>0) {
            // Fade between nested, beat-aligned gates. The downbeat stays
            // open at every rate, including midway through a rate change.
            const float r=p.roll*x;
            const float twice=(2*swing-1)*(2*swing-1);
            const float four=(2*twice-1)*(2*twice-1);
            swing=blend(swing,twice,unit((r-.40f)*6.25f));
            swing=blend(swing,four,unit((r-.78f)*7.14f));
        }
        const float gate=1+p.pulse*z*((.10f+1.43f*swing*swing)-1);
        const float depth=p.pan*z;
        float l=(.48f+(5.5f-4.7f*x)*(.52f+.48f*std::sin(angle*.25f+4.4f*x)))*rate*.001f;
        float r=(.59f+(5.9f-4.8f*x)*(.52f+.48f*std::sin(angle*.25f+.89f+4.4f*x)))*rate*.001f;
        if (first) { ll=l; lr=r; pan=turn*depth; pulse=gate; }
        speedL=(l-ll)/quantum;
        speedR=(r-lr)/quantum;
        panDelta=(turn*depth-pan)/quantum;
        pulseDelta=(gate-pulse)/quantum;
    }
    Frame process(Frame src, Settings s) noexcept {
        const int choice=modeIndex(s.program);
        const float target=unit(s.amount);
        bool first=!active;
        if (first) {
            active=true;
            which=choice; patch=programs[which].patch; fade=1;
            pan=0; pulse=1; control=0;
            clock.snap();
        } else if (choice!=which) {
            which=choice;
            start=patch; fade=0;
        }
        x+=step*(target-x);
        const bool refresh=control==0;
        if (refresh) update(first);
        control=(control+1)&(quantum-1);
        const auto& p=patch;
        const float z=x*(1.90f-.90f*x);
        ll+=speedL; lr+=speedR; pan+=panDelta; pulse+=pulseDelta;
        const float engage=std::min(1.f,x*7.5f);
        Frame main=mainHP.high(src,sweep);
        Frame focused=focusLP.low(main,focus);
        main=blend(src,blend(main,focused,p.focus*z),engage);

        Frame send=hpB.high(hpA.high(src,highA),highB);
        send=blend(send,send.width(p.width),.73f*z);
        Frame flange{jet.read(ll).l,jet.read(lr).r};
        jet.push(flangeTone.low(send+flange*(z*p.comb),jetPole));
        Frame metal=flange*(p.flange*z);

        clock.advance();
        Frame repeat=clock.read(delay,p);
        repeat=dark.low(repeat,damp);
        const float ping=p.bounce;
        Frame feed=blend(repeat,repeat.swap(),ping);
        const float stereoPush=.57f*ping*ping;
        Frame tapIn{send.l*(1+stereoPush*.44f), send.r*(1-stereoPush)};
        Frame shifted=pitch.process(send+feed*.49f+wetReturn*(p.shimmer*.38f),pDelta,resample);
        Frame sh=shifted*(p.pitch*z);
        Frame regen=blend(feed,shifted,(.62f*p.pitch+.23f*p.shimmer)*z);
        Frame loop=feedbackHP.high(regen,repeatHP);
        delay.push(color(tapIn+loop*sustain, .17f+p.drive*.42f*z));
        Frame slap=repeat*(p.echo*z);

        Frame diffuse=room.tick(send+slap*.63f+metal*.24f+shifted*(p.shimmer*z*.73f));
        wetReturn=fieldHP.high(diffuse,diffuseHP);
        Frame field=wetReturn.width(p.width)*(p.space*z);
        Frame out=(main*blend(1.f,p.dry,z)+metal+sh+slap)*pulse;
        // Constant power sweep. Keep the diffused return off the pan bus.
        out={out.l*std::sqrt(1.f-pan),out.r*std::sqrt(1.f+pan)};
        out=out+field*blend(1.f,pulse,.66f);
        out=color(out,p.drive*z);
        float makeup=level.tick(src,out,z,refresh);
        out=out*makeup;
        out=blend(out,{protect(out.l),protect(out.r)},std::min(1.f,x*45.f));
        return out;
    }

    Frame tick(Frame input,Settings s) noexcept {
        Frame y{clean(input.l),clean(input.r)};
        if (s.mutedFX || !(s.amount>0) || !std::isfinite(s.amount)) {
            if (active) invalidate();
        } else {
            y=process({std::clamp(y.l,-8.f,8.f),std::clamp(y.r,-8.f,8.f)},s);
            if (!std::isfinite(y.l+y.r)) { y={}; invalidate(); }
        }
        phase+=increment;
        if (phase>=8) phase-=8;
        peaks={std::max(peaks.l*decay,std::abs(y.l)),std::max(peaks.r*decay,std::abs(y.r))};
        return y;
    }
};

Processor::Processor() : dsp(std::make_unique<Core>()) {}
Processor::~Processor() = default;
void Processor::prepare(double rate) { dsp->prepare(rate); end(); }
void Processor::reset() noexcept { if (dsp->rate>0) dsp->reset(); end(); }
double Processor::sampleRate() const noexcept { return dsp->rate; }
void Processor::begin(double bpm, double beat) noexcept { dsp->begin(bpm,beat); }
Frame Processor::tick(Frame input, Settings settings) noexcept { return dsp->tick(input,settings); }
void Processor::end() noexcept {
    dsp->display.left=dsp->peaks.l;
    dsp->display.right=dsp->peaks.r;
    dsp->display.cutoff=dsp->cutoff;
    screen.publish(dsp->display);
}
} // namespace warp
