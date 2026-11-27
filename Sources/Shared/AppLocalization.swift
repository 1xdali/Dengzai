import Foundation
import SwiftUI
import AppKit

extension Notification.Name {
    static let appLanguageDidChange = Notification.Name("Dengzai.AppLanguageDidChange")
}

/// User-selectable app display language.
enum AppLanguage: String, CaseIterable, Identifiable, Equatable {
    case system = "system"
    case simplifiedChinese = "zh-Hans"
    case traditionalChinese = "zh-Hant"
    case english = "en"

    var id: String { rawValue }

    var localeIdentifier: String {
        switch self {
        case .system: return AppLanguageStore.resolveSystemLanguage().localeIdentifier
        case .simplifiedChinese: return "zh_CN"
        case .traditionalChinese: return "zh_TW"
        case .english: return "en_US"
        }
    }

    var lprojCode: String {
        switch self {
        case .system: return AppLanguageStore.resolveSystemLanguage().lprojCode
        case .simplifiedChinese: return "zh-Hans"
        case .traditionalChinese: return "zh-Hant"
        case .english: return "en"
        }
    }

    /// Display label in the language picker. Concrete languages keep their native autonym.
    var menuTitle: String {
        switch self {
        case .system: return L("跟随系统")
        case .simplifiedChinese: return "简体中文"
        case .traditionalChinese: return "繁體中文"
        case .english: return "English"
        }
    }
}

/// Thread-safe localization lookup backing `L(_:)` and `LF(_:_:)`.
final class AppLocalization: @unchecked Sendable {
    static let shared = AppLocalization()

    private let lock = NSLock()
    private var language: AppLanguage = .simplifiedChinese
    private var tables: [String: [String: String]] = [:]
    private var traditionalCache: [String: String] = [:]

    /// Curated Taiwan/HK terminology replacements applied before Hans->Hant character conversion
    /// when a string is not present verbatim in `zh-Hant.lproj/Localizable.strings`.
    private static let traditionalGlossary: [(String, String)] = [
        ("设置", "設定"),
        ("软件", "軟體"),
        ("网络", "網路"),
        ("联网", "連網"),
        ("默认", "預設"),
        ("信息", "資訊"),
        ("图标", "圖示"),
        ("窗口", "視窗"),
        ("菜单栏", "選單列"),
        ("菜单", "選單"),
        ("屏幕", "螢幕"),
        ("鼠标", "滑鼠"),
        ("快捷键", "快速鍵"),
        ("组合键", "組合鍵"),
        ("文件夹", "資料夾"),
        ("文件", "檔案"),
        ("点击", "點按"),
        ("支持", "支援"),
        ("连接", "連線"),
        ("数据", "資料"),
        ("日志", "日誌"),
        ("内存", "記憶體"),
        ("缓存", "快取"),
        ("插件", "外掛"),
        ("隐私", "隱私"),
        ("权限", "權限"),
        ("剪贴板", "剪貼簿"),
        ("重启", "重新啟動"),
        ("刷新", "重新整理"),
        ("加载", "載入"),
        ("拷贝", "拷貝"),
        ("粘贴", "貼上"),
        ("全选", "全選"),
        ("撤销", "還原"),
        ("废纸篓", "垃圾桶"),
        ("访达", "Finder"),
        ("备忘录", "備忘錄"),
        ("播客", "Podcast"),
        ("高清", "高畫質"),
        ("静音", "靜音"),
        ("音频", "音訊"),
        ("视频", "影片"),
        ("光标", "游標"),
        ("指针", "指標"),
        ("悬浮", "懸浮"),
        ("收起", "收合"),
        ("卸载", "解除安裝"),
        ("激活", "啟用"),
        ("离线", "離線"),
        ("在线", "線上"),
        ("账号", "帳號"),
        ("密钥", "金鑰"),
        ("地址", "網址"),
        ("链接", "連結"),
        ("数据库", "資料庫"),
        ("创建", "建立"),
        ("导入", "匯入"),
        ("导出", "匯出"),
        ("自定义", "自訂"),
        ("定制", "訂製"),
        ("启用", "啟用"),
        ("禁用", "停用"),
        ("停用", "停用"),
        ("打开", "開啟"),
        ("关闭", "關閉"),
        ("退出", "結束"),
        ("偏好", "偏好設定"),
        ("灯仔", "燈仔"),
    ]

    var current: AppLanguage {
        lock.lock()
        defer { lock.unlock() }
        return language
    }

    var currentLocale: Locale {
        Locale(identifier: current.localeIdentifier)
    }

    func setEffective(_ next: AppLanguage) {
        let resolved: AppLanguage = next == .system ? AppLanguageStore.resolveSystemLanguage() : next
        lock.lock()
        language = resolved
        lock.unlock()
    }

    func localized(_ key: String) -> String {
        guard !key.isEmpty else { return key }
        lock.lock()
        let active = language
        lock.unlock()
        switch active {
        case .simplifiedChinese, .system:
            return key
        case .english:
            let table = table(for: "en")
            return table[key] ?? key
        case .traditionalChinese:
            let table = table(for: "zh-Hant")
            if let exact = table[key] { return exact }
            return convertToTraditional(key)
        }
    }

