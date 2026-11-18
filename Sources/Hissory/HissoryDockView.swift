import AppKit
import SwiftUI

@MainActor enum HissoryAppIcons {
    private static let cache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 128
        return cache
    }()

    static func image(for bundle: String) -> NSImage? {
        guard !bundle.isEmpty else { return nil }
        let key = bundle as NSString
        if let image = cache.object(forKey: key) { return image }
        let workspace = NSWorkspace.shared
        let image = NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first?.icon
            ?? workspace.urlForApplication(withBundleIdentifier: bundle).map { workspace.icon(forFile: $0.path) }
        if let image { cache.setObject(image, forKey: key) }
        return image
    }
}

struct HissoryDockAppIcon: View {
    let bundle:String
    @State private var image:NSImage?
    var body: some View {
        Group {
            if let image { Image(nsImage:image).resizable().interpolation(.high) }
            else { Image(systemName:"app").resizable().scaledToFit().foregroundStyle(.secondary) }
        }.accessibilityHidden(true).task(id:bundle) {
            image = HissoryAppIcons.image(for: bundle)
        }
    }
}

enum HissorySnakeTrack {
    static func pellet(after phase:Double,round:Int,farther:Bool = false) -> Double? {
        var seed = UInt64(bitPattern:Int64(round)) &+ 73
        let targets = farther ? [0.43,0.88] : [0.18,0.46,0.78]
        for index in targets.indices {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            let fraction = targets[index] + Double((seed >> 32)%(farther ? 80 : 140))/1000
            if fraction > phase+0.012 { return fraction }
        }
        return nil
    }
    static func widePoints(size:CGSize,round:Int = 0) -> [CGPoint] {
        var seed = UInt64(bitPattern:Int64(round)) &* 6364136223846793005 &+ 73
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        let bend = 0.42 + Double((seed >> 32)%160)/1000
        let variants:[[(Double,Double)]] = [
            [(0.22,0.16),(0.86,0.16),(0.86,0.36),(bend,0.36),(bend,0.66),(0.86,0.66),(0.86,0.86),(0.14,0.86),(0.14,0.16)],
            [(0.22,0.16),(0.86,0.16),(0.86,0.86),(0.14,0.86),(0.14,0.66),(bend,0.66),(bend,0.36),(0.14,0.36),(0.14,0.16)],
            [(0.22,0.16),(0.86,0.16),(0.86,0.48),(0.66,0.48),(0.66,0.86),(0.14,0.86),(0.14,bend),(0.32,bend),(0.32,0.16)]
        ]
        var points = variants[Int((seed >> 24)%3)].map { CGPoint(x:$0.0*size.width,y:$0.1*size.height) }
        // Every route meets at the same point; the next lap never teleports.
        points.append(points[0]); return points
    }
    static func points(size:CGSize,round:Int = 0) -> [CGPoint] {
        if round != 0 {
            // Each lap uses a fresh deterministic shuffle of vertical turns.
            var seed = UInt64(bitPattern:Int64(round)) &* 6364136223846793005 &+ 1
            var result = [CGPoint(x:size.width*0.22,y:size.height*0.08)]
            for row in 0..<7 {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                let x = size.width*(0.35+Double((seed >> 32)%50)/100)
                let y = size.height*(0.06+Double(row)*0.14)
                result.append(CGPoint(x:x,y:result.last!.y))
                result.append(CGPoint(x:x,y:y))
            }
            result.append(CGPoint(x:size.width*0.22,y:result.last!.y))
            result.append(result[0]); return result
        }
        return basePoints(size:size)
    }
    private static func basePoints(size:CGSize) -> [CGPoint] {
        [(0.22,0.08),(0.76,0.08),(0.76,0.30),(0.32,0.30),(0.32,0.54),
         (0.76,0.54),(0.76,0.90),(0.10,0.90),(0.10,0.08),(0.22,0.08)]
            .map { CGPoint(x:$0.0*size.width,y:$0.1*size.height) }
    }
    static func point(at fraction:Double,points:[CGPoint]) -> CGPoint {
        let lengths = zip(points,points.dropFirst()).map { hypot($1.x-$0.x,$1.y-$0.y) }
        let total = lengths.reduce(0,+)
        var remaining = CGFloat(max(0,min(1,fraction)))*total
        for (i,length) in lengths.enumerated() {
            if remaining <= length && length > 0 {
                let t = remaining/length
                return CGPoint(x:points[i].x+(points[i+1].x-points[i].x)*t,y:points[i].y+(points[i+1].y-points[i].y)*t)
            }
            remaining -= length
        }
        return points.last ?? .zero
    }
}
