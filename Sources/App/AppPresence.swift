import AppKit
import Combine

enum AppPresence:String,CaseIterable,Identifiable {
    case both,dock,menuBar
    var id:String { rawValue }
    var title:String { switch self {case .both:return "Dock and Menu Bar";case .dock:return "Dock Only";case .menuBar:return "Menu Bar Only"} }
}
@MainActor final class AppPresenceStore:ObservableObject {
    static let shared=AppPresenceStore()
    @Published var mode:AppPresence {
        didSet { UserDefaults.standard.set(mode.rawValue,forKey:"Dengzai.AppPresence") }
    }
    private init() { mode=AppPresence(rawValue:UserDefaults.standard.string(forKey:"Dengzai.AppPresence") ?? "") ?? .both }
}
