#pragma once
#include <cassert>
inline void specificTests() {
    using namespace fd;
    Engine fx; fx.prepare(48000); fx.begin({120});
    auto s=initial(); s[Wear]=0; s[Mix]=100;
    for (int j=0;j<2000;++j) {
        auto x=j==0?Frame{.1f,-.2f}:Frame{};
        auto y=fx.tick(x,s);
        assert(y.l==(j==384?.1f:0.f) && y.r==(j==384?-.2f:0.f));
    }
    fx.reset(); s=initial(); s[Follow]=0; s[Noise]=100; s[Wear]=100; fx.begin({});
    double power=0;
    for (int i=0;i<402000;++i) power+=fx.tick({},s).power();
    assert(power>1 && power<10000);
    fx.reset(); s[Follow]=1; fx.begin({});
    for (int i=0;i<10000;++i) assert(fx.tick({},s).peak()==0);
}
