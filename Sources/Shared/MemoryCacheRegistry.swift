import AppKit
import Foundation

enum MemoryCacheRegistry {
    private static let lock = NSLock()
    private static var handlers: [@Sendable () -> Void] = []
    private static var source: DispatchSourceMemoryPressure?
    private static var started = false

    static func register(_ purge: @escaping @Sendable () -> Void) {
        lock.lock()
        handlers.append(purge)
        let shouldStart = !started
        started = true
        lock.unlock()
        if shouldStart {
            let src = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: .main)
            src.setEventHandler { purgeAll() }
            src.resume()
            lock.lock(); source = src; lock.unlock()
            NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { _ in purgeAll() }
        }
    }

    static func purgeAll() {
        lock.lock(); let list = handlers; lock.unlock()
        for purge in list { purge() }
    }
}
