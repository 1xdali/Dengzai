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

func testLocalCredentialVaultEncryptionPermissionsAndRecovery() throws {
    let fm = FileManager.default
    let dir = fm.temporaryDirectory.appendingPathComponent("dengzai-vault-\(UUID().uuidString)", isDirectory: true)
    defer { try? fm.removeItem(at: dir) }

    let vault = LocalCredentialVault(directory: dir, machineIDProvider: { "MAC-TEST-UUID-A" })
    XCTAssertEqual(vault.read(CredentialVault.Key.notion), "")

    let secretToken = "ntn_test_super_secret_token_987654321"
    let flomoURL = "https://flomoapp.com/iwh/test/secret123/"
    try vault.write(secretToken, for: CredentialVault.Key.notion)
    try vault.write(flomoURL, for: CredentialVault.Key.flomo)

    // Verify encrypted at rest (no plaintext leak) and strict 0700 / 0600 POSIX permissions
    let rawText = String(decoding: try Data(contentsOf: vault.fileURL), as: UTF8.self)
    XCTAssertFalse(rawText.contains(secretToken))
    XCTAssertFalse(rawText.contains(flomoURL))
    let dirPerms = (try fm.attributesOfItem(atPath: dir.path)[.posixPermissions] as? NSNumber)?.intValue
    let filePerms = (try fm.attributesOfItem(atPath: vault.fileURL.path)[.posixPermissions] as? NSNumber)?.intValue
    XCTAssertEqual(dirPerms, 0o700)
    XCTAssertEqual(filePerms, 0o600)

    // Reload from disk with same machine ID -> exact values preserved
    let reloaded = LocalCredentialVault(directory: dir, machineIDProvider: { "MAC-TEST-UUID-A" })
    XCTAssertEqual(reloaded.read(CredentialVault.Key.notion), secretToken)
    XCTAssertEqual(reloaded.read(CredentialVault.Key.flomo), flomoURL)

    // Delete single key preserves sibling key
    try reloaded.delete(CredentialVault.Key.flomo)
    let afterDelete = LocalCredentialVault(directory: dir, machineIDProvider: { "MAC-TEST-UUID-A" })
    XCTAssertEqual(afterDelete.read(CredentialVault.Key.notion), secretToken)
    XCTAssertEqual(afterDelete.read(CredentialVault.Key.flomo), "")

    // Foreign machine ID cannot decrypt and safely recovers by backing up unreadable vault on next write
    let foreign = LocalCredentialVault(directory: dir, machineIDProvider: { "MAC-OTHER-UUID-B" })
    XCTAssertEqual(foreign.read(CredentialVault.Key.notion), "")
    try foreign.write("ntn_new_machine_token", for: CredentialVault.Key.notion)
    let backups = try fm.contentsOfDirectory(atPath: dir.path).filter { $0.hasPrefix("credentials.vault.corrupted-") }
    XCTAssertEqual(backups.count, 1)
    let foreignReloaded = LocalCredentialVault(directory: dir, machineIDProvider: { "MAC-OTHER-UUID-B" })
    XCTAssertEqual(foreignReloaded.read(CredentialVault.Key.notion), "ntn_new_machine_token")
}
