#import "AudioFiles.h"
using namespace fd;
using namespace fd::demo;
int main(int argc,char** argv) {
    @autoreleasepool {
        if (argc==2 && std::string_view(argv[1])=="--presets") {
            int j=0; for (auto& p:factory()) printf("%2d  %s\n",j++,p.name.c_str());
            return 0;
        }
        if (argc<3 || argc>6) {
            fprintf(stderr,"Usage: Render input.wav output.wav [preset index] [bpm] [tail seconds]%s\n",hasKey?" [key.wav]":"");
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
        if (argc==6) {
            char* end=nullptr;
            plan.extraSeconds=strtod(argv[5],&end);
            if (!end || *end || end==argv[5] || !(plan.extraSeconds>=0 && plan.extraSeconds<=90)) return 2;
            plan.tail=plan.extraSeconds>0;
        }
        if (error || !plan.audio) { NSLog(@"%@",error); return 3; }
        plan.values=factory()[index].values;
        plan.bpm=plan.audio->tempo;
        if (!exportPlan(plan,out,&error)) { NSLog(@"%@",error); return 4; }
        printf("%s / %s, %llu frames, %.0f Hz, %.1f BPM\n",title,factory()[index].name.c_str(),
            (unsigned long long)plan.length(),plan.audio->sampleRate,plan.bpm);
        return 0;
    }
}
