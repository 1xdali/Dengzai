import Foundation

struct DengzaiData {
    #if FITNESS_PREVIEW
    static let current = DengzaiData(support: Bundle.main.bundleURL.deletingLastPathComponent()
        .appendingPathComponent(Bundle.main.bundleIdentifier == "local.dali.dengzai.fitness-verification"
            ? "VerificationData" : "PreviewData", isDirectory: true))
    #else
    static let current = DengzaiData(support: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0])
    #endif

    static func migratePreferences(in defaults: UserDefaults, domain: String) {
        guard let saved = defaults.persistentDomain(forName: domain) else { return }
        var migrated = saved
        var changed = false
        for (old, new) in [("LearningNotes.", "Dengzai."), ("NSWindow Frame LearningNotes.", "NSWindow Frame Dengzai.")] {
            for (key, value) in saved where key.hasPrefix(old) {
                let destination = new + key.dropFirst(old.count)
                if migrated[destination] == nil { migrated[destination] = value }
                migrated.removeValue(forKey: key)
                changed = true
            }
        }
        if changed { defaults.setPersistentDomain(migrated, forName: domain) }
    }

    enum Folder: String, CaseIterable {
        case drafts = "Drafts"
        case flight = "Flight"
        case hissory = "Hissory"
        case answerBook = "AnswerBook"
        case waterDrop = "WaterDropPlanet"
        case ambientLight = "AmbientLight"
        case fitnessCollection = "FitnessCollection"
        case plugins = "Plugins"

        var legacyName: String? {
            switch self {
            case .drafts: return "LearningNotes"
            case .flight: return "DengzaiFlights"
            case .hissory: return "DengzaiHissory"
            case .answerBook: return "DengzaiAnswerBook"
            case .waterDrop: return "DengzaiWaterDropPlanet"
            case .ambientLight: return "DengzaiAmbientLight"
            case .fitnessCollection: return nil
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
        func move(_ name: String, to destination: URL, archiveAs: String? = nil) throws {
            let source = support.appendingPathComponent(name, isDirectory: true)
            guard files.fileExists(atPath: source.path) else { return }
            if files.fileExists(atPath: destination.path) {
                try files.createDirectory(at: backups, withIntermediateDirectories: true)
                let archiveName = archiveAs ?? name
                let backup = backups.appendingPathComponent(archiveName, isDirectory: true)
                let target = files.fileExists(atPath: backup.path)
                    ? backups.appendingPathComponent("\(archiveName)-\(UUID().uuidString)", isDirectory: true) : backup
                try files.moveItem(at: source, to: target)
            } else {
                try files.moveItem(at: source, to: destination)
            }
        }
        for folder in Folder.allCases {
            guard let name = folder.legacyName else { continue }
            try move(name, to: directory(folder), archiveAs: folder == .drafts ? "Drafts" : nil)
        }
        let preview = "DengzaiAnswerBookPreview"
        if files.fileExists(atPath: support.appendingPathComponent(preview).path) {
            try files.createDirectory(at: backups, withIntermediateDirectories: true)
            try move(preview, to: backups.appendingPathComponent(preview, isDirectory: true))
        }
    }
}
