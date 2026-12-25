#import "Art.h"
#import "AudioFiles.h"
using namespace warp::ui;
int main(int argc,const char** argv) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        if (argc<2) return 1;
        if (argc==3 && !std::strcmp(argv[2],"icons")) {
            for (int px:{16,32,128,256,512}) for (int k=1;k<=2;++k) {
                double n=px*k;
                NSImage* image=render({n,n},1,^{ paintIcon({0,0,n,n}); });
                savePNG(image, [NSString stringWithFormat:@"%s/icon_%dx%d%@.png",argv[1],px,px,k==2?@"@2x":@""]);
            }
            return 0;
        }
        NSImage* sky=[[NSImage alloc] initWithContentsOfFile:@"Resources/Horizon.png"];
        Face face(sky);
        auto* ptr=&face;
        float x=argc>2?std::atof(argv[2]):.61;
        int preset=argc>3?std::atoi(argv[3]):0;
        double scale=argc>4?std::atof(argv[4]):1.;
        Motion m{.123,8,x};
        NSError* err=nil;
        auto clip=warp::demo::openClip([NSURL fileURLWithPath:@"Resources/Orbit.wav"],128,&err);
        if (!clip || !sky) return 2;
        warp::Processor processor;
        processor.prepare(clip->sampleRate); processor.begin(clip->tempo,0);
        warp::Settings controls{warp::unit(x),warp::modeIndex(preset),false};
        for (auto frame:clip->frames) processor.tick(frame,controls);
        processor.end();
        Snapshot s{controls,processor.meters().read()};
        NSImage* img=render({width,height},scale,^{ptr->paint(s,m,{0,0,width,height});});
        savePNG(img,@(argv[1]));
    }
}
