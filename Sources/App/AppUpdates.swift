import Foundation
#if canImport(Sparkle)
import Sparkle
#endif

@MainActor enum AppUpdates {
    #if canImport(Sparkle)
    private static let controller = SPUStandardUpdaterController(
        startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil
    )
    #endif

    static var available: Bool {
        #if canImport(Sparkle)
        return Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil
        #else
        return false
        #endif
    }

    static func check() {
        #if canImport(Sparkle)
        guard available else { return }
        controller.checkForUpdates(nil)
        #endif
    }
}
