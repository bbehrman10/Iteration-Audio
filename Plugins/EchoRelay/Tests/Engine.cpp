#include "Preview.h"
#include <cassert>
#include <chrono>
#include "Specific.h"
using namespace fd;
using namespace fd::demo;
namespace {
void checkControls() {
    assert(factory().size()==12);
    int id=0;
    for (auto& preset:factory()) {
        auto s=preset.values;
        sanitize(s); assert(preset.values==s && matchPreset(s)==id++);
        for (int i=0;i<N;++i) {
            auto& p=spec()[i];
            assert(!p.label.empty() && p.high>p.low && p.toUnit(p.low)==0);
            assert(std::abs(p.toUnit(p.high)-1)<.000001);
            assert(p.fromUnit(p.toUnit(s[i]))==s[i]);
            assert(p.limit(NAN)==p.initial);
            float y=0; assert(p.parse(p.display(s[i]),y));
            assert(std::abs(y-s[i])<=.5001f*std::pow(10.f,-p.precision));
            assert(!p.parse("not a value",y));
            for (int k=0;k<=100;++k) {
                float x=p.fromUnit(k*.01);
                assert(x>=p.low && x<=p.high);
                assert(std::abs(x-p.fromUnit(p.toUnit(x)))<.00001f*std::max(1.f,p.high));
            }
        }
    }
}
void controlsAtRate(double sr) {
    Engine fx; fx.prepare(sr);
    auto n=std::size_t(sr*.165);
    auto latency=latencyFor(sr);
    Scatter rnd;
    std::vector<Frame> test(n);
    for (auto& x:test) x={rnd.signedValue()*.23f,rnd.signedValue()*.23f};
    State settings=initial(); settings[Mix]=0; settings[Output]=10;
    for (int pass=0;pass<=1;++pass) {
        fx.reset();
        if (pass) settings[Mix]=100;
        for (std::size_t i=0;i<n;++i) {
            if (!(i%113)) fx.begin({133,double(i)*133/(60*sr),true});
            auto y=fx.tick(test[i],settings,pass,{.5f,.1f});
            auto dry=i<std::size_t(latency)?Frame{}:test[i-latency];
            assert((dry-y).peak()==0);
            if (i%113==112) fx.finish();
        }
    }
    double energy=0;
    for (auto& preset:factory()) {
        fx.reset(); fx.begin({172,0,hasKey});
        for (std::size_t i=0;i<n;++i) {
            auto y=fx.tick(test[i],preset.values,false,i<n/4?Frame{.6f,.6f}:Frame{});
            assert(std::isfinite(y.l+y.r) && y.peak()<8);
            energy+=y.power();
        }
        fx.finish();
    }
    assert(energy>10);
    for (int block=0;block<300;++block) {
        for (int i=0;i<N;++i) settings[i]=spec()[i].fromUnit(block%9==3?1:rnd.next());
        fx.begin({block%8==0?NAN:201.,block%9==1?-99.:NAN,true});
        for (int i=0;i<137;++i) {
            auto x=i==2?Frame{NAN,INFINITY}:test[i];
            auto y=fx.tick(x,settings,false,test[200+i]);
            assert(std::isfinite(y.l) && std::isfinite(y.r));
        }
        fx.finish();
        auto m=fx.meters();
        assert(std::isfinite(m.before.peak()+m.after.peak()+m.phase+m.amount+m.aux));
    }
    fx.reset(); fx.begin({120,0,false});
    for (int i=0;i<10000;++i) assert(fx.tick({},initial()).peak()==0);
}
void exportTest() {
    auto raw=std::make_shared<Clip>();
    raw->sampleRate=44100;
    Scatter random;
    for (int j=0;j<49343;++j) raw->frames.push_back({random.signedValue()*.12f,random.signedValue()*.08f});
    raw->scan();
    auto bpm=raw->estimateTempo();
    assert(bpm>=20 && bpm<=400);
    Plan p{raw,{},factory()[1].values,140};
    for (int dry:{0,1,2}) {
        p.tail=dry==2;
        p.extraSeconds=.3;
        p.bypass=dry==1;
        assert(p.length()==raw->frames.size()+(dry==2?13230:0));
        Bounce a(p),b(p);
        std::vector<float> l(p.length()+257),r(l.size()),x(l.size()),y(l.size());
        auto n=a.read(l.data(),r.data(),int(l.size()));
        assert(n==int(p.length()));
        std::size_t i=0;
        while (auto got=b.read(x.data()+i,y.data()+i,257)) i+=got;
        assert(i==p.length());
        for (std::size_t j=0;j<i;++j) {
            assert(std::abs(l[j]-x[j])<1.e-4f && std::abs(r[j]-y[j])<1.e-4f);
            if (dry==1) assert(l[j]==raw->frames[j].l && r[j]==raw->frames[j].r);
        }
        if (p.tail) assert(l[p.length()-1]==0 && r[p.length()-1]==0);
    }
}
}
int main() {
    NoDenormals guard;
    checkControls();
    for (int rate:{8000,32000,44100,48000,88200,96000,192000,384000}) controlsAtRate(rate);
    exportTest(); specificTests();
    Engine fx; fx.prepare(48000);
    auto begin=std::chrono::steady_clock::now();
    auto state=initial();
    for (int block=0;block<1500;++block) {
        fx.begin({128}); for (int i=0;i<256;++i) fx.tick({.1f,-.1f},state); fx.finish();
    }
    double t=std::chrono::duration<double>(std::chrono::steady_clock::now()-begin).count();
    printf("%s • all presets, 8 rates, automation, reset, exact dry path and block-size tests passed. %.1fx realtime (default)\n",title,8./t);
}
