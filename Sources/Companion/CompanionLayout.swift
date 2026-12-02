import Foundation
enum CompanionItem: String, Codable, CaseIterable, Identifiable, Sendable {
    case market, nowPlaying, musicControls, time, sound, flight, hissory, dispatch, answerBook, waterDrop, calcPad, notionForm, settings, clock, write
    var id: String { rawValue }
    var title: String { switch self {
        case .market: return L("行情")
        case .nowPlaying: return L("正在播放")
        case .musicControls: return L("播放控制")
        case .time: return L("时间")
        case .sound: return L("时钟声音")
        case .flight: return L("专注航程")
        case .hissory: return L("时间小蛇")
        case .dispatch: return L("随手投递")
        case .answerBook: return L("答案之书")
        case .waterDrop: return L("水滴星球")
        case .calcPad: return L("投资算盘")
        case .notionForm: return L("表格速记")
        case .settings: return L("设置")
        case .clock: return L("切换到时钟")
        case .write: return L("开始创作") } }
    var detail: String { switch self {
        case .market: return L("所选交易对价格，点按打开 TradingView")
        case .nowPlaying: return L("封面与曲名，未连接时显示连接按钮")
        case .musicControls: return L("上一首、播放／暂停、下一首与歌单")
        case .time: return L("点按时间切换 12／24 小时制")
        case .sound: return L("开关时钟声音")
        case .flight: return L("航程状态与计时，点按打开航程浮窗")
        case .hissory: return L("点按小蛇打开使用记录，可拖到屏幕侧边")
        case .dispatch: return L("打开随手投递浮窗")
        case .answerBook: return L("打开答案之书")
        case .waterDrop: return L("展开水滴星球小鱼缸，快捷记录饮水")
        case .calcPad: return L("打开投资算盘")
        case .notionForm: return L("打开表格速记")
        case .settings: return L("打开设置")
        case .clock: return L("从顶部陪伴切换为桌面时钟")
        case .write: return L("打开创作便签") } }
    func slotWidth(showsSeconds: Bool = false, use24Hour: Bool = true) -> CGFloat { switch self {
        case .market: return 98
        case .nowPlaying: return 104
        case .musicControls: return 90
        case .time: return (use24Hour ? 56 : 84) + (showsSeconds ? 28 : 0)
        case .flight: return 84
        case .hissory: return 24
        case .sound, .settings, .clock, .write, .dispatch, .answerBook, .waterDrop, .calcPad, .notionForm: return 24 } }
    var pluginID: String? { switch self {
        case .flight: return FeaturePluginID.flight.rawValue
        case .hissory: return FeaturePluginID.hissory.rawValue
        case .dispatch: return FeaturePluginID.dispatch.rawValue
        case .answerBook: return FeaturePluginID.answerBook.rawValue
        case .waterDrop: return FeaturePluginID.waterDrop.rawValue
        case .calcPad: return FeaturePluginID.calcPad.rawValue
        case .notionForm: return FeaturePluginID.notionForm.rawValue
        default: return nil } }
    var isMusic: Bool { self == .nowPlaying || self == .musicControls } }
enum CompanionZone: String, Codable, CaseIterable, Identifiable, Sendable {
    case left, right, trayLeft, trayRight
    var id: String { rawValue }; var isTray: Bool { self == .trayLeft || self == .trayRight }; var isLeft: Bool { self == .left || self == .trayLeft }
    var title: String { switch self {
        case .left: return L("顶栏左侧")
        case .right: return L("顶栏右侧")
        case .trayLeft: return L("展开区左侧")
        case .trayRight: return L("展开区右侧") } } }
struct TrayWingMeasure: Equatable, Sendable { var content: CGFloat?
    var edgeInset: CGFloat
    func differs(from other: TrayWingMeasure?) -> Bool { guard let other else { return true }
        switch (content, other.content) {
        case (nil, nil): break
        case let (a?, b?) where abs(a - b) < 1: break
        default: return true }
        return abs(edgeInset - other.edgeInset) >= 1 } }
