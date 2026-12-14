import AppKit
import Combine
import CoreGraphics
import Foundation

@MainActor
final class HealthRhythmCoordinator: ObservableObject {
    static let shared = HealthRhythmCoordinator()
    static let awaySleepIdleThreshold: TimeInterval = 180.0

    @Published private(set) var activeEvent: HealthReminderEvent?
    @Published private(set) var status: HealthRhythmStatus = .disabled
    @Published private(set) var isAwaySleeping = false
    var onAwaySleepChanged: ((Bool) -> Void)?
    private(set) var started = false

    private let hydration: HydrationPreferences
    private let light: EdgeLightPreferences
    private var engine = HealthRhythmEngine()
    private var tickTimer: Timer?
    private var activeClearTimer: Timer?
    private var subscriptions = Set<AnyCancellable>()
    private var isScreenLockedOrAsleep = false
    private var acknowledgedActiveEvent = false

    private let idleProvider: () -> TimeInterval
    private let fullscreenProvider: @MainActor () -> Bool

    convenience init() {
        self.init(
            hydration: .shared,
            light: .shared,
            idleProvider: { HealthRhythmCoordinator.systemIdleSeconds() },
            fullscreenProvider: { HealthRhythmCoordinator.frontmostScreenHasFullscreen() }
        )
    }

    init(
        hydration: HydrationPreferences,
        light: EdgeLightPreferences,
        idleProvider: @escaping () -> TimeInterval,
        fullscreenProvider: @escaping @MainActor () -> Bool
    ) {
        self.hydration = hydration
        self.light = light
        self.idleProvider = idleProvider
        self.fullscreenProvider = fullscreenProvider
    }

