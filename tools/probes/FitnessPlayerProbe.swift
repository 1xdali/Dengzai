import AppKit
import WebKit

@main
@MainActor
final class FitnessPlayerProbe: NSObject, NSApplicationDelegate, WKNavigationDelegate, WKScriptMessageHandler {
    private let videoIDs = [
        "7712004351228775714", "7711876554741621681", "7712703472819217314",
        "7701547761258937331", "7703942029289867110"
    ]
    private let arguments = Set(CommandLine.arguments.dropFirst())
    private let panel = NSPanel(
        contentRect: NSRect(x: 0, y: 0, width: 380, height: 720),
        styleMask: [.titled, .closable],
        backing: .buffered,
        defer: false
    )
    private let container = NSView()
    private let status = NSTextField(labelWithString: "")
    private var player: WKWebView?
    private var retiredPlayer: WKWebView?
    private var index = 0
    private var monitor: Any?
    private var observations: Timer?
    private var lastScroll: TimeInterval = 0

    static func main() {
        let app = NSApplication.shared
        let delegate = FitnessPlayerProbe()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        panel.title = "健身收藏 · 官方播放器验证"
        panel.isReleasedWhenClosed = false
        panel.center()
        let controls = NSStackView(views: [
            button("↑", #selector(previous)), button("↓", #selector(next)),
            button("推荐", #selector(recommendations)), button("添加", #selector(addTab)),
            button("我的", #selector(myTab)), button("收起", #selector(collapse))
        ])
        controls.distribution = .fillEqually
        let stack = NSStackView(views: [status, container, controls])
        stack.orientation = .vertical
        stack.spacing = 8
        stack.alignment = .width
        stack.translatesAutoresizingMaskIntoConstraints = false
        panel.contentView?.addSubview(stack)
        if let content = panel.contentView {
            NSLayoutConstraint.activate([
                stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 8),
                stack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -8),
                stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 8),
                stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -8)
            ])
        }
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        log("window=\(panel.windowNumber) arguments=\(arguments.sorted())")
        recommendations()
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .scrollWheel]) { [weak self] event in
            self?.handle(event) ?? event
        }
        observations = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.observe() }
        }
        if arguments.contains("--automated") {
            Task { await automate() }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { recommendations() }
        return true
    }

    private func button(_ title: String, _ action: Selector) -> NSButton {
        NSButton(title: title, target: self, action: action)
    }

    private func log(_ message: String) {
        let line = "\(Date().timeIntervalSince1970) \(message)\n"
        FileHandle.standardError.write(Data(line.utf8))
    }

    private func handle(_ event: NSEvent) -> NSEvent? {
        guard event.window === panel, player != nil else { return event }
        if event.type == .keyDown, let direction = [125: 1, 126: -1][Int(event.keyCode)] {
            if !event.isARepeat { move(direction) }
            return nil
        }
        if event.type == .scrollWheel, abs(event.scrollingDeltaY) > abs(event.scrollingDeltaX) {
            if event.momentumPhase.isEmpty, event.timestamp - lastScroll > 0.45,
               abs(event.scrollingDeltaY) >= (event.hasPreciseScrollingDeltas ? 7 : 0.5) {
                lastScroll = event.timestamp
                move(event.scrollingDeltaY < 0 ? 1 : -1)
            }
            return nil
        }
        return event
    }

    @objc private func previous() { move(-1) }
    @objc private func next() { move(1) }

    private func move(_ step: Int) {
        guard player != nil, videoIDs.indices.contains(index + step) else { return }
        index += step
        load()
    }

    @objc private func recommendations() {
        panel.makeKeyAndOrderFront(nil)
        if player == nil { load() }
    }

    @objc private func addTab() { park("添加") }
    @objc private func myTab() { park("我的") }
    @objc private func collapse() {
        park("收起")
        panel.orderOut(nil)
    }

    private func park(_ reason: String) {
        guard let current = player else { return }
        player = nil
        let id = current.identifier?.rawValue ?? "?"
        log("retire id=\(id) reason=\(reason)")
        current.setAllMediaPlaybackSuspended(true)
        current.closeAllMediaPresentations(completionHandler: nil)
        current.stopLoading()
        current.removeFromSuperview()
        retiredPlayer = current
        current.loadHTMLString("", baseURL: nil)
        current.configuration.userContentController.removeScriptMessageHandler(forName: "observation")
        status.stringValue = reason
        log("activeViews=\(container.subviews.count)")
    }

    private func load() {
        park("翻页")
        let id = videoIDs[index]
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.mediaTypesRequiringUserActionForPlayback = []
        let requestPlayback = arguments.contains("--request-play")
        let source = "const requestPlayback = \(requestPlayback); const fillPanel = \(arguments.contains("--fill-panel"));\n" + Self.observeMedia
        let script = WKUserScript(source: source, injectionTime: .atDocumentEnd,
                                  forMainFrameOnly: false, in: .defaultClient)
        configuration.userContentController.addUserScript(script)
        configuration.userContentController.add(self, contentWorld: .defaultClient, name: "observation")
        let webView = WKWebView(frame: container.bounds, configuration: configuration)
        webView.identifier = NSUserInterfaceItemIdentifier(id)
        webView.autoresizingMask = [.width, .height]
        webView.navigationDelegate = self
        container.addSubview(webView)
        player = webView
        status.stringValue = "\(index + 1) / \(videoIDs.count)     \(id)"
        let autoplay = arguments.contains("--manual") || requestPlayback ? 0 : 1
        let mode = arguments.contains("--pc") ? "&mode=pc" : ""
        let url = URL(string: "https://open.douyin.com/player/video?vid=\(id)&autoplay=\(autoplay)\(mode)")!
        if arguments.contains("--direct") {
            webView.load(URLRequest(url: url))
        } else {
            webView.loadHTMLString("""
                <meta name="viewport" content="width=device-width, initial-scale=1">
                <style>html,body,iframe { width:100%; height:100%; margin:0; border:0; background:#111; }</style>
                <iframe src="\(url.absoluteString)" referrerpolicy="unsafe-url" allow="autoplay" allowfullscreen></iframe>
                """, baseURL: nil)
        }
        log("load id=\(id) autoplay=\(autoplay) activeViews=\(container.subviews.count)")
    }

    private func observe() {
        for (role, view) in [("current", player), ("retired", retiredPlayer)] {
            guard let view else { continue }
            let id = view.identifier?.rawValue ?? "?"
            view.requestMediaPlaybackState { [weak self] state in
                self?.log("\(role) id=\(id) state=\(state.rawValue)")
            }
        }
    }

    private func automate() async {
        for position in videoIDs.indices {
            try? await Task.sleep(for: .seconds(position == 0 ? 16 : 12))
            if position < videoIDs.count - 1 { next() }
        }
        previous()
        try? await Task.sleep(for: .seconds(10))
        addTab()
        try? await Task.sleep(for: .seconds(4))
        recommendations()
        try? await Task.sleep(for: .seconds(10))
        myTab()
        try? await Task.sleep(for: .seconds(4))
        recommendations()
        try? await Task.sleep(for: .seconds(10))
        collapse()
        try? await Task.sleep(for: .seconds(4))
        NSApp.terminate(nil)
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let id = message.webView?.identifier?.rawValue,
              let body = message.body as? String else { return }
        log("page id=\(id) \(body)")
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        log("navigation id=\(webView.identifier?.rawValue ?? "?") \(error.localizedDescription)")
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        self.webView(webView, didFail: navigation, withError: error)
    }

    private static let observeMedia = """
      if (location.hostname === "open.douyin.com") {
        if (fillPanel) {
          const style = document.createElement("style");
          style.textContent = ".container-pc { width: 100vw !important; height: 100vh !important; } .interaction-bar-wrap { display: none !important; }";
          document.head.append(style);
        }
        const observed = new WeakSet();
        const frames = new WeakMap();
        const requested = new WeakSet();
        const send = value => webkit.messageHandlers.observation.postMessage(JSON.stringify(value));
        setInterval(() => {
          const videos = [...document.querySelectorAll("video")];
          for (const video of videos) {
            if (!observed.has(video)) {
              observed.add(video);
              if (video.requestVideoFrameCallback) {
                const countFrame = () => {
                  frames.set(video, (frames.get(video) || 0) + 1);
                  video.requestVideoFrameCallback(countFrame);
                };
                video.requestVideoFrameCallback(countFrame);
              }
            }
            if (requestPlayback && video.readyState >= 2 && !requested.has(video)) {
              requested.add(video);
              video.play().then(() => send({play: "accepted"}))
                .catch(error => send({play: error.name, message: error.message}));
            }
          }
          send({text: document.body?.innerText?.slice(0, 220), videos: videos.map(video => ({
            frames: frames.get(video) || 0, time: video.currentTime, paused: video.paused,
            muted: video.muted, volume: video.volume, ready: video.readyState,
            dimensions: [video.videoWidth, video.videoHeight], error: video.error?.code
          }))});
        }, 1500);
      }
      """
}
