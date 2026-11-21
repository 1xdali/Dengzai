import Foundation

private actor WeatherFixture: WeatherProviding {
    static let shanghai = WeatherCity(id: 1796236, name: "上海", latitude: 31.22, longitude: 121.46, admin1: "上海市", country: "中国")
    static let reading = WeatherReading(temperature: 18.4, code: 2, isDay: 1)
    var searches = 0
    var forecasts = 0
    func search(_ name: String) async throws -> [WeatherCity] {
        searches += 1
        return name == "上海" ? [Self.shanghai] : []
    }
    func current(_ city: WeatherCity) async throws -> WeatherReading {
        forecasts += 1
        return Self.reading
    }
}

@MainActor func testClockWeatherPreferencesAndRefresh() async throws {
    let name = "clock-weather-\(UUID())"
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    let model = ClockModel(defaults: defaults)
    model.screenContentRaw = ClockScreenContent.flight.rawValue
    XCTAssertEqual(model.screenPanel(installed: ClockScreenPanel.installed(in: [])), .weather)
    XCTAssertEqual(model.screenPanel(installed: ClockScreenPanel.installed(in: ["hissory"])), .snake)
    XCTAssertEqual(model.screenPanel(installed: ClockScreenPanel.installed(in: ["flight", "hissory"])), .flight)
    let both: [ClockScreenPanel] = [.flight, .snake]
    XCTAssertEqual(ClockScreenContent.choices(installed: both), [.flight, .snake, .weather, .alternate])
    XCTAssertEqual(ClockScreenContent.alternate.displayPanels(installed: both, weatherConfigured: false), both)
    XCTAssertEqual(ClockScreenContent.alternate.displayPanels(installed: both, weatherConfigured: true), [.flight, .snake, .weather])
    XCTAssertEqual(ClockScreenContent.alternate.displayPanels(installed: [.snake], weatherConfigured: true), [.snake, .weather])
    model.screenContentRaw = ClockScreenContent.weather.rawValue
    XCTAssertEqual(model.screenPanel(installed: both), .weather)
    XCTAssertEqual(ClockModel(defaults: defaults).screenContent, .weather)
    let provider = WeatherFixture()
    let store = WeatherStore(defaults: defaults, provider: provider)
    let results = try await store.search("上海")
    XCTAssertEqual(results, [WeatherFixture.shanghai])
    XCTAssertEqual(await provider.forecasts, 0)
    store.select(results.first)
    XCTAssertEqual(WeatherStore(defaults: defaults, provider: provider).city, WeatherFixture.shanghai)
    let visible = Task { await store.refreshWhileVisible(WeatherFixture.shanghai) }
    for _ in 0..<100 { if store.reading != nil { break }; await Task.yield() }
    XCTAssertEqual(store.reading, WeatherFixture.reading)
    XCTAssertEqual(store.reading?.condition.title, "少云")
    XCTAssertEqual(await provider.forecasts, 1)
    visible.cancel()
    await visible.value
    store.networkAllowed = false
    await store.refreshWhileVisible(WeatherFixture.shanghai)
    XCTAssertEqual(await provider.forecasts, 1)
    XCTAssertFalse(WeatherStore(defaults: defaults, provider: provider).networkAllowed)
    do {
        _ = try await store.search("上海")
        fatalError("Weather search should honor the privacy switch")
    } catch is CancellationError {}
    XCTAssertEqual(await provider.searches, 1)
    store.select(nil)
    XCTAssertEqual(store.reading, nil)
    XCTAssertEqual(WeatherStore(defaults: defaults, provider: provider).city, nil)
}
