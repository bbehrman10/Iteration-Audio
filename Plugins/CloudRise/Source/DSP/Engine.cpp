#include "Engine.h"
#include "Space.h"
#include "Effect.h"

namespace fd {
using namespace network;
struct Engine::Core {
    Effect effect;
    Meters visual;
    float rate=0,fall=0,slew=0,mix=0,gain=1,gainTarget=1,gainDb=-1000;
    bool first=true;
    unsigned serial=0;
    double beat=0,increment=0;
    void reset() noexcept {
        beat=0; increment=120./(60*rate);
        visual={}; gainDb=-1000;
        first=true;
        effect.reset();
    }
};
Engine::Engine():core(std::make_unique<Core>()) { (void)spec(); }
Engine::~Engine()=default;
double Engine::sampleRate() const noexcept { return core->rate; }
void Engine::prepare(double sr) {
    if (!std::isfinite(sr)) sr=48000;
    auto& c=*core;
    c.rate=float(std::clamp(sr,8000.,384000.));
    c.fall=std::exp(-1.f/(.23f*c.rate));
    c.slew=timePole(.006f,c.rate);
    c.effect.prepare(c.rate);
    reset();
}
void Engine::reset() noexcept {
    if (core->rate>0) core->reset();
    meterFeed.publish(core->visual);
}
void Engine::begin(Context host) noexcept {
    auto& c=*core;
    auto& m=c.visual;
    m.synced=std::isfinite(host.bpm) && host.bpm>0;
    double bpm=m.synced?std::clamp(host.bpm,20.,999.):120.;
    m.bpm=float(bpm); m.keyActive=host.keyConnected;
    if (std::isfinite(host.beat)) c.beat=std::fmod(host.beat,6144.);
    c.increment=bpm/(60*c.rate);
    c.effect.begin(bpm,host.keyConnected);
}
Frame Engine::tick(Frame input,const State& s,bool bypass,Frame side) noexcept {
    auto& c=*core;
    auto& m=c.visual;
    const auto x=finite(input);
    auto bounded=[](Frame v){return Frame{std::clamp(v.l,-8.f,8.f),std::clamp(v.r,-8.f,8.f)};};
    float amount=clamp01(s[Mix]*.01f);
    if (s[Output]!=c.gainDb) {
        c.gainDb=s[Output]; c.gainTarget=dbGain(std::clamp(c.gainDb,-36.f,12.f));
    }
    if (c.first) { c.mix=amount; c.gain=c.gainTarget; c.first=false; }
    c.mix+=c.slew*(amount-c.mix);
    c.gain+=c.slew*(c.gainTarget-c.gain);
    if (!amount) c.mix=0;
    Frame dry=c.effect.dry(x);
    auto wet=c.effect.process(bounded(x),bounded(finite(side)),s,c.beat,m);
    Frame y=dry;
    if (!bypass && amount && !c.effect.transparent()) {
        y=c.effect.mix(dry,wet,std::clamp(c.mix,0.f,1.f))*c.gain;
        y=c.effect.ceiling(y,c.mix);
    }
    if (!std::isfinite(y.l+y.r)) { y={}; c.reset(); }
    c.beat+=c.increment;
    if (c.beat>=6144.) c.beat-=6144.;
    m.before={std::max(std::abs(x.l),m.before.l*c.fall),std::max(std::abs(x.r),m.before.r*c.fall)};
    m.after={std::max(std::abs(y.l),m.after.l*c.fall),std::max(std::abs(y.r),m.after.r*c.fall)};
    c.effect.monitor(dry,y,m);
    return y;
}
bool Engine::transparent() const noexcept { return core->effect.transparent(); }
void Engine::finish() noexcept {
    core->effect.finish(core->visual);
    core->visual.serial=++core->serial;
    meterFeed.publish(core->visual);
}
} // namespace fd

