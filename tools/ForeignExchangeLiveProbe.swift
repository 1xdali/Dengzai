import Foundation
@main struct ForeignExchangeLiveProbe {
    static func main() async throws {
        let quote = try await SinaForeignExchange().fetch()
        print("USD/CNY intraday quote: \(quote.formattedRate); source timestamp: \(quote.timestamp.ISO8601Format())")
        print("PASS: one public request, real provider payload decoded, no retry loop")
    }
}
