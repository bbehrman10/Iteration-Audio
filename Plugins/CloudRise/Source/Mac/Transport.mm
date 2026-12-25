#import "Deck.h"
namespace fd::ui {
namespace {
NSString* fit(NSString* str,double available,NSFont* font) {
    if (!str.length || [str sizeWithAttributes:@{NSFontAttributeName:font}].width<=available) return str;
    NSRange r=NSMakeRange(0,str.length);
    while (r.length>1) {
        r.length=[str rangeOfComposedCharacterSequenceAtIndex:r.length-1].location;
        NSString* shortName=[[str substringWithRange:r] stringByAppendingString:@"…"];
        if ([shortName sizeWithAttributes:@{NSFontAttributeName:font}].width<available) return shortName;
    }
    return @"…";
}
void key(NSRect r,bool over,bool lit) {
    box(NSOffsetRect(r,0,1),6,0xffffff,.16);
    box(r,6,0x080b12);
    int c=lit?int(accent):blend(tint.first,0xffffff,.18);
    wash(grow(r,-1.8),5,blend(c,0xffffff,lit?.23:.09),blend(c,tint.ink,lit?.08:.36));
    outline(grow(r,-1.6),5,0xffffff,1,.19);
    if (over) box(grow(r,-2),5,0xffffff,.12);
}
}
void paintTransport(const Status& t) {
    wash({0,0,width,stripHeight},0,blend(tint.first,tint.ink,.6),blend(tint.first,0x040712,.32));
    line({0,0},{width,0},0xffffff,1,.14);
    for (int j:{Play,Stop,Tempo,Extra,Save})
        key(zones[j],t.hover==j,(j==Save&&!t.exporting)||(j==Extra&&t.armed));
    auto p=center(zones[Play]);
    if (t.at.playing) {
        for (double x:{p.x-5,p.x+5}) box({x-3,p.y-9,6,18},1.2,accent);
    } else triangle({p.x+1,p.y},10.5,accent,1);
    box({92,33,16,16},2,screenWhite);
    NSRect deck{136,11,414,62};
    box(deck,6,0x080d18);
    outline(deck,6,t.dropping?int(accent):tint.light,t.dropping?2:1,t.dropping?1:.41);
    auto font=sans(14.2,NSFontWeightBold);
    auto* name=fit(t.loading?@"Opening audio…":t.dropping?@"Drop to open":t.name,305,font);
    auto title=zones[Choose];
    text(name,title,font,t.hover==Choose?int(accent):screenWhite,.05,NSTextAlignmentLeft);
    triangle({NSMinX(title)+[name sizeWithAttributes:@{NSFontAttributeName:font}].width+17,NSMidY(title)},4.6,tint.light,0);
    separator(502,18,0,15);
    int col=t.hover==Load?int(accent):tint.light;
    box({514,20,8,6},1.2,col); box({514,22,18,10},1.5,col);
    path({{514,32},{516,24},{535,24},{532,32}},0x080d18,1.6);
    polygon({{514,32},{516,25},{535,25},{532,32}},col);
    if (t.audio && !t.audio->frames.empty()) {
        auto& a=*t.audio;
        auto w=zones[Wave];
        double u=t.at.frame/double(a.frames.size());
        int n=int(w.size.width*.5);
        for (int i=0;i<n;++i) {
            size_t l=i*a.peaks.size()/n,r=(i+1)*a.peaks.size()/n;
            double amp=*std::max_element(a.peaks.begin()+l,a.peaks.begin()+r);
            double h=std::max(1.,amp*11.7);
            int c=i<u*n?int(accent):tint.light;
            solid({w.origin.x+i*2,NSMidY(w)-h,1.32,2*h},c,t.hover==Wave?1:.88);
        }
        double x=w.origin.x+u*w.size.width;
        line({x,40},{x,66},0xffffff,1.6);
    }
    text([NSString stringWithFormat:@"%g",std::round(t.bpm*10)*.1],{565,20,94,24},mono(17),screenWhite);
    label(@"BPM",{565,43,94,17},tint.light,10.3,1.6);
    if constexpr (hasKey) {
        int c=t.armed?tint.ink:screenWhite;
        label(@"SIDECHAIN",{685,21,132,17},t.armed?tint.ink:tint.light,10.2,1.1);
        auto* f=sans(14.4,NSFontWeightBold);
        text(fit(t.key,125,f),{686,36,132,24},f,c);
        triangle({826,41},5,c,0);
    } else {
        lamp({697,41},4.6,accent,!t.disabled);
        label(t.disabled?@"Hear effect":@"Hear dry",{707,20,133,42},screenWhite,14,.3);
    }
    auto c=t.exporting?screenWhite:tint.ink;
    path({{881,44},{881,50},{899,50},{899,44}},c,1.7);
    line({890,31},{890,44},c,1.9);
    path({{885,39},{890,44},{895,39}},c,1.9);
    label(t.exporting?@"Writing…":t.saved?@"Saved":@"Export WAV",{904,18,104,46},c,13.6,.25);
}
} // namespace fd::ui
