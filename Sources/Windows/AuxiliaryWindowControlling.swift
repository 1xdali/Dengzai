import Foundation

/// Shared key-window & dismissal contract for standalone auxiliary windows
/// (settings and plugin panels) coordinated by `AppDelegate`.
@MainActor protocol AuxiliaryWindowControlling: AnyObject {
    var isKey: Bool { get }
    @discardableResult func closeIfKey() -> Bool
}
