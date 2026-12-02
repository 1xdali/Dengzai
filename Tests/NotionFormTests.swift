import Foundation

func testNotionFormSchemaAndPayload() throws {
    let raw: [String: Any] = [
        "id": "ds-trading-log",
        "title": [["plain_text": "交易复盘表"]],
        "parent": ["database_id": "12345678-1234-1234-1234-1234567890ab"],
        "properties": [
            "方向": [
                "id": "p_dir",
                "type": "select",
                "select": ["options": [["id": "o1", "name": "做多", "color": "green"], ["id": "o2", "name": "做空", "color": "red"]]]
            ],
            "标的": ["id": "p_title", "type": "title", "title": [:]],
            "风险": ["id": "p_risk", "type": "number", "number": ["format": "percent"]],
            "日期": ["id": "p_date", "type": "date", "date": [:]],
            "开单理由": ["id": "p_reason", "type": "rich_text", "rich_text": [:]],
            "情绪": [
                "id": "p_mood",
                "type": "multi_select",
                "multi_select": ["options": [["id": "m1", "name": "冷静", "color": "blue"], ["id": "m2", "name": "FOMO", "color": "orange"]]]
            ],
            "复盘完成": ["id": "p_done", "type": "checkbox", "checkbox": [:]],
            "只读公式": ["id": "p_formula", "type": "formula", "formula": ["expression": "1+1"]]
        ]
    ]

    let schema = try NotionFormPayload.parseSchema(from: raw)
    XCTAssertEqual(schema.id, "ds-trading-log")
    XCTAssertEqual(schema.name, "交易复盘表")
    XCTAssertEqual(schema.url, "https://www.notion.so/123456781234123412341234567890ab")
    XCTAssertEqual(schema.fields.first?.name, "标的")
    XCTAssertEqual(schema.fields.first?.type, .title)
    XCTAssertFalse(schema.fields.contains(where: { $0.name == "只读公式" }))
    XCTAssertEqual(schema.fields.first(where: { $0.name == "方向" })?.options.map(\.name), ["做多", "做空"])

    // Empty values should throw
    XCTAssertThrowsError(try NotionFormPayload.buildPageBody(schema: schema, values: [:]))

    // Invalid number should throw
    XCTAssertThrowsError(try NotionFormPayload.buildPageBody(schema: schema, values: [
        "标的": .text("BTC"),
        "风险": .number("abc")
    ]))

    // Valid full payload
    let fixedDate = Date(timeIntervalSince1970: 1_760_000_000)
    let data = try NotionFormPayload.buildPageBody(schema: schema, values: [
        "标的": .text("BTCUSDT"),
        "方向": .select("做多"),
        "风险": .number("1,250.5"),
        "日期": .date(fixedDate, includeTime: false),
        "开单理由": .text("突破回踩确认"),
        "情绪": .multiSelect(["冷静"]),
        "复盘完成": .checkbox(true)
    ])
    let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    let parent = try XCTUnwrap(json["parent"] as? [String: Any])
    XCTAssertEqual(parent["type"] as? String, "data_source_id")
    XCTAssertEqual(parent["data_source_id"] as? String, "ds-trading-log")

    let props = try XCTUnwrap(json["properties"] as? [String: Any])
    XCTAssertEqual((props["方向"] as? [String: Any])?["select"] as? [String: String], ["name": "做多"])
    XCTAssertEqual((props["风险"] as? [String: Any])?["number"] as? Double, 1250.5)
    XCTAssertEqual((props["复盘完成"] as? [String: Any])?["checkbox"] as? Bool, true)
    let dateStart = ((props["日期"] as? [String: Any])?["date"] as? [String: String])?["start"]
    XCTAssertEqual(dateStart?.count, 10)
    let moodList = (props["情绪"] as? [String: Any])?["multi_select"] as? [[String: String]]
    XCTAssertEqual(moodList?.count, 1)
    XCTAssertEqual(moodList?.first?["name"], "冷静")

    // Custom field ordering preserves layout order and appends new fields at the end
    let reordered = NotionFormPayload.orderedFields(from: schema.fields, layout: NotionFieldLayout(order: ["情绪", "标的"], hidden: []))
    XCTAssertEqual(reordered.prefix(2).map(\.name), ["情绪", "标的"])
    XCTAssertEqual(reordered.count, schema.fields.count)

    // Files & date-with-time payload validation
    let localID = UUID()
    let extAttachment = NotionFileAttachment(id: UUID(), name: "chart.png", source: .externalURL("https://example.com/chart.png"))
    let localAttachment = NotionFileAttachment(id: localID, name: "shot.png", source: .localFile(path: "/tmp/shot.png", mime: "image/png"))
    let filesSchema = NotionDatabaseSchema(
        id: "ds-files",
        name: "附件表",
        url: nil,
        fields: [
            NotionFieldSchema(id: "f1", name: "截图", type: .files),
            NotionFieldSchema(id: "f2", name: "时间", type: .date)
        ]
    )
    let filesData = try NotionFormPayload.buildPageBody(
        schema: filesSchema,
        values: [
            "截图": .files([extAttachment, localAttachment]),
            "时间": .date(fixedDate, includeTime: true)
        ],
        uploadedFileIDs: [localID: "upload-123"]
    )
    let filesJSON = try XCTUnwrap(JSONSerialization.jsonObject(with: filesData) as? [String: Any])
    let filesProps = try XCTUnwrap(filesJSON["properties"] as? [String: Any])
    let fileItems = try XCTUnwrap((filesProps["截图"] as? [String: Any])?["files"] as? [[String: Any]])
    XCTAssertEqual(fileItems.count, 2)
    XCTAssertEqual(fileItems[0]["type"] as? String, "external")
    XCTAssertEqual(fileItems[1]["type"] as? String, "file_upload")
    let dateTimeStart = ((filesProps["时间"] as? [String: Any])?["date"] as? [String: String])?["start"]
    XCTAssertTrue((dateTimeStart?.count ?? 0) > 10)

    // Invalid external URL should throw
    let badAttachment = NotionFileAttachment(id: UUID(), name: "bad", source: .externalURL("ftp://example.com/a.png"))
    XCTAssertThrowsError(try NotionFormPayload.buildPageBody(schema: filesSchema, values: ["截图": .files([badAttachment])]))
}
