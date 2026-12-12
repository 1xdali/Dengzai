import AppKit
import CoreGraphics
import Foundation
import SwiftUI

/// Shared fast paragraph splitter for both Specimen cards and Tweet cards.
enum CardPaginator {
    static func splitParagraph(_ paragraph: String, fits: (String) -> Bool) -> (String, String) {
        let chars = Array(paragraph)
        guard chars.count > 1 else { return (paragraph, "") }
        var low = 1
        var high = chars.count
        var best = 1
        while low <= high {
            let mid = (low + high) / 2
            if fits(String(chars[..<mid])) {
                best = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        var splitAt = best
        if best < chars.count {
            let floorIdx = max(1, best - 14)
            for i in stride(from: best, through: floorIdx, by: -1) {
                let c = chars[i - 1]
                if c.isWhitespace || "，。！？；：、.,!?;:".contains(c) {
                    splitAt = i
                    break
                }
            }
        }
        let head = String(chars[..<splitAt]).trimmingCharacters(in: .whitespaces)
        let tail = String(chars[splitAt...]).trimmingCharacters(in: .whitespaces)
        return (head.isEmpty ? String(chars[..<best]) : head, tail)
    }

    static func nonEmptyParagraphs(in text: String) -> [String] {
        text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            .map { String($0).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}

/// Shared zero-rasterization layout measurement & single-pass safe PNG rasterizer
/// for SpecimenCardView and TweetCardView.
@MainActor
enum CardRenderPipeline {
    nonisolated static let maxSafePixelHeight = 15_800

    /// Measures SwiftUI view height in points without rasterizing a CGImage bitmap.
    static func measureHeightPt<V: View>(_ view: V) -> CGFloat {
        let host = NSHostingView(rootView: view)
        host.layoutSubtreeIfNeeded()
        let h = host.fittingSize.height
        if h.isFinite && h > 0 { return h }
        let fallback = ImageRenderer(content: view)
        fallback.scale = 1.0
        return fallback.cgImage.map { CGFloat($0.height) } ?? .greatestFiniteMagnitude
    }

    /// Computes a safe scale under `maxPixelHeight` up front so ImageRenderer only runs once.
    static func renderSafely<V: View>(
        _ view: V,
        preferredScale: CGFloat,
        maxPixelHeight: Int = maxSafePixelHeight
    ) -> CGImage? {
        let heightPt = measureHeightPt(view)
        let effectiveScale: CGFloat
        if heightPt.isFinite && heightPt > 0 && heightPt * preferredScale > CGFloat(maxPixelHeight) {
            effectiveScale = max(0.25, (CGFloat(maxPixelHeight) / heightPt) * 0.98)
        } else {
            effectiveScale = preferredScale
        }
        let renderer = ImageRenderer(content: view)
        renderer.scale = effectiveScale
        if let cg = renderer.cgImage, cg.height <= maxPixelHeight {
            return cg
        }
        // Defensive fallback if measured height slightly underestimated final raster height.
        let retryScale = max(0.25, effectiveScale * 0.85)
        let retry = ImageRenderer(content: view)
        retry.scale = retryScale
        return retry.cgImage
    }
}
