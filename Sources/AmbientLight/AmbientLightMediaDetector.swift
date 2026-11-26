import AppKit
import CoreAudio
import Darwin
import Foundation
import UniformTypeIdentifiers

enum AmbientLightMediaSourceKind: Equatable, Sendable {
    /// Dedicated audio/video/podcast players (e.g. Apple Music, Spotify, IINA, VLC, QuickTime, wxplayer).
    case dedicatedPlayer
    /// Web browsers or media preview surfaces (e.g. Safari, Chrome, Dia, Ardia, Firefox, QuickLook, Photos).
    case browserOrWebMedia
    /// System sound daemons, notifications, input methods, chat/email/IDE/utility apps, or Dengzai itself.
    case ignored
}

struct AmbientLightAudioProcessSnapshot: Equatable, Sendable {
    var pid: pid_t
    var processBundleID: String
    var hostBundleID: String
    var hostCategory: String?
    var executablePath: String
    var localizedName: String
    var isRunningOutput: Bool
    var isRunningInput: Bool
}

struct AmbientLightMediaDiscoveryCatalog: Equatable, Sendable {
    var mediaPlayerBundleIDs: Set<String> = []
    var browserBundleIDs: Set<String> = []
    /// Running recognized browser/media app display names (lowercased), used to attribute WebKit XPC helpers.
    var runningWebHostNames: Set<String> = []
}

/// Pure, zero-permission classifier that distinguishes real audio/video playback from
/// system alerts, notification chimes, input methods, voice input/calls, and background utilities.
enum AmbientLightMediaClassifier {
    static let selfBundlePrefix = "local.dali.dengzai"

    private static let excludedBundleIDs: Set<String> = [
        "systemsoundserverd",
        "com.apple.systemsoundserverd",
        "com.apple.audiomxd",
        "com.apple.mediaremoted",
        "com.apple.corespeech",
        "com.apple.corespeechd",
        "com.apple.siri",
        "com.apple.sirincservice",
        "com.apple.assistantd",
        "com.apple.controlcenter",
        "com.apple.notificationcenterui",
        "com.apple.usernotificationcenter",
        "com.apple.loginwindow",
        "com.apple.dock",
        "com.apple.finder",
        "com.apple.systemuiserver",
        "com.apple.universalaccessd",
        "com.apple.avconferenced",
        "com.apple.telephonyutilities",
        "com.apple.facetime",
        "com.apple.mobilephone",
        "com.apple.cloudpaird",
        "com.apple.audioaccessoryd"
    ]

    private static let excludedBundlePrefixes: [String] = [
        "com.apple.audio.",
        "com.apple.coreaudio.",
        "com.apple.assistant.",
        "com.apple.accessibility.",
        "com.apple.speech.",
        "com.apple.voiceover",
        "com.apple.cmio."
    ]

    private static let excludedPathPrefixes: [String] = [
        "/usr/sbin/",
        "/usr/libexec/",
        "/usr/bin/",
        "/Library/Input Methods/",
        "/System/Library/Input Methods/",
        "/System/Library/CoreServices/",
        "/System/Library/PrivateFrameworks/"
    ]

