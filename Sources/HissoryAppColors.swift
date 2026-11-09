import AppKit
import SwiftUI

/// Count visible icon pixels, including neutral backgrounds. No green tint or
/// saturation preference: the largest color region wins, not the brightest one.
enum HissoryDominantColor {
    static func rgb(pixels:[UInt8]) -> UInt? {
        var buckets:[Int:(count:Int,r:Int,g:Int,b:Int)] = [:]
        for i in stride(from:0,to:pixels.count-3,by:4) {
            let alpha = Int(pixels[i+3])
            guard alpha >= 128 else { continue }
            let r = min(255,Int(pixels[i])*255/alpha)
            let g = min(255,Int(pixels[i+1])*255/alpha)
            let b = min(255,Int(pixels[i+2])*255/alpha)
            let key = (r >> 4) << 8 | (g >> 4) << 4 | (b >> 4)
            let old = buckets[key] ?? (0,0,0,0)
            buckets[key] = (old.count+1,old.r+r,old.g+g,old.b+b)
        }
        guard let winner = buckets.max(by:{ a,b in a.value.count == b.value.count ? a.key > b.key : a.value.count < b.value.count })?.value else { return nil }
        return UInt((winner.r/winner.count)<<16 | (winner.g/winner.count)<<8 | winner.b/winner.count)
    }
    static func pixels(image:NSImage) -> [UInt8]? {
        var rect = CGRect(origin:.zero,size:image.size)
        guard let source = image.cgImage(forProposedRect:&rect,context:nil,hints:nil) else { return nil }
        let width = 48, height = 48
        var pixels = [UInt8](repeating:0,count:width*height*4)
        let success = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data:buffer.baseAddress,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { return false }
            context.draw(source,in:CGRect(x:0,y:0,width:width,height:height)); return true
        }
        return success ? pixels : nil
    }
}

@MainActor final class HissoryAppColors: ObservableObject {
    @Published private(set) var values:[String:UInt] = [:]
    private var pending = Set<String>()
    private var attempted = Set<String>()
    func color(bundle:String) -> Color { values[bundle].map { Color(hex:$0) } ?? Color.gray }
    func load(_ bundles:Set<String>) async {
        for bundle in bundles where !attempted.contains(bundle) && !pending.contains(bundle) {
            pending.insert(bundle); attempted.insert(bundle)
            let running = NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier == bundle }
            let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier:bundle)
            let icon = running?.icon ?? url.map { NSWorkspace.shared.icon(forFile:$0.path) }
            if let icon, let pixels = HissoryDominantColor.pixels(image:icon) {
                let rgb = await Task.detached(priority:.utility) { HissoryDominantColor.rgb(pixels:pixels) }.value
                if let rgb { values[bundle] = rgb }
            }
            pending.remove(bundle)
        }
    }
}
