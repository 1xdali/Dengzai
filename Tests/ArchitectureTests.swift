import AppKit
import SwiftUI

final class ArchitectureTests: XCTestCase {
    @MainActor func testArchitectureContracts() {
        // 1. FeaturePluginID canonical uniqueness and format validity.
        let ids = FeaturePluginID.allCases.map(\.rawValue)
        XCTAssertEqual(ids.count, 9)
        XCTAssertEqual(Set(ids).count, ids.count)
        for id in ids {
            XCTAssertTrue(PluginFiles.isValidID(id))
        }

        // 2. ClockThemeID exhaustive parity with clockThemes & ClockInstrumentStyle.
        XCTAssertEqual(Set(ClockThemeID.allCases), Set(clockThemes.map(\.themeID)))
        for theme in clockThemes {
            XCTAssertEqual(theme.id, theme.themeID.rawValue)
            XCTAssertEqual(theme.instrument.themeID, theme.themeID)
            XCTAssertEqual(theme.instrument.id, theme.id)
        }

        // 3. Canonical HexColor round-trip fidelity across SwiftUI, AppKit, and CoreGraphics.
        for hex: UInt in [0x000000, 0xFFFFFF, 0x26D98B, 0xF5B041, 0x11151C] {
            XCTAssertEqual(Color(hex: hex).srgbHex, hex)
            XCTAssertEqual(NSColor(hex: hex).srgbHex, hex)
            XCTAssertEqual(CGColor.srgb(hex: hex).numberOfComponents, 4)
        }

        // 4. Unified AuxiliaryWindowControlling contract on AppDelegate.
        let suite = "dengzai-arch-aux-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let delegate = AppDelegate(clockModel: ClockModel(defaults: defaults), preferencesFrameName: nil)
        XCTAssertEqual(delegate.auxiliaryWindows.count, 5)
        XCTAssertFalse(CalcPadWindow.shared.closeIfKey())
        XCTAssertFalse(FitnessWindow.shared.closeIfKey())
    }
}
