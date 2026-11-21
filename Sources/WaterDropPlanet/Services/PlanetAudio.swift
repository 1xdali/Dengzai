import AVFoundation
import Foundation

/// Plays the original synthesized WAV effects while an aquarium is visible.
@MainActor final class PlanetAudio {
    static let shared = PlanetAudio()
    enum Sound: String { case drop, bubble, crack, hatch, levelup, rare, legendary, biome }

    private let playback = Playback()
    var canPlay: (() -> Bool)?
    var isPlaying: Bool { playback.isPlaying }

    func stopAll() { playback.stopAll() }

    func play(_ sound: Sound) {
        let prefs = WaterDropPlanetPreferences.shared
        guard canPlay?() == true, prefs.soundEnabled, prefs.soundVolume > 0.01 else { return }
        playback.play(sound, volume: Float(prefs.soundVolume))
    }

    private final class Playback: @unchecked Sendable {
        private let queue = DispatchQueue(label: "dengzai.water-drop.audio", qos: .userInitiated)
        private let lock = NSLock()
        private var generation = 0
        // Accessed only on the audio queue.
        private var players: [Sound: AVAudioPlayer] = [:]

        var isPlaying: Bool { queue.sync { players.values.contains(where: \.isPlaying) } }

        func play(_ sound: Sound, volume: Float) {
            let requested = lock.withLock { generation }
            queue.async { [self] in
                guard lock.withLock({ generation == requested }) else { return }
                let url = Bundle.main.url(forResource: sound.rawValue, withExtension: "wav", subdirectory: "WaterDropPlanet/Audio")
                    ?? URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                        .appendingPathComponent("Resources/WaterDropPlanet/Audio/\(sound.rawValue).wav")
                guard let player = try? AVAudioPlayer(contentsOf: url) else { return }
                player.volume = volume
                guard player.prepareToPlay() else { return }
                // The aquarium may have closed while Core Audio prepared the first sound.
                guard lock.withLock({ generation == requested }) else { return }
                players = players.filter { $0.value.isPlaying }
                players.removeValue(forKey: sound)?.stop()
                if player.play() { players[sound] = player }
            }
        }

        func stopAll() {
            lock.withLock { generation &+= 1 }
            queue.async { [self] in
                for player in players.values { player.stop() }
                players.removeAll()
            }
        }
    }
}
