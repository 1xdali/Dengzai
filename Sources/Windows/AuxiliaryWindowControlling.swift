import Foundation
@MainActor protocol AuxiliaryWindowControlling: AnyObject { var isKey: Bool { get }
    @discardableResult func closeIfKey() -> Bool }