    func table(for lproj: String) -> [String: String] {
        lock.lock()
        if let cached = tables[lproj] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let loaded = loadTable(for: lproj)
        lock.lock()
        tables[lproj] = loaded
        lock.unlock()
        return loaded
    }

    private func loadTable(for lproj: String) -> [String: String] {
        let candidates: [URL?] = [
            Bundle.main.url(forResource: "Localizable", withExtension: "strings", subdirectory: nil, localization: lproj),
            Bundle.main.resourceURL?.appendingPathComponent("\(lproj).lproj/Localizable.strings"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent("Resources/Localizations/\(lproj).lproj/Localizable.strings"),
        ]
        for case let url? in candidates {
            if FileManager.default.fileExists(atPath: url.path),
               let dict = NSDictionary(contentsOf: url) as? [String: String] {
                return dict
            }
        }
        return [:]
    }

    func convertToTraditional(_ input: String) -> String {
        lock.lock()
        if let cached = traditionalCache[input] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        var value = input
        for (hans, hant) in Self.traditionalGlossary {
            if value.contains(hans) {
                value = value.replacingOccurrences(of: hans, with: hant)
            }
        }
        let mutable = NSMutableString(string: value)
        CFStringTransform(mutable, nil, "Hans-Hant" as CFString, false)
        let result = mutable as String

        lock.lock()
        if traditionalCache.count > 4096 { traditionalCache.removeAll(keepingCapacity: true) }
        traditionalCache[input] = result
        lock.unlock()
        return result
    }
}

/// Primary localization lookup. Uses Simplified Chinese string as the canonical key.
@inline(__always) func L(_ key: String) -> String {
    AppLocalization.shared.localized(key)
}

/// Localized format helper. Formats `args` into the localized template for `format`.
func LF(_ format: String, _ args: CVarArg...) -> String {
    String(format: L(format), locale: AppLocalization.shared.currentLocale, arguments: args)
}

@MainActor final class AppLanguageStore: ObservableObject {
    static let storageKey = "Dengzai.AppLanguage.v1"
    static let shared = AppLanguageStore()

    @Published var selection: AppLanguage {
        didSet {
            guard selection != oldValue else { return }
            applySelection(persist: true)
        }
    }
    @Published private(set) var effective: AppLanguage

    private let defaults: UserDefaults
    private let syncGlobal: Bool

    var locale: Locale { Locale(identifier: effective.localeIdentifier) }

    init(defaults: UserDefaults = .standard, preferredLanguages: [String]? = nil, syncGlobal: Bool = true) {
        self.defaults = defaults
        self.syncGlobal = syncGlobal
        let saved = defaults.string(forKey: Self.storageKey).flatMap(AppLanguage.init(rawValue:)) ?? .system
        let resolved: AppLanguage
        #if UNIT_TEST || WINDOW_TRANSITION_TEST
        if saved == .system && preferredLanguages == nil {
            // Keep automated test suites deterministic in canonical Simplified Chinese unless explicitly overridden.
            resolved = .simplifiedChinese
        } else {
            resolved = saved == .system ? Self.resolveSystemLanguage(preferred: preferredLanguages ?? Locale.preferredLanguages) : saved
        }
        #else
        resolved = saved == .system ? Self.resolveSystemLanguage(preferred: preferredLanguages ?? Locale.preferredLanguages) : saved
        #endif
        self.selection = saved
        self.effective = resolved
        if syncGlobal {
            AppLocalization.shared.setEffective(resolved)
        }
    }

    nonisolated static func resolveSystemLanguage(preferred: [String] = Locale.preferredLanguages) -> AppLanguage {
        for raw in preferred {
            let tag = raw.lowercased()
            if tag.hasPrefix("zh-hant") || tag.hasPrefix("zh-tw") || tag.hasPrefix("zh-hk") || tag.hasPrefix("zh-mo") {
                return .traditionalChinese
            }
            if tag.hasPrefix("zh-hans") || tag.hasPrefix("zh-cn") || tag.hasPrefix("zh-sg") || tag == "zh" {
                return .simplifiedChinese
            }
            if tag.hasPrefix("en") {
                return .english
            }
        }
        return .simplifiedChinese
    }

    func set(_ language: AppLanguage) {
        selection = language
    }

    func refreshSystemLanguage(preferred: [String] = Locale.preferredLanguages) {
        guard selection == .system else { return }
        let next = Self.resolveSystemLanguage(preferred: preferred)
        guard next != effective else { return }
        effective = next
        if syncGlobal {
            AppLocalization.shared.setEffective(next)
            NotificationCenter.default.post(name: .appLanguageDidChange, object: next)
        }
    }

    private func applySelection(persist: Bool) {
        if persist {
            defaults.set(selection.rawValue, forKey: Self.storageKey)
        }
        let next = selection == .system ? Self.resolveSystemLanguage() : selection
        if effective != next {
            effective = next
        }
        if syncGlobal {
            AppLocalization.shared.setEffective(next)
            NotificationCenter.default.post(name: .appLanguageDidChange, object: next)
        }
    }
}

private struct AppLanguageEnvironmentKey: EnvironmentKey {
    static let defaultValue: AppLanguage = .simplifiedChinese
}

extension EnvironmentValues {
    var appLanguage: AppLanguage {
        get { self[AppLanguageEnvironmentKey.self] }
        set { self[AppLanguageEnvironmentKey.self] = newValue }
    }
}
