import Foundation
import Combine

/// Independent presentation preferences; classic clock settings stay intact.
final class NotchPreferences: ObservableObject {
    static let shared = NotchPreferences()
    private let defaults: UserDefaults
    @Published var allowsExpansion: Bool {
        didSet {
            if allowsExpansion || oldValue { showsMusic = true; showsMarket = true }
            defaults.set(allowsExpansion, forKey: "allowsExpansion")
        }
    }
    @Published var enabled: Bool { didSet { defaults.set(enabled, forKey: "enabled") } }
    @Published var showsMusic: Bool { didSet { defaults.set(showsMusic, forKey: "music") } }
    @Published var showsMarket: Bool { didSet { defaults.set(showsMarket, forKey: "market") } }
    var displaysMusic: Bool { allowsExpansion || showsMusic }
    var displaysMarket: Bool { allowsExpansion || showsMarket }
    init(defaults: UserDefaults = UserDefaults(suiteName: "local.dali.dengzai.Notch")!) {
        self.defaults = defaults
        allowsExpansion = defaults.bool(forKey: "allowsExpansion")
        enabled = defaults.bool(forKey: "enabled")
        showsMusic = defaults.object(forKey: "music") as? Bool ?? true
        showsMarket = defaults.object(forKey: "market") as? Bool ?? true
        if allowsExpansion {
            showsMusic = true; showsMarket = true
            defaults.set(true, forKey: "music"); defaults.set(true, forKey: "market")
        }
    }
}
