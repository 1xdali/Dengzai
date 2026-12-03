import AppKit

struct CardDraftPhoto {
    enum Source { case file(URL), data(Data), image(NSImage) }
    let original: NSImage
    let preview: NSImage

    static func prepare(_ source: Source) -> Self? {
        let origCG: CGImage?
        let prevCG: CGImage?
        switch source {
        case .file(let url):
            origCG = ThumbnailCache.decode(url, maxPixel: 1600)
            prevCG = ThumbnailCache.decode(url, maxPixel: 512)
        case .data(let data):
            origCG = ThumbnailCache.decode(data, maxPixel: 1600)
            prevCG = ThumbnailCache.decode(data, maxPixel: 512)
        case .image(let image):
            origCG = rasterize(image, maxPixel: 1600)
            prevCG = rasterize(image, maxPixel: 512)
        }
        guard let origCG else { return nil }
        let p = prevCG ?? origCG
        return Self(
            original: NSImage(cgImage: origCG, size: NSSize(width: origCG.width, height: origCG.height)),
            preview: NSImage(cgImage: p, size: NSSize(width: p.width, height: p.height))
        )
    }

    private static func rasterize(_ image: NSImage, maxPixel: Int) -> CGImage? {
        guard let src = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let maxDim = max(src.width, src.height)
        if maxDim <= maxPixel { return src }
        let scale = Double(maxPixel) / Double(maxDim)
        let w = max(1, Int((Double(src.width) * scale).rounded()))
        let h = max(1, Int((Double(src.height) * scale).rounded()))
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(src, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage()
    }
}
