import Foundation

enum CompanionItemGroup: String, CaseIterable, Identifiable, Sendable {
    case info, control
    var id: String { rawValue }
    var title: String {
        switch self {
        case .info: return L("信息")
        case .control: return L("控制")
        }
    }
    var subtitle: String {
        switch self {
        case .info: return L("抬头即看的实时状态与数字")
        case .control: return L("点按即触发的快捷开关与入口")
        }
    }
}

enum CompanionItem: String, Codable, CaseIterable, Identifiable, Sendable {
    case market, aiUsage, weather, stock, fx, countdown, hydration, nowPlaying, musicControls, time, audioOutput, sound, keepAwake, temporaryHide, notionForm, cardToaster, settings, clock, write
    var id: String { rawValue }
    var group: CompanionItemGroup {
        switch self {
        case .market, .aiUsage, .weather, .stock, .fx, .countdown, .hydration, .nowPlaying, .time:
            return .info
        case .musicControls, .audioOutput, .sound, .keepAwake, .temporaryHide, .notionForm, .cardToaster, .settings, .clock, .write:
            return .control
        }
    }
    static func items(in group: CompanionItemGroup) -> [CompanionItem] {
        allCases.filter { $0.group == group }
    }
    var title: String {
        switch self {
        case .market: return L("行情")
        case .aiUsage: return L("AI 用量")
        case .weather: return L("天气")
        case .stock: return L("股市")
        case .fx: return L("汇率")
        case .countdown: return L("倒计时")
        case .hydration: return L("喝水进度")
        case .nowPlaying: return L("正在播放")
        case .musicControls: return L("播放控制")
        case .time: return L("时间")
        case .audioOutput: return L("音频输出")
        case .sound: return L("时钟声音")
        case .keepAwake: return L("防休眠")
        case .temporaryHide: return L("临时收起")
        case .notionForm: return L("表格速记")
        case .cardToaster: return L("吐卡机")
        case .settings: return L("设置")
        case .clock: return L("切换到时钟")
        case .write: return L("开始创作")
        }
    }
    var detail: String {
        switch self {
        case .market: return L("所选交易对价格，点按打开 TradingView")
        case .aiUsage: return L("Codex / Claude / Antigravity / Grok 本地订阅用量，点按切换")
        case .weather: return L("当前城市实时天气与温度，点按刷新")
        case .stock: return L("美股、黄金与大盘指数，点按轮换标的")
        case .fx: return L("美元、港币、欧元、英镑与日元兑人民币汇率，点按轮换")
        case .countdown: return L("每日下班倒计时或重要倒数日，点按可快捷设置")
        case .hydration: return L("展示今日喝水杯数，点按记录一次")
        case .nowPlaying: return L("封面与曲名，未连接时显示连接按钮")
        case .musicControls: return L("上一首、播放／暂停、下一首与歌单")
        case .time: return L("点按时间切换 12／24 小时制")
        case .audioOutput: return L("多设备同时播放，并独立调节各设备音量")
        case .sound: return L("开关时钟声音")
        case .keepAwake: return L("点按开关屏幕常亮，阻止空闲休眠")
        case .temporaryHide: return L("点按临时收起陪伴栏，数秒后自动恢复显示")
        case .notionForm: return L("打开表格速记")
        case .cardToaster: return L("打开吐卡机")
        case .settings: return L("打开设置")
        case .clock: return L("从顶部陪伴切换为桌面时钟")
        case .write: return L("打开创作便签")
        }
    }
    func slotWidth(showsSeconds: Bool = false, use24Hour: Bool = true, style: CompanionAppearanceStyle = .classic) -> CGFloat {
        let glass = style == .obsidianGlass
        switch self {
        case .market: return glass ? 98 : 118
        case .aiUsage: return glass ? 90 : 96
        case .weather: return 72
        case .stock: return style == .braunCharcoal ? 154 : 144
        case .fx: return glass ? 72 : 86
        case .countdown: return style == .braunCharcoal ? 102 : 96
        case .hydration: return glass ? 42 : 58
        case .nowPlaying: return 104
        case .musicControls: return Self.musicControlsWidth(style: style, inBar: true)
        case .time:
            if glass {
                return (use24Hour ? 48 : 68) + (showsSeconds ? 22 : 0)
            }
            return (use24Hour ? (style == .braunCharcoal ? 60 : 56) : 84) + (showsSeconds ? 28 : 0)
        case .audioOutput, .sound, .keepAwake, .temporaryHide, .settings, .clock, .write, .notionForm, .cardToaster: return 24
        }
    }

    private static func musicControlsWidth(style: CompanionAppearanceStyle, inBar: Bool) -> CGFloat {
        switch style {
        case .classic: return inBar ? 90 : 96
        case .braunCharcoal: return inBar ? 93 : 99
        case .obsidianGlass: return inBar ? 91 : 97
        }
    }

