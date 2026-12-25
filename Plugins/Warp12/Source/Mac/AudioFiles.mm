#import <AVFoundation/AVFoundation.h>
#include "AudioFiles.h"
namespace warp::demo {
namespace {
void report(NSError** error,NSString* message) {
    if (error) *error=[NSError errorWithDomain:@"local.flightdeck.warp12.audio" code:1
                                       userInfo:@{NSLocalizedDescriptionKey:message}];
}
constexpr AVAudioFrameCount block=8192;
double tempoLabel(NSURL* url) {
    NSString* name=url.lastPathComponent.stringByDeletingPathExtension;
    auto* regex=[NSRegularExpression regularExpressionWithPattern:
        @"(?:^|[^0-9])([0-9]{2,3}(?:[.,][0-9])?)[ _-]*bpm(?:[^a-z]|$)"
        options:NSRegularExpressionCaseInsensitive error:nil];
    auto* match=[regex firstMatchInString:name options:0 range:NSMakeRange(0,name.length)];
    if (!match) return 0;
    auto* number=[name substringWithRange:[match rangeAtIndex:1]];
    double bpm=[number stringByReplacingOccurrencesOfString:@"," withString:@"."].doubleValue;
    return bpm>=20 && bpm<=400?bpm:0;
}
Audio decode(NSURL* url,double suggestedTempo,NSError** error) {
    if (!url || !url.isFileURL) { report(error,@"Choose a local audio file."); return {}; }
    auto* file=[[AVAudioFile alloc] initForReading:url commonFormat:AVAudioPCMFormatFloat32
        interleaved:NO error:error];
    if (!file) return {};
    auto* fmt=file.processingFormat;
    if (fmt.channelCount>2 || fmt.channelCount<1 || !(fmt.sampleRate>=8000 && fmt.sampleRate<=768000)) {
        report(error,@"Choose a mono or stereo file at a supported sample rate."); return {};
    }
    constexpr std::size_t budget=512*1024*1024/sizeof(Frame);
    const auto length=file.length;
    if (length<1 || std::uint64_t(length)>budget) {
        report(error,@"Choose a non-empty file under 67 million frames (about 23 minutes at 48 kHz).");
        return {};
    }
    AVAudioPCMBuffer* buf=[[AVAudioPCMBuffer alloc] initWithPCMFormat:fmt frameCapacity:block];
    if (!buf) { report(error,@"Couldn't allocate a file buffer."); return {}; }
    try {
        auto audio=std::make_shared<Clip>();
        audio->sampleRate=fmt.sampleRate;
        const auto size=std::size_t(length);
        audio->frames.reserve(size);
        // Some compressed streams support sequential decoding but cannot tell
        // AVAudioFile their current frame position. Count decoded frames.
        while (audio->frames.size()<size) {
            auto n=AVAudioFrameCount(std::min<std::size_t>(block,size-audio->frames.size()));
            if (![file readIntoBuffer:buf frameCount:n error:error]) return {};
            if (!buf.frameLength) break;
            auto channels=buf.floatChannelData;
            auto* left=channels[0]; auto* right=channels[fmt.channelCount-1];
            if (audio->frames.size()+buf.frameLength>budget) {
                report(error,@"This file is too long. Choose a shorter section."); return {};
            }
            for (UInt32 i=0;i<buf.frameLength;++i) audio->frames.push_back({left[i],right[i]});
        }
        if (audio->frames.empty()) { report(error,@"This file has no audio frames."); return {}; }
        audio->scan();
        double bpm=suggestedTempo>0?suggestedTempo:tempoLabel(url);
        audio->tempo=bpm>0?bpm:audio->estimateTempo();
        return audio;
    } catch (const std::bad_alloc&) {
        report(error,@"There isn't enough memory to open this file."); return {};
    }
}
}
Audio openClip(NSURL* url,double suggestedTempo,NSError** error) {
    @try {
        return decode(url,suggestedTempo,error);
    } @catch (NSException* exception) {
        report(error,@"macOS couldn't decode this file. Try a mono or stereo WAV or AIFF.");
        return {};
    }
}

bool sameFile(NSURL* a,NSURL* b) {
    if (!a || !b) return false;
    if ([a.URLByResolvingSymlinksInPath.URLByStandardizingPath
         isEqual:b.URLByResolvingSymlinksInPath.URLByStandardizingPath]) return true;
    id x=nil,y=nil;
    [a getResourceValue:&x forKey:NSURLFileResourceIdentifierKey error:nil];
    [b getResourceValue:&y forKey:NSURLFileResourceIdentifierKey error:nil];
    return x && y && [x isEqual:y];
}

namespace {
bool writeWave(const Plan& plan,NSURL* out,NSError** error) {
    auto settings=@{AVFormatIDKey:@(kAudioFormatLinearPCM),AVSampleRateKey:@(plan.audio->sampleRate),
        AVNumberOfChannelsKey:@2,AVLinearPCMBitDepthKey:@32,AVLinearPCMIsFloatKey:@YES,
        AVLinearPCMIsBigEndianKey:@NO,AVLinearPCMIsNonInterleaved:@NO};
    auto* file=[[AVAudioFile alloc] initForWriting:out settings:settings commonFormat:AVAudioPCMFormatFloat32
                                       interleaved:NO error:error];
    if (!file) return false;
    auto* buffer=[[AVAudioPCMBuffer alloc] initWithPCMFormat:file.processingFormat frameCapacity:block];
    if (!buffer) { report(error,@"Couldn't allocate an export buffer."); return false; }
    Bounce bounce(plan);
    auto channels=buffer.floatChannelData;
    while (auto n=bounce.read(channels[0],channels[1],block)) {
        buffer.frameLength=n;
        if (![file writeFromBuffer:buffer error:error]) return false;
    }
    return true;
}
}
bool exportPlan(const Plan& plan,NSURL* url,NSError** error) {
    if (!plan.audio || plan.audio->frames.empty() || !url) {
        report(error,@"Load a clip before exporting."); return false;
    }
    if (plan.kind==Plan::wholeFile && !plan.fits()) {
        report(error,@"Choose an earlier cue or fewer bars so the build fits inside the file."); return false;
    }
    if (plan.length()>0x1ffffffful) {
        report(error,@"This bounce is too long for WAV. Choose a shorter build."); return false;
    }
    auto* parent=url.URLByDeletingLastPathComponent;
    auto* name=[NSString stringWithFormat:@".warp-%@.wav",NSUUID.UUID.UUIDString];
    auto* temp=[parent URLByAppendingPathComponent:name];
    NSFileManager* fm=NSFileManager.defaultManager;
    bool written=false;
    @autoreleasepool {
        @try {
            try { written=writeWave(plan,temp,error); }
            catch (const std::bad_alloc&) { report(error,@"There isn't enough memory to export this build."); }
        } @catch (NSException* exception) {
            report(error,@"macOS couldn't encode this WAV. Check the sample rate and available disk space.");
        }
    }
    if (written) {
        if ([fm fileExistsAtPath:url.path]) {
            if ([fm replaceItemAtURL:url withItemAtURL:temp backupItemName:nil options:0
                 resultingItemURL:nil error:error]) return true;
        } else if ([fm moveItemAtURL:temp toURL:url error:error]) return true;
    }
    [fm removeItemAtURL:temp error:nil];
    return false;
}
} // namespace warp::demo
