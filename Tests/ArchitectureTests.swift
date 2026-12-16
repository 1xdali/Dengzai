import AppKit
import SwiftUI

final class ArchitectureTests: XCTestCase {
    @MainActor func testArchitectureContracts() throws {
        // 1. ClockThemeID exhaustive parity with clockThemes & ClockInstrumentStyle.
        XCTAssertEqual(Set(ClockThemeID.allCases), Set(clockThemes.map(\.themeID)))
        for theme in clockThemes {
            XCTAssertEqual(theme.id, theme.themeID.rawValue)
            XCTAssertEqual(theme.instrument.themeID, theme.themeID)
            XCTAssertEqual(theme.instrument.id, theme.id)
        }

        // 2. Canonical HexColor round-trip fidelity across SwiftUI, AppKit, and CoreGraphics.
        for hex: UInt in [0x000000, 0xFFFFFF, 0x26D98B, 0xF5B041, 0x11151C] {
            XCTAssertEqual(Color(hex: hex).srgbHex, hex)
            XCTAssertEqual(NSColor(hex: hex).srgbHex, hex)
            XCTAssertEqual(CGColor.srgb(hex: hex).numberOfComponents, 4)
        }

        // 3. Unified AuxiliaryWindowControlling contract on AppDelegate.
        let suite = "dengzai-arch-aux-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let delegate = AppDelegate(clockModel: ClockModel(defaults: defaults), preferencesFrameName: nil)
        let expectedWindows: [any AuxiliaryWindowControlling] = [CardToasterWindow.shared]
        XCTAssertEqual(delegate.auxiliaryWindows.map(ObjectIdentifier.init), expectedWindows.map(ObjectIdentifier.init))

        // 4. 4pt-multiple Gestalt spacing hierarchy (strict inner < outer nesting).
        let scale = [Spacing.xxs, Spacing.xs, Spacing.sm, Spacing.md, Spacing.lg, Spacing.xl, Spacing.xxl]
        for value in scale {
            XCTAssertEqual(value.truncatingRemainder(dividingBy: Spacing.unit), 0)
        }
        for pair in zip(scale, scale.dropFirst()) {
            XCTAssertTrue(pair.0 < pair.1)
        }
        XCTAssertTrue(SettingsMetrics.rowPadding < SettingsMetrics.cardInset)
        XCTAssertTrue(SettingsMetrics.cardInset < SettingsMetrics.pageInset)
        XCTAssertTrue(SettingsMetrics.pageInset < SettingsMetrics.sectionGap)
    }
}
