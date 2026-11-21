import Foundation

struct DengzaiData {
    static let current = DengzaiData(support: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0])

    enum Folder: String, CaseIterable {
        case drafts = "Drafts"
        case flight = "Flight"
        case hissory = "Hissory"
        case answerBook = "AnswerBook"
        case waterDrop = "WaterDropPlanet"
        case plugins = "Plugins"

        var legacyName: String {
            switch self {
            case .drafts: return "LearningNotes"
            case .flight: return "DengzaiFlights"
            case .hissory: return "DengzaiHissory"
            case .answerBook: return "DengzaiAnswerBook"
            case .waterDrop: return "DengzaiWaterDropPlanet"
            case .plugins: return "DengzaiPlugins"
            }
        }
    }

    let support: URL
    var root: URL { support.appendingPathComponent("Dengzai", isDirectory: true) }

    func directory(_ folder: Folder) -> URL { root.appendingPathComponent(folder.rawValue, isDirectory: true) }

    @discardableResult
    func trashLocalData() throws -> URL? {
        try migrateLegacyFolders()
        let files = FileManager.default
        // The history loader can still import this file when no current history exists.
        let legacyHistory = support.appendingPathComponent("HissoryPhosphor/sessions.json")
        if files.fileExists(atPath: legacyHistory.path) {
            let backups = root.appendingPathComponent("Legacy", isDirectory: true)
            try files.createDirectory(at: backups, withIntermediateDirectories: true)
            try files.moveItem(at: legacyHistory, to: backups.appendingPathComponent("HissoryPhosphor-\(UUID().uuidString).json"))
        }
        var trashedURL: NSURL?
        try files.trashItem(at: root, resultingItemURL: &trashedURL)
        return trashedURL as URL?
    }

    func migrateLegacyFolders() throws {
        let files = FileManager.default
        try files.createDirectory(at: root, withIntermediateDirectories: true)
        let backups = root.appendingPathComponent("Legacy", isDirectory: true)
        func move(_ name: String, to destination: URL) throws {
            let source = support.appendingPathComponent(name, isDirectory: true)
            guard files.fileExists(atPath: source.path) else { return }
            if files.fileExists(atPath: destination.path) {
                try files.createDirectory(at: backups, withIntermediateDirectories: true)
                let backup = backups.appendingPathComponent(name, isDirectory: true)
                let target = files.fileExists(atPath: backup.path)
                    ? backups.appendingPathComponent("\(name)-\(UUID().uuidString)", isDirectory: true) : backup
                try files.moveItem(at: source, to: target)
            } else {
                try files.moveItem(at: source, to: destination)
            }
        }
        for folder in Folder.allCases { try move(folder.legacyName, to: directory(folder)) }
        let preview = "DengzaiAnswerBookPreview"
        if files.fileExists(atPath: support.appendingPathComponent(preview).path) {
            try files.createDirectory(at: backups, withIntermediateDirectories: true)
            try move(preview, to: backups.appendingPathComponent(preview, isDirectory: true))
        }
    }
}
