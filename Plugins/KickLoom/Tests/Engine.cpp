#include "Engine.h"
#include <cassert>
using namespace fd;
int main() {
    assert(factory().size()==12 && initial()==factory()[0].values);
    auto built=starter();
    auto guess=estimate(*built,onset(*built));
    printf("Starter %.2f Hz, %.1f%% confidence.\n",guess.hz,guess.confidence*100);
    assert(std::abs(guess.hz-hz(29))<.3 && guess.confidence>.9f);
    for (int sr:{8000,32000,44100,48000,88200,96000,192000,384000}) {
        auto clip=std::make_shared<Clip>(); clip->sampleRate=sr;
        clip->frames.resize(sr);
        int hit=sr/5;
        for (int i=0;i<sr/2;++i) {
            float a=.48f*std::sin(2.*std::numbers::pi*55*i/sr)*std::exp(-5.*i/sr);
            clip->frames[hit+i]={a,a};
        }
        clip->frames[hit]={.4f,.4f}; clip->scan();
        auto select=onset(*clip);
        assert(select.first<std::size_t(hit) && select.last>std::size_t(hit));
        auto m=estimate(*clip,select);
        assert(m.confidence>.95 && std::abs(m.hz-55)<.12);
        int index=0;
        for (auto& patch:factory()) {
            auto state=patch.values;
            sanitize(state);
            assert(state==patch.values && matchPreset(state)==index++);
            for (int i=0;i<N;++i) assert(spec()[i].fromUnit(spec()[i].toUnit(state[i]))==state[i]);
            auto result=generate(clip,select,state,127);
            auto n=result.hit->frames.size();
            assert(n==std::size_t(std::round(duration(state,127)*sr)));
            assert(result.hit->frames.front().peak()==0 && result.hit->frames.back().peak()==0);
            assert(result.peak>0 && std::abs(result.peak-dbGain(state[Output]))<.00001f);
            for (std::size_t j=0;j<n;++j) {
                auto y=result.hit->frames[j];
                assert(std::isfinite(y.l+y.r) && y.peak()<=1);
                if (j>std::size_t(.18*sr)) assert(y.l==y.r);
            }
        }
        State s=factory()[10].values; s[Root]=12; s[PitchDrop]=0; s[Length]=900;
        auto result=generate(clip,select,s,127);
        double freq=estimate(*result.hit,{0,result.hit->frames.size()}).hz;
        assert(std::abs(freq-hz(33))<.24);
        s[Layer]=1;
        assert(generate(clip,select,s,120).peak==0);
        s[Click]=93; s[Trim]=19;
        auto normal=generate(clip,select,s,120);
        s[Flip]=1;
        auto inverse=generate(clip,select,s,120);
        for (size_t i=0;i<normal.hit->frames.size();++i) {
            assert((normal.hit->frames[i]+inverse.hit->frames[i]).peak()==0);
            if (i>size_t(.020*sr)) assert(normal.hit->frames[i].peak()==0);
        }
        s[Layer]=2; s[Nudge]=4;
        auto moved=generate(clip,select,s,124);
        for (int i=0;i<int(.004*sr);++i) assert(moved.hit->frames[i].peak()==0);
        assert(!generate(clip,select,s,124,[]{return true;}).hit);
    }
    Recorder recorder;
    recorder.prepare(48000); recorder.start();
    Frame out;
    for (int i=0;i<100;++i) assert(!recorder.tick({},out,false));
    assert(recorder.seconds()==0);
    for (int i=0;i<96000;++i) assert(!recorder.tick({.35f,.1f},out,false));
    assert(recorder.seconds()==2);
    auto take=recorder.finish();
    assert(!recorder.armed() && take->frames.size()==96000);
    auto result=generate(take,{100,4000},initial(),120);
    assert(result.hit->frames.size()==19776 && recorder.preview(result.hit));
    for (size_t i=0;i<result.hit->frames.size();++i) {
        assert(recorder.tick({},out,false));
        assert((out-result.hit->frames[i]).peak()==0);
    }
    auto four=previewFour(result.hit,120);
    assert(four->frames.size()==result.hit->frames.size()+72000);
    for (int j=0;j<4;++j) for (size_t i=0;i<result.hit->frames.size();++i)
        assert((four->frames[j*24000+i]-result.hit->frames[i]).peak()==0);
    assert(!recorder.busy());
    recorder.start();
    for (int i=0;i<732000;++i) recorder.tick({.5f,.3f},out,false);
    assert(recorder.full() && recorder.finish()->frames.size()==720000);
    puts("Kick Loom • 12 presets at 8 rates, pitch estimate, target tuning, isolation, phase, nudge, 4 beats, capture and preview passed");
}
