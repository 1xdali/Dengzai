import Foundation
import IOKit.pwr_mgt

/// Lightweight native Amphetamine-style keep-awake controller backed by IOKit power assertions.
/// Holds `kIOPMAssertionTypePreventUserIdleDisplaySleep` while enabled, preventing both display
/// dimming/sleep and idle system sleep with zero subprocesses or permissions.
@MainActor
final class KeepAwakeController: ObservableObject {
    static let shared = KeepAwakeController()
    static let storageKey = "Dengzai.Health.keepAwake"

    typealias AcquireAssertion = () -> IOPMAssertionID?
    typealias ReleaseAssertion = (IOPMAssertionID) -> Void

    @Published var enabled: Bool {
        didSet {
            guard oldValue != enabled else { return }
            defaults.set(enabled, forKey: Self.storageKey)
            syncAssertion()
        }
    }

    private(set) var isAssertionActive = false

    private let defaults: UserDefaults
    private let acquireAssertion: AcquireAssertion
    private let releaseAssertion: ReleaseAssertion
    private var assertionID: IOPMAssertionID?
    private var started = false

    init(
        defaults: UserDefaults = .standard,
        acquire: @escaping AcquireAssertion = KeepAwakeController.systemAcquire,
        release: @escaping ReleaseAssertion = KeepAwakeController.systemRelease
    ) {
        self.defaults = defaults
        self.acquireAssertion = acquire
        self.releaseAssertion = release
        self.enabled = defaults.bool(forKey: Self.storageKey)
    }

    func start() {
        started = true
        syncAssertion()
    }

    func stop() {
        started = false
        releaseIfHeld()
    }

    func reset() {
        enabled = false
        releaseIfHeld()
    }

    private func syncAssertion() {
        guard started else { return }
        if enabled {
            guard assertionID == nil else { return }
            if let id = acquireAssertion() {
                assertionID = id
                isAssertionActive = true
            } else {
                // Failed to acquire OS power assertion; keep UI honest.
                isAssertionActive = false
                if enabled {
                    enabled = false
                }
            }
        } else {
            releaseIfHeld()
        }
    }

    private func releaseIfHeld() {
        guard let id = assertionID else {
            isAssertionActive = false
            return
        }
        assertionID = nil
        isAssertionActive = false
        releaseAssertion(id)
    }

    private nonisolated static func systemAcquire() -> IOPMAssertionID? {
        var id: IOPMAssertionID = 0
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "Dengzai Keep Awake" as CFString,
            &id
        )
        return result == kIOReturnSuccess ? id : nil
    }

    private nonisolated static func systemRelease(_ id: IOPMAssertionID) {
        _ = IOPMAssertionRelease(id)
    }
}