    static let knownDedicatedPlayerBundleIDs: Set<String> = [
        // Apple media apps
        "com.apple.music",
        "com.apple.tv",
        "com.apple.podcasts",
        "com.apple.quicktimeplayerx",
        "com.apple.ibooksx",
        "com.apple.voicememos",
        "com.apple.itunes",
        "com.apple.classical",
        "com.apple.garageband10",
        "com.apple.logic10",
        "com.apple.finalcut",
        // Music, audio & podcast apps
        "com.spotify.client",
        "com.tidal.desktop",
        "com.roon.roon",
        "com.roonlabs.roon",
        "com.amazon.music",
        "com.deezer.deezer-desktop",
        "com.pandora.desktop",
        "com.coppertino.vox",
        "com.vox.vox",
        "com.swinsian.swinsian",
        "org.foobar2000.foobar2000",
        "com.audirvana.audirvana-studio",
        "com.audirvana.audirvana-origin",
        "com.audirvana.audirvana-plus",
        "com.brushedtype.doppler",
        "com.pocketcasts.desktop",
        "fm.overcast.overcast",
        "com.qobuz.qobuzdesktop",
        "com.soundcloud.desktop",
        "com.youtube.music",
        "com.github.th-ch.youtube-music",
        "app.ytmdesktop.ytmdesktop",
        "dev.egoist.music",
        "com.lxmusic.desktop",
        "cn.toside.music.desktop",
        "com.yesplaymusic",
        "com.qier222.yesplaymusic",
        "com.splayer.music",
        "com.netease.163music",
        "com.tencent.qqmusicmac",
        "com.kugou.mac",
        "com.kuwo.mac",
        "com.luna.music",
        "com.bytedance.luna",
        "com.ximalaya.ting",
        "com.ximalaya.mac",
        "com.xiaoyuzhoufm.podcast",
        "com.migu.music",
        // Video & streaming players
        "com.colliderli.iina",
        "org.videolan.vlc",
        "io.mpv",
        "com.firecore.infuse",
        "com.eltima.elmedia6",
        "com.eltima.elmediaplayer",
        "com.movist.movistpro",
        "com.movist.movist",
        "com.plexapp.plex",
        "tv.plex.desktop",
        "com.jellyfin.jellyfin-media-player",
        "com.bilibili.bilibili",
        "tv.danmaku.bilianime",
        "com.qiyi.iqiyivideo",
        "com.iqiyi.player",
        "com.tencent.tenvideo",
        "com.youku.mac",
        "com.hunantv.mgtv",
        "com.ss.mac.ugc.aweme",
        "com.bytedance.douyin",
        "com.kuaishou.nebula",
        "com.netflix.netflix",
        "com.amazon.aiv.aivapp",
        "com.disney.disneyplus",
        "com.splayer.splayer",
        "com.nplayer.mac",
        "com.omniplayer.mac",
        "com.potplayer.mac",
        "com.dandanplay.mac",
        "com.kodi.kodi"
    ]

    static let knownBrowserBundleIDs: Set<String> = [
        "com.apple.safari",
        "com.apple.safaritechnologypreview",
        "com.google.chrome",
        "com.google.chrome.beta",
        "com.google.chrome.dev",
        "com.google.chrome.canary",
        "org.chromium.chromium",
        "company.thebrowser.browser",
        "company.thebrowser.dia",
        "com.ardia.browser",
        "com.microsoft.edgemac",
        "com.microsoft.edgemac.beta",
        "com.microsoft.edgemac.dev",
        "com.microsoft.edgemac.canary",
        "org.mozilla.firefox",
        "org.mozilla.firefoxdeveloperedition",
        "org.mozilla.nightly",
        "app.zen-browser.zen",
        "org.floorp.floorp",
        "net.waterfox.waterfox",
        "org.mozilla.librewolf",
        "com.brave.browser",
        "com.brave.browser.beta",
        "com.brave.browser.nightly",
        "com.operasoftware.opera",
        "com.operasoftware.operagx",
        "com.operasoftware.operabeta",
        "com.vivaldi.vivaldi",
        "com.kagi.kagimacos",
        "com.duckduckgo.macos.browser",
        "com.sigmaos.sigmaos.macos",
        "ai.perplexity.comet",
        "com.bot.pc.doubao.browser",
        "com.tencent.qqbrowser",
        "com.quark.browser",
        "com.uc.browser"
    ]

    static let mediaCategoryTypes: Set<String> = [
        "public.app-category.music",
        "public.app-category.video"
    ]

    /// Categories that should not be auto-promoted via dynamic LaunchServices handler discovery.
    static let nonMediaDiscoveryCategories: Set<String> = [
        "public.app-category.developer-tools",
        "public.app-category.utilities",
        "public.app-category.productivity",
        "public.app-category.business",
        "public.app-category.finance",
        "public.app-category.social-networking",
        "public.app-category.games",
        "public.app-category.education",
        "public.app-category.graphics-design",
        "public.app-category.medical",
        "public.app-category.reference",
        "public.app-category.news",
        "public.app-category.weather",
        "public.app-category.travel",
        "public.app-category.lifestyle",
        "public.app-category.healthcare-fitness"
    ]

