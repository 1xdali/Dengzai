import Foundation
import CoreGraphics

enum CardExportAspectRatio: String, CaseIterable, Identifiable, Equatable {
    case auto
    case portrait3x4
    case story9x16
    case square1x1

    var id: String { rawValue }

    var label: String {
        switch self {
        case .auto: return L("长图")
        case .portrait3x4: return L("3:4 小红书")
        case .story9x16: return L("9:16 竖屏")
        case .square1x1: return L("1:1 方图")
        }
    }

    var shortHardwareLabel: String { shortHardwareLabel(for: AppLocalization.shared.current) }

    func shortHardwareLabel(for language: AppLanguage) -> String {
        switch self {
        case .auto: return language == .english ? "Long" : L("长图")
        case .portrait3x4: return "3:4"
        case .story9x16: return "9:16"
        case .square1x1: return "1:1"
        }
    }

    var next: CardExportAspectRatio {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self) else { return .auto }
        return all[(idx + 1) % all.count]
    }

    /// Logical canvas size in points (rendered at 3x). Nil for `.auto`.
    var canvasPointSize: CGSize? {
        switch self {
        case .auto: return nil
        case .portrait3x4: return CGSize(width: 414, height: 552)   // 1242 × 1656 px
        case .story9x16: return CGSize(width: 390, height: 694)     // 1170 × 2082 px
        case .square1x1: return CGSize(width: 400, height: 400)     // 1200 × 1200 px
        }
    }
}

enum CardShareBehavior: String, CaseIterable, Identifiable, Equatable {
    case systemShare
    case airDrop

    var id: String { rawValue }

    var label: String {
        switch self {
        case .systemShare: return L("系统分享")
        case .airDrop: return L("一键 AirDrop")
        }
    }
}

struct CardExportOptions: Equatable {
    var aspectRatio: CardExportAspectRatio = .auto
    var splitLongCard: Bool = true
    var showSerial: Bool = true
    var showWatermark: Bool = true
    var watermarkText: String = ""

    var resolvedWatermark: String? {
        guard showWatermark else { return nil }
        let trimmed = watermarkText.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Delight" : trimmed
    }

    var cacheSignature: String {
        "\(aspectRatio.rawValue)-\(splitLongCard ? 1 : 0)-\(showSerial ? 1 : 0)-\(showWatermark ? 1 : 0)-\(watermarkText)"
    }
}

@MainActor
final class CardExportPreferences: ObservableObject {
    static let shared = CardExportPreferences()

    private let defaults: UserDefaults
    private let ratioKey = "Dengzai.CardToaster.ExportAspectRatio.v1"
    private let splitKey = "Dengzai.CardToaster.ExportSplitLongCard.v1"
    private let showSerialKey = "Dengzai.CardToaster.ExportShowSerial.v1"
    private let showWatermarkKey = "Dengzai.CardToaster.ExportShowWatermark.v1"
    private let watermarkTextKey = "Dengzai.CardToaster.ExportWatermarkText.v1"
    private let shareBehaviorKey = "Dengzai.CardToaster.ShareBehavior.v1"

    @Published var aspectRatio: CardExportAspectRatio {
        didSet {
            guard aspectRatio != oldValue else { return }
            defaults.set(aspectRatio.rawValue, forKey: ratioKey)
            revision &+= 1
        }
    }
    @Published var splitLongCard: Bool {
        didSet {
            guard splitLongCard != oldValue else { return }
            defaults.set(splitLongCard, forKey: splitKey)
            revision &+= 1
        }
    }
    @Published var showSerial: Bool {
        didSet {
            guard showSerial != oldValue else { return }
            defaults.set(showSerial, forKey: showSerialKey)
            revision &+= 1
        }
    }
    @Published var showWatermark: Bool {
        didSet {
            guard showWatermark != oldValue else { return }
            defaults.set(showWatermark, forKey: showWatermarkKey)
            revision &+= 1
        }
    }
    @Published var watermarkText: String {
        didSet {
            guard watermarkText != oldValue else { return }
            defaults.set(watermarkText, forKey: watermarkTextKey)
            revision &+= 1
        }
    }
    @Published var shareBehavior: CardShareBehavior {
        didSet {
            guard shareBehavior != oldValue else { return }
            defaults.set(shareBehavior.rawValue, forKey: shareBehaviorKey)
        }
    }
    @Published private(set) var revision: Int = 0

    var currentOptions: CardExportOptions {
        CardExportOptions(
            aspectRatio: aspectRatio,
            splitLongCard: splitLongCard,
            showSerial: showSerial,
            showWatermark: showWatermark,
            watermarkText: watermarkText
        )
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        aspectRatio = defaults.string(forKey: ratioKey).flatMap(CardExportAspectRatio.init(rawValue:)) ?? .auto
        splitLongCard = defaults.object(forKey: splitKey) as? Bool ?? true
        showSerial = defaults.object(forKey: showSerialKey) as? Bool ?? true
        showWatermark = defaults.object(forKey: showWatermarkKey) as? Bool ?? true
        watermarkText = defaults.string(forKey: watermarkTextKey) ?? ""
        shareBehavior = defaults.string(forKey: shareBehaviorKey).flatMap(CardShareBehavior.init(rawValue:)) ?? .systemShare
    }
}
