import Foundation
import Combine

@main struct FlightWorker {
    @MainActor static func main() {
        let engine = FlightStore(directory: WorkerHost.dataRoot)
        var sentTicketCount: Int?
        let host = WorkerHost {
            var ledger = engine.ledger
            let count = ledger.tickets.count
            let offset = sentTicketCount.flatMap { $0 <= count ? $0 : nil }
            if let offset { ledger.tickets = Array(ledger.tickets.dropFirst(offset)) }
            WorkerHost.emit(FlightPluginState(ledger: ledger, now: engine.now, loading: engine.isLoading, error: engine.storageError, ticketOffset: offset))
            if !engine.isLoading { sentTicketCount = count }
        }
        engine.objectWillChange.sink { [weak host] in host?.schedule() }.store(in: &host.tokens)
        engine.start()
        host.run(stop: { engine.stop() }) { command in
            switch command.action {
            case "ticket-history": sentTicketCount = nil
            case "advance": engine.advance()
            case "mode": if let raw = command.value, let mode = FocusFlightMode(rawValue: raw) { engine.setMode(mode) }
            case "focus": if let value = command.number { engine.setFocusMinutes(value) }
            case "rest": if let value = command.number { engine.setBreakMinutes(value) }
            case "city": if let value = command.value { engine.chooseCity(value) }
            default: break
            }
        }
    }
}
