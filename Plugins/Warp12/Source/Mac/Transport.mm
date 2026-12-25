#import "Deck.h"
namespace warp::demo {
using namespace ui;
NSString* clockTime(double seconds) {
    int ms=int(std::llround(1000.*seconds));
    return [NSString stringWithFormat:@"%d:%02d.%03d",ms/60000,(ms/1000)%60,ms%1000];
}
bool parseTime(NSString* text,double& seconds) {
    text=[text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    text=[text stringByReplacingOccurrencesOfString:@"," withString:@"."];
    auto* parts=[text componentsSeparatedByString:@":"];
    if (parts.count>2 || parts.count==0) return false;
    int minutes=0;
    if (parts.count==2) {
        auto* mins=[NSScanner scannerWithString:parts.firstObject];
        if (![mins scanInt:&minutes] || !mins.isAtEnd || minutes<0 || minutes>1440) return false;
    }
    auto* secs=[NSScanner scannerWithString:parts.lastObject];
    double s=0;
    if (![secs scanDouble:&s] || !secs.isAtEnd || !std::isfinite(s) || s<0 || s>86400 ||
        (parts.count==2 && s>=60)) return false;
    seconds=minutes*60.+s;
    return true;
}
namespace {
void button(NSRect r,bool hover,bool lit=false) {
    box(NSOffsetRect(grow(r,1),0,1),8,0x46506a);
    box(grow(r,1),8,0x040915);
    wash(grow(r,-.8),6,lit?0xffe59a:0x647495,lit?0xbf5d0f:0x26314a);
    wash(grow(r,-2),5,lit?(hover?0xffed9b:0xffd45b):(hover?0x5f7194:0x47546f),
                     lit?(hover?0xffb137:0xff8d17):(hover?0x445273:0x333d57));
}
void caret(double x,double y,int c) { path({{x-3.5,y-1.5},{x,y+2},{x+3.5,y-1.5}},c,1.5); }
}
void paintTransport(const Transport& s) {
    constexpr int bright=0xf4f7ff, accent=0xffc638, faint=0xb2c1da, charcoal=0x181e36;
    const NSRect band={0,0,ui::width,deckHeight};
    wash(band,0,0x27304a,0x181f33);
    line({0,.5},{ui::width,.5},0x8b93ad,1.3);
    line({0,1.9},{ui::width,1.9},0x101423,1.3);
    auto hover=[&](int n) { return s.hover==n; };
    bool active=s.position.automatic;
    button(playButton,hover(0));
    button(stopButton,hover(1));
    if (s.position.playing) {
        for (double x:{44.,54.}) box({x,36,5,17},1,accent);
    } else polygon({{45,35.5},{45,54.5},{60,45}},bright);
    box({92.5,37.5,15,15},2,bright);
    // Clip drawer with a mono overview. A click moves the starting flag.
    box(NSOffsetRect(grow(clipBox,.6),0,1.4),7,0x52617e);
    box(grow(clipBox,.5),7,0x03071b);
    wash(grow(clipBox,-1.4),5,0x10182d,0x0e1425);
    if (hover(2) || hover(3)) box(hover(2)?picker:openButton,4,0x8296de,.11);
    auto* label=s.loading?@"Reading audio…":s.name;
    if (hover(4) && !s.loading && s.clip) {
        const double duration=s.clip->frames.size()/s.clip->sampleRate;
        label=[NSString stringWithFormat:@"%@   →   %@%@",clockTime(duration*s.start),
               clockTime(duration*s.drop),s.drop>1?@"  ↻":@""];
    }
    if (label.length>30)
        label=[NSString stringWithFormat:@"%@…%@",[label substringToIndex:20],[label substringFromIndex:label.length-8]];
    auto* f=sans(13.2,NSFontWeightSemibold);
    auto w=[label sizeWithAttributes:@{NSFontAttributeName:f}].width;
    CGContextSaveGState(context());
    CGContextClipToRect(context(),NSMakeRect(150,16,245,27));
    text(label,{151,18,237,23},f,bright,.08,NSTextAlignmentLeft);
    CGContextRestoreGState(context());
    if (!hover(4)) caret(151+std::min(247.,w+15.),30,faint);
    line({421,21},{421,38},0x343c54);
    polygon({{434,24},{440,24},{442,26},{451,26},{451,36},{434,36}},hover(3)?bright:faint);
    path({{434,28.2},{451,28.2}},0x242d48,1.3);
    if (s.clip) {
        const auto& peaks=s.clip->peaks;
        double progress=NSMinX(wave)+s.progress*NSWidth(wave);
        double cue=NSMinX(wave)+s.start*NSWidth(wave);
        for (int j=0;j<150;++j) {
            auto peak=*std::max_element(peaks.begin()+j*peaks.size()/150,peaks.begin()+(j+1)*peaks.size()/150);
            double x=NSMinX(wave)+j*2;
            double h=std::max(1.,std::round(double(peak)*22));
            solid({x,NSMidY(wave)-h*.5,1.4,h},x<progress?accent:hover(4)?0xc1e8ff:0x849fc9);
        }
        if (s.start>0) {
            line({cue,42},{cue,70},0x51efff,1);
            polygon({{cue,42},{cue+6,42},{cue,48}},0x51efff);
        }
        if (s.drop>0 && s.drop<1) {
            double end=NSMinX(wave)+s.drop*NSWidth(wave);
            line({end,43},{end,70},accent,1);
            polygon({{end,42},{end-6,42},{end,48}},accent);
        }
        line({progress,43},{progress,69},0xffffff,1.5);
    }
    button(speedBox,hover(5));
    auto* bpm=[NSString stringWithFormat:@"%.1f",s.bpm];
    if ([bpm hasSuffix:@".0"]) bpm=[bpm substringToIndex:bpm.length-2];
    text(bpm,{476,27,80,19},mono(16,NSFontWeightBold),bright);
    text(@"BPM",{476,46,80,15},mono(10.5),faint,1.45);
    button(lengthBox,hover(6));
    if (active) {
        int bar=std::min(s.bars,int(s.position.value*s.bars)+1);
        NSString* label=s.position.afterDrop?@"DROP":[NSString stringWithFormat:@"%d / %d",bar,s.bars];
        text(label,{575,27,85,19},mono(14.2,NSFontWeightBold),accent);
        text(s.position.afterDrop?@"DRY":@"BAR",{575,46,85,15},mono(10.5),faint,1.45);
    } else {
        text([NSString stringWithFormat:@"%d %@",s.bars,s.bars==1?@"bar":@"bars"],
             {577,23,62,44},sans(13.2,NSFontWeightBold),bright);
        caret(643,45,faint);
    }
    button(runButton,hover(7),true);
    if (active) {
        text(!s.position.playing?@"Restart":s.position.afterDrop?@"Dry drop":@"Drop now",
             runButton,sans(14.5,NSFontWeightHeavy),charcoal,.15);
    } else {
        path({{682,52},{696,38},{696,51},{682,52}},charcoal,1.9);
        text(@"Auto Build",{701,22,94,46},sans(14.5,NSFontWeightHeavy),charcoal,.15);
    }
    button(exportButton,hover(8));
    if (s.saved) {
        path({{841,45},{846,50},{856,39}},0x81f2c1,2.);
    } else if (!s.saving) {
        path({{840,47},{840,52},{854,52},{854,47}},bright,1.55);
        line({847,36},{847,47},bright,1.7);
        path({{842,42},{847,47},{852,42}},bright,1.7);
    }
    text(s.saving?@"Saving…":s.saved?@"Saved":@"Export",s.saving?exportButton:NSMakeRect(860,22,59,46),
        sans(13.7,NSFontWeightBold),bright,.1);
    if (s.dragActive) {
        box(grow(clipBox,1),7,0x10182d,.94);
        outline(grow(clipBox,1),7,accent,2);
        text(@"Drop audio here",clipBox,sans(15,NSFontWeightBold),accent);
    }
}
} // namespace warp::demo
