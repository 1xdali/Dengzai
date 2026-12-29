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
    let reordered = NotionFormPayload.orderedFields(from: schema.fields, layout: NotionFieldLayout(order: ["情绪", "标的", "情绪"], hidden: []))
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


@MainActor func testNotionFormSubmissionRecovery() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }

    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [StubProtocol.self]
    let session = URLSession(configuration: configuration)
    defer { session.invalidateAndCancel() }
    weak var submittingStore: NotionFormStore?
    func makeStore(at root: URL) -> NotionFormStore {
        NotionFormStore(directory: root, readToken: { "test-token" }, makeClient: { token in
            NotionClient(token: token, session: session, waitForRetry: { _ in
                await MainActor.run {
                    submittingStore?.clearForm()
                    submittingStore?.setValue(.text("should not replace the draft"), for: "标题")
                }
            })
        })
    }

    let schema = NotionDatabaseSchema(id: "form-a", name: "表格 A", url: nil,
                                      fields: [
                                        NotionFieldSchema(id: "file", name: "附件", type: .files),
                                        NotionFieldSchema(id: "title", name: "标题", type: .title)
                                      ])
    let submittedTitle = NotionFieldValue.text("第一次提交")
    let store = makeStore(at: directory)
    submittingStore = store
    defer { submittingStore = nil }
    store.schema = schema
    // Fresh form starts completely empty (no auto-dated title) and pins title as the first row.
    XCTAssertEqual(store.formFields.first?.type, .title)
    XCTAssertEqual(store.filledFieldCount, 0)
    XCTAssertFalse(store.hasAnyInput)
    store.setBodyMarkdown("补充备注")
    XCTAssertTrue(store.hasAnyInput)
    store.clearForm()
    XCTAssertEqual(store.bodyMarkdown, "")
    XCTAssertFalse(store.hasAnyInput)

    // Checkbox fields count as filled (whether on or off) once the user starts filling the form.
    let checkboxSchema = NotionDatabaseSchema(id: "db-cb", name: "复盘表", url: nil,
                                              fields: [
                                                NotionFieldSchema(id: "t", name: "标的", type: .title),
                                                NotionFieldSchema(id: "c", name: "上头 (纪律)", type: .checkbox)
                                              ])
    store.schema = checkboxSchema
    XCTAssertEqual(store.filledFieldCount, 0)
    XCTAssertFalse(store.hasAnyInput)
    store.setValue(.text("BTC"), for: "标的")
    XCTAssertEqual(store.filledFieldCount, 2)
    store.setValue(.checkbox(true), for: "上头 (纪律)")
    XCTAssertEqual(store.filledFieldCount, 2)
    store.setValue(.checkbox(false), for: "上头 (纪律)")
    XCTAssertEqual(store.filledFieldCount, 2)
    store.clearForm()
    XCTAssertEqual(store.filledFieldCount, 0)
    XCTAssertFalse(store.hasAnyInput)
    store.schema = schema
    // Applying a record initializes the field values through the store's normal draft API.
    store.applyRecordTemplate(NotionFormRecord(id: UUID(), databaseID: schema.id, databaseName: schema.name,
                                               title: "初稿", summary: "", pageURL: "", createdAt: Date(),
                                               values: ["标题": submittedTitle]))
    store.setBodyMarkdown("待确认的正文")

    StubProtocol.requests = 0
    let attachment = directory.appendingPathComponent("attachment.txt")
    try Data("small file".utf8).write(to: attachment)
    store.addLocalFile(url: attachment, to: "附件")
    guard case .files(let attachments) = store.values["附件"] else { fatalError("Expected a staged attachment") }
    let attachmentID = try XCTUnwrap(attachments.first).id
    let file = try FileHandle(forWritingTo: attachment)
    try file.truncate(atOffset: UInt64(MediaFiles.maximumBytes + 1))
    try file.close()
    XCTAssertFalse(await store.submit())
    XCTAssertEqual(StubProtocol.requests, 0)
    XCTAssertEqual(store.values["附件"], .files(attachments))
    XCTAssertFalse(store.awaitingSubmissionConfirmation)
    store.removeAttachment(attachmentID, from: "附件")

    StubProtocol.statuses = [429, 503]
    await store.submit()
    XCTAssertTrue(store.awaitingSubmissionConfirmation)
    XCTAssertEqual(store.values["标题"], submittedTitle)
    XCTAssertEqual(StubProtocol.requests, 2)

    let reopened = makeStore(at: directory)
    XCTAssertTrue(reopened.awaitingSubmissionConfirmation)
    XCTAssertEqual(reopened.schema, schema)
    XCTAssertEqual(reopened.values["标题"], submittedTitle)
    XCTAssertEqual(reopened.bodyMarkdown, "待确认的正文")
    await reopened.submit()
    XCTAssertEqual(StubProtocol.requests, 2)

    reopened.resolvePendingSubmission(keepDraft: true)
    XCTAssertFalse(reopened.awaitingSubmissionConfirmation)
    XCTAssertEqual(reopened.values["标题"], submittedTitle)
    StubProtocol.statuses = [400]
    await reopened.submit()
    XCTAssertFalse(reopened.awaitingSubmissionConfirmation)
    XCTAssertEqual(reopened.values["标题"], submittedTitle)

    StubProtocol.statuses = [200]
    await reopened.submit()
    XCTAssertFalse(reopened.awaitingSubmissionConfirmation)
    XCTAssertEqual(reopened.records.first?.title, "第一次提交")
    XCTAssertEqual(reopened.values["标题"], .text(""))
    XCTAssertEqual(reopened.bodyMarkdown, "")
    XCTAssertFalse(reopened.hasAnyInput)
    let finished = makeStore(at: directory)
    XCTAssertEqual(finished.records.first?.title, "第一次提交")
    XCTAssertFalse(finished.awaitingSubmissionConfirmation)
}
