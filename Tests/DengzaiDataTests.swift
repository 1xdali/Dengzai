import Foundation

func testDengzaiDataMigration() throws {
    let files = FileManager.default
    let support = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    defer { try? files.removeItem(at: support) }
    let paths = DengzaiData(support: support)
    for folder in DengzaiData.Folder.allCases {
        let legacy = support.appendingPathComponent(folder.legacyName).appendingPathComponent("nested")
        try files.createDirectory(at: legacy, withIntermediateDirectories: true)
        try Data(folder.legacyName.utf8).write(to: legacy.appendingPathComponent("saved"))
    }
    let drafts = paths.directory(.drafts).appendingPathComponent("nested")
    try files.createDirectory(at: drafts, withIntermediateDirectories: true)
    try Data("current".utf8).write(to: drafts.appendingPathComponent("saved"))
    let preview = support.appendingPathComponent("DengzaiAnswerBookPreview")
    try files.createDirectory(at: preview, withIntermediateDirectories: true)
    try paths.migrateLegacyFolders()
    try paths.migrateLegacyFolders()

    for folder in DengzaiData.Folder.allCases {
        precondition(!files.fileExists(atPath: support.appendingPathComponent(folder.legacyName).path))
        let destination = folder == .drafts ? paths.root.appendingPathComponent("Legacy/LearningNotes") : paths.directory(folder)
        let migrated = try Data(contentsOf: destination.appendingPathComponent("nested/saved"))
        precondition(migrated == Data(folder.legacyName.utf8))
    }
    let current = try Data(contentsOf: drafts.appendingPathComponent("saved"))
    precondition(current == Data("current".utf8))
    precondition(!files.fileExists(atPath: preview.path))
    precondition(files.fileExists(atPath: paths.root.appendingPathComponent("Legacy/DengzaiAnswerBookPreview").path))
}
