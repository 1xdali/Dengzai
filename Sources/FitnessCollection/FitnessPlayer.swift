import SwiftUI
import WebKit

@MainActor final class FitnessPlayer: NSObject, ObservableObject, WKNavigationDelegate {
    enum State: Equatable { case loading, ready, unavailable }

    let surface = NSView()
    @Published private(set) var state = State.loading
    private(set) var webView: WKWebView?
    private(set) var id: String?
    private var timeout: Task<Void, Never>?
    var onEnded: ((String) -> Void)?
    var onPoster: ((String, URL) -> Void)?
    #if FITNESS_PREVIEW || WINDOW_TRANSITION_TEST
    var onMediaObservation: ((String, String, Double, Int, Bool) -> Void)?
    var onRetirement: ((String, WKWebView) -> Void)?
    #endif

    func show(_ id: String?, retry: Bool = false) {
        guard retry || id != self.id else { return }
        stop()
        guard let id, let url = FitnessLink.playerURL(id) else { return }
        self.id = id
        state = .loading
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.mediaTypesRequiringUserActionForPlayback = []
        let content = configuration.userContentController
        content.add(Observer(owner: self), contentWorld: .defaultClient, name: "fitnessPlayback")
        let script = """
          if (location.origin === "https://open.douyin.com" &&
              location.pathname === "/player/video" &&
              new URLSearchParams(location.search).get("vid") === "\(id)") {
            \(Self.observe)
          }
          """
        content.addUserScript(WKUserScript(source: script, injectionTime: .atDocumentEnd,
                                           forMainFrameOnly: false, in: .defaultClient))
        let web = WKWebView(frame: surface.bounds, configuration: configuration)
        #if FITNESS_PREVIEW || WINDOW_TRANSITION_TEST
        web.identifier = NSUserInterfaceItemIdentifier(id)
        #endif
        web.autoresizingMask = [.width, .height]
        web.navigationDelegate = self
        webView = web
        surface.addSubview(web)
        web.loadHTMLString("""
            <!doctype html><meta name="viewport" content="width=device-width, initial-scale=1">
            <style>html,body,iframe {width:100%;height:100%;margin:0;border:0;background:#111;display:block}</style>
            <iframe src="\(url.absoluteString.replacingOccurrences(of: "&", with: "&amp;"))"
              title="抖音视频播放器" referrerpolicy="unsafe-url" allow="autoplay"></iframe>
            """, baseURL: nil)
        timeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(18)) } catch { return }
            guard let self, state == .loading else { return }
            state = .unavailable
        }
    }

    func stop() {
        timeout?.cancel()
        timeout = nil
        id = nil
        guard let web = webView else { return }
        webView = nil
        web.setAllMediaPlaybackSuspended(true)
        web.closeAllMediaPresentations(completionHandler: nil)
        web.stopLoading()
        web.removeFromSuperview()
        web.configuration.userContentController.removeScriptMessageHandler(forName: "fitnessPlayback", contentWorld: .defaultClient)
        web.loadHTMLString("", baseURL: nil)
        #if FITNESS_PREVIEW || WINDOW_TRANSITION_TEST
        onRetirement?(web.identifier?.rawValue ?? "?", web)
        #endif
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let frame = action.targetFrame, let url = action.request.url else {
            decisionHandler(.cancel)
            return
        }
        let permitted = frame.isMainFrame
            ? (url.scheme == "about" || url.scheme == "file" || url.scheme == "applewebdata")
            : (FitnessLink.videoID(url) == id && url.host == "open.douyin.com")
        decisionHandler(permitted ? .allow : .cancel)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if webView === self.webView { state = .unavailable }
    }

    private final class Observer: NSObject, WKScriptMessageHandler {
        weak var owner: FitnessPlayer?

        init(owner: FitnessPlayer) { self.owner = owner }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let owner, let id = owner.id, message.webView === owner.webView,
                  let url = message.frameInfo.request.url, url.host == "open.douyin.com",
                  FitnessLink.videoID(url) == id,
                  let value = message.body as? [String: Any], let event = value["event"] as? String else { return }
            if event == "ready" { owner.state = .ready }
            if event == "error" { owner.state = .unavailable }
            if event == "ready", let poster = value["poster"] as? String, let url = URL(string: poster) {
                owner.onPoster?(id, url)
            }
            #if FITNESS_PREVIEW || WINDOW_TRANSITION_TEST
            owner.onMediaObservation?(id, event, value["time"] as? Double ?? 0,
                                      value["frames"] as? Int ?? 0, value["muted"] as? Bool ?? true)
            #endif
            if event == "ended" { owner.onEnded?(id) }
        }
    }

    private static let observe = """
      const layout = document.createElement("style");
      layout.textContent = `
        .container-pc { width: 100vw !important; height: 100vh !important; background: #000 !important; }
        .container-pc .xgplayer { background: #000 !important; }
        .interaction-bar-wrap, .container-pc .video-title, .container-pc .video-desc,
        .container-pc .xgplayer-dynamic-bg, .container-pc .xgplayer-fullscreen { display: none !important; }
      `;
      document.head.append(layout);
      const seen = new WeakSet();
      const send = (event, detail = {}) => webkit.messageHandlers.fitnessPlayback.postMessage({event, ...detail});
      const attach = () => {
        const video = document.querySelector("video");
        if (!video || seen.has(video)) return;
        seen.add(video);
        let attempted = false;
        const start = () => {
          if (attempted || video.readyState < 2) return;
          attempted = true;
          video.loop = false;
          const posterBackground = document.querySelector(".xgplayer-poster")?.style.backgroundImage || "";
          const poster = video.getAttribute("poster") || posterBackground.replace(/^url\\(["']?|["']?\\)$/g, "");
          send("ready", {poster: poster.startsWith("//") ? "https:" + poster : poster});
          if (video.paused) video.play().catch(() => {});
        };
        video.addEventListener("loadeddata", start);
        video.addEventListener("canplay", start);
        video.addEventListener("error", () => send("error"));
        video.addEventListener("ended", () => {
          if (video === document.querySelector("video")) send("ended");
        });
        \(frameObservation)
        start();
      };
      new MutationObserver(attach).observe(document.documentElement, {childList: true, subtree: true});
      attach();
      """

    private static var frameObservation: String {
        #if FITNESS_PREVIEW || WINDOW_TRANSITION_TEST
        return """
          if (video.requestVideoFrameCallback) {
            let frames = 0;
            const tick = () => {
              if (++frames % 12 === 0)
                send("frame", {frames, time: video.currentTime, muted: video.muted || video.volume === 0});
              video.requestVideoFrameCallback(tick);
            };
            video.requestVideoFrameCallback(tick);
          }
          """
        #else
        return ""
        #endif
    }
}

struct FitnessPlayerSurface: NSViewRepresentable {
    let player: FitnessPlayer

    func makeNSView(context: Context) -> NSView { player.surface }
    func updateNSView(_ view: NSView, context: Context) {}
}
