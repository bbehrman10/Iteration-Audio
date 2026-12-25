#include "Processor.h"
#include "Network.h"
#include "Preview.h"

#include <array>
#include <bit>
#include <cassert>
#include <chrono>
#include <cstdio>
#include <limits>
#include <random>
using namespace warp;

namespace {
void same(Frame x,Frame y) {
    assert(std::bit_cast<std::uint64_t>(x)==std::bit_cast<std::uint64_t>(y));
}
void delays() {
    using namespace network;
    for (float fs:{8000,44100,48000,88200,96000,192000}) {
        Line<Frame> line;
        line.size(int(fs*6)+4);
        Clock clk;
        for (double bpm:{20.,65.,110.4,128.,174.,271.,399.}) {
            clk.prepare(fs); clk.sync(fs,bpm);
            line.reset();
            std::array<double,3> total{},moments{};
            const double single=fs*60./bpm;
            for (int n=0;n<int(2*single)+5;++n) {
                for (int k=0;k<3;++k) {
                    Patch p{}; p.eighth=k==0; p.quarter=k==1; p.half=k==2;
                    auto v=clk.read(line,p);
                    assert(v.r==0);
                    total[k]+=v.l; moments[k]+=n*v.l;
                }
                line.push({n==0?1.f:0.f,0});
            }
            for (int i=0;i<3;++i) {
                assert(std::abs(total[i]-1)<.0001);
                assert(std::abs(moments[i]/total[i]-single*std::exp2(i-1))<.1);
            }
        }
    }
    puts("Delay taps • 126 rate / tempo / division pairs within 0.1 sample");
}
void filters() {
    using namespace network;
    for (float fs:{8000,44100,48000,96000,192000}) {
        SVF one,two;
        Coeff first=Coeff::make(200,.5411961f,fs),second=Coeff::make(200,1.306563f,fs);
        // DC rejection and the transfer function evaluated from an impulse.
        std::array<double,3> re{}, im{}, hz{50,200,1000};
        for (int i=0;i<fs*.15;++i) {
            auto y=two.high(one.high({i==0?1.f:0.f,1.f},first),second);
            for (int j=0;j<3;++j) {
                double a=2*std::numbers::pi*i*hz[j]/fs;
                re[j]+=y.l*std::cos(a); im[j]+=y.l*std::sin(a);
            }
            if (i>.13*fs) assert(std::abs(y.r)<.0001);
        }
        auto db=[&](int i){return 20*std::log10(std::hypot(re[i],im[i]));};
        assert(db(0)<-47 && std::abs(db(1)+3.01)<.1 && std::abs(db(2))<.05);
    }
    puts("Echo send • fourth-order high-pass, 200 Hz corner, >47 dB rejection at 50 Hz");
}
void dry() {
    Processor fx;
    fx.prepare(48000);
    for (int mode=0;mode<numModes;++mode) {
        for (bool bypassed:{false,true}) {
            fx.begin(128,0);
            for (int i=0;i<64000;++i) fx.tick({i%2?.12f:-.21f,i%7?.17f:-.13f},{.91f,mode,false});
            for (int i=0;i<200;++i) {
                Frame input{.231f*i-.02f,-.118f*i};
                same(input,fx.tick(input,{bypassed?.83f:0.f,mode,bypassed}));
            }
            fx.begin(128,2);
            for (int i=0;i<78000;++i) {
                Frame y=fx.tick({},{.82f,mode,false});
                assert(y.l==0 && y.r==0);
            }
        }
    }
    puts("Clean drop • 12 modes, dry and bypass null exactly, no old tails on re-entry");
}
void throughput() {
    Processor fx;
    fx.prepare(48000);
    std::mt19937 gen{8972};
    std::uniform_real_distribution<float> noise{-1,1};
    const auto start=std::chrono::steady_clock::now();
    for (int m=0;m<12;++m) {
        fx.reset(); fx.begin(120,0);
        double head=0,tail=0;
        for (int j=0;j<48000*26;++j) {
            Frame x=j<48000?Frame{noise(gen),noise(gen)}:Frame{};
            auto y=fx.tick(x,{1,m,false});
            assert(std::isfinite(y.l+y.r));
            if (j>4800) assert(std::max(std::abs(y.l),std::abs(y.r))<.991f);
            if (j<48000) head+=y.power();
            if (j>=25*48000) tail+=y.power();
        }
        assert(tail<1.e-5*head);
    }
    const auto elapsed=std::chrono::duration<double>(std::chrono::steady_clock::now()-start).count();
    printf("Feedback • 12 full-scale patches decayed at least 50 dB by 24 s at 120 BPM, %.2f%% of realtime\n",
        elapsed*100/(12*26));
}
void changing() {
    std::mt19937 gen{15};
    std::uniform_real_distribution<float> random{-6.f,6.f};
    for (int rate:{8000,22050,44100,48000,88200,96000,176400,192000,384000,768000}) {
        Processor fx;
        fx.prepare(rate);
        for (int block=0;block<300;++block) {
            fx.begin(block%29?random(gen)*56:std::numeric_limits<double>::quiet_NaN(),-1+block*.072);
            int frames=1+gen()%1025;
            for (int i=0;i<frames;++i) {
                Frame in{random(gen),random(gen)};
                if (i==73 && block%17==0) in={INFINITY,NAN};
                float amount=(block%8==0)?0.f:std::abs(random(gen));
                auto y=fx.tick(in,{amount,int((block/2)%18)-3,block%69==0});
                assert(std::isfinite(y.l) && std::isfinite(y.r));
                assert(std::abs(y.l)<10.f && std::abs(y.r)<10.f);
            }
            fx.end();
        }
        fx.reset(); fx.begin(0);
        for (int i=0;i<1000;++i) {
            auto y=fx.tick({},{.8f,i%12});
            assert(y.l==0 && y.r==0);
        }
    }
    puts("Stress • 8–768 kHz, abrupt automation, variable buffers, non-finite hosts and samples");
}

void previews() {
    using namespace demo;
    auto input=std::make_shared<Clip>();
    std::mt19937 rng{55};
    for (int i=0;i<53029;++i) input->frames.push_back({.0001f*float(rng()%1200),float(rng()%200)*-.001f});
    input->tempo=127.35; input->sampleRate=44100;
    input->scan();
    std::array<float,777> a{},b{},l{},r{};
    Plan plan{input,2233,127.35,3,{.9f,7,false}};
    Bounce bounce(plan);
    Playback playback(input);
    playback.command(Playback::launch,plan.cue,plan.bars);
    playback.program=7;
    std::size_t frame=0;
    while (int n=bounce.read(l.data(),r.data(),int(l.size()))) {
        playback.render(a.data(),b.data(),n,false);
        for (int i=0;i<n;++i) {
            same({l[i],r[i]},{a[i],b[i]});
            if (frame>=plan.barFrames(3))
                same({l[i],r[i]},input->frames[(plan.cue+frame)%input->frames.size()]);
            ++frame;
        }
    }
    assert(frame==plan.length());
    assert(!playback.position().playing && playback.position().frame==plan.cue && playback.position().value==0);
    auto go=[&] { playback.render(a.data(),b.data(),123); };
    playback.command(Playback::launch,10,1); go();
    assert(playback.position().automatic);
    playback.command(Playback::pause); go();
    assert(!playback.position().playing && playback.position().frame==133);
    playback.command(Playback::play); go();
    assert(playback.position().frame==256);
    playback.setAmount(.38f); go();
    assert(!playback.position().automatic && playback.position().value==.38f);
    playback.command(Playback::drop); go(); assert(playback.position().value==0);
    playback.command(Playback::stop); go(); assert(!playback.position().playing);
    playback.command(Playback::seek,input->frames.size()-10); playback.command(Playback::play); go();
    assert(playback.position().frame==113);
    puts("Transport • cue, loop, pause, takeover, drop, fractional tempo, exact offline bounce");
}
void wholeTrack() {
    using namespace demo;
    auto input=std::make_shared<Clip>();
    input->sampleRate=8000;
    std::mt19937 rng{246};
    for (int i=0;i<45299;++i) input->frames.push_back({.001f*float(rng()%200),float(rng()%400)*-.001f});
    Plan plan{input,8537,174.4,2,{0,6,false},Plan::wholeFile};
    assert(plan.fits());
    std::vector<float> left(plan.length()),right(left.size()),a(left.size()),b(left.size());
    auto rise=plan;
    rise.kind=Plan::buildOnly;
    Bounce justRise(rise);
    assert(justRise.read(a.data(),b.data(),int(a.size()))==int(rise.length()));
    for (int block:{1,127,8192,65536}) {
        Bounce output(plan);
        std::size_t i=0;
        while (int n=output.read(left.data()+i,right.data()+i,block)) {
            for (int j=0;j<n;++j,++i) {
                Frame expected=input->frames[i];
                if (i>=plan.cue && i<plan.cue+rise.length())
                    expected={a[i-plan.cue],b[i-plan.cue]};
                same({left[i],right[i]},expected);
            }
        }
        assert(i==input->frames.size());
    }
    plan.cue=plan.length()-plan.riseFrames();
    assert(plan.fits());
    ++plan.cue;
    assert(!plan.fits());
    puts("Whole track • exact build, unchanged intro and drop through end, 1–65536 frame buffers");
}
}
int main() {
    QuietFloats guard;
    delays(); filters(); dry(); changing(); previews(); wholeTrack(); throughput();
}