    func start() {
        guard !started else { return }
        started = true
        let now = Date()
        hydration.refreshDayIfNeeded(at: now)
        engine.resetSession(at: now)
        if let lastDrink = hydration.lastDrinkAt {
            engine.recordDrink(at: lastDrink)
        }

        // Observe preference changes
        Publishers.MergeMany([
            hydration.$reminderEnabled.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            hydration.$reminderIntervalMinutes.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            hydration.$reminderStart.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            hydration.$reminderEnd.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            hydration.$skipLunch.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            hydration.$reminderPausedUntil.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            light.$enabled.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            light.$lookFarEnabled.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            light.$lookFarIntervalMinutes.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            light.$standUpEnabled.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            light.$standUpIntervalMinutes.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            light.$deepBreathEnabled.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            light.$deepBreathIntervalMinutes.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            light.$reminderPace.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            light.$showsToast.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            light.$hideInFullscreen.dropFirst().map { _ in () }.eraseToAnyPublisher()
        ])
        .debounce(for: .milliseconds(250), scheduler: DispatchQueue.main)
        .sink { [weak self] in self?.handlePreferencesChanged() }
        .store(in: &subscriptions)

        // System sleep / wake
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.willSleepNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.isScreenLockedOrAsleep = true
                self.engine.handleSleepOrLock(at: Date())
                self.stopActiveReminder()
                self.refreshStatus()
            }
            .store(in: &subscriptions)

        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.isScreenLockedOrAsleep = false
                self.engine.handleWakeOrUnlock(at: Date())
                self.refreshStatus()
            }
            .store(in: &subscriptions)

        // Screen lock / unlock
        DistributedNotificationCenter.default().publisher(for: Notification.Name("com.apple.screenIsLocked"))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.isScreenLockedOrAsleep = true
                self.engine.handleSleepOrLock(at: Date())
                self.stopActiveReminder()
                self.refreshStatus()
            }
            .store(in: &subscriptions)

        DistributedNotificationCenter.default().publisher(for: Notification.Name("com.apple.screenIsUnlocked"))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.isScreenLockedOrAsleep = false
                self.engine.handleWakeOrUnlock(at: Date())
                self.refreshStatus()
            }
            .store(in: &subscriptions)

        tickTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.performTick()
            }
        }
        refreshStatus()
    }

    func stop() {
        started = false
        tickTimer?.invalidate()
        tickTimer = nil
        subscriptions.removeAll()
        stopActiveReminder()
        updateAwaySleep(false)
        refreshStatus()
    }

    func reschedule() {
        handlePreferencesChanged()
    }

    func recordDrink(at now: Date = Date()) {
        engine.recordDrink(at: now)
        if let event = activeEvent, event.includesHydration {
            acknowledgedActiveEvent = true
            engine.acknowledge(scenes: event.scenes, at: now)
        }
        HydrationReminderScheduler.shared.clearReminder()
        refreshStatus(at: now)
    }

    func snoozeHydration(minutes: Int = 15, at now: Date = Date()) {
        engine.snoozeHydration(minutes: minutes, at: now)
        acknowledgedActiveEvent = true
        stopActiveReminder()
        HydrationReminderScheduler.shared.clearReminder()
        refreshStatus(at: now)
    }

    func acknowledgeActiveEvent(at now: Date = Date()) {
        guard let event = activeEvent else { return }
        acknowledgedActiveEvent = true
        engine.acknowledge(scenes: event.scenes, at: now)
        EdgeLightOverlayController.shared.hide()
        EdgeLightScheduler.shared.clearActiveSceneFromCoordinator()
        refreshStatus(at: now)
    }

    func dismissActiveEvent(ignored: Bool) {
        if ignored, !acknowledgedActiveEvent, let event = activeEvent {
            engine.markIgnored(scenes: event.scenes)
        }
        stopActiveReminder()
        refreshStatus()
    }

    func stopActiveReminder() {
        activeClearTimer?.invalidate()
        activeClearTimer = nil
        activeEvent = nil
        acknowledgedActiveEvent = false
        EdgeLightOverlayController.shared.hide()
        EdgeLightToastController.shared.hide()
        HydrationReminderToastController.shared.hide()
        EdgeLightScheduler.shared.clearActiveSceneFromCoordinator()
    }

    func nextHydrationEstimatedDate(from now: Date = Date()) -> Date? {
        let cfg = currentConfig()
        guard cfg.hydrationEnabled else { return nil }
        if let until = cfg.pausedUntil, until > now { return nil }
        let rem = max(60, engine.remainingSeconds(for: .hydration, at: now, config: cfg))
        let candidate = now.addingTimeInterval(rem)
        let calendar = Calendar.current
        let c = calendar.dateComponents([.hour, .minute], from: candidate)
        let m = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        if cfg.skipLunch && m >= HealthRhythmEngine.lunchStartMinute && m < HealthRhythmEngine.lunchEndMinute {
            return calendar.date(bySettingHour: 13, minute: 30, second: 0, of: candidate)
        }
        if m >= cfg.endMinute || m < cfg.startMinute {
            return HydrationReminderScheduler.plan(from: now, preferences: hydration, limit: 1).first
        }
        return candidate
    }

    func currentConfig() -> HealthRhythmConfig {
        HealthRhythmConfig(
            startMinute: hydration.reminderStart,
            endMinute: hydration.reminderEnd,
            skipLunch: hydration.skipLunch,
            pausedUntil: hydration.reminderPausedUntil,
            hydrationEnabled: hydration.reminderEnabled,
            hydrationIntervalMinutes: hydration.reminderIntervalMinutes,
            edgeLightEnabled: light.enabled,
            lookFarEnabled: light.lookFarEnabled,
            lookFarIntervalMinutes: light.lookFarIntervalMinutes,
            standUpEnabled: light.standUpEnabled,
            standUpIntervalMinutes: light.standUpIntervalMinutes,
            deepBreathEnabled: light.deepBreathEnabled,
            deepBreathIntervalMinutes: light.deepBreathIntervalMinutes,
            hideInFullscreen: light.hideInFullscreen,
            showsToast: light.showsToast,
            pace: light.reminderPace
        )
    }

    func statusSummaryText() -> String {
        switch status {
        case .disabled:
            return L("未开启定时提醒")
        case .pausedToday:
            return L("今日已暂停")
        case .lunchBreak:
            return L("午休免打扰中")
        case .outsideWindow:
            return L("当前非提醒时段")
        case .away:
            return L("离席自动休息中")
        case .upcoming(let scene, let remainingSeconds):
            let mins = max(1, Int(ceil(remainingSeconds / 60.0)))
            return LF("约 %d 分钟后 · %@", mins, scene.title)
        }
    }

    // MARK: - Private Tick & Presentation

    private func handlePreferencesChanged() {
        let now = Date()
        let cfg = currentConfig()
        let isPaused = cfg.pausedUntil.map { $0 > now } ?? false
        if isPaused || !cfg.anySceneEnabled {
            stopActiveReminder()
            HydrationReminderScheduler.shared.clearReminder()
        }
        refreshStatus(at: now)
    }

    private func performTick() {
        guard started else { return }
        let now = Date()
        hydration.refreshDayIfNeeded(at: now)
        let cfg = currentConfig()
        let input = HealthRhythmInput(
            now: now,
            idleSeconds: idleProvider(),
            isFullscreen: cfg.hideInFullscreen ? fullscreenProvider() : false,
            isLockedOrAsleep: isScreenLockedOrAsleep,
            lastDrinkAt: hydration.lastDrinkAt
        )

        // Do not overlap if a reminder or manual preview is currently active
        if activeEvent != nil || EdgeLightScheduler.shared.activeScene != nil {
            refreshStatus(at: now, idleSeconds: input.idleSeconds)
            return
        }

        if let event = engine.tick(input: input, config: cfg) {
            present(event: event)
        }
        refreshStatus(at: now, idleSeconds: input.idleSeconds)
    }

    private func present(event: HealthReminderEvent) {
        activeClearTimer?.invalidate()
        activeClearTimer = nil
        activeEvent = event
        acknowledgedActiveEvent = false

        // Always ensure at most one toast & one edge light
        EdgeLightOverlayController.shared.hide()
        EdgeLightToastController.shared.hide()
        HydrationReminderToastController.shared.hide()

        let color = light.color(for: event.primaryScene)
        let duration = event.duration

        if event.presentation == .edgeLightOnly || event.presentation == .edgeLightAndToast {
            EdgeLightScheduler.shared.setActiveSceneFromCoordinator(event.primaryScene)
            EdgeLightOverlayController.shared.show(
                scene: event.primaryScene,
                color: color,
                duration: duration,
                intensity: light.intensity
            )
        }

        if event.presentation == .toastOnly || event.presentation == .edgeLightAndToast {
            if event.includesHydration {
                HydrationReminderToastController.shared.show(
                    headline: event.headline,
                    detail: event.detail,
                    doneHeadline: event.doneHeadline,
                    actionTitle: event.actionTitle,
                    duration: max(18, duration)
                )
            } else {
                EdgeLightToastController.shared.show(
                    scene: event.primaryScene,
                    color: color,
                    duration: duration,
                    headline: event.headline,
                    detail: event.detail,
                    doneHeadline: event.doneHeadline,
                    doneDetail: event.doneDetail,
                    actionTitle: event.actionTitle,
                    onAcknowledge: { [weak self] in
                        self?.acknowledgeActiveEvent()
                    },
                    onDismiss: { [weak self] in
                        self?.dismissActiveEvent(ignored: true)
                    }
                )
            }
        } else if event.includesHydration {
            HydrationReminderScheduler.shared.triggerReminder()
        }

        let clearDelay = (event.includesHydration ? max(18, duration) : duration) + 0.5
        activeClearTimer = Timer.scheduledTimer(withTimeInterval: clearDelay, repeats: false) { [weak self] timer in
            Task { @MainActor in
                guard let self, self.activeClearTimer === timer else { return }
                let wasIgnored = !self.acknowledgedActiveEvent && event.presentation != .edgeLightOnly
                if wasIgnored {
                    self.engine.markIgnored(scenes: event.scenes)
                }
                self.activeEvent = nil
                self.activeClearTimer = nil
                self.acknowledgedActiveEvent = false
                EdgeLightScheduler.shared.clearActiveSceneFromCoordinator()
                self.refreshStatus()
            }
        }
    }

    private func refreshStatus(at now: Date = Date(), idleSeconds: TimeInterval? = nil) {
        let idle = idleSeconds ?? idleProvider()
        updateAwaySleep(started && (isScreenLockedOrAsleep || idle >= Self.awaySleepIdleThreshold))
        let raw = engine.status(
            at: now,
            idleSeconds: idle,
            isLockedOrAsleep: isScreenLockedOrAsleep,
            config: currentConfig()
        )
        let next: HealthRhythmStatus
        if case .upcoming(let scene, let remainingSeconds) = raw {
            let quantized = Double(max(1, Int(ceil(remainingSeconds / 60.0)))) * 60.0
            next = .upcoming(scene: scene, remainingSeconds: quantized)
        } else {
            next = raw
        }
        if status != next {
            status = next
        }
    }

    private func updateAwaySleep(_ sleeping: Bool) {
        guard isAwaySleeping != sleeping else { return }
        isAwaySleeping = sleeping
        onAwaySleepChanged?(sleeping)
    }

    // MARK: - System Sensors

    static func systemIdleSeconds() -> TimeInterval {
        let anyEvent = CGEventType(rawValue: ~0) ?? .mouseMoved
        let seconds = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyEvent)
        guard seconds.isFinite && seconds >= 0 else { return 0 }
        return seconds
    }

    private static func frontmostScreenHasFullscreen() -> Bool {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return false }
        return CompanionFullscreenMonitor.cachedFullscreen(on: screen)
    }
}
