#include "Engine.h"
#include <cassert>
#include <algorithm>
using namespace fd;
int main() {
    assert(factory().size()==12 && initial()==factory()[0].values);
    for (int sr:{8000,32000,44100,48000,88200,96000,192000,384000}) {
        auto clip=std::make_shared<Clip>(); clip->sampleRate=sr;
        clip->frames.resize(sr);
        int hit=sr/5;
        clip->frames[hit]={.65f,.4f};
        clip->scan();
        auto select=onset(*clip);
        assert(select.first<std::size_t(hit) && select.last>std::size_t(hit));
        int index=0;
        for (auto& patch:factory()) {
            auto state=patch.values;
            assert(matchPreset(state)==index++);
            auto result=generate(clip,select,state,127);
            auto n=result.swell->frames.size();
            assert(n==std::size_t(std::round(duration(state,127)*sr)));
            assert(result.combined->frames.size()==n+select.size());
            assert(result.swell->frames.front().peak()==0 && result.swell->frames.back().peak()==0);
            assert(result.peak>0 && std::abs(result.peak-dbGain(state[Output]))<.00001f);
            assert(result.combined->frames[n+hit-select.first].l==.65f);
            auto gap=std::size_t(std::round(state[Gap]*.001*sr));
            for (auto i=n-gap;i<n;++i) assert(result.swell->frames[i].peak()==0);
            double start=0,end=0;
            for (std::size_t j=0;j<n;++j) {
                auto y=result.swell->frames[j];
                assert(std::isfinite(y.l+y.r) && y.peak()<=1);
                if (j<n/5) start+=y.power();
                if (j>=n*2/3) end+=y.power();
            }
            assert(start<end);
        }
        clip->frames[hit]={}; clip->scan();
        auto silent=generate(clip,select,initial(),136);
        assert(!silent.peak);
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
    assert(result.swell->frames.size()==96000 && recorder.preview(result.swell));
    for (int i=0;i<96000;++i) {
        assert(recorder.tick({},out,false));
        assert((out-result.swell->frames[i]).peak()==0);
    }
    assert(!recorder.busy());
    recorder.start();
    for (int i=0;i<732000;++i) recorder.tick({.5f,.3f},out,false);
    assert(recorder.full() && recorder.finish()->frames.size()==720000);
    puts("Reverse Lift • 12 presets at 8 rates, leading edge, exact landing, peak, capture and audition checks passed");
}
