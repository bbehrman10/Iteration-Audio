// Optional end-to-end test after installation. Use Apple's registry, AU
// wrapper and mixer. Playback is manual and never reaches an audio device.
import AVFoundation
import AudioToolbox
import Foundation

func fourCC(_ code: String) -> UInt32 {
    precondition(code.utf8.count == 4)
    return code.utf8.reduce(0) { ($0 << 8) | UInt32($1) }
}

func check() throws {
    let url = URL(fileURLWithPath: "Resources/Orbit.wav")
    let source = try AVAudioFile(forReading: url)
    let format = source.processingFormat
    let total = Int(source.length)
    let bar = total / 4
    let block: AVAudioFrameCount = 240
    precondition(total == 360000 && format.sampleRate == 48000 && format.channelCount == 2)
    let clip = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(total))!
    try source.read(into: clip)
    let requested = AudioComponentDescription(componentType: fourCC("aufx"),
        componentSubType: fourCC("Wb12"), componentManufacturer: fourCC("Fldk"),
        componentFlags: 0, componentFlagsMask: 0)
    var query = requested
    precondition(AudioComponentFindNext(nil, &query) != nil, "Install Warp 12 first")
    let effect = AVAudioUnitEffect(audioComponentDescription: requested)
    let node = effect.auAudioUnit
    guard let build = node.parameterTree?.parameter(withAddress: 0),
          let mode = node.parameterTree?.parameter(withAddress: 1) else {
        fatalError("The installed Audio Unit did not publish its parameters")
    }
    precondition(build.maxValue == 100 && mode.maxValue == 11)
    let engine = AVAudioEngine()
    let player = AVAudioPlayerNode()
    engine.attach(player)
    engine.attach(effect)
    engine.connect(player, to: effect, format: format)
    engine.connect(effect, to: engine.mainMixerNode, format: format)
    try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: block)
    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: block)!
    try engine.start()
    defer { engine.stop() }
    player.scheduleBuffer(clip, at: nil, options: .loops)
    player.play()
    let dry = clip.floatChannelData!
    var maxError: Float = 0
    var maxPeak: Float = 0
    var absoluteFrame = 0
    for program in 0..<12 {
        mode.value = AUValue(program)
        var difference = 0.0
        for offset in stride(from: 0, to: total + bar, by: Int(block)) {
            let rising = (bar..<total).contains(offset)
            build.value = rising ? 100 * Float(offset-bar) / Float(total-bar-Int(block)) : 0
            let state = try engine.renderOffline(block, to: buffer)
            precondition(state == .success && buffer.frameLength == block)
            let channels = buffer.floatChannelData!
            for i in 0..<Int(block) {
                for channel in 0..<2 {
                    let actual = channels[channel][i]
                    precondition(actual.isFinite)
                    let delta = abs(actual - dry[channel][(absoluteFrame+i) % total])
                    maxPeak = max(maxPeak,abs(actual))
                    if rising { difference += Double(delta) }
                    else { maxError = max(maxError,delta) }
                }
            }
            absoluteFrame += Int(block)
        }
        precondition(difference > 100, "Build did not alter the input")
    }
    print("Installed AU • 12 builds via AVAudioEngine, peak \(maxPeak), largest dry-sample difference \(maxError)")
    precondition(maxError == 0 && maxPeak <= 1)
}

try check()
