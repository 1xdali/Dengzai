import AppKit
import Combine
import ServiceManagement

enum LoginItemState {
    case off, enabled, requiresApproval, unavailable
    var requested: Bool { self == .enabled || self == .requiresApproval }
}

@MainActor protocol LoginItemManaging {
    var state: LoginItemState { get }
    func register() throws
    func unregister() async throws
    func openSettings()
}

@MainActor struct SystemLoginItemService: LoginItemManaging {
    var state: LoginItemState {
        switch SMAppService.mainApp.status {
        case .notRegistered: return .off
        case .enabled: return .enabled
        case .requiresApproval: return .requiresApproval
        case .notFound: return .unavailable
        @unknown default: return .unavailable
        }
    }
    func register() throws { try SMAppService.mainApp.register() }
    func unregister() async throws { try await SMAppService.mainApp.unregister() }
    func openSettings() { SMAppService.openSystemSettingsLoginItems() }
}

@MainActor final class LaunchAtLoginStore: ObservableObject {
    static let shared = LaunchAtLoginStore(service: SystemLoginItemService())
    @Published private(set) var state: LoginItemState
    @Published private(set) var busy = false
    @Published private(set) var message: String?
    private let service: any LoginItemManaging
    init(service: any LoginItemManaging) {
        self.service = service
        state = service.state // Reading never registers a login item.
    }
    func refresh() { state = service.state }
    func openSettings() { service.openSettings() }
    func setEnabled(_ enabled: Bool) async {
        guard !busy else { return }
        busy = true; message = nil
        defer { refresh(); busy = false }
        await Task.yield()
        do {
            if enabled {
                if !service.state.requested { try service.register() }
            } else if service.state.requested {
                try await service.unregister()
            }
            if enabled && !service.state.requested { message = L("系统尚未启用，请在登录项中检查。") }
        } catch {
            message = L("未能更新开机自启动，请稍后重试。")
        }
    }
}