    /// Extracts the outermost `.app` bundle path from an executable path (so Chromium/Electron/app helpers map to their host app).
    static func outermostAppBundlePath(for executablePath: String) -> String? {
        guard !executablePath.isEmpty else { return nil }
        if let range = executablePath.range(of: ".app/") {
            return String(executablePath[..<range.upperBound].dropLast())
        }
        if executablePath.hasSuffix(".app") {
            return executablePath
        }
        return nil
    }

    static func classify(
        processes: [AmbientLightAudioProcessSnapshot],
        selfPID: pid_t,
        catalog: AmbientLightMediaDiscoveryCatalog
    ) -> AmbientLightMediaSourceKind {
        // Track host bundle IDs currently capturing microphone input (calls / dictation / recording).
        var inputActiveHosts = Set<String>()
        var inputActiveWebKitNames = Set<String>()
        for proc in processes where proc.isRunningInput {
            let host = normalizedHostID(for: proc)
            if !host.isEmpty { inputActiveHosts.insert(host) }
            if isWebKitMediaHelper(proc.processBundleID.lowercased()), !proc.localizedName.isEmpty {
                inputActiveWebKitNames.insert(proc.localizedName.lowercased())
            }
        }

        var best: AmbientLightMediaSourceKind = .ignored
        for proc in processes {
            guard proc.isRunningOutput else { continue }
            let kind = classifySingle(
                proc,
                selfPID: selfPID,
                catalog: catalog,
                inputActiveHosts: inputActiveHosts,
                inputActiveWebKitNames: inputActiveWebKitNames
            )
            if kind == .dedicatedPlayer {
                return .dedicatedPlayer
            }
            if kind == .browserOrWebMedia {
                best = .browserOrWebMedia
            }
        }
        return best
    }

    private static func classifySingle(
        _ proc: AmbientLightAudioProcessSnapshot,
        selfPID: pid_t,
        catalog: AmbientLightMediaDiscoveryCatalog,
        inputActiveHosts: Set<String>,
        inputActiveWebKitNames: Set<String>
    ) -> AmbientLightMediaSourceKind {
        if proc.pid == selfPID { return .ignored }
        if proc.isRunningInput { return .ignored }

        let pBid = proc.processBundleID.lowercased()
        let hBid = normalizedHostID(for: proc)

        if pBid.hasPrefix(selfBundlePrefix) || hBid.hasPrefix(selfBundlePrefix) {
            return .ignored
        }

        if isHardExcluded(processBundleID: pBid, hostBundleID: hBid, executablePath: proc.executablePath) {
            return .ignored
        }

        // WebKit GPU / WebContent XPC helpers are shared by Safari and non-browser apps (Raycast, etc.).
        // Only treat them as web media when their localized name belongs to a running recognized browser/media app.
        if isWebKitMediaHelper(pBid) {
            let loweredName = proc.localizedName.lowercased()
            if inputActiveWebKitNames.contains(loweredName) { return .ignored }
            guard matchesRunningWebHost(localizedName: loweredName, catalog: catalog) else {
                return .ignored
            }
            return .browserOrWebMedia
        }

        // Dedicated embedded/CLI media player binaries (e.g. WeChat wxplayer plays video/audio while WeChat main app plays notification dings).
        if !proc.executablePath.isEmpty {
            let execName = URL(fileURLWithPath: proc.executablePath).lastPathComponent.lowercased()
            if execName == "wxplayer" || execName == "mpv" || execName == "ffplay" {
                return .dedicatedPlayer
            }
        }
        // WeChat Channels / mini-program media runtime (separate from WeChat main message chime process).
        if pBid == "com.tencent.flue.wechatappex" {
            return inputActiveHosts.contains(hBid) ? .ignored : .browserOrWebMedia
        }

        // Finder QuickLook video/audio preview & Apple Photos video playback.
        if pBid == "com.apple.quicklook.quicklookuiservice" || hBid == "com.apple.photos" {
            return .browserOrWebMedia
        }

        // If the owning app is currently using microphone input (e.g. browser meeting/call, voice dictation),
        // treat it as voice communication rather than media playback.
        if !hBid.isEmpty && inputActiveHosts.contains(hBid) {
            return .ignored
        }

        // Dedicated media / audio / video / podcast players.
        if knownDedicatedPlayerBundleIDs.contains(hBid) || catalog.mediaPlayerBundleIDs.contains(hBid) {
            return .dedicatedPlayer
        }
        if let category = proc.hostCategory?.lowercased(), mediaCategoryTypes.contains(category) {
            return .dedicatedPlayer
        }

        // Web browsers playing web audio/video (YouTube, Bilibili, Netflix, podcasts, etc.).
        if knownBrowserBundleIDs.contains(hBid) || catalog.browserBundleIDs.contains(hBid) {
            return .browserOrWebMedia
        }

        return .ignored
    }

