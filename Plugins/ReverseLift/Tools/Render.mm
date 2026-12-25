#import "AudioFiles.h"
#include "Engine.h"
using namespace fd;
using namespace fd::demo;
int main(int argc,char** argv) {
    @autoreleasepool {
        if (argc==2 && !strcmp(argv[1],"--presets")) {
            int i=0; for (auto& p:factory()) printf("%2d  %s\n",i++,p.name.c_str());
            return 0;
        }
        if (argc<3 || argc>9) {
            fprintf(stderr,"Usage: Render input.wav output.wav [preset] [bpm] [with-source] [start sec] [end sec] [peak dB]\n"); return 2;
        }
        auto* from=[NSURL fileURLWithPath:@(argv[1])];
        auto* to=[NSURL fileURLWithPath:@(argv[2])];
        int index=argc>=4?std::atoi(argv[3]):0;
        if (index<0 || index>=int(factory().size()) || sameFile(from,to) ||
           [NSFileManager.defaultManager fileExistsAtPath:to.path] ||
           [to.pathExtension caseInsensitiveCompare:@"wav"]!=NSOrderedSame) {
            fprintf(stderr,"Use a valid preset and an unused WAV destination.\n"); return 2;
        }
        NSError* error=nil;
        Audio raw=openClip(from,argc>=5?std::atof(argv[4]):0,&error);
        if (!raw) { NSLog(@"%@",error); return 3; }
        auto s=factory()[index].values;
        if (argc>=9) s[Output]=spec()[Output].limit(std::atof(argv[8]));
        auto range=onset(*raw);
        auto position=[&](const char* t) {
            auto seconds=std::atof(t);
            if (!std::isfinite(seconds) || seconds<0) return std::size_t(0);
            return std::size_t(std::min(double(raw->frames.size()),std::round(seconds*raw->sampleRate)));
        };
        if (argc>=7) range.first=position(argv[6]);
        if (argc>=8) range.last=position(argv[7]);
        if (!range.size() || range.size()>15*raw->sampleRate) {
            fprintf(stderr,"Select up to 15 seconds of source audio.\n"); return 2;
        }
        auto result=generate(raw,range,s,raw->tempo);
        if (result.peak<=0) {fprintf(stderr,"No usable sound in selection.\n"); return 3;}
        bool full=argc>=6 && (atoi(argv[5]) || !strcmp(argv[5],"with-source"));
        if (!exportPlan({full?result.combined:result.swell},to,&error)) { NSLog(@"%@",error); return 4; }
        printf("%s at %.1f BPM, %.3f seconds of swell, dry cue %zu frames from the left edge\n",
            factory()[index].name.c_str(),raw->tempo,result.duration,result.swell->frames.size());
        return 0;
    }
}
