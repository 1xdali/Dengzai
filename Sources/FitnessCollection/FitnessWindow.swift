import AppKit
import SwiftUI

@MainActor final class FitnessWindow: NSObject, NSWindowDelegate, AuxiliaryWindowControlling {
    static let shared = FitnessWindow()

    let player = FitnessPlayer()
    private(set) var window: NSWindow?
    private(set) var session: FitnessSession?
    private var library: FitnessLibrary?
    private var events: Any?
    private var scrollDistance: CGFloat = 0
    private var lastWheelPage: TimeInterval = 0
    private var scrolledInGesture = false

    var isKey: Bool { window?.isKeyWindow == true }

    @discardableResult func closeIfKey() -> Bool {
        guard isKey else { return false }
        collapse()
        return true
    }

    func show(root: URL? = nil) {
        if let window, window.isVisible {
            window.makeKeyAndOrderFront(nil)
            return
        }
        if library == nil {
            library = FitnessLibrary(root: root ?? DengzaiData.current.directory(.fitnessCollection))
        }
        guard let library else { return }
        let panel = window ?? makeWindow()
        let session = FitnessSession(library: library, player: player)
        self.session = session
        let view = FitnessPanelView(session: session, library: library, player: player) { [weak self] in
            self?.collapse()
        }
        let host: NSView
        #if FITNESS_PREVIEW
        if previewReducedEffects {
            host = hosting(view.environment(\._accessibilityReduceTransparency, true)
                .environment(\._accessibilityReduceMotion, true))
        } else {
            host = hosting(view)
        }
        #else
        host = hosting(view)
        #endif
        panel.contentView = host
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        session.select(.recommend)
        if events == nil {
            events = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .scrollWheel]) { [weak self] event in
                guard let self else { return event }
                return self.handle(event)
            }
        }
    }

    #if FITNESS_PREVIEW
    var previewReducedEffects = false
    #endif

    private func hosting<Content: View>(_ content: Content) -> NSView {
        let host = NSHostingView(rootView: content)
        if #available(macOS 13.3, *) { host.safeAreaRegions = [] }
        return host
    }

    func collapse() {
        session?.stop()
        player.stop()
        window?.orderOut(nil)
        window?.contentView = nil
        session = nil
        if let events { NSEvent.removeMonitor(events) }
        events = nil
    }

    func unload() async {
        collapse()
        window?.close()
        window = nil
        library = nil
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool { collapse(); return false }

    private func makeWindow() -> NSWindow {
        let height = min(736, (NSScreen.main?.visibleFrame.height ?? 760) - 18)
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 400, height: height),
                            styleMask: [.titled, .closable, .fullSizeContentView],
                            backing: .buffered, defer: false)
        panel.title = L("健身收藏")
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.titlebarSeparatorStyle = .none
        panel.backgroundColor = FitnessColors.nsCanvas
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.delegate = self
        panel.standardWindowButton(.closeButton)?.isHidden = true
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        if !panel.setFrameUsingName("Dengzai.FitnessCollection") { panel.center() }
        panel.setFrameAutosaveName("Dengzai.FitnessCollection")
        window = panel
        return panel
    }

    private func handle(_ event: NSEvent) -> NSEvent? {
        guard event.window === window, let session else { return event }
        if event.type == .keyDown, event.keyCode == 53, session.tab == .recommend {
            collapse()
            return nil
        }
        guard session.tab == .recommend else { return event }
        if event.type == .keyDown, event.keyCode == 125 || event.keyCode == 126 {
            guard event.modifierFlags.intersection([.command, .shift, .control, .option]).isEmpty else { return event }
            if !event.isARepeat { session.page(event.keyCode == 125 ? 1 : -1) }
            return nil
        }
        guard event.type == .scrollWheel,
              abs(event.scrollingDeltaY) > abs(event.scrollingDeltaX) else { return event }
        guard event.momentumPhase.isEmpty else { return nil }
        if event.hasPreciseScrollingDeltas, !event.phase.isEmpty {
            if event.phase == .began || event.phase == .mayBegin {
                scrollDistance = 0
                scrolledInGesture = false
            }
            if !scrolledInGesture {
                scrollDistance += event.scrollingDeltaY
                if abs(scrollDistance) >= 26 {
                    scrolledInGesture = true
                    session.page(scrollDistance < 0 ? 1 : -1)
                }
            }
        } else if event.timestamp - lastWheelPage > 0.32 {
            lastWheelPage = event.timestamp
            session.page(event.scrollingDeltaY < 0 ? 1 : -1)
        }
        return nil
    }
}

@MainActor final class FitnessSession: ObservableObject {
    enum Tab: String, CaseIterable {
        case recommend = "推荐", add = "添加", mine = "我的"

        var glyph: FitnessGlyphKind {
            switch self {
            case .recommend: return .play
            case .add: return .plus
            case .mine: return .grid
            }
        }
    }

    let library: FitnessLibrary
    let player: FitnessPlayer
    @Published private(set) var tab = Tab.recommend
    @Published private(set) var queue: [String] = []
    @Published private(set) var index = 0
    @Published var share = ""
    @Published var title = ""
    @Published var areas = Set<FitnessBodyArea>()
    @Published private(set) var pendingID: String?
    @Published private(set) var resolving = false
    @Published private(set) var feedback: String?
    @Published private(set) var saved = false
    private var resolution: Task<Void, Never>?

    init(library: FitnessLibrary, player: FitnessPlayer) {
        self.library = library
        self.player = player
        player.onEnded = { [weak self] id in
            guard let self, tab == .recommend, current?.id == id else { return }
            page(1)
        }
        player.onPoster = { [weak library] id, url in library?.rememberPoster(url, for: id) }
    }

    var current: FitnessVideo? { queue.indices.contains(index) ? library.video(queue[index]) : nil }

    func select(_ tab: Tab) {
        if self.tab == tab && player.id != nil { return }
        self.tab = tab
        if tab == .recommend {
            queue = library.recommendations.map(\.id)
            index = 0
        }
        syncPlayer()
    }

    func open(_ id: String) {
        let other = library.recommendations.map(\.id).filter { $0 != id }
        queue = [id] + other
        index = 0
        tab = .recommend
        syncPlayer()
    }

    func page(_ step: Int) {
        guard !queue.isEmpty else { return }
        let destination = min(queue.count, max(0, index + step))
        guard destination != index else { return }
        index = destination
        syncPlayer()
    }

    func react(_ reaction: FitnessReaction) {
        guard let current else { return }
        library.toggleReaction(reaction, for: current.id)
    }

    func resolve() {
        guard !resolving else { return }
        let text = share
        resolving = true
        feedback = nil
        saved = false
        resolution = Task { [weak self] in
            do {
                let id = try await FitnessLink.resolve(text)
                guard let self, !Task.isCancelled else { return }
                if library.video(id) != nil {
                    feedback = L("这个视频已经在收藏夹里。")
                } else {
                    pendingID = id
                }
            } catch {
                guard let self, !Task.isCancelled else { return }
                feedback = error.localizedDescription
            }
            self?.resolving = false
        }
    }

    func save() {
        guard let pendingID, library.add(pendingID, title: title, areas: areas) else { return }
        share = ""
        title = ""
        areas = []
        self.pendingID = nil
        saved = true
        feedback = L("已加入收藏。")
    }

    func changeLink() {
        pendingID = nil
        feedback = nil
        saved = false
    }

    func stop() {
        resolution?.cancel()
        player.onEnded = nil
        player.onPoster = nil
    }

    private func syncPlayer() { player.show(tab == .recommend ? current?.id : nil) }
}
