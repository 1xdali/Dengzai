import CoreGraphics

/// Global 4pt-grid spacing tokens grounded in Gestalt principles
/// (Proximity, Common Region, and strict inner < outer nesting hierarchy).
///
/// Every token is a multiple of `unit` (4pt) and monotonically increasing:
/// `xxs (4) < xs (8) < sm (12) < md (16) < lg (20) < xl (24) < xxl (32)`.
enum Spacing {
    /// Base grid quantum (4pt).
    static let unit: CGFloat = 4

    /// 4pt — Atomic coupling: icon ↔ label, title ↔ subtitle, badge ↔ value, dock micro-inset.
    static let xxs: CGFloat = 4

    /// 8pt — Related peers & Common Region: sibling chips/pills, section title → card, compact row vertical padding.
    static let xs: CGFloat = 8

    /// 12pt — Grouped sub-blocks: Bento card gutter, stacked rows/controls inside a card, icon ↔ text block.
    static let sm: CGFloat = 12

    /// 16pt — Container enclosure: standard card padding, peer card spacing, split workbench gap.
    static let md: CGFloat = 16

    /// 20pt — Page breathing room: outer horizontal and bottom page margins.
    static let lg: CGFloat = 20

    /// 24pt — Distinct functional sections: vertical separation between unrelated top-level groups.
    static let xl: CGFloat = 24

    /// 32pt — Major layout breaks: hero stage or onboarding structural separation.
    static let xxl: CGFloat = 32
}
