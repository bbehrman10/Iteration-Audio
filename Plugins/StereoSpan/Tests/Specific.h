#pragma once
inline void specificTests() {
    using namespace fd;
    Engine fx; fx.prepare(48000);
    auto neutral=factory()[11].values;
    auto s=initial();
    Scatter rand;
    auto run=[&](const State& v,float freq,bool mono=false) {
        fx.reset(); fx.begin({120,0,false});
        double fraction=0,total=0;
        for (int i=0;i<48000;++i) {
            float a=.28f*std::sin(i*(2*std::numbers::pi*freq/48000.));
            Frame input{a,mono?a:-a};
            auto out=fx.tick(input,v);
            assert(std::abs(out.mono()-input.mono())<.000001f);
            if (i>12000) { fraction+=(out.l-out.r)*(out.l-out.r)*.25; total+=a*a; }
        }
        fx.finish();
        return std::sqrt(fraction/total);
    };
    assert(std::abs(run(neutral,1000)-1)<.000001);
    s=factory()[1].values;
    double bass=run(s,40),top=run(s,4500);
    assert(bass<.009 && top>.999 && top<1.001);
    assert(fx.meters().amount<-.999);
    assert(run(factory()[10].values,1300)==0);
    s=factory()[6].values; s[Output]=0;
    double width=run(s,2341,true);
    assert(width>.24 && width<.6);
    assert(run(s,35,true)<.001);
    s=initial(); s[Create]=100;
    assert(run(s,3000)<.02);
    fx.reset(); fx.begin({127});
    for (int i=0;i<36000;++i) {
        Frame x{.32f*rand.signedValue(),.47f*rand.signedValue()};
        s[Span]=i%200;
        s[Upper]=4200+std::sin(i*.016)*2900;
        auto y=fx.tick(x,s);
        assert(std::abs(y.mono()-x.mono())<2.e-6f);
    }
    s=neutral; s[Listen]=3;
    fx.reset(); fx.begin({127});
    for (int i=0;i<2048;++i) {
        Frame x{rand.signedValue(),rand.signedValue()};
        assert(fx.tick(x,s).peak()<5.e-7);
    }
    printf("Mono sum preserved. Side gain at 40 Hz %.1f dB / 4500 Hz %.3f dB. Mono spread %.2f.\n",
           20*std::log10(bass),20*std::log10(top),width);
}
