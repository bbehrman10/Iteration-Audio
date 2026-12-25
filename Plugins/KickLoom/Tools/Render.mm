#import "AudioFiles.h"
#include "Engine.h"
using namespace fd;
int main(int argc,char** argv) {
    @autoreleasepool {
        if (argc==2 && !strcmp(argv[1],"--presets")) {
            int i=0; for (auto& p:factory()) printf("%2d  %s\n",i++,p.name.c_str());
            return 0;
        }
        if (argc<3 || argc>8) {
            fprintf(stderr,"Usage: Render input.wav|--studio output.wav [preset] [target Hz] [start sec] [full|click|body|source|four] [BPM]\n"); return 2;
        }
        auto* from=[NSURL fileURLWithPath:@(argv[1])];
        auto* to=[NSURL fileURLWithPath:@(argv[2])];
        int index=argc>=4?std::atoi(argv[3]):0;
        if (index<0 || index>=int(factory().size()) || demo::sameFile(from,to) ||
           [NSFileManager.defaultManager fileExistsAtPath:to.path] ||
           [to.pathExtension caseInsensitiveCompare:@"wav"]!=NSOrderedSame) {
            fprintf(stderr,"Use an existing preset and an unused WAV destination.\n"); return 2;
        }
        NSError* error=nil;
        Audio raw=!strcmp(argv[1],"--studio")?starter():demo::openClip(from,120,&error);
        if (!raw) {NSLog(@"%@",error); return 3;}
        auto s=factory()[index].values;
        auto range=onset(*raw);
        if (argc>=5 && strcmp(argv[4],"auto")) {
            double target=atof(argv[4]);
            if (!(target>=hz(20.5) && target<=hz(48.5))) return 2;
            double midi=note(target);
            s[Root]=spec()[Root].limit(std::round(midi)-lowestNote);
            s[Cents]=100*(midi-lowestNote-s[Root]);
        }
        if (argc>=6 && strcmp(argv[5],"auto")) {
            double at=atof(argv[5]);
            if (!(at>=0 && at<raw->frames.size()/raw->sampleRate)) return 2;
            range.first=std::size_t(at*raw->sampleRate);
            range.last=std::min(raw->frames.size(),range.first+std::size_t(raw->sampleRate*.425));
        }
        std::string mode=argc>=7?argv[6]:"full";
        if (mode=="click") s[Layer]=1;
        else if (mode=="body") s[Layer]=2;
        else if (mode!="full" && mode!="four" && mode!="source") return 2;
        double bpm=argc>=8?atof(argv[7]):120;
        if (!(bpm>=40 && bpm<=300)) return 2;
        auto result=generate(raw,range,s,bpm);
        if (!result.peak) {fprintf(stderr,"No sound in this layer.\n"); return 3;}
        Audio clip=mode=="source"?crop(raw,range):mode=="four"?previewFour(result.hit,bpm):result.hit;
        if (!demo::exportPlan({clip},to,&error)) { NSLog(@"%@",error); return 4; }
        printf("%s • source %.2f Hz (%.0f%%), target %.2f Hz, %zu frames at %.0f Hz\n",
            factory()[index].name.c_str(),result.measured,100*result.confidence,fundamental(s),clip->frames.size(),clip->sampleRate);
        return 0;
    }
}
