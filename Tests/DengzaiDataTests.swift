import Foundation

func testDengzaiDataMigration() throws {
    let files = FileManager.default
    let support = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    defer { try? files.removeItem(at: support) }
    let paths = DengzaiData(support: support)
    for folder in DengzaiData.Folder.allCases {
        guard let name = folder.legacyName else { continue }
        let legacy = support.appendingPathComponent(name).appendingPathComponent("nested")
        try files.createDirectory(at: legacy, withIntermediateDirectories: true)
        try Data(name.utf8).write(to: legacy.appendingPathComponent("saved"))
    }
    let drafts = paths.directory(.drafts).appendingPathComponent("nested")
    try files.createDirectory(at: drafts, withIntermediateDirectories: true)
    try Data("current".utf8).write(to: drafts.appendingPathComponent("saved"))
    let preview = support.appendingPathComponent("DengzaiAnswerBookPreview")
    try files.createDirectory(at: preview, withIntermediateDirectories: true)
    try paths.migrateLegacyFolders()
    try paths.migrateLegacyFolders()

    for folder in DengzaiData.Folder.allCases {
        guard let name = folder.legacyName else { continue }
        precondition(!files.fileExists(atPath: support.appendingPathComponent(name).path))
        let destination = folder == .drafts ? paths.root.appendingPathComponent("Legacy/Drafts") : paths.directory(folder)
        let migrated = try Data(contentsOf: destination.appendingPathComponent("nested/saved"))
        precondition(migrated == Data(name.utf8))
    }
    let current = try Data(contentsOf: drafts.appendingPathComponent("saved"))
    precondition(current == Data("current".utf8))
    precondition(!files.fileExists(atPath: preview.path))
    precondition(files.fileExists(atPath: paths.root.appendingPathComponent("Legacy/DengzaiAnswerBookPreview").path))
}

func testDengzaiPreferenceMigration() throws {
    let domain = "dengzai-migration-\(UUID())"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }
    defaults.setPersistentDomain([
        "LearningNotes.Theme.preset": "pixel",
        "LearningNotes.TitleIncludesDate": true,
        "LearningNotes.NoteService": "notion",
        "Dengzai.NoteService": "flomo",
        "NSWindow Frame LearningNotes.EditorWindow": "100 100 300 400 0 0 1000 800",
        "unrelated": "keep"
    ], forName: domain)
    DengzaiData.migratePreferences(in: defaults, domain: domain)
    DengzaiData.migratePreferences(in: defaults, domain: domain)
    let migrated = try XCTUnwrap(defaults.persistentDomain(forName: domain))
    XCTAssertEqual(migrated["Dengzai.Theme.preset"] as? String, "pixel")
    XCTAssertEqual(migrated["Dengzai.TitleIncludesDate"] as? Bool, true)
    XCTAssertEqual(migrated["Dengzai.NoteService"] as? String, "flomo")
    XCTAssertEqual(migrated["NSWindow Frame Dengzai.EditorWindow"] as? String, "100 100 300 400 0 0 1000 800")
    XCTAssertEqual(migrated["unrelated"] as? String, "keep")
    XCTAssertTrue(migrated.keys.allSatisfy { !$0.contains("LearningNotes") })
}
