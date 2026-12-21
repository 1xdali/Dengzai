import AVFoundation
import Foundation

/// 吐卡机机械声学合成器（纯 PCM 实时合成，闲置自动停机释放音频线程）。
@MainActor
final class CardToasterSound: ObservableObject {
    static let shared = CardToasterSound()
    private static let mutedKey = "Dengzai.CardToaster.SoundMuted"

    @Published var muted: Bool {
        didSet {
            UserDefaults.standard.set(muted, forKey: Self.mutedKey)
            if muted { suspend() }
        }
    }

    private let playback = CardToasterAudioPlayback()
    private init() { muted = UserDefaults.standard.bool(forKey: Self.mutedKey) }

    func toggleMuted() {
        muted.toggle()
        if !muted { playRatchetNotch(step: 2) }
    }

    func playKeyDown() { if !muted { playback.play { $0.keyBuffer } } }
    func playRatchetNotch(step: Int) { if !muted { playback.play { $0.notchBuffers.indices.contains(step) ? $0.notchBuffers[step] : nil } } }
    func playLatchClick() { if !muted { playback.play { $0.latchBuffer } } }
    func playSpringPop() { if !muted { playback.play { $0.popBuffer } } }
    func playCardInsert() { if !muted { playback.play { $0.insertBuffer } } }
    func prepareIfNeeded() { if !muted { playback.prepareIfNeeded() } }
    func suspend() { playback.suspend() }
}

private final class CardToasterAudioPlayback: @unchecked Sendable {
    private let queue = DispatchQueue(label: "Dengzai.CardToaster.Audio", qos: .userInitiated)
    private lazy var engine = AVAudioEngine()
    // 短促的按键、棘轮、锁扣声可与弹簧尾音重叠，避免连续操作时排队。
    private lazy var players = (0..<4).map { _ in AVAudioPlayerNode() }
    private var nextPlayer = 0
    fileprivate var notchBuffers: [AVAudioPCMBuffer] = []
    fileprivate var keyBuffer: AVAudioPCMBuffer?
    fileprivate var latchBuffer: AVAudioPCMBuffer?
    fileprivate var popBuffer: AVAudioPCMBuffer?
    fileprivate var insertBuffer: AVAudioPCMBuffer?
    private var prepared = false
    private var idleWork: DispatchWorkItem?

    func prepareIfNeeded() { queue.async(qos: .utility) { _ = self.ensureReady() } }
    func suspend() { queue.async { self.stopEngine() } }

    func play(_ pick: @escaping @Sendable (CardToasterAudioPlayback) -> AVAudioPCMBuffer?) {
        queue.async {
            guard self.ensureReady(), let buf = pick(self) else { return }
            if !self.engine.isRunning { do { try self.engine.start() } catch { return } }
            let player = self.players[self.nextPlayer]
            self.nextPlayer = (self.nextPlayer + 1) % self.players.count
            player.scheduleBuffer(buf, completionHandler: nil)
            if !player.isPlaying { player.play() }
            self.idleWork?.cancel()
            let work = DispatchWorkItem { [weak self] in self?.stopEngine() }
            self.idleWork = work
            self.queue.asyncAfter(deadline: .now() + 2.5, execute: work)
        }
    }

    private func stopEngine() {
        idleWork?.cancel()
        idleWork = nil
        guard prepared, engine.isRunning else { return }
        for player in players { player.stop() }
        nextPlayer = 0
        engine.stop()
    }

    private func ensureReady() -> Bool {
        if prepared { return true }
        guard let fmt = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1) else { return false }
        notchBuffers = [780.0, 890, 1020, 1160, 1320].compactMap { freq in
            Self.synthesize(format: fmt, duration: 0.022, seed: 0x5A17_9C31) { t, white in
                let noise = white * exp(-t * 320)
                let click = sin(2 * .pi * freq * t) * exp(-t * 175)
                let harm = sin(2 * .pi * freq * 2.4 * t) * exp(-t * 260) * 0.35
                return (click * 0.55 + harm + noise * 0.25) * 0.28
            }
        }
        keyBuffer = Self.synthesize(format: fmt, duration: 0.036, seed: 0xAC37_4162) { t, white in
            let body = sin(2 * .pi * 410 * t) * exp(-t * 145)
            let tap = sin(2 * .pi * 1930 * t) * exp(-t * 280)
            return (body * 0.58 + tap * 0.25 + white * exp(-t * 350) * 0.30) * 0.24
        }
        latchBuffer = Self.synthesize(format: fmt, duration: 0.055, seed: 0x91E2_4B07) { t, white in
            let thud = sin(2 * .pi * 210 * t) * exp(-t * 85)
            let snap = sin(2 * .pi * 1680 * t) * exp(-t * 190) * 0.45
            return (thud * 0.65 + snap + white * exp(-t * 210) * 0.30) * 0.42
        }
        var popFilter = 0.0
        popBuffer = Self.synthesize(format: fmt, duration: 0.19, seed: 0x2F4A_8811) { t, white in
            let click = sin(2 * .pi * 1450 * t) * exp(-t * 240) * 0.45 + sin(2 * .pi * 320 * t) * exp(-t * 95) * 0.50
            let st = max(0, t - 0.008)
            let f = 260 + 200 * min(1, st / 0.075)
            let sEnv = t >= 0.008 ? (1 - exp(-st * 180)) * exp(-st * 24) : 0
            let spring = (sin(2 * .pi * f * st) + 0.32 * sin(2 * .pi * f * 2.02 * st)) * sEnv * 0.38
            popFilter = popFilter * 0.72 + white * 0.28
            let pEnv = t >= 0.012 ? sin(min(1, (t - 0.012) / 0.03) * .pi * 0.5) * exp(-(t - 0.012) * 26) : 0
            return (click + spring + popFilter * pEnv * 0.16) * 0.48
        }
        var insSmooth = 0.0
        insertBuffer = Self.synthesize(format: fmt, duration: 0.11, seed: 0x7713_C409) { t, white in
            insSmooth = insSmooth * 0.78 + white * 0.22
            let st = max(0, t - 0.055)
            let settle = t >= 0.055 ? sin(2 * .pi * 240 * st) * exp(-st * 95) * 0.35 : 0
            return (insSmooth * exp(-t * 32) * 0.18 + settle) * 0.45
        }
        for player in players {
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: fmt)
        }
        prepared = true
        return true
    }

    private static func synthesize(format: AVAudioFormat, duration: Double, seed initialSeed: UInt32, sample: (Double, Double) -> Double) -> AVAudioPCMBuffer? {
        let sr = format.sampleRate
        let count = AVAudioFrameCount(sr * duration)
        guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count), let ptr = buf.floatChannelData?[0] else { return nil }
        buf.frameLength = count
        var seed = initialSeed
        for i in 0..<Int(count) {
            seed = seed &* 1664525 &+ 1013904223
            let white = Double(seed & 0xFFFF) / 32768.0 - 1.0
            // 约 0.2 ms 起音，最后 1 ms 收至零，避免缓冲区边界的突变。
            let envelope = min(1, Double(i) / 9, Double(Int(count) - 1 - i) / 44)
            ptr[i] = Float(sample(Double(i) / sr, white) * envelope)
        }
        return buf
    }
}
