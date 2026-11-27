import Combine
import Foundation

struct WeatherCity: Codable, Equatable, Identifiable, Sendable {
    let id: Int
    let name: String
    let latitude, longitude: Double
    let admin1, country: String?

    var region: String {
        [admin1, country].compactMap { $0 }.filter { !$0.isEmpty && $0 != name }.joined(separator: " · ")
    }
    var isValid: Bool { !name.isEmpty && (-90...90).contains(latitude) && (-180...180).contains(longitude) }
}

struct WeatherReading: Decodable, Equatable, Sendable {
    let temperature: Double
    let code: Int
    let isDay: Int

    enum CodingKeys: String, CodingKey {
        case temperature = "temperature_2m", code = "weather_code", isDay = "is_day"
    }

    var condition: (symbol: String, title: String) {
        switch code {
        case 0: return (isDay == 1 ? "sun.max.fill" : "moon.stars.fill", L("晴"))
        case 1, 2: return (isDay == 1 ? "cloud.sun.fill" : "cloud.moon.fill", L("少云"))
        case 3: return ("cloud.fill", L("阴"))
        case 45, 48: return ("cloud.fog.fill", L("雾"))
        case 51...57: return ("cloud.drizzle.fill", L("毛毛雨"))
        case 61...67, 80...82: return ("cloud.rain.fill", L("有雨"))
        case 71...77, 85, 86: return ("cloud.snow.fill", L("有雪"))
        case 95...99: return ("cloud.bolt.rain.fill", L("雷雨"))
        default: return ("cloud", L("天气"))
        }
    }
}

protocol WeatherProviding: Sendable {
    func search(_ name: String) async throws -> [WeatherCity]
    func current(_ city: WeatherCity) async throws -> WeatherReading
}

struct OpenMeteoWeather: WeatherProviding {
    static let geocodingHost = "geocoding-api.open-meteo.com"
    static let forecastHost = "api.open-meteo.com"
    let session: URLSession
    init(session: URLSession = .shared) { self.session = session }

    func search(_ name: String) async throws -> [WeatherCity] {
        struct Results: Decodable { let results: [WeatherCity]? }
        let response: Results = try await fetch(host: Self.geocodingHost, path: "/v1/search", parameters: [
            "name": name, "count": "8", "language": "zh"
        ])
        return (response.results ?? []).filter(\.isValid)
    }

    func current(_ city: WeatherCity) async throws -> WeatherReading {
        struct Result: Decodable { let current: WeatherReading }
        let response: Result = try await fetch(host: Self.forecastHost, path: "/v1/forecast", parameters: [
            "latitude": String(city.latitude), "longitude": String(city.longitude),
            "current": "temperature_2m,weather_code,is_day", "temperature_unit": "celsius"
        ])
        guard (-100...100).contains(response.current.temperature) else { throw URLError(.cannotParseResponse) }
        return response.current
    }

    private func fetch<Value: Decodable>(host: String, path: String, parameters: [String: String]) async throws -> Value {
        var url = URLComponents()
        url.scheme = "https"; url.host = host; url.path = path
        url.queryItems = parameters.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let address = url.url else { throw URLError(.badURL) }
        let (data, response) = try await session.data(for: URLRequest(url: address, timeoutInterval: 12))
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        if http.statusCode == 429 {
            throw RateLimit(delay: HTTPRetryAfter.delay(http.value(forHTTPHeaderField: "Retry-After"), fallback: 300))
        }
        guard http.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(Value.self, from: data)
    }

    struct RateLimit: Error { let delay: TimeInterval }
}

@MainActor final class WeatherStore: ObservableObject {
    static let shared = WeatherStore()
    private let defaults: UserDefaults
    private let provider: any WeatherProviding
    private var nextRefresh = Date.distantPast
    private var activeRefresh: (city: WeatherCity, token: UUID)?

    @Published var networkAllowed: Bool {
        didSet { defaults.set(networkAllowed, forKey: "clockWeatherNetworkAllowed") }
    }
    @Published private(set) var city: WeatherCity?
    @Published private(set) var reading: WeatherReading?
    @Published private(set) var failed = false

    init(defaults: UserDefaults = .standard, provider: any WeatherProviding = OpenMeteoWeather()) {
        self.defaults = defaults
        self.provider = provider
        networkAllowed = defaults.object(forKey: "clockWeatherNetworkAllowed") as? Bool ?? true
        if let data = defaults.data(forKey: "clockWeatherCity"),
           let saved = try? JSONDecoder().decode(WeatherCity.self, from: data), saved.isValid { city = saved }
    }

    func select(_ next: WeatherCity?) {
        guard next != city, next?.isValid != false else { return }
        defaults.set(next.flatMap { try? JSONEncoder().encode($0) }, forKey: "clockWeatherCity")
        activeRefresh = nil
        nextRefresh = .distantPast
        reading = nil
        failed = false
        city = next
    }

    func search(_ query: String) async throws -> [WeatherCity] {
        guard networkAllowed else { throw CancellationError() }
        let cities = try await provider.search(query)
        try Task.checkCancellation()
        guard networkAllowed else { throw CancellationError() }
        return cities
    }

    /// Driven by the visible screen instead of the clock's one-second tick.
    func refreshWhileVisible(_ requestedCity: WeatherCity) async {
        while !Task.isCancelled && networkAllowed && city == requestedCity {
            let wait = nextRefresh.timeIntervalSinceNow
            if wait > 0 || activeRefresh?.city == requestedCity {
                do { try await Task.sleep(nanoseconds: UInt64(max(1, min(900, wait)) * 1_000_000_000)) }
                catch { return }
                continue
            }
            let token = UUID()
            activeRefresh = (requestedCity, token)
            do {
                let latest = try await provider.current(requestedCity)
                guard finish(token), !Task.isCancelled, networkAllowed else { return }
                nextRefresh = Date().addingTimeInterval(900)
                reading = latest
                failed = false
            } catch {
                guard finish(token), !Task.isCancelled, networkAllowed else { return }
                let retry = (error as? OpenMeteoWeather.RateLimit)?.delay ?? 300
                nextRefresh = Date().addingTimeInterval(max(300, retry))
                failed = true
            }
        }
    }

    private func finish(_ token: UUID) -> Bool {
        guard activeRefresh?.token == token else { return false }
        activeRefresh = nil
        return true
    }
}
