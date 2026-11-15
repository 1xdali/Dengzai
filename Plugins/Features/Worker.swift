import AppKit
import Combine

@MainActor final class FeatureWorker {
    private var pending=false
    private var tokens=Set<AnyCancellable>()
    private var sentHistory=false
    private var resting=false
    #if FLIGHT_ENGINE
    private let engine:FlightStore
    #else
    private let engine:HissoryTracker
    #endif
    init() {
        let args=CommandLine.arguments
        let directory=args.firstIndex(of:"--data-root").flatMap { $0+1<args.count ? URL(fileURLWithPath:args[$0+1]) : nil }
        #if FLIGHT_ENGINE
        engine=FlightStore(directory:directory)
        #else
        engine=HissoryTracker(directory:directory,legacyFile:directory?.appendingPathComponent("unused-legacy.json"))
        engine.isResting={ [weak self] in self?.resting ?? false }
        SnakePresenceState.shared.objectWillChange.sink { [weak self] in self?.schedule() }.store(in:&tokens)
        #endif
        engine.objectWillChange.sink { [weak self] in self?.schedule() }.store(in:&tokens)
        engine.start();schedule()
    }
    func schedule() {
        guard !pending else { return };pending=true
        DispatchQueue.main.async { [weak self] in self?.pending=false;self?.publish() }
    }
    func publish() {
        #if FLIGHT_ENGINE
        let state=FlightPluginState(ledger:engine.ledger,now:engine.now,loading:engine.isLoading,error:engine.storageError)
        #else
        let date=Date()
        let state=HissoryPluginState(history:!sentHistory && !engine.isLoading ? engine.sessions : nil,today:Array(engine.sessions(on:date).suffix(2)),date:date,current:engine.current,bundle:engine.currentBundle,idle:engine.idle,mood:SnakePresenceState.shared.mood,currentSession:engine.currentSession,previousSession:engine.previousSession,loading:engine.isLoading,error:engine.storageError)
        if !engine.isLoading { sentHistory=true }
        #endif
        if let data=try? JSONEncoder().encode(state) { FileHandle.standardOutput.write(data+Data([10])) }
    }
    func handle(_ command:FeatureCommand) {
        if command.action=="stop" { engine.stop();exit(0) }
        #if FLIGHT_ENGINE
        switch command.action {
        case "advance":engine.advance()
        case "mode":if let raw=command.value,let mode=FocusFlightMode(rawValue:raw) { engine.setMode(mode) }
        case "focus":if let value=command.number { engine.setFocusMinutes(value) }
        case "rest":if let value=command.number { engine.setBreakMinutes(value) }
        case "city":if let value=command.value { engine.chooseCity(value) }
        default:break
        }
        #else
        if command.action=="resting" { resting=command.flag ?? false;engine.tick() }
        #endif
        schedule()
    }
}
@main struct FeaturePluginMain {
    @MainActor static func main() {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let worker=FeatureWorker()
        DispatchQueue.global(qos:.utility).async {
            while let line=readLine() {
                if let data=line.data(using:.utf8),let command=try? JSONDecoder().decode(FeatureCommand.self,from:data) { DispatchQueue.main.async { worker.handle(command) } }
            }
            DispatchQueue.main.async { worker.handle(FeatureCommand(action:"stop")) }
        }
        withExtendedLifetime(worker) { NSApplication.shared.run() }
    }
}
