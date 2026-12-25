#import "Art.h"
#import <AVFAudio/AVFAudio.h>
using namespace fd;
using namespace fd::ui;
int main(int argc,const char** argv) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        if (argc<2) return 1;
        if (argc==3 && !std::strcmp(argv[2],"icons")) {
            for (int px:{16,32,128,256,512}) for (int k=1;k<=2;++k) {
                double n=px*k;
                NSImage* image=render({n,n},1,^{ paintIcon({0,0,n,n}); });
                savePNG(image,[NSString stringWithFormat:@"%s/icon_%dx%d%@.png",argv[1],px,px,k==2?@"@2x":@""]);
            }
            return 0;
        }
        int patch=argc>2?std::clamp(std::atoi(argv[2]),0,int(factory().size())-1):0;
        double scale=argc>3?std::clamp(std::atof(argv[3]),.5,3.):1;
        int lane=argc>4?std::clamp(std::atoi(argv[4]),0,2):0;
        Motion m;
        m.lane=lane; m.patch=patch;
        m.time=3.27;
        NSError* err=nil;
        auto* url=[NSURL fileURLWithPath:@"Resources/Keys.wav"];
        auto* f=[[AVAudioFile alloc] initForReading:url error:&err];
        auto* clip=[[AVAudioPCMBuffer alloc] initWithPCMFormat:f.processingFormat frameCapacity:AVAudioFrameCount(f.length)];
        if (!f || !clip || ![f readIntoBuffer:clip error:&err]) { NSLog(@"%@",err); return 2; }
        Engine fx;
        auto sr=f.processingFormat.sampleRate;
        fx.prepare(sr);
        auto s=factory()[patch].values;
        auto buf=clip.floatChannelData;
        if (argc<=5 || std::strcmp(argv[5],"static")) {
            auto n=std::min(int(clip.frameLength),int(sr*5.287));
            for (int i=0;i<n;) {
                int frames=std::min(256,n-i);
                fx.begin({120,2*i/sr,false});
                for (int j=0;j<frames;++j,++i) fx.tick({buf[0][i],buf[1][i]},s);
                fx.finish();
            }
        }
        Snapshot snap{s,false,fx.meters()};
        Face face;
        auto* ptr=&face;
        NSImage* out=render({width,height},scale,^{ptr->paint(snap,m,{0,0,width,height});});
        savePNG(out,@(argv[1]));
    }
}
