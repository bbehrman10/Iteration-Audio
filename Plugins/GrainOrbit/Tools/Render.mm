#import "AudioFiles.h"
using namespace fd;
using namespace fd::demo;
int main(int argc,char** argv) {
    @autoreleasepool {
        if (argc==2 && std::string_view(argv[1])=="--presets") {
            int j=0; for (auto& p:factory()) printf("%2d  %s\n",j++,p.name.c_str());
            return 0;
        }
        if (argc<3 || argc>5+int(hasKey)) {
            fprintf(stderr,"Usage: Render input.wav output.wav [preset index] [bpm]%s\n",hasKey?" [key.wav]":"");
            return 2;
        }
        NSError* error=nil;
        auto* input=[NSURL fileURLWithPath:@(argv[1])];
        auto* out=[NSURL fileURLWithPath:@(argv[2])];
        int index=argc>=4?std::atoi(argv[3]):0;
        if (index<0 || index>=int(factory().size()) || sameFile(input,out) ||
            [NSFileManager.defaultManager fileExistsAtPath:out.path] ||
            [out.pathExtension caseInsensitiveCompare:@"wav"]!=NSOrderedSame) {
            fprintf(stderr,"Select an existing preset and an unused WAV path.\n"); return 2;
        }
        Plan plan;
        plan.audio=openClip(input,argc>4?std::atof(argv[4]):0,&error);
        if (argc==6) plan.key=openClip([NSURL fileURLWithPath:@(argv[5])],0,&error);
        if (error || !plan.audio || (argc==6 && !plan.key)) { NSLog(@"%@",error); return 3; }
        plan.values=factory()[index].values;
        plan.bpm=plan.audio->tempo;
        if (!exportPlan(plan,out,&error)) { NSLog(@"%@",error); return 4; }
        printf("%s / %s, %llu frames, %.0f Hz, %.1f BPM\n",title,factory()[index].name.c_str(),
            (unsigned long long)plan.length(),plan.audio->sampleRate,plan.bpm);
        return 0;
    }
}
