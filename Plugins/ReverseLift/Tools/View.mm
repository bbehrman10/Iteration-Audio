#import "Art.h"
#import "AudioFiles.h"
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
        int patch=argc>=3?std::clamp(atoi(argv[2]),0,11):0;
        double scale=argc>3?std::clamp(atof(argv[3]),.5,3.):1;
        NSError* error=nil;
        Session room;
        room.source=demo::openClip([NSURL fileURLWithPath:@"Resources/Keys.wav"],120,&error);
        if (!room.source) return 2;
        room.name="Piano chord"; room.plugin=true; room.hostBpm=120;
        room.region=onset(*room.source);
        auto state=factory()[patch].values;
        room.result=generate(room.source,room.region,state,120);
        Motion m; m.studio=&room; m.patch=patch;
        Snapshot snap{state,false,{}};
        Face face;
        auto* ptr=&face;
        NSImage* out=render({width,height},scale,^{ptr->paint(snap,m,{0,0,width,height});});
        savePNG(out,@(argv[1]));
    }
}
