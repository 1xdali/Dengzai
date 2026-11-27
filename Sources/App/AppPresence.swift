import AppKit
import Combine

enum AppPresence:String,CaseIterable,Identifiable {
    case both,dock,menuBar
    var id:String { rawValue }
    var title:String { switch self {case .both:return L("Dock 和菜单栏");case .dock:return L("仅 Dock");case .menuBar:return L("仅菜单栏")} }
}
@MainActor final class AppPresenceStore:ObservableObject {
    static let shared=AppPresenceStore()
    @Published var mode:AppPresence {
        didSet { UserDefaults.standard.set(mode.rawValue,forKey:"Dengzai.AppPresence") }
    }
    private init() { mode=AppPresence(rawValue:UserDefaults.standard.string(forKey:"Dengzai.AppPresence") ?? "") ?? .both }
}