struct CompanionLayout: Codable, Equatable, Sendable { var left: [CompanionItem]
    var right: [CompanionItem]; var trayLeft: [CompanionItem] = []; var trayRight: [CompanionItem] = []
    static func standard(music: Bool = true, market: Bool = true) -> Self { .init(left: (market ? [.market] : []) + (music ? [.nowPlaying] : []) + [.time, .hissory],
              right: (music ? [.musicControls] : []) + [.sound, .flight, .settings, .clock, .write]) }
    static let compact = CompanionLayout(left: [.market], right: [.time, .hissory], trayLeft: [.nowPlaying, .musicControls], trayRight: [.sound, .flight, .settings, .clock, .write])
    static var presets: [(name: String, detail: String, layout: CompanionLayout)] { [(L("标准"), L("行情、音乐、时间和常用按钮都在顶栏"), .standard()), (L("简洁"), L("行情、时间和小蛇在顶栏，点按展开其余按钮"), .compact)] }
    subscript(zone: CompanionZone) -> [CompanionItem] { get { switch zone { case .left: return left; case .right: return right; case .trayLeft: return trayLeft; case .trayRight: return trayRight } }
        set { switch zone { case .left: left = newValue; case .right: right = newValue; case .trayLeft: trayLeft = newValue; case .trayRight: trayRight = newValue } } }
    var all: [CompanionItem] { left + right + trayLeft + trayRight }
    var separatingLegacySnake: Self { guard !contains(.hissory), let zone = zone(of: .time), let index = self[zone].firstIndex(of: .time) else { return self }
        var updated = self; updated[zone].insert(.hissory, at: index + 1)
        return updated }
    func visible(installed: Set<String>) -> Self { func keep(_ items: [CompanionItem]) -> [CompanionItem] { items.filter { $0.pluginID.map(installed.contains) ?? true } }
        return .init(left: keep(left), right: keep(right), trayLeft: keep(trayLeft), trayRight: keep(trayRight)) }
    var expandable: Bool { !trayLeft.isEmpty || !trayRight.isEmpty }
    func zone(of item: CompanionItem) -> CompanionZone? { CompanionZone.allCases.first { self[$0].contains(item) } }
    func contains(_ item: CompanionItem) -> Bool { all.contains(item) }
    static let outerPadding: CGFloat = 20
    static let innerPadding: CGFloat = 10
    static let barItemSpacing: CGFloat = 2
    static let trayDividerGap: CGFloat = 8
    static let leftBase: CGFloat = outerPadding + innerPadding
    static let rightBase: CGFloat = innerPadding + outerPadding
    static let minimumWing: CGFloat = 48
    private static func barItemsWidth(_ items: [CompanionItem], showsSeconds: Bool, use24Hour: Bool) -> CGFloat {
        CGFloat(max(0, items.count - 1)) * barItemSpacing + items.reduce(0) { $0 + $1.slotWidth(showsSeconds: showsSeconds, use24Hour: use24Hour) } }
    func wingWidths(showsSeconds: Bool = false, use24Hour: Bool = true) -> (left: CGFloat, right: CGFloat) { let l = Self.leftBase + Self.barItemsWidth(left, showsSeconds: showsSeconds, use24Hour: use24Hour)
        let r = Self.rightBase + Self.barItemsWidth(right, showsSeconds: showsSeconds, use24Hour: use24Hour)
        if expandable { let w = max(Self.minimumWing, l, r)
            return (w, w) }
        return (max(Self.minimumWing, l), max(Self.minimumWing, r)) }
    enum EditError: Error, Equatable {
        case wingFull(CompanionZone)
        case emptyBar
        var message: String { switch self {
            case .wingFull(let zone): return LF("%@空间不够，先移走一些项目。", zone.title)
            case .emptyBar: return L("陪伴栏至少保留一个项目。") } } }
    func placing(_ item: CompanionItem, in zone: CompanionZone, at index: Int? = nil, maxWing: CGFloat) throws -> Self { var next = self
        for z in CompanionZone.allCases { next[z].removeAll { $0 == item } }
        var items = next[zone]; let position = min(max(0, index ?? items.count), items.count); items.insert(item, at: position); next[zone] = items
        try next.validate(maxWing: maxWing, changed: zone)
        return next }
    func removing(_ item: CompanionItem) throws -> Self { var next = self
        for z in CompanionZone.allCases { next[z].removeAll { $0 == item } }
        try next.validate(maxWing: .greatestFiniteMagnitude, changed: nil)
        return next }
    func validate(maxWing: CGFloat, changed: CompanionZone?) throws { if left.isEmpty && right.isEmpty && !expandable { throw EditError.emptyBar }
        guard let changed else { return }; let width = changed.isTray ? trayWidth(changed) : (changed.isLeft ? Self.leftBase : Self.rightBase) + Self.barItemsWidth(self[changed], showsSeconds: false, use24Hour: true)
        if width > maxWing { throw EditError.wingFull(changed) } }
    func trayDivider(width: CGFloat, fraction: CGFloat?, measured: [CompanionZone: TrayWingMeasure] = [:]) -> CGFloat { let range = trayDividerRange(width: width, measured: measured)
        return min(range.upperBound, max(range.lowerBound, fraction.map { $0 * width } ?? range.upperBound)).rounded() }
    func trayDividerFraction(for position: CGFloat, width: CGFloat, measured: [CompanionZone: TrayWingMeasure] = [:]) -> CGFloat { let range = trayDividerRange(width: width, measured: measured)
        return position >= range.upperBound - 0.5 ? 1 : max(0, min(1, position / max(width, 1))) }
    func trayDividerRange(width: CGFloat, measured: [CompanionZone: TrayWingMeasure] = [:]) -> ClosedRange<CGFloat> { func extent(_ zone: CompanionZone) -> CGFloat {
            guard !self[zone].contains(.nowPlaying), let content = measured[zone]?.content else { return trayWidth(zone) }
            return Self.outerPadding + content + Self.trayDividerGap }
        let left = extent(.trayLeft); let optical = (measured[.trayRight]?.edgeInset ?? 0) - (measured[.trayLeft]?.edgeInset ?? 0); let right = extent(.trayRight) - optical
        guard width >= left + right else { let split = width * left / (left + right)
            return split...split }
        return left...(width - right) }
    func trayWidth(_ zone: CompanionZone) -> CGFloat { let items = self[zone]
        return 30 + CGFloat(max(0, items.count - 1)) * Self.barItemSpacing + items.reduce(0) { width, item in
            switch item {
            case .nowPlaying: return width + 64
            case .musicControls: return width + 4 * 24
            default: return width + item.slotWidth() } } }
    var sanitized: Self { var seen = Set<CompanionItem>()
        func clean(_ items: [CompanionItem]) -> [CompanionItem] { items.filter { seen.insert($0).inserted } }
        let result = CompanionLayout(left: clean(left), right: clean(right), trayLeft: clean(trayLeft), trayRight: clean(trayRight))
        return result.all.isEmpty ? .standard() : result }
    static func maxWing(screenWidth: CGFloat, gap: CGFloat) -> CGFloat { min(440, max(160, (screenWidth - gap - 24) / 2)) } }