    private static func normalizedHostID(for proc: AmbientLightAudioProcessSnapshot) -> String {
        let host = proc.hostBundleID.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !host.isEmpty { return host }
        return proc.processBundleID.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func isHardExcluded(processBundleID: String, hostBundleID: String, executablePath: String) -> Bool {
        for bid in [processBundleID, hostBundleID] where !bid.isEmpty {
            if excludedBundleIDs.contains(bid) { return true }
            if bid.contains(".inputmethod.") || bid.hasSuffix(".inputmethod") { return true }
            if excludedBundlePrefixes.contains(where: { bid.hasPrefix($0) }) { return true }
        }
        if excludedPathPrefixes.contains(where: { executablePath.hasPrefix($0) }) {
            return true
        }
        return false
    }

    private static func isWebKitMediaHelper(_ processBundleID: String) -> Bool {
        processBundleID == "com.apple.webkit.gpu" || processBundleID == "com.apple.webkit.webcontent"
    }

    private static func matchesRunningWebHost(localizedName: String, catalog: AmbientLightMediaDiscoveryCatalog) -> Bool {
        guard !localizedName.isEmpty else { return false }
        for hostName in catalog.runningWebHostNames where !hostName.isEmpty {
            if localizedName == hostName || localizedName.hasPrefix(hostName + " ") {
                return true
            }
        }
        return false
    }
}

/// Time-based hysteresis state machine so brief notification chimes, UI clicks, or track gaps
/// never cause false triggers or flickering.
struct AmbientLightMediaPlaybackStateMachine: Sendable {
    static let dedicatedPlayerConfirmDuration: TimeInterval = 1.2
    static let browserConfirmDuration: TimeInterval = 2.4
    static let releaseHoldDuration: TimeInterval = 1.6

    private(set) var isPlaying = false
    private var candidateSince: TimeInterval?
    private var quietSince: TimeInterval?

    mutating func reset() {
        isPlaying = false
        candidateSince = nil
        quietSince = nil
    }

    @discardableResult
    mutating func update(
        appleMusicPlaying: Bool,
        detectedKind: AmbientLightMediaSourceKind,
        at now: TimeInterval
    ) -> Bool {
        // Connected music player already verified directly by Dengzai -> immediate confirmation.
        if appleMusicPlaying {
            isPlaying = true
            candidateSince = candidateSince ?? now
            quietSince = nil
            return true
        }

        switch detectedKind {
        case .dedicatedPlayer, .browserOrWebMedia:
            quietSince = nil
            if isPlaying {
                return true
            }
            if candidateSince == nil {
                candidateSince = now
            }
            let elapsed = now - (candidateSince ?? now)
            let required = (detectedKind == .dedicatedPlayer)
                ? Self.dedicatedPlayerConfirmDuration
                : Self.browserConfirmDuration
            if elapsed >= required {
                isPlaying = true
            }
            return isPlaying

        case .ignored:
            candidateSince = nil
            guard isPlaying else {
                quietSince = nil
                return false
            }
            if quietSince == nil {
                quietSince = now
            }
            if now - (quietSince ?? now) >= Self.releaseHoldDuration {
                isPlaying = false
                quietSince = nil
            }
            return isPlaying
        }
    }
}

/// Runtime CoreAudio + LaunchServices probe used by `AmbientLightStore`.
@MainActor final class AmbientLightSystemMediaProbe {
    private struct BundleMetadata {
        let bundleID: String
        let category: String?
    }

    private var cachedMediaPlayers = Set<String>()
    private var cachedBrowsers = Set<String>()
    private var lastDiscoveryAt: TimeInterval = -.infinity
    private var bundleMetadataCache: [String: BundleMetadata] = [:]

