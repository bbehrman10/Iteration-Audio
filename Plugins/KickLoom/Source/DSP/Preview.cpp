#include "Preview.h"
#include <stdexcept>
namespace fd::demo {
void Clip::scan() {
    peaks.fill(0);
    float peak=.001f;
    for (std::size_t i=0;i<frames.size();++i) {
        auto& f=frames[i];
        if (!std::isfinite(f.l)) f.l=0;
        if (!std::isfinite(f.r)) f.r=0;
        auto& bin=peaks[i*peaks.size()/frames.size()];
        bin=std::max({bin,std::abs(f.l),std::abs(f.r)});
        peak=std::max(peak,bin);
    }
    for (auto& v:peaks) v=std::sqrt(v/peak);
}

double Clip::estimateTempo() const {
    // Use a short onset envelope to rank periodicities, giving a bonus to
    // exact whole-bar loop lengths. Never changes playback speed or duration.
    const int hop=std::max(1,int(std::round(sampleRate/250.)));
    const double hz=sampleRate/hop;
    const int size=int(std::min(frames.size()/hop,std::size_t(hz*45.)));
    if (size<int(hz*1.35)) return defaultBpm;
    std::vector<float> env(size);
    float prev=0,bass=0,prior=0;
    double sum=0;
    const float low=float(1.-std::exp(-820/sampleRate));
    for (int i=0;i<size;++i) {
        float e=0,b=0;
        for (int j=0;j<hop;++j) {
            auto sample=frames[i*hop+j];
            float center=(sample.l+sample.r)*.5f;
            bass+=low*(center-bass);
            e+=sample.power(); b+=bass*bass;
        }
        float val=std::sqrt(e/hop), sub=std::sqrt(b/hop);
        env[i]=std::max(0.f,val-prev)+.82f*std::max(0.f,sub-prior);
        sum+=env[i]; prev=.58f*prev+.42f*val; prior=sub;
    }
    if (sum<.0001) return defaultBpm;
    for (auto& v:env) v-=float(sum/size);
    int maxLag=std::min(size-1,int(std::ceil(hz*4.1)));
    std::vector<double> corr(maxLag+2);
    for (int lag=0;lag<=maxLag;++lag) {
        double v=0;
        for (int i=lag;i<size;++i) v+=env[i]*env[i-lag];
        corr[lag]=v;
    }
    if (corr[0]<1e-7) return defaultBpm;
    auto at=[&](double lag) {
        int i=int(std::round(lag));
        double best=0;
        for (int j=std::max(0,i-2);j<=std::min(maxLag,i+2);++j)
            best=std::max(best,corr[j]*(1-.11*std::abs(lag-j))/corr[0]);
        return best;
    };
    double best=0, answer=defaultBpm;
    const double seconds=frames.size()/sampleRate;
    for (int k=650;k<=2100;++k) {
        double bpm=k/10., lag=60.*hz/bpm;
        double score=at(lag)+.76*at(2*lag)+.4*at(3*lag)+.71*at(4*lag)+.17*at(.5*lag);
        double bars=seconds*bpm/240.;
        const int n=int(std::round(bars));
        bool evenBars=n>0 && (n&(n-1))==0;
        if (evenBars && seconds<70)
            score+=.31*std::max(0.,1.-std::abs(bars-n)*70.);
        if (bpm<94 || bpm>186) score*=.9;
        if (score>best) { best=score; answer=bpm; }
    }
    if (best<.13) return defaultBpm;
    double bars=seconds*answer/240.;
    if (seconds<70 && std::abs(std::round(bars)-bars)<.025)
        answer=240.*std::round(bars)/seconds;
    return std::round(answer*10.)/10.;
}


} // namespace fd::demo
