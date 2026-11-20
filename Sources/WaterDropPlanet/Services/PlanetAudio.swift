import AppKit

/// Plays original 16-bit synthesized WAV sound effects from Resources/WaterDropPlanet/Audio.
/// Non-looping, gentle, respects mute toggle and volume slider.
@MainActor final class PlanetAudio {
    static let shared = PlanetAudio()
    enum Sound: String { case drop, bubble, crack, hatch, levelup, rare, legendary, biome }

    private var cache: [Sound: NSSound] = [:]

    private var players: [Sound: NSSound] = [:]
    var canPlay: (() -> Bool)?
    var isPlaying: Bool { players.values.contains(where: \.isPlaying) }

    func stopAll() {
        for player in players.values { player.stop() }
        players.removeAll()
    }

    func play(_ sound: Sound) {
        let prefs = WaterDropPlanetPreferences.shared
        guard canPlay?() == true, prefs.soundEnabled, prefs.soundVolume > 0.01 else { return }
        guard let template = load(sound), let instance = template.copy() as? NSSound else { return }
        instance.volume = Float(prefs.soundVolume)
        players = players.filter { $0.value.isPlaying }
        players[sound]?.stop()
        if instance.play() { players[sound] = instance }
    }

    private func load(_ sound: Sound) -> NSSound? {
        if let hit = cache[sound] { return hit }
        let url = Bundle.main.url(forResource: sound.rawValue, withExtension: "wav", subdirectory: "WaterDropPlanet/Audio")
            ?? URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent("Resources/WaterDropPlanet/Audio/\(sound.rawValue).wav")
        guard FileManager.default.fileExists(atPath: url.path), let loaded = NSSound(contentsOf: url, byReference: true) else { return nil }
        cache[sound] = loaded
        return loaded
    }
}
