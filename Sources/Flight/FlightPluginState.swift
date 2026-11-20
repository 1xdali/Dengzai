import Foundation

struct FlightPluginState: Codable, @unchecked Sendable {
    let ledger: FlightLedger
    let now: Date
    let loading: Bool
    let error: String?
    var ticketOffset: Int? = nil

    func applying(to previous: FlightLedger) -> FlightLedger? {
        guard let ticketOffset else { return ledger }
        guard ticketOffset == previous.tickets.count else { return nil }
        var updated = ledger
        updated.tickets = previous.tickets
        if !ledger.tickets.isEmpty { updated.tickets.append(contentsOf: ledger.tickets) }
        return updated
    }
}
