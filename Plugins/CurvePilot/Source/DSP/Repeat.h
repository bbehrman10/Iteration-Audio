#pragma once
#include "Settings.h"
#include "Space.h"

namespace fd {
// Capture the first division of the main input, then play that same audio
// against the cycle. Key input clocks the recorder but never enters the loop.
// Read positions come from beat time, avoiding accumulated fractional-sample
// drift. During a tempo change the read head follows the new grid.
class Repeat {
    std::vector<Frame> audio;
    double previous=-1, began=0, slice=0, period=0;
    float wet=0,gate=1,edge=0,oldPhase=0;
    int captured=0,mode=-1,rep=-1;
    bool have=false;
    Frame last{}, releaseFrom{};
    float release=0, fade=0;
    static float ease(float x) noexcept { return x*x*(3-2*x); }
public:
    void prepare(float rate) {
        audio.resize(std::size_t(std::ceil(3.*rate))+4); // one quarter at 20 BPM
        fade=1.f/std::max(4.f,rate*.0011f);
        reset();
    }
    void reset() noexcept {
        previous=-1; have=false; wet=release=0; rep=-1; last={};
        captured=0; mode=-1; slice=period=0; gate=1;
    }
    Frame tick(Frame input,const State& s,double where,double cycle,double dt,
               float phaseOfShape,float smoothing,bool retrigger,Meters& m) noexcept {
        const bool on=s[StutterOn]>.5f && where<1;
        const double length=slices[int(s[Slice])];
        const int style=int(s[Direction]);
        bool jumped=previous>=0 && (where<previous-.45*dt/cycle || where-previous>3.*dt/cycle);
        if (have && (!on || jumped || retrigger || cycle!=period || length!=slice || mode!=style)) {
            if (rep>0 && wet>0) { releaseFrom=last; release=1; }
            have=false; rep=-1;
        }
        if (on && !have) {
            began=where; captured=0; rep=0; have=true; slice=length; period=cycle;
            wet=0; gate=s[Gate]*.01f; mode=style; oldPhase=0;
        }
        previous=where;
        Frame out=input;
        m.marks[0]={};
        if (have) {
            double position=std::max(0.,(where-began)*period/slice);
            // Widen the boundary by a tiny fraction of a sample to absorb
            // numerical noise in the host's beat position.
            int index=int(position+1e-7);
            float phase=clamp01(position-index);
            if (!index && !rep) {
                if (captured<int(audio.size())) audio[captured++]=input;
            } else if (captured>1) {
                if (!index && rep>0) { index=rep; phase=oldPhase; }
                bool reverse=style==1 || (style==2 && (index&1));
                double head=std::max(0.,(reverse?1.-phase:phase)*captured);
                int i=std::min(captured-1,int(head));
                Frame loop=network::blend(audio[i],audio[std::min(i+1,captured-1)],clamp01(head-i));
                if (index!=rep) { rep=index; gate=s[Gate]*.01f; }
                gate+=smoothing*(s[Gate]*.01f-gate);
                const float band=std::min(.12f,float(dt/slice)/fade);
                edge=ease(clamp01(phase/band))*ease(clamp01((gate-phase)/band));
                float target=curve(s,3,phaseOfShape)*s[StutterDepth]*.01f;
                wet+=std::min(1.f,std::max(fade,smoothing))*(target-wet);
                float leave=ease(clamp01((1.-where)*period*fade/dt));
                out=network::blend(input,loop*edge,clamp01(wet*leave));
                oldPhase=phase;
            }
            m.marks[0]={phase,float(rep),float(style),wet};
        }
        if (release>0) {
            out=network::blend(out,releaseFrom,release);
            release=std::max(0.f,release-fade);
        }
        return last=out;
    }
};
} // namespace fd
