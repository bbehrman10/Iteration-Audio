#import "AudioFiles.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>
using namespace warp::demo;
namespace {
int usage() {
    std::fprintf(stderr,"Render INPUT OUTPUT.wav BPM BARS MODE [amount | --build-only | --drop SECONDS]\n"
        "BPM 20–400 or 0 to detect, 1–32 bars, mode index 0–11, fixed amount 0–1.\n"
        "Default output is the build and one dry bar. --drop saves the whole track.\n");
    return 2;
}
double number(const char* text) {
    char* end=nullptr;
    double val=std::strtod(text,&end);
    return (end!=text && !*end && std::isfinite(val))?val:-1;
}
}
int main(int argc,const char** argv) {
    @autoreleasepool {
        if (argc<6 || argc>8) return usage();
        auto tempo=number(argv[3]), bars=number(argv[4]), mode=number(argv[5]);
        if ((tempo!=0 && (tempo<20 || tempo>400)) || bars<1 || bars>32 || bars!=std::floor(bars)
            || mode<0 || mode>=warp::numModes || mode!=std::floor(mode)) return usage();
        auto* in=[NSURL fileURLWithPath:@(argv[1])];
        auto* out=[NSURL fileURLWithPath:@(argv[2])];
        if (![out.pathExtension.lowercaseString isEqualToString:@"wav"]) return usage();
        if (sameFile(in,out) || [NSFileManager.defaultManager fileExistsAtPath:out.path]) {
            std::fprintf(stderr,"Choose a fresh output path.\n"); return 1;
        }
        NSError* e=nil;
        auto src=openClip(in,tempo,&e);
        if (!src) { NSLog(@"%@",e); return 1; }
        Plan plan;
        plan.audio=src; plan.bpm=src->tempo; plan.bars=int(bars);
        plan.preset.program=int(mode);
        if (argc==8) {
            if (std::strcmp(argv[6],"--drop")) return usage();
            auto seconds=number(argv[7]);
            if (seconds<0 || seconds>src->frames.size()/src->sampleRate+.5/src->sampleRate) return usage();
            auto drop=std::uint64_t(std::llround(seconds*src->sampleRate));
            if (drop<plan.riseFrames()) {
                std::fprintf(stderr,"The build starts before the file. Choose a later drop or fewer bars.\n");
                return 1;
            }
            plan.cue=drop-plan.riseFrames(); plan.kind=Plan::wholeFile;
        } else if (argc==7) {
            if (!std::strcmp(argv[6],"--build-only")) plan.kind=Plan::buildOnly;
            else {
                double v=number(argv[6]);
                if (v<0 || v>1) return usage();
                plan.kind=Plan::fixed; plan.preset.amount=float(v);
            }
        }
        if (!exportPlan(plan,out,&e)) { NSLog(@"%@",e); return 1; }
        std::printf("%s • %.1f BPM • %llu frames at %.0f Hz\n",
            warp::programs[plan.preset.program].name,plan.bpm,plan.length(),src->sampleRate);
    }
}
