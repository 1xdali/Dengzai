import Foundation
import Combine

enum CompanionAppearanceStyle: String, CaseIterable, Identifiable, Sendable {
    case classic
    case braunCharcoal
    case obsidianGlass
    var id: String { rawValue }
    var title: String {
        switch self {
        case .classic: return L("经典")
        case .braunCharcoal: return L("博朗炭黑")
        case .obsidianGlass: return L("黑曜玻璃")
        }
    }
}

final class CompactBarWidth: ObservableObject {
    private static let key = "compactBarWidth"
    private let defaults: UserDefaults
    @Published var fraction: Double
    init(defaults: UserDefaults) {
        self.defaults = defaults
        let saved = defaults.double(forKey: Self.key)
        fraction = (0...1).contains(saved) ? saved : 0
    }
    func save() { defaults.set(fraction, forKey: Self.key) }
}

final class NotchPreferences: ObservableObject {
    static let shared = NotchPreferences()
    static let layoutKey = "layout.v2"
    static let legacyLayoutKey = "layout.v1"
    static let trayDividerKey = "trayDividerFraction.v2"
    private let defaults: UserDefaults
    @Published private(set) var layout: CompanionLayout
    @Published private(set) var trayDividerFraction: CGFloat?
    let compactWidth: CompactBarWidth

    func setTrayDividerFraction(_ fraction: CGFloat) {
        guard fraction.isFinite, (0...1).contains(fraction), fraction != trayDividerFraction else { return }
        trayDividerFraction = fraction
        defaults.set(Double(fraction), forKey: Self.trayDividerKey)
    }

    func setLayout(_ next: CompanionLayout) {
        let clean = next.sanitized
        guard clean != layout else { return }
        layout = clean
        persistLayout()
    }

    private func persistLayout() {
        let stored = CompanionZone.allCases.reduce(into: [String: [String]]()) { $0[$1.rawValue] = layout[$1].map(\.rawValue) }
        if let data = try? JSONEncoder().encode(stored) { defaults.set(data, forKey: Self.layoutKey) }
        defaults.set(layout.expandable, forKey: "allowsExpansion")
        defaults.set(layout.all.contains(where: \.isMusic), forKey: "music")
        defaults.set(layout.contains(.market), forKey: "market")
    }

    private static func loadLayout(_ defaults: UserDefaults, key: String) -> CompanionLayout? {
        guard let data = defaults.data(forKey: key),
              let stored = try? JSONDecoder().decode([String: [String]].self, from: data) else { return nil }
        func items(_ zone: String) -> [CompanionItem] { (stored[zone] ?? []).compactMap(CompanionItem.init(rawValue:)) }
        let legacyTray = items("tray")
        return CompanionLayout(
            left: items("left"),
            right: items("right"),
            trayLeft: items("trayLeft") + legacyTray.filter(\.isMusic),
            trayRight: items("trayRight") + legacyTray.filter { !$0.isMusic }
        ).sanitized
    }

    var allowsExpansion: Bool {
        get { layout.expandable }
        set {
            guard newValue != layout.expandable else { return }
            setLayout(newValue ? .compact : .standard())
        }
    }

    @Published var marketAsset: MarketAsset { didSet { defaults.set(marketAsset.rawValue, forKey: "marketAsset") } }
    @Published var autoHide: Bool { didSet { defaults.set(autoHide, forKey: "autoHide") } }
    @Published var hideInFullscreen: Bool { didSet { defaults.set(hideInFullscreen, forKey: "hideInFullscreen") } }
    @Published var temporaryHideDuration: Int {
        didSet {
            let clamped = Self.clampTemporaryHideDuration(temporaryHideDuration)
            if temporaryHideDuration != clamped { temporaryHideDuration = clamped; return }
            defaults.set(clamped, forKey: "temporaryHideDuration")
        }
    }
    @Published var appearanceStyle: CompanionAppearanceStyle { didSet { defaults.set(appearanceStyle.rawValue, forKey: "appearanceStyle") } }
    static func clampTemporaryHideDuration(_ seconds: Int) -> Int { min(60, max(1, seconds)) }
    @Published var enabled: Bool { didSet { defaults.set(enabled, forKey: "enabled") } }

    var showsMusic: Bool {
        get { layout.all.contains(where: \.isMusic) }
        set {
            guard newValue != showsMusic else { return }
            var next = layout
            if newValue {
                if next.expandable {
                    next.trayLeft.insert(contentsOf: [.nowPlaying, .musicControls], at: 0)
                } else {
                    next.left.insert(.nowPlaying, at: next.left.firstIndex(of: .time) ?? next.left.count)
                    next.right.insert(.musicControls, at: 0)
                }
            } else {
                for zone in CompanionZone.allCases { next[zone].removeAll(where: \.isMusic) }
            }
            setLayout(next)
        }
    }

    var showsMarket: Bool {
        get { layout.contains(.market) }
        set {
            guard newValue != showsMarket else { return }
            var next = layout
            if newValue {
                next.left.insert(.market, at: 0)
            } else {
                for zone in CompanionZone.allCases { next[zone].removeAll { $0 == .market } }
            }
            setLayout(next)
        }
    }

    var displaysMusic: Bool { showsMusic }
    var displaysMarket: Bool { showsMarket }

    init(defaults: UserDefaults = UserDefaults(suiteName: "local.dali.dengzai.Notch")!) {
        self.defaults = defaults
        compactWidth = CompactBarWidth(defaults: defaults)
        if let saved = defaults.object(forKey: Self.trayDividerKey) as? Double, (0...1).contains(saved) {
            trayDividerFraction = CGFloat(saved)
        }
        marketAsset = MarketAsset(rawValue: defaults.string(forKey: "marketAsset") ?? "") ?? .btc
        autoHide = defaults.bool(forKey: "autoHide")
        hideInFullscreen = defaults.object(forKey: "hideInFullscreen") as? Bool ?? true
        let savedTempHide = defaults.object(forKey: "temporaryHideDuration") as? Int ?? 5
        temporaryHideDuration = Self.clampTemporaryHideDuration(savedTempHide)
        appearanceStyle = CompanionAppearanceStyle(rawValue: defaults.string(forKey: "appearanceStyle") ?? "") ?? .braunCharcoal
        enabled = defaults.bool(forKey: "enabled")
        if let stored = Self.loadLayout(defaults, key: Self.layoutKey) {
            layout = stored
        } else if let stored = Self.loadLayout(defaults, key: Self.legacyLayoutKey) {
            layout = stored
            persistLayout()
        } else {
            layout = defaults.bool(forKey: "allowsExpansion")
                ? .compact
                : .standard(
                    music: defaults.object(forKey: "music") as? Bool ?? true,
                    market: defaults.object(forKey: "market") as? Bool ?? true
                )
            persistLayout()
        }
    }
}
