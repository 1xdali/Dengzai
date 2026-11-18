import AppKit
import SwiftUI

/// Count visible icon pixels, including neutral backgrounds. No green tint or
/// saturation preference: the largest color region wins, not the brightest one.
enum HissoryDominantColor {
    static func rgb(pixels:[UInt8]) -> UInt? { ranked(pixels:pixels).first }
    static func ranked(pixels:[UInt8]) -> [UInt] {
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
        let ordered = buckets.sorted { a,b in a.value.count == b.value.count ? a.key < b.key : a.value.count > b.value.count }
        var result:[UInt] = []
        for bucket in ordered {
            let v = bucket.value
            let rgb = UInt((v.r/v.count)<<16 | (v.g/v.count)<<8 | v.b/v.count)
            if !result.contains(where:{ distance($0,rgb) < 48 }) { result.append(rgb) }
        }
        return result
    }
    static func distance(_ a:UInt,_ b:UInt) -> Double {
        var sum = 0.0
        for shift in [16,8,0] {
            let first = Double((a >> shift)&255)
            let second = Double((b >> shift)&255)
            let delta = first-second
            sum += delta*delta
        }
        return sqrt(sum)
    }
    static func neutral(_ rgb:UInt) -> Int {
        let channels = [16,8,0].map { Int((rgb >> $0)&255) }
        if channels.min()! > 210 { return 1 }
        if channels.max()! < 55 { return -1 }
        return 0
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
    @Published private(set) var rankedValues:[String:[UInt]] = [:]
    private var pending = Set<String>()
    private var attempted = Set<String>()
    static func override(bundle:String,name:String = "") -> UInt? {
        switch bundle.lowercased() {
        case "notion.id": return 0xFFFFFF
        case "com.apple.safari": return 0x3287D9
        case "com.tencent.xinwechat": return 0x30B854
        case "com.t3tools.t3code", "local.t3": return 0x8C8C8C
        default:
            if name == "确定没有" || name == "未知应用" || bundle.isEmpty { return 0x000000 }
            return nil
        }
    }
    func color(bundle:String) -> Color { Color(hex:Self.override(bundle:bundle) ?? values[bundle] ?? 0x000000) }
    func bookSpineColors(_ sessions:[HissorySession]) -> [String:UInt] {
        var colors:[String:UInt] = [:]
        for bundle in Set(sessions.map(\.bundle)) {
            let ranked = rankedValues[bundle] ?? []
            let chromatic = ranked.first { rgb in
                let channels = [16,8,0].map { Int((rgb >> $0) & 255) }
                return channels.reduce(0,max) - channels.reduce(255,min) >= 40
            }
            colors[bundle] = Self.override(bundle:bundle) ?? chromatic ?? ranked.first ?? 0x888888
        }
        return colors
    }
    func resolved(_ sessions:[HissorySession]) -> [UUID:UInt] {
        var result:[UUID:UInt] = [:]
        var previous:UInt?
        var previousBundle:String?
        for session in sessions {
            if let fixed = Self.override(bundle:session.bundle,name:session.app) {
                result[session.id] = fixed; previous = fixed; previousBundle = session.bundle
                continue
            }
            let ranked = rankedValues[session.bundle] ?? [0x000000]
            var rgb = ranked.first ?? 0x000000
            if let previous,previousBundle != session.bundle,
               HissoryDominantColor.neutral(rgb) != 0,
               HissoryDominantColor.neutral(previous) == HissoryDominantColor.neutral(rgb),ranked.count > 1 {
                rgb = ranked[1]
            }
            result[session.id] = rgb
            previous = rgb; previousBundle = session.bundle
        }
        return result
    }
    func load(_ bundles:Set<String>) async {
        for bundle in bundles where !attempted.contains(bundle) && !pending.contains(bundle) {
            pending.insert(bundle); attempted.insert(bundle)
            if let icon = HissoryAppIcons.image(for: bundle), let pixels = HissoryDominantColor.pixels(image:icon) {
                let ranked = await Task.detached(priority:.utility) { HissoryDominantColor.ranked(pixels:pixels) }.value
                rankedValues[bundle] = ranked
                if let rgb = ranked.first { values[bundle] = rgb }
            }
            pending.remove(bundle)
        }
    }
}
