import AppKit
import Combine
import Foundation

@MainActor
final class EdgeLightScheduler: ObservableObject {
    static let shared = EdgeLightScheduler()

    @Published private(set) var activeScene: EdgeLightScene?
    private(set) var started = false

    private let preferences: EdgeLightPreferences
    private let present: @MainActor (EdgeLightScene, EdgeLightColorPreset, TimeInterval, Double) -> Void
    private let presentToast: @MainActor (EdgeLightScene, EdgeLightColorPreset, TimeInterval, @escaping @MainActor () -> Void) -> Void
    private let dismissOverlay: @MainActor () -> Void
    private let isFullscreen: @MainActor () -> Bool

    private var timers: [EdgeLightScene: Timer] = [:]
    private var subscriptions = Set<AnyCancellable>()
    private var activeClearTimer: Timer?

    convenience init() {
        self.init(
            preferences: .shared,
            present: { scene, color, duration, intensity in
                EdgeLightOverlayController.shared.show(scene: scene, color: color, duration: duration, intensity: intensity)
            },
            presentToast: { scene, color, duration, onDismiss in
                if scene == .hydration {
                    HydrationReminderToastController.shared.show()
                } else {
                    EdgeLightToastController.shared.show(scene: scene, color: color, duration: duration, onDismiss: onDismiss)
                }
            },
            dismissOverlay: {
                EdgeLightOverlayController.shared.hide()
                EdgeLightToastController.shared.hide()
            },
            isFullscreen: {
                EdgeLightScheduler.frontmostScreenHasFullscreen()
            }
        )
    }

    init(
        preferences: EdgeLightPreferences,
        present: @escaping @MainActor (EdgeLightScene, EdgeLightColorPreset, TimeInterval, Double) -> Void,
        presentToast: @escaping @MainActor (EdgeLightScene, EdgeLightColorPreset, TimeInterval, @escaping @MainActor () -> Void) -> Void = { _, _, _, _ in },
        dismissOverlay: @escaping @MainActor () -> Void,
        isFullscreen: @escaping @MainActor () -> Bool
    ) {
        self.preferences = preferences
        self.present = present
        self.presentToast = presentToast
        self.dismissOverlay = dismissOverlay
        self.isFullscreen = isFullscreen
    }

    func start() {
        guard !started else { return }
        started = true
        if self === EdgeLightScheduler.shared {
            HealthRhythmCoordinator.shared.start()
            return
        }
        Publishers.MergeMany([
            preferences.$enabled.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            preferences.$lookFarEnabled.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            preferences.$lookFarIntervalMinutes.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            preferences.$standUpEnabled.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            preferences.$standUpIntervalMinutes.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            preferences.$deepBreathEnabled.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            preferences.$deepBreathIntervalMinutes.dropFirst().map { _ in () }.eraseToAnyPublisher()
        ])
        .debounce(for: .milliseconds(250), scheduler: DispatchQueue.main)
        .sink { [weak self] in self?.reschedule() }
        .store(in: &subscriptions)

        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.reschedule() }
            .store(in: &subscriptions)

        reschedule()
    }

    func stop() {
        started = false
        subscriptions.removeAll()
        invalidateTimers()
        stopActiveLight()
        if self === EdgeLightScheduler.shared {
            HealthRhythmCoordinator.shared.stop()
        }
    }

    func reschedule() {
        invalidateTimers()
        if self === EdgeLightScheduler.shared {
            HealthRhythmCoordinator.shared.reschedule()
            return
        }
        guard started, preferences.enabled else { return }
        if preferences.lookFarEnabled {
            schedule(.lookFar, intervalMinutes: preferences.lookFarIntervalMinutes)
        }
        if preferences.standUpEnabled {
            schedule(.standUp, intervalMinutes: preferences.standUpIntervalMinutes)
        }
        if preferences.deepBreathEnabled {
            schedule(.deepBreath, intervalMinutes: preferences.deepBreathIntervalMinutes)
        }
    }

    func setActiveSceneFromCoordinator(_ scene: EdgeLightScene) {
        activeClearTimer?.invalidate()
        activeClearTimer = nil
        activeScene = scene
    }

    func clearActiveSceneFromCoordinator() {
        activeClearTimer?.invalidate()
        activeClearTimer = nil
        if activeScene != nil { activeScene = nil }
    }

    @discardableResult
    func triggerHydrationIfLinked() -> Bool {
        guard preferences.enabled else { return false }
        if preferences.hideInFullscreen && isFullscreen() { return false }
        trigger(.hydration, duration: EdgeLightScene.hydration.defaultDuration, manual: false)
        return true
    }

    func preview(_ scene: EdgeLightScene) {
        if activeScene == scene {
            stopActiveLight()
            return
        }
        trigger(scene, duration: scene.previewDuration, manual: true)
    }

    func triggerManually(_ scene: EdgeLightScene) {
        trigger(scene, duration: scene.defaultDuration, manual: true)
    }

    func stopActiveLight() {
        activeClearTimer?.invalidate()
        activeClearTimer = nil
        if activeScene != nil { activeScene = nil }
        dismissOverlay()
    }

    private func schedule(_ scene: EdgeLightScene, intervalMinutes: Int) {
        let interval = TimeInterval(max(1, intervalMinutes) * 60)
        timers[scene] = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.started, self.preferences.enabled else { return }
                if self.preferences.hideInFullscreen && self.isFullscreen() { return }
                self.trigger(scene, duration: scene.defaultDuration, manual: false)
            }
        }
    }

    private func trigger(_ scene: EdgeLightScene, duration: TimeInterval, manual: Bool) {
        if !manual && preferences.hideInFullscreen && isFullscreen() { return }
        activeClearTimer?.invalidate()
        activeScene = scene
        let color = preferences.color(for: scene)
        present(scene, color, duration, preferences.intensity)
        if scene != .hydration && preferences.showsToast {
            presentToast(scene, color, duration) { [weak self] in
                self?.stopActiveLight()
            }
        } else if scene == .hydration && manual {
            presentToast(.hydration, color, duration) { [weak self] in
                self?.stopActiveLight()
            }
        }
        activeClearTimer = Timer.scheduledTimer(withTimeInterval: duration + 0.15, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.activeScene == scene else { return }
                self.activeScene = nil
                self.activeClearTimer = nil
            }
        }
    }

    private func invalidateTimers() {
        timers.values.forEach { $0.invalidate() }
        timers.removeAll()
    }

    private static func frontmostScreenHasFullscreen() -> Bool {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return false }
        return CompanionFullscreenMonitor.isFullscreen(on: screen)
    }
}
