#pragma once
#include <cassert>
inline void specificTests() {
    using namespace fd;
    auto s=initial();
    for (int lane=0;lane<3;++lane) for (int i=0;i<patterns;++i) {
        shape(s,lane,i);
        for (int j=0;j<=16;++j)
            assert(std::abs(curve(s,lane,j/16.f)*100-bank[i][j])<.0001f);
    }
    Engine fx; fx.prepare(48000);
    s=factory()[3].values;
    fx.begin({120,0,true});
    for (int i=0;i<23000;++i) {
        auto y=fx.tick({.24f,.24f},s,false,i<800?Frame{.8f,.8f}:Frame{});
        if (i==1100) assert(y.l<.05f);
        if (i==20000) assert(std::abs(y.l-.24f)<.001);
    }
    fx.reset(); fx.begin({120,0,true});
    for (int i=0;i<6000;++i) assert(fx.tick({},s,false,{1,1}).peak()==0);
    s=initial(); fx.reset(); fx.begin({120,0,false});
    for (int i=0;i<=12000;++i) fx.tick({},s);
    fx.finish(); assert(std::abs(fx.meters().phase-.5f)<1.e-4f);
    fx.begin({120,1,false}); fx.tick({},s); fx.finish(); assert(fx.meters().phase==0);
    // An impulse inside the first slice must reappear three more times.
    // A later impulse proves this isn't merely a gain gate.
    s=factory()[12].values;
    fx.reset(); fx.begin({120,0,false});
    int hits=0;
    for (int i=0;i<48000;++i) {
        auto x=i==710?Frame{.52f,-.27f}:i==8712?Frame{.81f,.45f}:Frame{};
        auto y=fx.tick(x,s);
        if (y.peak()>.1f) {
            assert(i==710+6000*hits && std::abs(y.r+.27f)<.002 && std::abs(y.l-.52f)<.002);
            ++hits;
        }
    }
    assert(hits==4);
    s[Direction]=1;
    fx.reset(); fx.begin({120,0,false});
    for (int i=0;i<18000;++i) {
        auto y=fx.tick(i==1200?Frame{.27f,.3f}:Frame{},s);
        if (i==10800) assert(y.r>.299f);
        if (i==7200) assert(y.peak()<1e-6);
    }
    s=factory()[15].values;
    fx.reset(); fx.begin({120,0,true});
    for (int i=0;i<54000;++i) {
        auto r=fx.tick({},s,false,i<20?Frame{.8f,.9f}:Frame{});
        assert(!r.peak());
    }
    assert(hostID(N)==72);
    for (int j=0;j<=N;++j) assert(localID(hostID(j))==j);
}
