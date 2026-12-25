#pragma once
#include <cassert>
inline void specificTests() {
    using namespace fd;
    Engine fx; fx.prepare(48000); fx.begin({128,0});
    auto s=initial(); s[Mix]=100; s[Freeze]=1; s[Space]=0;
    Scatter random;
    double power=0;
    for (int i=0;i<96000;++i) {
        auto sample=i<24000?Frame{random.signedValue()*.34f,random.signedValue()*.3f}:Frame{};
        auto out=fx.tick(sample,s);
        if (i>70000) power+=out.power();
    }
    fx.finish();
    assert(fx.meters().aux==1 && power>1.);
    s[Freeze]=0;
    for (int i=0;i<320000;++i) fx.tick({},s);
    fx.finish();
    assert(fx.meters().aux==0 && fx.meters().progress==1);
    fx.reset(); fx.begin({120,0});
    for (int i=0;i<30000;++i) assert(fx.tick({},s).peak()==0);
}
