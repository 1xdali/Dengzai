import Foundation
import Combine

/// A small critically damped spring, independent of native appearance changes.
/// Retargeting keeps the current position and velocity instead of restarting.
@MainActor final class SettingsTabIndicator: ObservableObject {
    @Published private(set) var position: Double = 0
    private(set) var velocity: Double = 0
    private var target: Double = 0
    private var timer: Timer?
    private var lastTime: TimeInterval = 0

    func snap(to tab: SettingsTab) {
        timer?.invalidate(); timer = nil
        target = Double(SettingsTab.allCases.firstIndex(of: tab) ?? 0)
        position = target; velocity = 0
    }
    func move(to tab: SettingsTab, animated: Bool) {
        guard animated else { snap(to: tab); return }
        let next: Double = Double(SettingsTab.allCases.firstIndex(of: tab) ?? 0)
        guard next != target || abs(position - next) > 0.001 else { return }
        target = next
        guard timer == nil else { return }
        lastTime = ProcessInfo.processInfo.systemUptime
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            MainActor.assumeIsolated {
                let now = ProcessInfo.processInfo.systemUptime
                self.advance(by: now - self.lastTime)
                self.lastTime = now
            }
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }
    func advance(by seconds: TimeInterval) {
        let dt = min(1, max(0, seconds))
        let omega = 2 * Double.pi / 0.28
        let offset = position - target
        let b = velocity + omega * offset
        let decay = exp(-omega * dt)
        let next = target + (offset + b * dt) * decay
        velocity = (velocity - omega * b * dt) * decay
        position = min(Double(SettingsTab.allCases.count - 1), max(0, next))
        if abs(position - target) < 0.001 && abs(velocity) < 0.005 {
            position = target; velocity = 0
            timer?.invalidate(); timer = nil
        }
    }
}
