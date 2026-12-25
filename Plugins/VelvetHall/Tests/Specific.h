#pragma once
inline void specificTests() {
    using namespace fd;
    Engine fx; fx.prepare(48000);
    auto s=initial(); s[Mix]=100; s[Duck]=0; s[Pre]=50;
    auto impulse=[&](float decay,float* corr=nullptr) {
        s[Decay]=decay;
        fx.reset(); fx.begin({120,0});
        double L=0,R=0,LR=0,late=0,total=0;
        int first=-1;
        for (int i=0;i<192000;++i) {
            auto y=fx.tick(i?Frame{}:Frame{1,1},s);
            if (y.peak()>1e-7 && first<0) first=i;
            if (i>=9600) {
                L+=y.l*y.l; R+=y.r*y.r; LR+=y.l*y.r;
                if (i>72000) late+=y.power();
            }
            total+=y.power();
            assert(y.peak()<1);
        }
        assert(first==2400);
        if (corr) *corr=float(LR/std::sqrt(L*R));
        assert(total>.0005 && total<4.);
        return late/total;
    };
    float corr=0;
    auto shortTail=impulse(.8f),longTail=impulse(7.2f,&corr);
    assert(std::abs(corr)<.58 && longTail>shortTail*1000 && longTail>.0001);
    s[Grid]=4; s[Width]=0;
    fx.reset(); fx.begin({120,0});
    for (int i=0;i<11000;++i) {
        Frame y=fx.tick(i?Frame{}:Frame{1,.5f},s);
        if (i<6000) assert(y.peak()==0);
        if (i==6000) assert(y.peak()>1e-8);
        assert(std::abs(y.l-y.r)<2e-6);
    }
    // The feedback matrix remains bounded with no new input during hold.
    s=initial(); s[Duck]=0; s[Mix]=100; s[Decay]=4;
    fx.reset(); fx.begin({120,0});
    double before=0,after=0,released=0;
    for (int i=0;i<48000*10;++i) {
        if (i==24000) s[Freeze]=1;
        if (i==48000*6) {s[Freeze]=0; s[Decay]=.3f;}
        auto y=fx.tick(i<11000?Frame{.25f*float(std::sin(.043*i)),.1f*float(std::sin(.14*i))}:Frame{},s);
        if (i>48000 && i<96000) before+=y.power();
        if (i>=48000*5 && i<48000*6) after+=y.power();
        if (i>=48000*9) released+=y.power();
        assert(y.peak()<1);
    }
    assert(before>.001 && after>before*.45 && after<before*2 && released<after*1e-4);
    auto steady=[&](float duck) {
        s=initial(); s[Duck]=duck; s[Mix]=100;
        fx.reset(); fx.begin({120,0});
        double energy=0;
        for (int i=0;i<96000;++i) {
            auto y=fx.tick({.3f*float(std::sin(.13*i)),.2f*float(std::sin(.07*i))},s);
            if (i>48000) energy+=y.power();
        }
        return energy;
    };
    assert(steady(100)<.12*steady(0));
    printf("Tail fractions at 1.5s %.3g / %.3g. Correlation %.3f. Freeze shift %.2f dB.\n",
        shortTail,longTail,corr,10*std::log10(after/before));
}