    func detectCurrentSourceKind(now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> AmbientLightMediaSourceKind {
        guard #available(macOS 14.2, *) else { return .ignored }
        let snapshots = readActiveAudioProcesses()
        guard snapshots.contains(where: \.isRunningOutput) else { return .ignored }
        refreshDiscoveryIfNeeded(now: now)
        let catalog = AmbientLightMediaDiscoveryCatalog(
            mediaPlayerBundleIDs: cachedMediaPlayers,
            browserBundleIDs: cachedBrowsers,
            runningWebHostNames: runningRecognizedWebHostNames()
        )
        return AmbientLightMediaClassifier.classify(
            processes: snapshots,
            selfPID: getpid(),
            catalog: catalog
        )
    }

    private func refreshDiscoveryIfNeeded(now: TimeInterval) {
        guard now - lastDiscoveryAt >= 60 else { return }
        lastDiscoveryAt = now

        var players = Set<String>()
        let mediaTypes: [UTType] = [.mp3, .mpeg4Audio, .mpeg4Movie, .quickTimeMovie]
        for type in mediaTypes {
            for appURL in NSWorkspace.shared.urlsForApplications(toOpen: type) {
                let meta = metadata(forAppPath: appURL.path)
                guard !meta.bundleID.isEmpty else { continue }
                if let cat = meta.category?.lowercased(),
                   AmbientLightMediaClassifier.nonMediaDiscoveryCategories.contains(cat),
                   !AmbientLightMediaClassifier.knownDedicatedPlayerBundleIDs.contains(meta.bundleID) {
                    continue
                }
                players.insert(meta.bundleID)
            }
        }
        cachedMediaPlayers = players

        var browsers = Set<String>()
        if let httpsURL = URL(string: "https://example.com") {
            for appURL in NSWorkspace.shared.urlsForApplications(toOpen: httpsURL) {
                let meta = metadata(forAppPath: appURL.path)
                guard !meta.bundleID.isEmpty else { continue }
                if let cat = meta.category?.lowercased(),
                   !cat.isEmpty,
                   AmbientLightMediaClassifier.nonMediaDiscoveryCategories.contains(cat),
                   !AmbientLightMediaClassifier.knownBrowserBundleIDs.contains(meta.bundleID) {
                    continue
                }
                browsers.insert(meta.bundleID)
            }
        }
        cachedBrowsers = browsers
    }

    private func runningRecognizedWebHostNames() -> Set<String> {
        var names = Set<String>()
        for app in NSWorkspace.shared.runningApplications {
            guard let bid = app.bundleIdentifier?.lowercased() else { continue }
            let isBrowser = AmbientLightMediaClassifier.knownBrowserBundleIDs.contains(bid) || cachedBrowsers.contains(bid)
            let isPlayer = AmbientLightMediaClassifier.knownDedicatedPlayerBundleIDs.contains(bid) || cachedMediaPlayers.contains(bid)
            guard isBrowser || isPlayer else { continue }
            if let localized = app.localizedName?.trimmingCharacters(in: .whitespacesAndNewlines), !localized.isEmpty {
                names.insert(localized.lowercased())
            }
            if let bundleURL = app.bundleURL,
               let bundleName = Bundle(url: bundleURL)?.object(forInfoDictionaryKey: "CFBundleName") as? String {
                let trimmed = bundleName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { names.insert(trimmed.lowercased()) }
            }
        }
        return names
    }

    @available(macOS 14.2, *)
    private func readActiveAudioProcesses() -> [AmbientLightAudioProcessSnapshot] {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr,
              size > 0 else { return [] }
        let count = Int(size) / MemoryLayout<AudioObjectID>.size
        var objects = [AudioObjectID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &objects) == noErr else {
            return []
        }

        let selfPID = getpid()
        var active: [AmbientLightAudioProcessSnapshot] = []
        active.reserveCapacity(4)

        for obj in objects {
            let runningOut = readUInt32Property(obj, selector: kAudioProcessPropertyIsRunningOutput) != 0
            let runningIn = readUInt32Property(obj, selector: kAudioProcessPropertyIsRunningInput) != 0
            guard runningOut || runningIn else { continue }

            let pid = readPIDProperty(obj)
            guard pid > 0, pid != selfPID else { continue }

            let processBundleID = readBundleIDProperty(obj) ?? ""
            let execPath = Self.executablePath(for: pid)
            let runningApp = NSRunningApplication(processIdentifier: pid)
            let localizedName = runningApp?.localizedName ?? ""

            let (hostBundleID, hostCategory) = resolveHostMetadata(
                pid: pid,
                processBundleID: processBundleID,
                executablePath: execPath,
                runningApp: runningApp
            )

            active.append(AmbientLightAudioProcessSnapshot(
                pid: pid,
                processBundleID: processBundleID,
                hostBundleID: hostBundleID,
                hostCategory: hostCategory,
                executablePath: execPath,
                localizedName: localizedName,
                isRunningOutput: runningOut,
                isRunningInput: runningIn
            ))
        }
        return active
    }

    private func resolveHostMetadata(
        pid: pid_t,
        processBundleID: String,
        executablePath: String,
        runningApp: NSRunningApplication?
    ) -> (bundleID: String, category: String?) {
        // 1. Outermost .app bundle from executable path reliably attributes Chromium/Electron/framework helpers.
        if let appPath = AmbientLightMediaClassifier.outermostAppBundlePath(for: executablePath) {
            let meta = metadata(forAppPath: appPath)
            if !meta.bundleID.isEmpty {
                return (meta.bundleID, meta.category)
            }
        }

        // 2. Fallback to NSRunningApplication's own bundle URL if present.
        if let bundleURL = runningApp?.bundleURL {
            let meta = metadata(forAppPath: bundleURL.path)
            if !meta.bundleID.isEmpty {
                return (meta.bundleID, meta.category)
            }
        }

        // 3. Walk up parent PIDs (up to 4 hops) for subprocesses launched outside an .app path.
        var cursor = pid
        for _ in 0..<4 {
            guard let ppid = Self.parentPID(of: cursor), ppid > 1, ppid != cursor else { break }
            cursor = ppid
            if let parentApp = NSRunningApplication(processIdentifier: ppid) {
                if let bundleURL = parentApp.bundleURL {
                    let meta = metadata(forAppPath: bundleURL.path)
                    if !meta.bundleID.isEmpty {
                        return (meta.bundleID, meta.category)
                    }
                }
                if let bid = parentApp.bundleIdentifier, !bid.isEmpty {
                    return (bid.lowercased(), nil)
                }
            }
        }

        return (processBundleID.lowercased(), nil)
    }

    private func metadata(forAppPath path: String) -> BundleMetadata {
        if let cached = bundleMetadataCache[path] { return cached }
        if bundleMetadataCache.count > 128 { bundleMetadataCache.removeAll(keepingCapacity: true) }
        let bundle = Bundle(path: path)
        let bid = (bundle?.bundleIdentifier ?? "").lowercased()
        let category = bundle?.object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String
        let result = BundleMetadata(bundleID: bid, category: category)
        bundleMetadataCache[path] = result
        return result
    }

    private func readUInt32Property(_ objectID: AudioObjectID, selector: AudioObjectPropertySelector) -> UInt32 {
        var addr = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(objectID, &addr, 0, nil, &size, &value) == noErr else { return 0 }
        return value
    }

    private func readPIDProperty(_ objectID: AudioObjectID) -> pid_t {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyPID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var pid: pid_t = 0
        var size = UInt32(MemoryLayout<pid_t>.size)
        guard AudioObjectGetPropertyData(objectID, &addr, 0, nil, &size, &pid) == noErr else { return 0 }
        return pid
    }

    private func readBundleIDProperty(_ objectID: AudioObjectID) -> String? {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyBundleID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var cfValue: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(objectID, &addr, 0, nil, &size, &cfValue) == noErr else { return nil }
        return cfValue?.takeRetainedValue() as String?
    }

    private static func executablePath(for pid: pid_t) -> String {
        var buf = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let len = proc_pidpath(pid, &buf, UInt32(buf.count))
        return len > 0 ? String(cString: buf) : ""
    }

    private static func parentPID(of pid: pid_t) -> pid_t? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&mib, 4, &info, &size, nil, 0) == 0, size > 0 else { return nil }
        return info.kp_eproc.e_ppid
    }
}
