import Foundation

/// One short-lived worker per request, never a resident polling process.
private final class ExchangeRunControl:@unchecked Sendable {
    private let lock=NSLock()
    private var cancelled=false
    private var process:Process?
    func start(_ value:Process)throws {
        lock.lock();defer { lock.unlock() }
        guard !cancelled else { throw CancellationError() }
        process=value
        try value.run()
    }
    func stop() {
        lock.lock();cancelled=true
        let value=process
        if let value,value.isRunning { value.terminate() }
        lock.unlock()
    }
}
enum ExchangePluginRunner {
    // Four sources can make five sequential requests when currency-api uses its mirror.
    // Each may consume its full eight-second timeout before the next one starts.
    private static let workerDeadline: TimeInterval = 45
    private static let lock=NSLock()
    private static var active:ExchangeRunControl?
    static func stop() { lock.lock();let control=active;lock.unlock();control?.stop() }
    static func run(_ worker:URL) async throws->ExchangePluginReply {
        let control=ExchangeRunControl()
        return try await withTaskCancellationHandler(operation:{
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos:.utility).async {
                    let process=Process(),output=Pipe()
                    process.executableURL=worker;process.standardOutput=output;process.standardError=FileHandle.nullDevice
                    lock.lock();active=control;lock.unlock()
                    defer { lock.lock();if active === control { active=nil };lock.unlock() }
                    do {
                        try control.start(process)
                        let deadline=DispatchWorkItem { control.stop() }
                        DispatchQueue.global(qos:.utility).asyncAfter(deadline:.now()+workerDeadline,execute:deadline)
                        defer { deadline.cancel() }
                        let data=output.fileHandleForReading.readDataToEndOfFile()
                        process.waitUntilExit()
                        guard process.terminationStatus==0,data.count<65536 else { throw NoteError(message: L("汇率插件未正常响应。")) }
                        continuation.resume(returning:try JSONDecoder().decode(ExchangePluginReply.self,from:data))
                    } catch { continuation.resume(throwing:error) }
                }
            }
        },onCancel:{ control.stop() })
    }
}
struct PluginForeignExchangeProvider:ForeignExchangeProviding {
    var dailyReference:Bool { true }
    func fetch() async throws->ForeignExchangeQuote {
        let (listing,root)=try await MainActor.run { try PluginManager.shared.location(of: "exchange", missing: L("请先安装汇率插件。")) }
        let worker=try await Task.detached(priority:.utility) { try PluginFiles.verifiedWorker(listing:listing,root:root) }.value
        let reply=try await ExchangePluginRunner.run(worker)
        try Task.checkCancellation()
        if let until=reply.retryAt { throw ForeignExchangeError.throttled(until) }
        guard let quote=reply.quote,quote.valid,quote.isReference,quote.timestamp <= Date().addingTimeInterval(300),Date().timeIntervalSince(quote.timestamp)<=10*86400 else { throw ForeignExchangeError.invalidResponse }
        return quote
    }
}
