import Foundation
@main struct ForeignExchangeLiveProbe {
    static func main() async throws {
        for provider in [ReferenceForeignExchange() as any ForeignExchangeProviding, ECBForeignExchange()] {
            let q = try await provider.fetch()
            print("USD/CNY daily reference: \(q.formattedRate); source date: \(q.timestamp.ISO8601Format())")
        }
    }
}
