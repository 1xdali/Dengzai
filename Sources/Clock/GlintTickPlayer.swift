import AVFoundation
final class TickPlayer: ClockSoundPlaying { private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let tickBuffer: AVAudioPCMBuffer?
    private let tockBuffer: AVAudioPCMBuffer?
    private let chimeBuffer: AVAudioPCMBuffer?
    private var ready = false
    init() { let sampleRate = 44_100.0
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else { tickBuffer = nil
            tockBuffer = nil; chimeBuffer = nil
            NSLog("TickPlayer: could not create audio format; ticking disabled")
            return }
        tickBuffer = TickPlayer.makeClick(format: format, frequency: 1_000, duration: 0.045, decay: 90); tockBuffer = TickPlayer.makeClick(format: format, frequency: 750, duration: 0.060, decay: 70)
        chimeBuffer = TickPlayer.makeChime(format: format, frequency: 880, duration: 0.7)
        guard tickBuffer != nil, tockBuffer != nil else { NSLog("TickPlayer: could not synthesize click buffers; ticking disabled")
            return }
        engine.attach(player); engine.connect(player, to: engine.mainMixerNode, format: format)
        do { try engine.start()
            player.play(); ready = true
        } catch { NSLog("TickPlayer: audio engine failed to start: \(error)") } }
    func clearPending() { guard ready, engine.isRunning else { return }
        player.stop()
        engine.pause() }
    private func resumeIfNeeded() -> Bool { guard ready else { return false }
        if !engine.isRunning { do { try engine.start() } catch { return false } }
        if !player.isPlaying { player.play() }
        return true }
    func play(forSecond second: Int) { guard resumeIfNeeded() else { return }
        guard let buffer = (second % 2 == 0) ? tockBuffer : tickBuffer else { return }
        player.scheduleBuffer(buffer, completionHandler: nil) }
    func playChime(times: Int = 1) { guard let chimeBuffer, resumeIfNeeded() else { return }
        for _ in 0..<max(1, times) { player.scheduleBuffer(chimeBuffer, completionHandler: nil) } }
    private static func makeChime(format: AVAudioFormat, frequency: Double, duration: Double
    ) -> AVAudioPCMBuffer? { let sampleRate = format.sampleRate
        let frameCount = AVAudioFrameCount(sampleRate * duration); guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else { return nil }; buffer.frameLength = frameCount
        guard let samples = buffer.floatChannelData?[0] else { return nil }
        for i in 0..<Int(frameCount) { let t = Double(i) / sampleRate
            let envelope = exp(-t * 5.0); let tone = sin(2.0 * .pi * frequency * t)
                + 0.5 * sin(2.0 * .pi * frequency * 2 * t)
                + 0.25 * sin(2.0 * .pi * frequency * 3 * t)
            samples[i] = Float(tone * envelope * 0.25) }
        return buffer }
    private static func makeClick(format: AVAudioFormat, frequency: Double, duration: Double, decay: Double
    ) -> AVAudioPCMBuffer? { let sampleRate = format.sampleRate
        let frameCount = AVAudioFrameCount(sampleRate * duration); guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else { return nil }; buffer.frameLength = frameCount
        guard let samples = buffer.floatChannelData?[0] else { return nil }
        for i in 0..<Int(frameCount) { let t = Double(i) / sampleRate
            let envelope = exp(-t * decay); let value = sin(2.0 * .pi * frequency * t) * envelope
            samples[i] = Float(value * 0.5) }
        return buffer } }
