import AppKit
import ApplicationServices
import SwiftUI
import Combine
import SpriteKit

/// Mounts the real Notch presentation in a native panel and swaps hosts on expansion / setting
/// changes the same way AppDelegate.applyMode does. Uses a temporary world and preference suite.
@main struct WaterDropPlanetProbe {
    @MainActor static func main() throws {
        setvbuf(stdout, nil, _IONBF, 0)
        let env = ProcessInfo.processInfo.environment
        guard let root = env["DENGZAI_WATER_DROP_ROOT"], root.contains("water-drop-probe"),
              let suite = env["DENGZAI_WATER_DROP_DEFAULTS"], suite.hasPrefix("water-drop-probe") else {
            fatalError("Run through tools/verify-preview.sh water-drop so the probe uses isolated data")
        }
        defer { try? FileManager.default.removeItem(atPath: root); UserDefaults().removePersistentDomain(forName: suite) }
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.finishLaunching()
        _ = AXUIElementSetAttributeValue(AXUIElementCreateApplication(getpid()), "AXManualAccessibility" as CFString, kCFBooleanTrue)
        let output = URL(fileURLWithPath: ".build/previews/water-drop")
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

        let measureGulp = env["DENGZAI_WATER_DROP_GULP_ONLY"] == "1"
        let freshStart = env["DENGZAI_WATER_DROP_FRESH_START"] == "1"
        let resetData = env["DENGZAI_WATER_DROP_RESET_ONLY"] == "1"
        let ecology = env["DENGZAI_WATER_DROP_ECOLOGY_ONLY"] == "1"
        let disk = PlanetDisk(root: URL(fileURLWithPath: root))
        if ecology {
            var archive = PlanetArchive()
            var rng = SplitMix64(seed: 17)
            _ = GrowthEngine.addXP(2_519, to: &archive.world, now: Date(), rng: &rng)
            precondition(disk.writeSync(archive: archive, sandbox: nil))
        } else if !freshStart {
            var archive = PlanetArchive()
            archive.profile.dailyGoalML = 1500
            var rng = SplitMix64(seed: 11)
            _ = GrowthEngine.addXP(PlanetCatalog.container(level: 7).requiredXP, to: &archive.world, now: Date(), rng: &rng)
            SandboxEngine.unlockAllForTesting(&archive.world, now: Date())
            if measureGulp && env["DENGZAI_WATER_DROP_LONG_HISTORY"] == "1" {
                let now = Date()
                archive.records = (1...500).flatMap { offset -> [DrinkRecord] in
                    let date = now.addingTimeInterval(-Double(offset) * 86_400)
                    let key = PlanetDate.key(date)
                    return (0..<20).map { drink in
                        DrinkRecord(id: UUID(), timestamp: date.addingTimeInterval(Double(-drink)), volumeML: 100,
                                    drinkType: .water, source: .quick, localDateKey: key,
                                    timeZoneIdentifier: TimeZone.current.identifier)
                    }
                }
            }
            precondition(disk.writeSync(archive: archive, sandbox: nil))
        }
        let store = PlanetStore.shared
        store.prepareNow()
        if ecology {
            precondition(store.world.unlockedBiomes == ["freshwater"] && store.archive.profile.dailyGoalML == nil)
        } else if freshStart {
            precondition(store.world.displayedFish.isEmpty && store.world.fishCollection.isEmpty)
        } else {
            precondition(store.world.containerLevel == 7 && store.world.displayedFish.count == 10 && store.world.fishCollection.count == 48)
        }
        let planet = WaterDropPlanetPreferences.shared
        precondition(!planet.enabled, "Default must be off")
        planet.introDismissed = true

        let domain = "water-drop-probe-notch-" + UUID().uuidString
        let d = UserDefaults(suiteName: domain)!
        defer { d.removePersistentDomain(forName: domain) }
        let prefs = NotchPreferences(defaults: d), model = ClockModel(defaults: d)
        prefs.setLayout(try CompanionLayout.compact.placing(.waterDrop, in: .right, maxWing: 440))
        let music = AppleMusicStore(executor: ProbeMusic(), openMusic: {})
        func wait(_ seconds: Double = 0.25) {
            // WindowServer visibility changes are delivered through NSApplication's event queue.
            let deadline = Date().addingTimeInterval(seconds)
            while Date() < deadline, let event = NSApp.nextEvent(matching: .any, until: deadline, inMode: .default, dequeue: true) {
                NSApp.sendEvent(event)
                NSApp.updateWindows()
            }
        }
        func until(_ message: String, _ condition: () -> Bool) {
            let deadline = Date().addingTimeInterval(5)
            while !condition() && Date() < deadline { wait(0.02) }
            if !condition() {
                let world = WaterDropPlanetWindow.shared.window
                let view = AquariumSceneController.shared.fullView
                let details = "\(message): window visible=\(world?.isVisible as Any) occ=\(world?.occlusionState.rawValue as Any) frame=\(world?.frame as Any) appHidden=\(NSApp.isHidden) viewHidden=\(view?.isHiddenOrHasHiddenAncestor as Any) rect=\(view?.superview?.visibleRect as Any) paused=\(view?.isPaused as Any)\n"
                FileHandle.standardError.write(Data(details.utf8))
                preconditionFailure(message)
            }
        }
        func escape(from window: NSWindow) {
            until("\(window.title) must have keyboard focus") { window.isKeyWindow }
            NSApp.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                            context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}",
                                            isARepeat: false, keyCode: 53)!)
        }
        let catalog = try JSONDecoder().decode([PluginListing].self, from: Data(contentsOf: URL(fileURLWithPath: ".build/plugins/PluginCatalog.json")))
        let official = catalog.filter { !$0.isExperimental }
        precondition(official.firstIndex { $0.id == "water-drop" } == 4)
        let listing = official[4]
        let plugins = PluginManager(root: URL(fileURLWithPath: root).appendingPathComponent("plugins"), catalog: catalog,
                                    bundledPackages: URL(fileURLWithPath: ".build/plugins/packages"))
        let navigation = PreferencesNavigation(catalog: plugins.catalog)
        plugins.registerRemoval(for: "water-drop") { await WaterDropPlanetWindow.shared.unload() }
        let layout = NotchGeometry.metrics(width: 1512, cameraGap: 180, safeTop: 37, menuHeight: 24, layout: prefs.layout)
        let screen = NSScreen.main!.frame
        let panel = DengzaiPanel(contentRect: layout.frame(on: screen), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        let expansion = NotchExpansionState()
        var mounts = 0
        var rendered: NotchGeometry?
        // Same rule as AppDelegate.currentNotchGeometry / applyMode: rebuild only when geometry changes.
        func geometry() -> NotchGeometry {
            let shown = prefs.layout.visible(installed: plugins.installed)
            let layout = NotchGeometry.metrics(width: 1512, cameraGap: 180, safeTop: 37, menuHeight: 24, layout: shown)
            switch expansion.mode {
            case .collapsed: return layout
            case .tray: return layout.expanded(true, layout: prefs.layout, panelHeight: 32)
            case .waterDrop: return layout.expanded(plugins.installed.contains("water-drop"), layout: shown, panelHeight: WaterDropPlanetCompactView.panelHeight)
            }
        }
        func mount() {
            let g = geometry()
            guard g != rendered else { return }
            rendered = g; mounts += 1
            panel.setFrame(g.frame(on: screen), display: true)
            let host = NotchHostingView(rootView: NotchPresentationView(model: model, preferences: prefs, music: music, market: nil, geometry: g, expansion: expansion, write: {}, settings: {}, plugins: plugins).ignoresSafeArea())
            host.sizingOptions = []
            if #available(macOS 13.3, *) { host.safeAreaRegions = [] }
            panel.contentView = host
            host.layoutSubtreeIfNeeded()
            panel.displayIfNeeded()
        }
        mount()
        var subs = Set<AnyCancellable>()
        expansion.$mode.dropFirst().sink { _ in DispatchQueue.main.async { mount() } }.store(in: &subs)
        plugins.$installed.sink { installed in
            DispatchQueue.main.async { navigation.updateInstalled(installed); mount() }
        }.store(in: &subs)
        panel.orderFrontRegardless()
        wait()

        func allElements(in target: NSWindow = panel) -> [NSObject] {
            func walk(_ element: NSObject) -> [NSObject] {
                let children = element.responds(to: NSSelectorFromString("accessibilityChildren")) ? element.value(forKey: "accessibilityChildren") as? [NSObject] : nil
                return [element] + (children ?? []).flatMap(walk)
            }
            return walk(target) + (target.contentView.map(walk) ?? [])
        }
        func labels(in target: NSWindow = panel) -> [String] {
            allElements(in: target).compactMap { element in
                for key in ["accessibilityLabel", "accessibilityTitle"] where element.responds(to: NSSelectorFromString(key)) {
                    if let text = element.value(forKey: key) as? String, !text.isEmpty { return text }
                }
                return nil
            }
        }
        func action(_ label: String, in window: NSWindow) -> () -> Void {
            let selector = NSSelectorFromString("accessibilityPerformPress")
            let elements = allElements(in: window) + (window.childWindows ?? []).flatMap { allElements(in: $0) }
            guard let target = elements.first(where: { el in
                guard el.responds(to: selector) else { return false }
                for key in ["accessibilityIdentifier", "accessibilityLabel", "accessibilityTitle"] where el.responds(to: NSSelectorFromString(key)) {
                    if (el.value(forKey: key) as? String) == label { return true }
                }
                return false
            }) else {
                fatalError("Missing control \(label): \(labels(in: window))")
            }
            typealias Press = @convention(c) (AnyObject, Selector) -> Bool
            return { _ = unsafeBitCast(target.method(for: selector), to: Press.self)(target, selector) }
        }
        func press(_ label: String, in window: NSWindow = panel) { action(label, in: window)() }
        if resetData {
            store.setDefaultDrink(.tea)
            precondition(store.record(volumeML: 250, type: .water))
            store.setSandboxActive(true)
            store.pourSandbox(500)
            let originalArchive = store.archive
            let originalSandbox = store.sandbox
            precondition(store.todaySummary.totalML == 250)
            let settings = NSWindow(contentRect: NSRect(x: 80, y: 50, width: 600, height: 820),
                                    styleMask: [.titled], backing: .buffered, defer: false)
            settings.contentView = NSHostingView(rootView: WaterDropPlanetHostSettingsView(palette: .mono(.white)))
            panel.orderOut(nil)
            settings.makeKeyAndOrderFront(nil)
            settings.orderFrontRegardless()
            until("Settings did not show the reset entry") { labels(in: settings).contains("重置数据") }

            func chooseReset(_ title: String) {
                press("重置数据", in: settings)
                until("Reset did not show a confirmation sheet") { settings.attachedSheet != nil }
                func views(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(views) }
                let controls = views(settings.attachedSheet!.contentView!)
                precondition(controls.compactMap { ($0 as? NSTextField)?.stringValue }.contains { $0.contains("沙盒存档") })
                let button = controls.compactMap { $0 as? NSButton }.first { $0.title == title && $0.isEnabled }
                precondition(button != nil, "Confirmation is missing \(title)")
                button!.performClick(nil)
            }
            chooseReset("取消")
            until("Cancel did not dismiss confirmation") { settings.attachedSheet == nil }
            precondition(store.archive == originalArchive && store.sandbox == originalSandbox && store.sandboxActive)
            chooseReset("重置数据")
            until("Confirmation did not reset the stored worlds") {
                !store.resetting && store.archive.records.isEmpty && store.sandbox == nil && !store.sandboxActive
            }
            precondition(store.archive.ledger.isEmpty && store.world.totalXP == 0 && store.world.fishCollection.isEmpty)
            precondition(store.todaySummary.totalML == 0 && store.drinkCooldownRemaining() == 0)
            precondition(store.archive.profile == originalArchive.profile)
            let reloaded = disk.loadSync()
            precondition(reloaded.archive == store.archive && reloaded.sandbox == nil)
            precondition(!FileManager.default.fileExists(atPath: disk.sandboxFile.path))
            precondition(store.record(volumeML: 30, type: .water))
            precondition(store.world.pendingEggs.map(\.source) == [.welcome] && store.world.totalXP == 1)
            print("PASS: settings confirmation, cancellation, persisted water-drop reset, retained profile, and first drink reward")
            return
        }
        func container(in target: NSWindow = panel) -> AquariumContainerView? {
            func find(_ view: NSView) -> AquariumContainerView? { (view as? AquariumContainerView) ?? view.subviews.lazy.compactMap(find).first }
            return target.contentView.flatMap(find)
        }
        func controlFrame(_ identifier: String, in window: NSWindow) -> CGRect {
            for element in allElements(in: window) where element.responds(to: NSSelectorFromString("accessibilityIdentifier")) {
                if element.value(forKey: "accessibilityIdentifier") as? String == identifier,
                   element.responds(to: NSSelectorFromString("accessibilityFrame")),
                   let frame = (element.value(forKey: "accessibilityFrame") as? NSValue)?.rectValue, !frame.isEmpty {
                    return frame
                }
            }
            fatalError("Missing frame for \(identifier)")
        }
        func captureWindow(_ target: NSWindow, _ name: String) {
            let file = output.appendingPathComponent(name + ".png")
            try? FileManager.default.removeItem(at: file)
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            task.arguments = ["-x", "-o", "-l", String(target.windowNumber), file.path]
            try? task.run(); task.waitUntilExit()
            if !FileManager.default.fileExists(atPath: file.path), let view = target.contentView {
                view.layoutSubtreeIfNeeded()
                guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
                view.cacheDisplay(in: view.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: file)
            }
        }
        func capture(_ name: String) { captureWindow(panel, name) }
        func footprint() -> Double {
            var info = task_vm_info_data_t()
            var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
            _ = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) } }
            return Double(info.phys_footprint) / 1_048_576
        }

        func verifyMinimize(_ window: NSWindow) {
            let aquarium = AquariumSceneController.shared
            let activeTicks = aquarium.simulation.tickCount
            until("The visible aquarium did not advance") { aquarium.simulation.tickCount > activeTicks }
            let audio = PlanetAudio.shared
            audio.play(.legendary)
            precondition(audio.isPlaying, "A visible full aquarium should play sounds")
            press("最小化", in: window)
            until("Minimizing did not pause the aquarium") { window.isMiniaturized && aquarium.fullScene?.isPaused == true }
            precondition(!audio.isPlaying)
            audio.play(.legendary)
            precondition(!audio.isPlaying)
            let minimizedTicks = aquarium.simulation.tickCount
            wait(0.7)
            precondition(aquarium.simulation.tickCount == minimizedTicks, "A minimized aquarium must not advance")
            window.deminiaturize(nil)
            until("Restoring did not resume the aquarium") { !window.isMiniaturized && aquarium.simulation.tickCount > minimizedTicks }
            print("PASS: minimize pauses the aquarium; restoring resumes it")
        }

        func verifyOcclusion(_ window: NSWindow) {
            let aquarium = AquariumSceneController.shared
            let audio = PlanetAudio.shared
            let cover = NSWindow(contentRect: window.frame.insetBy(dx: -4, dy: -4), styleMask: .borderless, backing: .buffered, defer: false)
            cover.backgroundColor = .black
            cover.level = NSWindow.Level(rawValue: window.level.rawValue + 1)
            defer { cover.orderOut(nil) }
            audio.play(.legendary)
            precondition(audio.isPlaying)
            cover.orderFrontRegardless()
            until("A fully covered aquarium did not pause") { aquarium.fullScene?.isPaused == true }
            let hiddenTicks = aquarium.simulation.tickCount
            precondition(!audio.isPlaying)
            audio.play(.legendary)
            precondition(!audio.isPlaying)
            wait(0.4)
            precondition(aquarium.simulation.tickCount == hiddenTicks)
            cover.orderOut(nil)
            until("Uncovering the world did not resume it") { aquarium.simulation.tickCount > hiddenTicks }
            print("PASS: fully covering the aquarium stops simulation and audio; uncovering resumes it")
        }

        if ecology || freshStart || measureGulp || env["DENGZAI_WATER_DROP_WINDOW_ONLY"] == "1" {
            panel.orderOut(nil)
            let settings = NSWindow(contentRect: NSRect(x: 80, y: 100, width: 600, height: 650), styleMask: [.titled], backing: .buffered, defer: false)
            settings.contentView = NSHostingView(rootView: WaterDropPlanetHostSettingsView(palette: .mono(.white)))
            settings.makeKeyAndOrderFront(nil)
            let world = WaterDropPlanetWindow.shared
            func openFromSettings() -> NSWindow {
                press("打开", in: settings)
                until("Water world did not open with its live aquarium") {
                    guard let window = world.window else { return false }
                    return window.isVisible && container(in: window)?.hasLiveScene == true && labels(in: window).contains("关闭窗口")
                }
                let window = world.window!
                // Keep the probe visible even if the IDE is frontmost during the unattended run.
                window.level = .floating
                window.orderFrontRegardless()
                until("Probe window remained behind another window") { window.occlusionState.contains(.visible) }
                return window
            }
            if ecology {
                let window = openFromSettings()
                func containsText(_ expected: String) -> Bool {
                    if labels(in: window).contains(expected) { return true }
                    return allElements(in: window).contains {
                        $0.responds(to: NSSelectorFromString("accessibilityValue")) &&
                            ($0.value(forKey: "accessibilityValue") as? String) == expected
                    }
                }
                press("planet-dock-生态建设", in: window)
                until("Ecology dock did not open the page") { world.navigation.page == .ecology }
                until("Coral unlock XP not shown") { containsText("全景解锁 · 还差 1 XP") }
                press("返回鱼缸", in: window)
                press("planet-drink-gulp", in: window)
                until("Drinking did not open coral and award its egg") {
                    store.world.unlockedBiomes == ["freshwater", "coral"] && store.world.pendingEggs.contains {
                        $0.source == .biomeUnlock && $0.biomeID == "coral"
                    }
                }
                press("孵化巢", in: window)
                until("Nest does not show the next coral egg") {
                    containsText("下一枚成长蛋：珊瑚世界 · 还差 180 XP")
                }
                press("查看生态", in: window)
                until("Nest did not open ecology") { world.navigation.page == .ecology }
                press("planet-egg-target-freshwater", in: window)
                until("Freshwater target was not saved") { disk.loadSync().archive.world.preferredEggBiomeID == "freshwater" }
                press("返回鱼缸", in: window)
                press("孵化巢", in: window)
                until("Nest did not update the target") {
                    containsText("下一枚成长蛋：淡水世界 · 还差 180 XP")
                }
                captureWindow(window, "ecology-egg-target")
                print("PASS: native ecology unlock progress, drink, coral gift, nest and persistent egg target")
                return
            }
            if freshStart {
                let window = openFromSettings()
                until("A new aquarium did not show its empty count") {
                    labels(in: window).contains("0/3") || allElements(in: window).contains {
                        $0.responds(to: NSSelectorFromString("accessibilityValue")) &&
                            ($0.value(forKey: "accessibilityValue") as? String) == "0/3"
                    }
                }
                captureWindow(window, "fresh-start")
                precondition(store.archive.profile.dailyGoalML == nil && store.world.eggs.isEmpty)
                action("planet-drink-gulp", in: window)()
                until("The first drink did not grant one egg and show where to hatch it") {
                    store.archive.records.first?.volumeML == 30 && store.world.pendingEggs.count == 1 &&
                    store.world.pendingEggs.first?.source == .welcome && store.world.totalXP == 1 &&
                    labels(in: window).contains("孵化第一枚鱼蛋")
                }
                precondition(store.world.displayedFish.isEmpty)
                captureWindow(window, "fresh-after-gulp")
                press("孵化第一枚鱼蛋", in: window)
                until("First fish did not hatch") {
                    store.world.displayedFish.count == 1 && labels(in: window).contains("收入水世界")
                }
                press("收入水世界", in: window)
                captureWindow(window, "fresh-first-fish")
                until("The first fish and egg state did not reach disk") {
                    let reloaded = disk.loadSync().archive
                    return reloaded.records.count == 1 && reloaded.world.fishCollection.count == 1 &&
                        reloaded.world.eggs.map(\.state) == [.hatched]
                }
                press("关闭窗口", in: window)
                print("PASS: empty world, first drink earns one egg without a goal, hatch puts the first fish in the tank, and the save reloads")
                return
            }
            if measureGulp {
                planet.soundEnabled = env["DENGZAI_WATER_DROP_MUTE"] != "1"
                let window = openFromSettings()
                wait(0.8)
                let gulp = action("planet-drink-gulp", in: window)
                let recordCount = store.archive.records.count
                var previous = ProcessInfo.processInfo.systemUptime
                var longestGap = 0.0
                let timer = Timer(timeInterval: 0.004, repeats: true) { _ in
                    let current = ProcessInfo.processInfo.systemUptime
                    longestGap = max(longestGap, current - previous)
                    previous = current
                }
                RunLoop.main.add(timer, forMode: .common)
                defer { timer.invalidate() }
                wait(0.6)
                let idleGap = longestGap
                longestGap = 0
                previous = ProcessInfo.processInfo.systemUptime
                let start = previous
                gulp()
                let click = ProcessInfo.processInfo.systemUptime - start
                wait(0.65)
                print(String(format: "Gulp sound=%@ records=%d, click %.1f ms, main gap %.1f ms (idle %.1f ms)",
                             String(planet.soundEnabled), recordCount, click * 1_000, longestGap * 1_000, idleGap * 1_000))
                if store.archive.records.count != recordCount + 1 || store.archive.records.last?.volumeML != 30 {
                    fatalError("Gulp did not add exactly one 30 mL record")
                }
                until("Gulp record did not reach disk") { disk.loadSync().archive.records.last?.id == store.archive.records.last?.id }
                let showsCooldown = allElements(in: window).contains { element in
                    ["accessibilityLabel", "accessibilityValue"].contains { key in
                        element.responds(to: NSSelectorFromString(key)) &&
                            (element.value(forKey: key) as? String)?.contains("后可再记") == true
                    }
                }
                if !showsCooldown { fatalError("Gulp must show the cooldown: \(labels(in: window))") }
                press("关闭窗口", in: window)
                until("Closing did not release the aquarium") { AquariumSceneController.shared.fullScene == nil }
                print("PASS: a single gulp records and saves 30 mL, shows the cooldown and releases the aquarium on close")
                return
            }
            var closedWindow: NSWindow?
            for _ in 0..<3 {
                let window = openFromSettings()
                precondition(window !== closedWindow, "A closed window must not be reused")
                precondition(!labels(in: window).contains { ["沙盒", "沙盒台", "退出沙盒"].contains($0) })
                press("关闭窗口", in: window)
                until("Closing the water world did not release its aquarium") {
                    !window.isVisible && AquariumSceneController.shared.fullScene == nil
                }
                closedWindow = window
            }
            let window = openFromSettings()
            verifyMinimize(window)
            verifyOcclusion(window)
            press("进入沙盒", in: settings)
            until("Settings did not enable sandbox and expose its console") {
                store.sandboxActive && labels(in: window).contains("沙盒台")
            }
            precondition(!labels(in: window).contains("退出沙盒"))
            press("沙盒台", in: window)
            until("Sandbox console did not open") { world.navigation.sandboxDrawerOpen }
            press("进入沙盒", in: settings)
            until("Settings did not leave sandbox and close its console") {
                !store.sandboxActive && !world.navigation.sandboxDrawerOpen && !labels(in: window).contains("沙盒台")
            }
            press("关闭窗口", in: window)
            let replacement = openFromSettings()
            wait(0.5)
            precondition(replacement !== window && replacement.isVisible && container(in: replacement)?.hasLiveScene == true,
                         "An immediate reopen must survive the previous window's cleanup")
            press("关闭窗口", in: replacement)
            until("Reopened window did not release its aquarium") { AquariumSceneController.shared.fullScene == nil }
            print("PASS: repeated and immediate reopen; sandbox mode changes only in settings")
            return
        }

        precondition(!labels().contains("水滴星球") && !navigation.order.contains(.waterDrop))
        Task { await plugins.install(listing) }
        until("Water Drop Planet did not install") { labels().contains("水滴星球") && navigation.order.contains(.waterDrop) }

        // 1. Ordinary tray expansion keeps its original 32 pt height.
        expansion.mode = .tray; wait(0.4)
        precondition(panel.frame.height == layout.height + 32, "Original expansion height changed: \(panel.frame.height)")
        precondition(labels().contains("收起陪伴控制") && !labels().contains("水滴星球鱼缸"), "Unexpected labels in tray mode: \(labels())")
        capture("1-original")
        print("PASS: ordinary tray expansion shows the original expanded content at 32 pt")

        // 2. Clicking Water Drop Planet expands the aquarium dropdown in place.
        press("水滴星球"); wait(0.6)
        precondition(expansion.mode == .waterDrop, "Clicking water drop icon must enter waterDrop expansion")
        precondition(panel.frame.height == layout.height + WaterDropPlanetCompactView.panelHeight, "Panel height mismatch: \(panel.frame.height) vs \(layout.height + WaterDropPlanetCompactView.panelHeight)")
        precondition(panel.frame.width >= 540, "Dropdown must be at least 540 pt wide")
        precondition(labels().contains("水滴星球鱼缸") && !labels().contains("连接 Apple Music"), "Both contents visible or swap failed: \(labels())")
        guard let tank = container(), tank.hasLiveScene, let scene = AquariumSceneController.shared.compactScene else { fatalError("Live scene not attached") }
        precondition(!scene.isPaused, "Scene is paused")
        let ticks = AquariumSceneController.shared.simulation.tickCount
        wait(1.0)
        let rate = AquariumSceneController.shared.simulation.tickCount - ticks
        precondition(rate >= 15, "Compact fish not swimming (\(rate) ticks/s)")
        capture("2-planet")
        print("PASS: clicking water drop expands the aquarium panel in place; live tank at \(rate) simulation ticks/s")

        // 3. Quick record from the Notch saves before any animation.
        let before = store.archive.records.count
        press("记录一小口 15 毫升"); wait(0.5)
        precondition(store.archive.records.count == before + 1 && store.archive.records.last?.volumeML == 15)
        wait(0.3)
        precondition(disk.loadSync().archive.records.count == before + 1, "Record must be on disk")
        capture("3-after-drink")
        print("PASS: Notch quick record writes 15 mL to disk")

        // 4. The last viewport closing stops audio and releases the compact renderer.
        let audio = PlanetAudio.shared
        audio.play(.legendary)
        precondition(audio.isPlaying, "A visible compact aquarium should play sounds")
        panel.makeKey()
        escape(from: panel)
        precondition(expansion.mode == .collapsed && panel.isVisible, "Esc must collapse the aquarium and keep the companion bar visible")
        until("Collapsing did not remove the compact renderer") { AquariumSceneController.shared.compactScene == nil && !tank.hasLiveScene }
        precondition(!audio.isPlaying, "An in-flight sound must stop when the aquarium collapses")
        audio.play(.legendary)
        precondition(!audio.isPlaying, "A hidden aquarium must not start sounds")
        let pausedTicks = AquariumSceneController.shared.simulation.tickCount
        wait(0.4)
        precondition(AquariumSceneController.shared.simulation.tickCount == pausedTicks, "Simulation must not run while hidden")
        expansion.mode = .waterDrop
        until("Reopening did not start a new live scene") { AquariumSceneController.shared.simulation.tickCount > pausedTicks }
        precondition(AquariumSceneController.shared.compactScene !== scene)
        expansion.collapse(); wait(0.25)
        print("PASS: collapsing stops sound and simulation; reopening rebuilds the compact renderer")

        // 5. Pop out to independent floating window.
        expansion.mode = .waterDrop; wait(0.4)
        press("弹出为独立悬浮窗"); wait(0.6)
        precondition(expansion.mode == .collapsed && WaterDropPlanetFloatingController.shared.isVisible, "Pop out must collapse Notch and show floating panel")
        if let floating = WaterDropPlanetFloatingController.shared.panel {
            precondition(floating.frame.height == 344 && container(in: floating)?.frame.height == 256,
                         "The extra height must go to the aquarium, not empty chrome")
            captureWindow(floating, "4-floating-panel")
            escape(from: floating)
        }
        wait(0.3)
        precondition(!WaterDropPlanetFloatingController.shared.isVisible)
        print("PASS: pop out transitions cleanly from Notch dropdown to independent floating panel")

        // 6. Full window and Notch dropdown share one world and one simulation.
        let settings = NSWindow(contentRect: NSRect(x: 80, y: 100, width: 600, height: 560), styleMask: [.titled], backing: .buffered, defer: false)
        settings.contentView = NSHostingView(rootView: WaterDropPlanetHostSettingsView(palette: .mono(.white)))
        settings.makeKeyAndOrderFront(nil); wait(0.4)
        precondition(labels(in: settings).contains("打开") && !labels(in: settings).contains("桌面悬浮鱼缸"))
        press("打开", in: settings); wait(1.2)
        settings.orderOut(nil)
        if let world = WaterDropPlanetWindow.shared.window {
            world.level = .floating
            world.orderFrontRegardless()
            until("Probe world window remained covered") { world.occlusionState.contains(.visible) }
        }
        expansion.mode = .waterDrop
        until("Both aquariums should be visible after the water world takes focus") {
            AquariumSceneController.shared.fullScene != nil && AquariumSceneController.shared.compactScene != nil
        }
        audio.play(.legendary)
        precondition(audio.isPlaying)
        expansion.collapse()
        until("Collapsing the top aquarium did not release it") { AquariumSceneController.shared.compactScene == nil }
        precondition(AquariumSceneController.shared.fullScene?.isPaused == false)
        audio.play(.legendary)
        precondition(audio.isPlaying, "The visible full aquarium must still be audible")
        expansion.mode = .waterDrop
        until("The top aquarium did not return") { AquariumSceneController.shared.compactScene != nil }
        let both = AquariumSceneController.shared.simulation.tickCount
        wait(1.0)
        let bothRate = AquariumSceneController.shared.simulation.tickCount - both
        precondition(bothRate <= 75, "Two viewports must not double the simulation (\(bothRate) ticks/s)")
        if let window = WaterDropPlanetWindow.shared.window {
            captureWindow(window, "5-world-window")
            precondition(controlFrame("planet-dock-饮水记录", in: window).midX < controlFrame("planet-dock-造景工坊", in: window).midX)
            press("planet-dock-饮水记录", in: window); wait(0.4)
            precondition(WaterDropPlanetWindow.shared.navigation.page == .history)
            let historyTab = controlFrame("planet-tab-饮水记录", in: window)
            precondition(historyTab.midX < controlFrame("planet-tab-造景工坊", in: window).midX)
            press("planet-tab-成就收藏", in: window); wait(0.4)
            captureWindow(window, "6-collection-page")
            WaterDropPlanetWindow.shared.navigation.page = .dex; wait(0.4)
            captureWindow(window, "7-dex-page")
            press("planet-tab-造景工坊", in: window); wait(0.4)
            precondition(WaterDropPlanetWindow.shared.navigation.page == .aquascape)
            precondition(controlFrame("planet-tab-饮水记录", in: window) == historyTab, "The tab row should not move when opening Aquascape")
            captureWindow(window, "8-aquascape-page")
            WaterDropPlanetWindow.shared.navigation.page = .ecology; wait(0.4)
            captureWindow(window, "9-ecology-page")
            press("返回鱼缸", in: window); wait(0.4)
            precondition(store.archive.profile.favorites(for: .world).count == 5 && store.archive.profile.worldQuickIDs == nil,
                         "An older archive should retain the original 5 shortcuts")
            press("配置常用饮水", in: window); wait(0.4)
            if let popover = window.childWindows?.first(where: { labels(in: $0).contains("常用饮水") }) {
                captureWindow(popover, "10-favorites-picker")
            }
            press("planet-favorite-sip", in: window); wait(0.2)
            press("planet-favorite-tea", in: window); wait(0.2)
            press("完成", in: window); wait(0.4)
            precondition(labels(in: window).contains("记录一杯茶 350 毫升") && !labels(in: window).contains("记录一小口 15 毫升"))
            precondition(store.archive.profile.favorites(for: .compact).map(\.id) == QuickAmount.compactIDs)
            precondition(disk.loadSync().archive.profile.favorites(for: .world).last?.id == "tea")
            // 3-minute cooldown is active right after the Notch drink above, so clicking tea now should be blocked.
            let countBeforeCooldown = store.archive.records.count
            press("planet-drink-tea", in: window); wait(0.3)
            precondition(store.archive.records.count == countBeforeCooldown, "3-minute cooldown must prevent immediate consecutive drinks in normal mode")
            // Bypass cooldown for the probe's second drink verification by clearing rules cooldown temporarily.
            store.rules.drinkCooldownSeconds = 0
            wait(1.1)
            press("planet-drink-tea", in: window); wait(0.4)
            store.rules.drinkCooldownSeconds = 180
            precondition(store.archive.records.last?.drinkType == .tea && store.archive.records.last?.volumeML == 350)
            captureWindow(window, "11-custom-favorites")
            print("PASS: history comes first, Aquascape shares the tab frame, and edited favorites persist and record the right drink")
        }
        let worldWindow = WaterDropPlanetWindow.shared.window!
        worldWindow.makeKey()
        WaterDropPlanetWindow.shared.navigation.page = .history
        escape(from: worldWindow)
        precondition(worldWindow.isVisible && WaterDropPlanetWindow.shared.navigation.page == .world)
        escape(from: worldWindow)
        until("Esc must close the main water world") { WaterDropPlanetWindow.shared.window == nil }
        wait(0.4)
        precondition(AquariumSceneController.shared.fullScene == nil)
        print("PASS: full window and Notch share one simulation (\(bothRate) ticks/s with both visible); closing frees the full scene")

        expansion.collapse(); wait(0.3)
        WaterDropPlanetFloatingController.shared.show()
        WaterDropPlanetWindow.shared.show()
        navigation.select(.waterDrop)
        planet.enabled = true
        Task { await plugins.uninstall(listing.id) }
        until("Uninstall did not hide the windows and entries") {
            !plugins.installed.contains(listing.id) && !labels().contains("水滴星球") && navigation.page == .plugins
                && !WaterDropPlanetFloatingController.shared.isVisible && WaterDropPlanetWindow.shared.window?.isVisible != true
        }
        expansion.mode = .waterDrop; wait(0.3)
        precondition(!labels().contains("水滴星球鱼缸") && disk.loadSync().archive.records.last?.volumeML == 350)
        expansion.collapse()
        Task { await plugins.install(listing) }
        until("Reinstall did not restore the previous layout") { labels().contains("水滴星球") && navigation.order.contains(.waterDrop) }
        precondition(prefs.layout.contains(.waterDrop) && planet.enabled && disk.loadSync().archive.profile.favorites(for: .world).last?.id == "tea")
        print("PASS: fifth official plugin installs, unloads and reinstalls with its records and layout intact")
        panel.orderOut(nil)
        print("Screenshots: \(output.path)")
    }
}

private struct ProbeMusic: MusicExecuting {
    func execute(_ command: MusicCommand) async throws -> Data {
        command == MusicCommand.status ? Data(#"{"running":true,"playing":false,"title":"","artist":""}"#.utf8) : Data("{}".utf8)
    }
}
