import AppKit
import ImageIO
final class ThumbnailCache { static let shared = ThumbnailCache()
    private let cache = NSCache<NSString, NSImage>()
    init() { cache.totalCostLimit = 8 * 1024 * 1024
        cache.countLimit = 16 }
    func removeAll() { cache.removeAllObjects() }
    private func key(for url: URL, maxPixel: Int) -> NSString { "\(url.path)#\(maxPixel)" as NSString }
    func remove(at url: URL, maxPixel: Int) { cache.removeObject(forKey: key(for: url, maxPixel: maxPixel)) }
    func image(at url: URL, maxPixel: Int = 600) -> NSImage? { let key = key(for: url, maxPixel: maxPixel)
        if let hit = cache.object(forKey: key) { return hit }
        guard let cg = Self.decode(url, maxPixel: maxPixel) else { return nil }
        let image = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height)); cache.setObject(image, forKey: key, cost: cg.bytesPerRow * cg.height)
        return image }

    static func decode(_ url: URL, maxPixel: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        return decode(source, maxPixel: maxPixel)
    }

    static func decode(_ data: Data, maxPixel: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        return decode(source, maxPixel: maxPixel)
    }

    private static func decode(_ source: CGImageSource, maxPixel: Int) -> CGImage? {
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel
        ] as CFDictionary)
    }
}
