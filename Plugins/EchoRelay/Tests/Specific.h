#pragma once
inline void specificTests() {
    using namespace fd;
    State s=initial(); s[Mix]=100; s[Beat]=6; s[Duck]=0; s[Voice]=0;
    s[Retain]=94; s[Repeats]=4; s[Width]=100;
    Engine fx; fx.prepare(48000);
    auto run=[&](float speed) {
        s[Rush]=speed; fx.reset(); fx.begin({120,0});
        int count=0,until=0;
        for (int i=0;i<100000;++i) {
            auto a=fx.tick(i==0?Frame{.45f,.45f}:Frame{},s);
            if (i>=until && a.peak()>.02f) {
                assert(count<4);
                int when=int(std::round(onsetMs(s,120,count)*48));
                assert(std::abs(when-i)<2);
                // The previous tap can retain the tiny tail of its high-pass.
                assert(std::abs(count%2?a.l:a.r)<1e-7);
                ++count; until=i+2000;
            }
        }
        assert(count==4);
    };
    run(0); run(69); run(-49);
    s[Pattern]=0; s[Repeats]=1; s[FirstPitch]=12;
    // The exact peak may move a few hertz with non-periodic material.
    fx.reset(); fx.begin({120});
    int crossings=0; float prior=0;
    for (int i=0;i<80000;++i) {
        float t=.15f*std::sin(2*std::numbers::pi*440*i/48000);
        auto y=fx.tick({t,t},s);
        if (i>=32000 && prior<0 && y.l>=0) ++crossings;
        prior=y.l;
    }
    assert(crossings>=878 && crossings<=882);
    s[FirstPitch]=0;
    fx.reset(); fx.begin({120});
    int hits=0;
    for (int i=0;i<96000;++i) {
        if (i==12000) s[HoldLoop]=1;
        if (i==72000) s[Kill]=1;
        if (i==73000) { s[HoldLoop]=s[Kill]=s[InputOn]=0; }
        Frame x=i==4000 || i>=12000?Frame{.45f,.45f}:Frame{};
        auto y=fx.tick(x,s);
        if (i>=72000) assert(y.peak()==0);
        if (i%12000==4000 && y.peak()>.1f) ++hits;
    }
    assert(hits==5);
    fx.reset(); fx.begin({120});
    s=factory()[10].values;
    assert(fx.printer->start());
    std::vector<Frame> print;
    for (int i=0;i<48000;++i) print.push_back(fx.tick(i==0?Frame{.2f,.4f}:Frame{},s));
    fx.printer->stop();
    assert(fx.printer->sampleRate()==48000 && fx.printer->frames()==48000);
    for (int i=0;i<48000;++i) assert((fx.printer->data()[i]-print[i]).peak()<1e-6);
    printf("Tap timing, panning, hold, cut and closed feed passed. Octave estimate %d Hz.\n",crossings);
}
