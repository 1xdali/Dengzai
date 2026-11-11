import Foundation

/// Reads and prepares history off the UI thread. Only termination/tests wait.
final class HistoryLoader<Value>: @unchecked Sendable {
    private let queue=DispatchQueue(label:"local.dali.dengzai.history-load",qos:.utility)
    private var result:Result<Value,Error>?
    init(load:@escaping () throws -> Value,finished:@escaping ()->Void) {
        queue.async { [self] in
            result=Result { try load() }
            DispatchQueue.main.async(execute:finished)
        }
    }
    func completed() -> Result<Value,Error> { queue.sync { result! } }
}
