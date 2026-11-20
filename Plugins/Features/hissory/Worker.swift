import Foundation
import Combine

@main struct HissoryWorker {
    @MainActor static func main() {
        let directory = WorkerHost.dataRoot
        let engine = HissoryTracker(directory: directory, legacyFile: directory?.appendingPathComponent("unused-legacy.json"))
        var sentHistory = false
        let host = WorkerHost {
            let date = Date()
            WorkerHost.emit(HissoryPluginState(history: !sentHistory && !engine.isLoading ? engine.sessions : nil,
                today: engine.recentSessions(on: date, limit: 2), date: date, current: engine.current,
                bundle: engine.currentBundle, idle: engine.idle, mood: SnakePresenceState.shared.mood,
                currentSession: engine.currentSession, previousSession: engine.previousSession,
                loading: engine.isLoading, error: engine.storageError))
            if !engine.isLoading { sentHistory = true }
        }
        SnakePresenceState.shared.objectWillChange.sink { [weak host] in host?.schedule() }.store(in: &host.tokens)
        engine.objectWillChange.sink { [weak host] in host?.schedule() }.store(in: &host.tokens)
        engine.start()
        host.run(stop: { engine.stop() })
    }
}
