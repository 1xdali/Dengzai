import Foundation
struct AppleNotesFolder: Identifiable, Codable, Equatable, Hashable { var id: String
    var name: String; var account: String
    var displayName: String { if account.isEmpty || account == "iCloud" { return name }
        return "\(name) (\(account))" } }
struct AppleNotesTarget: Codable, Equatable { var folderID: String
    var folderName: String; var accountName: String
    static let preferenceKey = "Dengzai.AppleNotesTarget"
    static let `default` = AppleNotesTarget(folderID: "", folderName: "默认备忘录", accountName: "")
    var isDefault: Bool { folderID.isEmpty }
    var displayName: String { if folderName.isEmpty || folderID.isEmpty { return L("默认备忘录") }
        if accountName.isEmpty || accountName == "iCloud" { return folderName }
        return "\(folderName) (\(accountName))" }
    static func load(defaults: UserDefaults = .standard) -> AppleNotesTarget { guard let data = defaults.data(forKey: preferenceKey), let target = try? JSONDecoder().decode(AppleNotesTarget.self, from: data) else { return .default }
        return target }
    func persist(defaults: UserDefaults = .standard) { if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.preferenceKey) } } }
enum NoteService: String, Codable, CaseIterable {
    case appleNotes = "appleNotes"
    case notion = "notion"
    case flomo
    case obsidian
    case cardToaster
    static let preferenceKey = "Dengzai.NoteService"
    var displayName: String { switch self {
        case .notion: return "Notion"
        case .appleNotes: return L("Apple 备忘录")
        case .flomo: return "flomo"
        case .obsidian: return "Obsidian"
        case .cardToaster: return L("吐卡机") } }
    static func load(defaults: UserDefaults = .standard) -> NoteService { if let raw = defaults.string(forKey: preferenceKey), let service = NoteService(rawValue: raw) { return service }
        return .notion }
    func persist(defaults: UserDefaults = .standard) { defaults.set(rawValue, forKey: Self.preferenceKey) } }
