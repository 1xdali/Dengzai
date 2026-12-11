import Foundation

final class URLRouterTests: XCTestCase {
    func testURLSchemeRouting() {
        func parse(_ raw: String) -> AppURLCommand? {
            guard let url = URL(string: raw) else { return nil }
            return AppURLRouter.parse(url)
        }

        // Invalid or unsupported schemes
        XCTAssertEqual(parse("https://dengzai.app/note"), nil)
        XCTAssertEqual(parse("dengzai://"), nil)
        XCTAssertEqual(parse("dengzai://unknown"), nil)

        // Note / Creation
        XCTAssertEqual(parse("dengzai://note"), .note(text: nil, title: nil, append: false))
        XCTAssertEqual(
            parse("dengzai://note?text=%E4%BB%8A%E5%A4%A9%E7%9A%84%E7%81%B5%E6%84%9F&title=%E9%9A%8F%E8%AE%B0&append=1"),
            .note(text: "今天的灵感", title: "随记", append: true)
        )
        XCTAssertEqual(
            parse("dengzai://write?body=hello&append=true"),
            .note(text: "hello", title: nil, append: true)
        )

        // Core modes & Notion Form
        XCTAssertEqual(parse("dengzai://notion-form"), .notionForm)
        XCTAssertEqual(parse("dengzai://table"), .notionForm)
        XCTAssertEqual(parse("dengzai://clock"), .clock)
        XCTAssertEqual(parse("dengzai://companion"), .companion)
        XCTAssertEqual(parse("dengzai://notch"), .companion)

        // Settings pages
        XCTAssertEqual(parse("dengzai://settings"), .settings(.general))
        XCTAssertEqual(parse("dengzai://settings/shortcuts"), .settings(.shortcuts))
        XCTAssertEqual(parse("dengzai://settings?page=automation"), .settings(.shortcuts))
        XCTAssertEqual(parse("dengzai://settings/health"), .settings(.health))
        XCTAssertEqual(parse("dengzai://settings?page=ai-usage"), .settings(.aiUsage))
        XCTAssertEqual(parse("dengzai://settings?page=network"), .settings(.networkPrivacy))
        XCTAssertEqual(parse("dengzai://settings/card"), .settings(.card))

        // CardToaster & Tweet card
        XCTAssertEqual(parse("dengzai://card"), .card(.open))
        XCTAssertEqual(parse("dengzai://card/draw"), .card(.draw))
        XCTAssertEqual(parse("dengzai://card/archive"), .card(.archive))
        XCTAssertEqual(
            parse("dengzai://card/new?text=hello&theme=kindle"),
            .card(.compose(text: "hello", style: .eink))
        )
        XCTAssertEqual(
            parse("dengzai://card?text=quick&style=receipt"),
            .card(.compose(text: "quick", style: .receipt))
        )
        XCTAssertEqual(
            parse("dengzai://tweet?url=https%3A%2F%2Fx.com%2Fopenai%2Fstatus%2F1234567890"),
            .card(.tweet(url: "https://x.com/openai/status/1234567890"))
        )
        XCTAssertEqual(
            parse("dengzai://card/tweet?url=https%3A%2F%2Fx.com%2Fuser%2Fstatus%2F42"),
            .card(.tweet(url: "https://x.com/user/status/42"))
        )

        // Health rhythm actions
        XCTAssertEqual(parse("dengzai://health"), .settings(.health))
        XCTAssertEqual(parse("dengzai://health/drink"), .healthDrink)
        XCTAssertEqual(parse("dengzai://health/pause"), .healthPauseToday)
        XCTAssertEqual(parse("dengzai://health/resume"), .healthResume)
        XCTAssertEqual(parse("dengzai://health/preview"), .healthPreview(.hydration))
        XCTAssertEqual(parse("dengzai://health/preview?scene=deep-breath"), .healthPreview(.deepBreath))
        XCTAssertEqual(parse("dengzai://health/preview?kind=eye"), .healthPreview(.lookFar))
        XCTAssertEqual(parse("dengzai://health/preview/stand"), .healthPreview(.standUp))
    }
}