    func traySlotWidth(style: CompanionAppearanceStyle) -> CGFloat {
        switch self {
        case .nowPlaying: return 64
        case .musicControls: return Self.musicControlsWidth(style: style, inBar: false)
        default: return slotWidth(style: style)
        }
    }
    var isMusic: Bool { self == .nowPlaying || self == .musicControls }
}

enum CompanionZone: String, Codable, CaseIterable, Identifiable, Sendable {
    case left, right, trayLeft, trayRight
    var id: String { rawValue }
    var isTray: Bool { self == .trayLeft || self == .trayRight }
    var isLeft: Bool { self == .left || self == .trayLeft }
    var title: String {
        switch self {
        case .left: return L("顶栏左侧")
        case .right: return L("顶栏右侧")
        case .trayLeft: return L("展开区左侧")
        case .trayRight: return L("展开区右侧")
        }
    }
}

struct TrayWingMeasure: Equatable, Sendable {
    var content: CGFloat?
    var edgeInset: CGFloat
    func differs(from other: TrayWingMeasure?) -> Bool {
        guard let other else { return true }
        switch (content, other.content) {
        case (nil, nil): break
        case let (a?, b?) where abs(a - b) < 1: break
        default: return true
        }
        return abs(edgeInset - other.edgeInset) >= 1
    }
}

struct CompanionLayout: Codable, Equatable, Sendable {
    var left: [CompanionItem]
    var right: [CompanionItem]
    var trayLeft: [CompanionItem] = []
    var trayRight: [CompanionItem] = []

    static func standard(music: Bool = true, market: Bool = true) -> Self {
        .init(
            left: (market ? [.market] : []) + (music ? [.nowPlaying] : []) + [.time],
            right: (music ? [.musicControls] : []) + [.sound, .settings, .notionForm, .cardToaster, .clock, .write]
        )
    }

    static let compact = CompanionLayout(
        left: [.market],
        right: [.time],
        trayLeft: [.nowPlaying, .musicControls],
        trayRight: [.sound, .settings, .notionForm, .cardToaster, .clock, .write]
    )

    static var presets: [(name: String, detail: String, layout: CompanionLayout)] {
        [
            (L("标准"), L("行情、音乐、时间和常用按钮都在顶栏"), .standard()),
            (L("简洁"), L("行情和时间在顶栏，点按展开其余按钮"), .compact)
        ]
    }

    subscript(zone: CompanionZone) -> [CompanionItem] {
        get {
            switch zone {
            case .left: return left
            case .right: return right
            case .trayLeft: return trayLeft
            case .trayRight: return trayRight
            }
        }
        set {
            switch zone {
            case .left: left = newValue
            case .right: right = newValue
            case .trayLeft: trayLeft = newValue
            case .trayRight: trayRight = newValue
            }
        }
    }

    var all: [CompanionItem] { left + right + trayLeft + trayRight }
    var expandable: Bool { !trayLeft.isEmpty || !trayRight.isEmpty }
    func zone(of item: CompanionItem) -> CompanionZone? { CompanionZone.allCases.first { self[$0].contains(item) } }
    func contains(_ item: CompanionItem) -> Bool { all.contains(item) }

    static let outerPadding: CGFloat = 18
    static let braunGrilleInset: CGFloat = 14
    static let braunGrilleDotSize: CGFloat = 1.2
    static let braunGrilleColumnSpacing: CGFloat = 2
    static let braunGrilleColumns = 3
    private static let braunOuterPadding = ceil(braunGrilleInset + CGFloat(braunGrilleColumns) * braunGrilleDotSize
        + CGFloat(braunGrilleColumns - 1) * braunGrilleColumnSpacing + 6)
    private static let barCenterPadding: CGFloat = 6
    private static let cameraEdgePadding: CGFloat = 8
    static let barItemSpacing: CGFloat = 2
    static let trayDividerGap: CGFloat = 8
    static let minimumWing: CGFloat = 48

    static func outerPadding(for style: CompanionAppearanceStyle) -> CGFloat {
        style == .braunCharcoal ? braunOuterPadding : outerPadding
    }

    static func innerPadding(hasCameraGap: Bool) -> CGFloat {
        hasCameraGap ? cameraEdgePadding : barCenterPadding
    }

    private static func barItemsWidth(_ items: [CompanionItem], showsSeconds: Bool, use24Hour: Bool, style: CompanionAppearanceStyle = .classic) -> CGFloat {
        CGFloat(max(0, items.count - 1)) * barItemSpacing + items.reduce(0) { $0 + $1.slotWidth(showsSeconds: showsSeconds, use24Hour: use24Hour, style: style) }
    }

