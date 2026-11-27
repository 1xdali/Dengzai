import Foundation
import CoreFoundation
import Darwin

/// The CLI speaks MCP over stdin/stdout. Only validated tool calls cross into the app.
enum DengzaiMCP {
    static let maxBytes = 16_384
    private static let versions = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]

    static func connectionPrompt(executable: URL) -> String? {
        let config = ["mcpServers": ["dengzai": ["command": executable.path, "args": ["--mcp"]] as [String: Any]]]
        guard let data = try? JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]),
              let json = String(data: data, encoding: .utf8) else { return nil }
        return LF("""
        请将下面的本机 MCP 配置合并到当前 AI 客户端，保留已有配置。保持灯仔打开，重载客户端后确认 `dengzai` 可用；如果你不能配置，请告诉我该在哪里粘贴。

        ```json
        %@
        ```

        我会直接说「把创作主题换成日落」「把时钟主题换成像素」「列出创作主题」「列出时钟主题」。也可以问「昨天喝了多少水」「昨天用时最久的 App 是哪个」、汇率、航程、正在播放的歌和币价，或请答案之书给一句答案。请按我的请求调用灯仔工具。
        """, json)
    }

    enum Tool: String, CaseIterable {
        case mode = "set_mode", theme = "set_theme", focus = "get_focus_duration", app = "get_app_usage"
        case exchange = "get_exchange_rate", flight = "get_current_flight", music = "get_now_playing"
        case crypto = "get_crypto_price", answer = "draw_book_answer", themes = "list_themes"
        case appRanking = "get_app_usage_ranking"
        case hydration = "get_hydration"

        var responseTimeout: TimeInterval {
            switch self {
            case .exchange: return 55
            case .music, .crypto, .answer: return 16
            default: return 4
            }
        }

        var required: [String] {
            switch self {
            case .mode: return ["mode"]
            case .theme: return ["surface", "theme"]
            case .themes: return ["surface"]
            case .focus, .appRanking, .hydration: return ["date"]
            case .app: return ["app", "start_date"]
            case .exchange: return ["base"]
            case .crypto: return ["symbol"]
            case .flight, .music, .answer: return []
            }
        }
        private static let definitions = Dictionary(uniqueKeysWithValues: allCases.map { ($0, $0.describe()) })
        var fields: Set<String> { Set(Self.definitions[self]!.properties.keys) }

        private func describe() -> (description: String, properties: [String: Any]) {
            func string(_ description: String, choices: [String]? = nil) -> [String: Any] {
                var field: [String: Any] = ["type": "string", "description": description]
                if let choices { field["enum"] = choices }
                return field
            }
            let description: String, properties: [String: Any]
            switch self {
            case .mode:
                description = "Switch Dengzai to writing (创作), companion (陪伴), or desktop clock (时钟)."
                properties = ["mode": string("Target mode", choices: ["writing", "companion", "clock"])]
            case .theme:
                description = "Change a built-in theme without switching Dengzai's current mode."
                properties = ["surface": string("Theme to change", choices: ["writing", "clock"]),
                              "theme": string("Theme name or ID. Clock: metal, terminal, lamp, silicone, pixel, blueprint. Writing: lamp, sunset, twilight, aurora, denim, rose, silicone, blueprint, pixel, white, black, terminal.")]
            case .themes:
                description = "List the available built-in themes for writing (创作) or desktop clock (时钟), including their names and IDs."
                properties = ["surface": string("Theme collection", choices: ["writing", "clock"])]
            case .hydration:
                description = "Read the recorded plain water and total beverage volume in milliliters from Water Drop Planet for one local date. Excludes sandbox water."
                properties = ["date": string("Local calendar date, YYYY-MM-DD")]
            case .focus:
                description = "Read daily focus seconds from completed Focus Flight tickets, attributed to the ticket's end date. Ongoing and unticketed sessions are not recorded in this total."
                properties = ["date": string("Local calendar date, YYYY-MM-DD")]
            case .app:
                description = "Read total tracked usage for one app across up to 31 local calendar days. Returns only aggregates."
                properties = ["app": string("Exact app display name or bundle identifier"),
                              "start_date": string("First day, YYYY-MM-DD"),
                              "end_date": string("Last day inclusive, YYYY-MM-DD. Defaults to the first day.")]
            case .appRanking:
                description = "Find the most-used apps on a local calendar date, ranked by tracked foreground usage. Returns only per-app totals, not raw history."
                properties = ["date": string("Local calendar date, YYYY-MM-DD"),
                              "limit": string("Number of apps to return, as a string from 1 to 20. Defaults to 1.")]
            case .exchange:
                description = "Get the latest available daily reference FX rate, with its date and source. Not an intraday trading price."
                let currencies = ["CNY"] + ForeignExchangeCurrency.codes
                properties = ["base": string("Base currency code", choices: currencies),
                              "quote": string("Quote currency code; defaults to CNY", choices: currencies)]
            case .flight:
                description = "Read current virtual Focus Flight route and status. Does not use device location."
                properties = [:]
            case .music:
                description = "Read the track currently playing on the desktop player already connected in Dengzai."
                properties = [:]
            case .crypto:
                description = "Get the last traded price of a Binance USDT perpetual contract (not spot), with the quote time and delay status. Requires contract market networking."
                properties = ["symbol": string("Asset or full contract symbol, e.g. BTC, ETH, BTCUSDT, ETHUSDT")]
            case .answer:
                description = "Draw one original answer from Dengzai's Book of Answers. No question is sent, no reading is counted or saved."
                properties = [:]
            }
            return (description, properties)
        }

        var definition: [String: Any] {
            let schema = Self.definitions[self]!
            return ["name": rawValue, "description": schema.description,
                    "inputSchema": ["type": "object", "properties": schema.properties, "required": required, "additionalProperties": false],
                    "annotations": ["readOnlyHint": self != .mode && self != .theme,
                                    "destructiveHint": false, "idempotentHint": self != .answer,
                                    "openWorldHint": self == .exchange || self == .crypto || self == .music]]
        }
    }

    struct Call: Codable {
        let name: String
        let arguments: [String: String]
        var tool: Tool? {
            guard let tool = Tool(rawValue: name), Set(arguments.keys).isSubset(of: tool.fields),
                  tool.required.allSatisfy({ arguments[$0] != nil }),
                  arguments.values.allSatisfy({ !$0.isEmpty && $0.utf8.count <= 256 }) else { return nil }
            return tool
        }
    }

    struct Result: Codable {
        let status: String
        let message: String
        var date: String? = nil
        var startDate: String? = nil
        var endDate: String? = nil
        var seconds: Int? = nil
        var daysWithRecords: Int? = nil
        var mode: String? = nil
        var surface: String? = nil
        var theme: String? = nil
        var timeZone: String? = nil
        var exchange: ExchangeReading? = nil
        var flight: FlightReading? = nil
        var track: TrackReading? = nil
        var market: MarketReading? = nil
        var answer: AnswerReading? = nil
        var themes: [ThemeReading]? = nil
        var apps: [AppUsageReading]? = nil
        var hydration: HydrationReading? = nil
        var isError: Bool { !["ok", "no_records", "no_active_flight", "not_playing"].contains(status) }
    }

    struct ExchangeReading: Codable {
        let base, quote: String
        let rate: Double
        let asOf: String
        let source: String?
        let stale: Bool
    }
    struct FlightReading: Codable {
        struct City: Codable { let code, name: String }
        let from, to: City
        let state: String
    }
    struct TrackReading: Codable { let provider, title, artist: String }
    struct MarketReading: Codable {
        let symbol, currency, source: String
        let price: Double
        let asOf: String
        let stale: Bool
    }
    struct AnswerReading: Codable { let text, english: String }
    struct ThemeReading: Codable { let id, name: String }
    struct AppUsageReading: Codable {
        let name, bundle: String
        let seconds: Int
    }
    struct HydrationReading: Codable { let waterML, totalML: Int }

    struct Session {
        private var initialized = false
        private var ready = false

        mutating func handle(_ data: Data, version: String, invoke: (Call) -> Result) -> [String: Any]? {
            func error(_ code: Int, _ message: String, id: Any = NSNull()) -> [String: Any] {
                ["jsonrpc": "2.0", "id": id, "error": ["code": code, "message": message]]
            }
            guard data.count <= maxBytes,
                  let value = try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed) else { return error(-32700, "Parse error") }
            guard let request = value as? [String: Any], request["jsonrpc"] as? String == "2.0",
                  let method = request["method"] as? String else { return error(-32600, "Invalid request") }
            guard let id = request["id"] else {
                if initialized && method == "notifications/initialized" { ready = true }
                return nil
            }
            if let number = id as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() { return error(-32600, "Invalid request ID") }
            guard id is String || id is NSNumber else { return error(-32600, "Invalid request ID") }
            let result: [String: Any]
            switch method {
            case "initialize":
                guard !initialized, let params = request["params"] as? [String: Any],
                      let requested = params["protocolVersion"] as? String else { return error(-32602, "Invalid initialization", id: id) }
                initialized = true
                result = ["protocolVersion": versions.contains(requested) ? requested : versions[0],
                          "capabilities": ["tools": [:] as [String: Any]],
                          "serverInfo": ["name": "dengzai", "version": version]]
            case "ping": result = [:]
            case "tools/list":
                guard ready else { return error(-32002, "Initialize first", id: id) }
                result = ["tools": Tool.allCases.map(\.definition)]
            case "tools/call":
                guard ready else { return error(-32002, "Initialize first", id: id) }
                guard let params = request["params"] as? [String: Any], let name = params["name"] as? String,
                      let arguments = (params["arguments"] ?? [:] as [String: String]) as? [String: String] else {
                    return error(-32602, "Expected a tool name and string arguments", id: id)
                }
                let call = Call(name: name, arguments: arguments)
                guard call.tool != nil else { return error(-32602, "Unknown tool or invalid arguments", id: id) }
                let reply = invoke(call)
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
                let bytes = (try? encoder.encode(reply)) ?? Data()
                let text = String(decoding: bytes, as: UTF8.self)
                // Text carries the same machine-readable result on older MCP clients.
                result = ["content": [["type": "text", "text": text]], "isError": reply.isError]
            default: return error(-32601, "Method not found", id: id)
            }
            return ["jsonrpc": "2.0", "id": id, "result": result]
        }
    }

    static func run() {
        var session = Session()
        var reader = MCPLineReader(fd: STDIN_FILENO)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
        while let data = reader.line() {
            guard let response = session.handle(data, version: version, invoke: MCPUnixSocket.call),
                  var encoded = try? JSONSerialization.data(withJSONObject: response, options: [.sortedKeys, .fragmentsAllowed]) else { continue }
            encoded.append(10)
            do { try FileHandle.standardOutput.write(contentsOf: encoded) } catch { return }
        }
    }
}
