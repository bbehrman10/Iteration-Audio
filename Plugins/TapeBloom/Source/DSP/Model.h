#pragma once
#include "Base.h"
namespace fd {
enum ID {
    Mix,Output,Wear,Tone,Width,
    Noise,Wobble,Drive,Crush,Reverb,Dropout,
    NoiseMode,Speed,Type,Bandwidth,Decay,Flutter,
    NoiseOn,WobbleOn,DriveOn,CrushOn,ReverbOn,DropoutOn,
    Follow, N
};
constexpr const char* sectionNames[]{"Texture","Wobble","Drive","Digital","Space","Magnet"};
struct Surface {
    const unsigned char* data=nullptr;
    int size=0;
    float get(int sample) const noexcept {
        auto j=sample*2;
        return float(int16_t(uint16_t(data[j])|uint16_t(data[j+1])<<8))/32768.f;
    }
    Frame at(double cursor) const noexcept {
        int i=int(cursor),j=i+1==size?0:i+1;
        float f=float(cursor-i);
        Frame a{get(i*2),get(i*2+1)},b{get(j*2),get(j*2+1)};
        return a+(b-a)*f;
    }
};
extern const Surface textures[2];
} // namespace fd
