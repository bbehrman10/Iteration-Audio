// Audition one factory patch with caller-supplied stereo float32 PCM at 48 kHz.
#include "Engine.h"
#include <chrono>
using namespace fd;
static std::vector<Frame> readClip(const char* name){
    std::vector<Frame> data;
    auto* f=std::fopen(name,"rb");
    if (!f) return {};
    Frame x;
    while (std::fread(&x,sizeof x,1,f)==1) data.push_back(x);
    std::fclose(f);
    return data;
}
int main(int argc,char** argv){
    if (argc!=5 && argc!=6) return 2;
    int id=std::atoi(argv[3]);
    if (id<0 || id>=int(factory().size())) return 2;
    auto input=readClip(argv[1]);
    auto key=argc==6?readClip(argv[5]):std::vector<Frame>{};
    if (input.empty()) return 3;
    auto settings=factory()[id].values;
    State p=settings;
    Engine engine; engine.prepare(48000);
    auto t=std::chrono::steady_clock::now();
    auto* out=std::fopen(argv[2],"wb"); if(!out) return 4;
    double bpm=std::atof(argv[4]),peak=0,si=0,so=0,diff=0;
    int latency=latencyFor(48000);
    NoDenormals guard;
    for (size_t i=0;i<input.size()+latency;++i) {
        if (i%256==0) engine.begin({bpm,i*bpm/2880000.,!key.empty()});
        auto y=engine.tick(i<input.size()?input[i]:Frame{},p,false,key.empty()?Frame{}:key[i%key.size()]);
        if (i%256==255) engine.finish();
        if (int(i)<latency) continue;
        if(std::fwrite(&y,sizeof y,1,out)!=1) return 4;
        auto a=input[i-latency]; si+=a.power(); so+=y.power(); diff+=(y-a).power();
        peak=std::max(peak,double(y.peak()));
    }
    std::fclose(out);
    double total=std::chrono::duration<double>(std::chrono::steady_clock::now()-t).count();
    std::printf("%2d %-19s %+.2f dB RMS  peak %+.2f  diff %.2f  time %.2f%%\n",id,
        factory()[id].name.c_str(),10*std::log10(so/si),20*std::log10(peak),std::sqrt(diff/si),total*4800000./input.size());
}
