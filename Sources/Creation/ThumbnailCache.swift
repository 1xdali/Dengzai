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
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: maxPixel
              ] as CFDictionary)
        else { return nil }
        let image = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height)); cache.setObject(image, forKey: key, cost: cg.bytesPerRow * cg.height)
        return image } }
