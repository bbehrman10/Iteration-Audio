#pragma once
inline void specificTests() {
    using namespace fd;
    Engine fx; fx.prepare(48000);
    for(int j=0;j<=100;++j) {
        assert(trajectory(0,2*j-100)==0 && std::abs(trajectory(1,2*j-100)-1)<.000001);
        float previous=0;
        for (int k=1;k<=100;++k) {
            float y=trajectory(k*.01f,2*j-100);
            assert(y>=previous); previous=y;
        }
    }
    auto s=initial();
    auto run=[&](bool spill) {
        s=initial(); s[Rise]=100; s[Release]=spill;
        fx.reset(); fx.begin({120,0});
        double tail=0,peak=0;
        for (int i=0;i<144000;++i) {
            Frame x=i<90000?Frame{.17f*float(std::sin(.315*i)),.2f*float(std::sin(.426*i))}:Frame{};
            if (i==96000) s[Rise]=0;
            auto y=fx.tick(x,s);
            if (i>=96000) tail+=y.power();
            peak=std::max(peak,double(y.peak()));
        }
        assert(peak>.01 && peak<2);
        return tail;
    };
    assert(run(false)==0);
    assert(run(true)>1);
    s=initial(); s[Rise]=100;
    fx.reset(); fx.begin({120,0});
    Scatter rnd;
    for (int i=0;i<48000;++i) {
        Frame x{rnd.signedValue(),rnd.signedValue()};
        if (i==3275) {s[Output]=6; s[Rise]=0;}
        auto y=fx.tick(x,s);
        if (i>=3275) assert(fx.transparent() && (y-x).peak()==0);
    }
    s=factory()[10].values;
    fx.reset(); fx.begin({120,0});
    for (int i=0;i<=96000;++i) {
        auto y=fx.tick({.41f,.33f},s);
        if (i==96000 || !i) {
            assert(fx.transparent() && y.l==.41f && y.r==.33f);
        }
        if (i==95500) { fx.finish(); assert(fx.meters().amount>.96); }
    }
    // Echo location follows host tempo. No wash or shimmer on this test.
    s=initial(); s[Rise]=100; s[Bloom]=s[Spark]=s[Floor]=0; s[Echo]=100; s[Division]=4;
    fx.reset(); fx.begin({120,0});
    for (int i=0;i<24000;++i) {
        auto y=fx.tick(i?Frame{}:Frame{.7f,.1f},s);
        if (i==12000) assert(y.l>.1);
        if (i>0 && i<12000) assert(y.peak()==0);
    }
    printf("Manual and ramp drops exact. Cut leaves no tail. Spill, ramp timing and synced echo passed.\n");
}
