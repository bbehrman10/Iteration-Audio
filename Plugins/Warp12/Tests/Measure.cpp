// stdin and stdout contain only interleaved float32 stereo test audio.
// The input is always provided by the caller.
#include "Processor.h"
#include <cstdio>
#include <cstdlib>
#include <chrono>
#include <vector>
using namespace warp;
int main(int argc,char** argv) {
    if (argc<4) { std::fprintf(stderr,"Usage: measure RATE BPM MODE [fixed amount] [seconds of build] [dry seconds]\n"); return 1; }
    const int fs=std::atoi(argv[1]);
    const double bpm=std::atof(argv[2]);
    const int mode=std::atoi(argv[3]);
    const float fixed=argc>4?std::atof(argv[4]):-1;
    std::vector<Frame> input;
    Frame f;
    while (std::fread(&f,sizeof(f),1,stdin)==1) input.push_back(f);
    if (input.empty() || fs<8000 || fs>768000) return 1;
    const int buildSamples=argc>5?int(fs*std::atof(argv[5])):int(input.size());
    const int drySamples=argc>6?int(fs*std::atof(argv[6])):0;
    std::vector<Frame> output(buildSamples+drySamples);
    Processor p;
    p.prepare(fs);
    QuietFloats quiet;
    const auto start=std::chrono::steady_clock::now();
    for (size_t i=0;i<output.size();++i) {
        if (i%256==0) p.begin(bpm,i*bpm/(60.*fs));
        float x=fixed<0 ? float(i)/buildSamples : fixed;
        if (int(i)>=buildSamples) x=0;
        output[i]=p.tick(input[i%input.size()],{x,mode,false});
        if (i%256==255) p.end();
    }
    double cost=std::chrono::duration<double>(std::chrono::steady_clock::now()-start).count();
    std::fprintf(stderr,"%s %.2f%% of real time\n",programs[modeIndex(mode)].name,100.*cost*fs/output.size());
    return std::fwrite(output.data(),sizeof(Frame),output.size(),stdout)==output.size()?0:1;
}
