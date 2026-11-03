import AppKit
import SwiftUI

@MainActor
final class WritingActivity: ObservableObject {
    @Published private(set) var isWriting = false
    private var idleWork: DispatchWorkItem?

    func recordEdit() {
        idleWork?.cancel()
        if !isWriting { isWriting = true }
        let work = DispatchWorkItem { [weak self] in self?.isWriting = false }
        idleWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: work)
    }

    deinit { idleWork?.cancel() }
}

enum CompanionColorMode: String, CaseIterable {
    case contrast, theme

    var title: String { self == .contrast ? "强烈反差" : "跟随主题" }
    var compactTitle: String { self == .contrast ? "反差" : "主题" }
}

/// Both styles preserve a readable silhouette and independently contrasted eyes.
struct CompanionColors {
    let body: NSColor
    let eyes: NSColor

    init(palette: ThemePalette, mode: CompanionColorMode = .contrast) {
        if mode == .theme {
            var color = palette.nsAccent
            // Neutral themes intentionally use their own ink rather than a rainbow colour.
            if ThemePalette.contrast(color, palette.nsPaper) < 3.2 { color = palette.nsInk }
            body = color
            eyes = ThemePalette.contrast(color, .white) > ThemePalette.contrast(color, .black) ? .white : .black
            return
        }
        let source = palette.nsAccent.usingColorSpace(.sRGB)!
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
        source.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        let opposite: CGFloat
        if s < 0.08 { opposite = palette.isDark ? 0.065 : 0.78 }
        else if h >= 0.08 && h < 0.43 { opposite = 0.015 } // Yellow/green → fiery red.
        else if h >= 0.43 && h < 0.55 { opposite = 0.065 } // Cyan → orange.
        else if h >= 0.55 && h < 0.72 { opposite = 0.15 } // Blue/indigo → yellow.
        else if h >= 0.72 && h < 0.88 { opposite = 0.34 } // Purple → green.
        else if h >= 0.88 { opposite = 0.70 } // Pink → indigo.
        else { opposite = 0.61 } // Red/orange → blue.
        var brightness: CGFloat = palette.isDark ? 1 : 0.97
        var color = NSColor(calibratedHue: opposite, saturation: 0.88, brightness: brightness, alpha: 1)
        for _ in 0..<30 {
            if ThemePalette.contrast(color, palette.nsPaper) >= 3.2 || palette.isDark { break }
            brightness *= 0.96
            color = NSColor(calibratedHue: opposite, saturation: 0.88, brightness: brightness, alpha: 1)
        }
        body = color
        eyes = ThemePalette.contrast(color, .white) > ThemePalette.contrast(color, .black) ? .white : .black
    }
}

/// Only this tiny native view redraws during input; the editor is never animated.
struct NoteCompanion: NSViewRepresentable {
    let palette: ThemePalette
    let writing: Bool
    var colorMode: CompanionColorMode = .contrast

    func makeNSView(context: Context) -> CompanionView { CompanionView() }
    func updateNSView(_ view: CompanionView, context: Context) {
        let colors = CompanionColors(palette: palette, mode: colorMode)
        view.configure(color: colors.body, eyeColor: colors.eyes, writing: writing)
    }
}

final class CompanionView: NSView {
    private var ink = NSColor.controlAccentColor
    private var eyeInk = NSColor.white
    private var writing = false
    private var phase: TimeInterval = 0
    private(set) var activityLevel = 0.0
    private var frameInterval = 0.0
    private var lastFrame: TimeInterval = 0
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var motionObserver: NSObjectProtocol?
    private var visibleObservation: NSKeyValueObservation?

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(false)
        motionObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil, queue: .main
        ) { [weak self] _ in self?.updateMotion() }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(color: NSColor, eyeColor: NSColor, writing: Bool) {
        ink = color
        eyeInk = eyeColor
        self.writing = writing
        needsDisplay = true
        updateMotion()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers.removeAll()
        visibleObservation = nil
        if let window {
            visibleObservation = window.observe(\.isVisible, options: [.new]) { [weak self] _, _ in
                DispatchQueue.main.async { self?.updateMotion() }
            }
            for name in [NSWindow.didChangeOcclusionStateNotification, NSWindow.didMiniaturizeNotification,
                         NSWindow.didDeminiaturizeNotification, NSWindow.didBecomeKeyNotification] {
                observers.append(NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) {
                    [weak self] _ in self?.updateMotion()
                })
            }
            for name in [NSApplication.didHideNotification, NSApplication.didUnhideNotification] {
                observers.append(NotificationCenter.default.addObserver(forName: name, object: NSApp, queue: .main) {
                    [weak self] _ in self?.updateMotion()
                })
            }
        }
        updateMotion()
        DispatchQueue.main.async { [weak self] in self?.updateMotion() }
    }

    private func updateMotion() {
        // Native panels can report indeterminate occlusion while already displayed.
        let visible = WindowVisibility.isActive(self)
        let animate = visible && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        guard animate else {
            timer?.invalidate()
            timer = nil
            frameInterval = 0
            if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { activityLevel = 0 }
            needsDisplay = true
            return
        }
        // Idle still has gaze drift and blinking. Only active morphing needs 60Hz.
        let interval = writing || activityLevel > 0 ? 1 / 60.0 : 1 / 20.0
        guard timer == nil || frameInterval != interval else { return }
        timer?.invalidate()
        frameInterval = interval
        lastFrame = ProcessInfo.processInfo.systemUptime
        let tick = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            guard let self else { return }
            let now = ProcessInfo.processInfo.systemUptime
            let dt = min(now - self.lastFrame, 0.1)
            self.phase += dt
            self.lastFrame = now
            let target = self.writing ? 1.0 : 0.0
            self.activityLevel += (target - self.activityLevel) * (1 - exp(-dt / 0.09))
            if abs(self.activityLevel - target) < 0.005 { self.activityLevel = target }
            self.needsDisplay = true
            self.updateMotion()
        }
        tick.tolerance = 0.003
        timer = tick
        RunLoop.main.add(tick, forMode: .common)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        CompanionDrawing.draw(in: context, bounds: bounds, time: phase, ink: ink, eyes: eyeInk, allowsBlink: timer != nil, activity: activityLevel)
    }

    deinit {
        timer?.invalidate()
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        if let motionObserver { NSWorkspace.shared.notificationCenter.removeObserver(motionObserver) }
    }
}