    func wingWidths(showsSeconds: Bool = false, use24Hour: Bool = true, style: CompanionAppearanceStyle = .classic, hasCameraGap: Bool = false) -> (left: CGFloat, right: CGFloat) {
        let base = Self.outerPadding(for: style) + Self.innerPadding(hasCameraGap: hasCameraGap)
        let l = base + Self.barItemsWidth(left, showsSeconds: showsSeconds, use24Hour: use24Hour, style: style)
        let r = base + Self.barItemsWidth(right, showsSeconds: showsSeconds, use24Hour: use24Hour, style: style)
        return (max(Self.minimumWing, l), max(Self.minimumWing, r))
    }

    enum EditError: Error, Equatable {
        case wingFull(CompanionZone)
        case emptyBar
        var message: String {
            switch self {
            case .wingFull(let zone): return LF("%@空间不够，先移走一些项目。", zone.title)
            case .emptyBar: return L("陪伴栏至少保留一个项目。")
            }
        }
    }

    func placing(_ item: CompanionItem, in zone: CompanionZone, at index: Int? = nil, maxWing: CGFloat,
                 style: CompanionAppearanceStyle = .classic, hasCameraGap: Bool = false, use24Hour: Bool = true) throws -> Self {
        var next = self
        for z in CompanionZone.allCases { next[z].removeAll { $0 == item } }
        var items = next[zone]
        let position = min(max(0, index ?? items.count), items.count)
        items.insert(item, at: position)
        next[zone] = items
        try next.validate(maxWing: maxWing, changed: zone, style: style, hasCameraGap: hasCameraGap, use24Hour: use24Hour)
        return next
    }

    func removing(_ item: CompanionItem) throws -> Self {
        var next = self
        for z in CompanionZone.allCases { next[z].removeAll { $0 == item } }
        try next.validate(maxWing: .greatestFiniteMagnitude, changed: nil)
        return next
    }

    private func validate(maxWing: CGFloat, changed: CompanionZone?, style: CompanionAppearanceStyle = .classic,
                          hasCameraGap: Bool = false, use24Hour: Bool = true) throws {
        if left.isEmpty && right.isEmpty && !expandable { throw EditError.emptyBar }
        guard let changed else { return }
        let wings = wingWidths(use24Hour: use24Hour, style: style, hasCameraGap: hasCameraGap)
        let width = changed.isTray ? trayWidth(changed, style: style) : (changed.isLeft ? wings.left : wings.right)
        if width > maxWing { throw EditError.wingFull(changed) }
    }

    func trayDivider(width: CGFloat, fraction: CGFloat?, measured: [CompanionZone: TrayWingMeasure] = [:], style: CompanionAppearanceStyle = .classic) -> CGFloat {
        let range = trayDividerRange(width: width, measured: measured, style: style)
        return min(range.upperBound, max(range.lowerBound, fraction.map { $0 * width } ?? range.upperBound)).rounded()
    }

    func trayDividerFraction(for position: CGFloat, width: CGFloat, measured: [CompanionZone: TrayWingMeasure] = [:], style: CompanionAppearanceStyle = .classic) -> CGFloat {
        let range = trayDividerRange(width: width, measured: measured, style: style)
        return position >= range.upperBound - 0.5 ? 1 : max(0, min(1, position / max(width, 1)))
    }

    func trayDividerRange(width: CGFloat, measured: [CompanionZone: TrayWingMeasure] = [:], style: CompanionAppearanceStyle = .classic) -> ClosedRange<CGFloat> {
        func extent(_ zone: CompanionZone) -> CGFloat {
            guard !self[zone].contains(.nowPlaying), let content = measured[zone]?.content else { return trayWidth(zone, style: style) }
            return Self.outerPadding(for: style) + content + Self.trayDividerGap
        }
        let left = extent(.trayLeft)
        let optical = (measured[.trayRight]?.edgeInset ?? 0) - (measured[.trayLeft]?.edgeInset ?? 0)
        let right = extent(.trayRight) - optical
        guard width >= left + right else {
            let split = width * left / (left + right)
            return split...split
        }
        return left...(width - right)
    }

    func trayWidth(_ zone: CompanionZone, style: CompanionAppearanceStyle = .classic) -> CGFloat {
        let items = self[zone]
        return Self.outerPadding(for: style) + Self.trayDividerGap + CGFloat(max(0, items.count - 1)) * Self.barItemSpacing
            + items.reduce(0) { $0 + $1.traySlotWidth(style: style) }
    }

    var sanitized: Self {
        var seen = Set<CompanionItem>()
        func clean(_ items: [CompanionItem]) -> [CompanionItem] { items.filter { seen.insert($0).inserted } }
        let result = CompanionLayout(left: clean(left), right: clean(right), trayLeft: clean(trayLeft), trayRight: clean(trayRight))
        return result.all.isEmpty ? .standard() : result
    }

    static func maxWing(screenWidth: CGFloat, gap: CGFloat) -> CGFloat { min(440, max(160, (screenWidth - gap - 24) / 2)) }
}
