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
    @Published private(set) var marketAssets:[MarketAsset]
    func setMarketAsset(_ asset:MarketAsset,included:Bool) {
        var next=marketAssets
        if included { if !next.contains(asset) { next.append(asset) } }
        else { next.removeAll { $0 == asset } }
        guard !next.isEmpty else { return }
        marketAssets=next;defaults.set(next.map(\.rawValue),forKey:"marketAssets")
        if !next.contains(marketAsset) { marketAsset=next[0] }
    }
    @Published var marketAsset:MarketAsset {
        didSet { defaults.set(marketAsset.rawValue,forKey:"marketAsset") }
    }
    @Published var enabled: Bool { didSet { defaults.set(enabled, forKey: "enabled") } }
    @Published var showsMusic: Bool { didSet { defaults.set(showsMusic, forKey: "music") } }
    @Published var showsMarket: Bool { didSet { defaults.set(showsMarket, forKey: "market") } }
    var displaysMusic: Bool { allowsExpansion || showsMusic }
    var displaysMarket: Bool { allowsExpansion || showsMarket }
    init(defaults: UserDefaults = UserDefaults(suiteName: "local.dali.dengzai.Notch")!) {
        self.defaults = defaults
        let saved=(defaults.stringArray(forKey:"marketAssets") ?? ["BTC"]).compactMap(MarketAsset.init(rawValue:))
        let filtered=MarketAsset.allCases.filter { saved.contains($0) }
        let initialAssets:[MarketAsset]=filtered.isEmpty ? [.btc] : filtered
        marketAssets=initialAssets
        let preferred=MarketAsset(rawValue:defaults.string(forKey:"marketAsset") ?? "") ?? .btc
        marketAsset=preferred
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
