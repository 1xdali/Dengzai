import Foundation

@main struct ExchangeWorker {
    static func main() async {
        let reply:ExchangePluginReply
        do { reply=ExchangePluginReply(quote:try await ResilientForeignExchange().fetch()) }
        catch ForeignExchangeError.throttled(let until) { reply=ExchangePluginReply(retryAt:until,error:"来源暂时限流") }
        catch { reply=ExchangePluginReply(error:"汇率来源暂不可用") }
        if let data=try? JSONEncoder().encode(reply) { FileHandle.standardOutput.write(data) }
    }
}
