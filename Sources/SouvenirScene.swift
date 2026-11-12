import SwiftUI

/// Original city postcards, painted on a 72 × 54 grid. No image files or network.
/// Rectangles and scan-converted polygons keep every edge on the pixel lattice.
struct SouvenirScene {
    static let width = 72, height = 54
    var pixels = [UInt32](repeating: 0, count: width * height)
    mutating func box(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ color: UInt32) {
        let left = max(0, x), right = min(Self.width, x+w)
        let top = max(0, y), bottom = min(Self.height, y+h)
        guard left < right, top < bottom else { return }
        for yy in top..<bottom {
            for xx in left..<right { pixels[yy*Self.width+xx] = color }
        }
    }
    mutating func polygon(_ points: [(Int, Int)], _ color: UInt32) {
        for y in 0..<Self.height {
            var crossings: [Double] = []
            for i in points.indices {
                let a = points[i], b = points[(i+1) % points.count]
                let scan = Double(y) + 0.5
                if (Double(a.1) <= scan && Double(b.1) > scan) || (Double(b.1) <= scan && Double(a.1) > scan) {
                    crossings.append(Double(a.0) + (scan-Double(a.1))*Double(b.0-a.0)/Double(b.1-a.1))
                }
            }
            crossings.sort()
            for i in stride(from: 0, to: crossings.count-1, by: 2) {
                let left = Int(ceil(crossings[i]-0.5)), right = Int(ceil(crossings[i+1]-0.5))
                box(left, y, right-left, 1, color)
            }
        }
    }
    mutating func cloud(_ x: Int, _ y: Int, _ color: UInt32) {
        box(x+3,y,8,2,color); box(x,y+2,17,2,color); box(x+2,y+4,12,1,color)
    }
    static let cities: [String: SouvenirScene] = {
        var result: [String: SouvenirScene] = [:]
        // Dalian: a full sail, terracotta hull, distant headland and layered sea.
        var s = SouvenirScene()
        s.box(0,0,72,54,0xb9d7c2); s.box(0,23,72,31,0x558f8b)
        s.box(0,32,72,22,0x397c7e); s.box(0,44,72,10,0x30656b)
        s.box(55,5,7,7,0xe8d99a); s.box(53,7,11,3,0xe8d99a)
        s.cloud(8,6,0xe2e5c8); s.cloud(35,12,0xd5e2ca)
        s.polygon([(0,23),(7,17),(14,18),(22,24)],0x668c73)
        s.polygon([(57,24),(65,19),(72,18),(72,26)],0x6c9980)
        s.box(35,9,1,30,0x344e49)
        s.polygon([(33,12),(33,32),(16,32)],0xf0e8bc)
        s.polygon([(38,17),(51,32),(38,32)],0xd4dba8)
        s.polygon([(33,17),(33,32),(28,32)],0xd5c98e)
        s.box(14,35,42,2,0x384d45)
        s.polygon([(16,37),(54,37),(47,43),(24,43)],0xad6c4d)
        s.box(24,41,23,2,0x795b45); s.box(29,34,12,1,0xe3d59b)
        for (x,y,w) in [(4,29,9),(56,31,11),(6,41,9),(47,46,16),(21,48,18),(3,51,11),(57,39,7),(29,45,10)] { s.box(x,y,w,1,0x8bb8a5) }
        result["DLC"] = s
        // Beijing: a broad red gate, gold double eaves and stone terraces.
        s = SouvenirScene(); s.box(0,0,72,54,0xcacda7)
        s.box(55,6,8,8,0xe6bb76); s.cloud(5,7,0xe3dfba); s.cloud(35,3,0xdeddb9)
        s.box(0,34,72,20,0x989c77)
        s.box(0,34,12,6,0x64795b); s.box(62,31,10,9,0x718361)
        s.box(15,23,42,17,0xa65d45); s.box(21,14,30,12,0xb97650)
        s.polygon([(16,15),(23,11),(49,11),(56,15),(52,18),(20,18)],0x59654b)
        s.box(21,16,30,2,0xd1ad67); s.box(27,10,18,1,0x83734a)
        s.polygon([(6,26),(13,22),(59,22),(66,26),(61,29),(11,29)],0x53624b)
        s.box(12,27,48,2,0xd7b36e); s.box(15,29,42,1,0x794f3b)
        for x in stride(from: 24, through: 46, by: 7) { s.box(x,19,3,3,0x614f3c); s.box(x,19,1,2,0xd6ae70) }
        for x in [21,33,45] { s.box(x,34,6,7,0x634d3c); s.box(x+1,32,4,2,0x634d3c) }
        s.box(11,41,50,3,0xd3cda5); s.box(7,45,58,3,0xb9b793); s.box(3,49,66,3,0xd8d0aa)
        for x in stride(from: 13, through: 60, by: 6) { s.box(x,39,1,4,0xe6d9ae) }
        s.box(33,44,6,1,0x8f9273); s.box(31,48,10,1,0x8f9273)
        result["PEK"] = s
        // Shanghai: Oriental Pearl spheres against a twilight river skyline.
        s = SouvenirScene(); s.box(0,0,72,54,0xa5b8b6); s.box(0,20,72,19,0x9caaa7)
        s.box(56,6,7,7,0xe2cc9d); s.cloud(5,7,0xc9d1bb)
        for (x,y,w) in [(0,26,7),(9,22,6),(18,29,7),(46,25,6),(55,19,7),(64,27,8)] { s.box(x,y,w,14,0x667e7b) }
        s.polygon([(57,18),(59,14),(61,18),(61,38),(57,38)],0x526e70)
        s.box(47,15,5,24,0x526e70); s.box(48,12,3,3,0x526e70)
        s.box(34,4,1,35,0x4f6565); s.box(33,9,3,26,0x556d6b)
        s.box(31,14,7,5,0xa7706a); s.box(30,15,9,3,0xbe8d7e); s.box(32,14,3,2,0xe4c198)
        s.box(29,27,11,7,0xa26763); s.box(27,29,15,3,0xbd8777); s.box(30,27,5,3,0xe1bc91)
        s.polygon([(31,34),(33,34),(28,40),(25,40)],0x536c68)
        s.polygon([(36,34),(38,34),(44,40),(41,40)],0x536c68)
        for x in [11,20,48,58,66] { for y in stride(from: 28, through: 36, by: 4) { s.box(x,y,2,1,0xc7be90) } }
        s.box(0,40,72,14,0x496f76); s.box(0,40,72,2,0x7c9690)
        for (x,y,w) in [(7,45,10),(26,44,14),(47,48,17),(2,51,17),(29,50,7),(57,44,10)] { s.box(x,y,w,1,0x91aaa0) }
        s.box(30,46,7,1,0xc6ae88); s.box(32,48,4,1,0xb49f83)
        result["PVG"] = s
        // Chengdu: cream-and-ink panda nestled in a layered bamboo grove.
        s = SouvenirScene(); s.box(0,0,72,54,0xb6c69a)
        s.box(0,35,72,19,0x8fa879); s.polygon([(0,42),(20,36),(48,40),(72,35),(72,54),(0,54)],0x739363)
        for (x,y) in [(6,1),(15,6),(57,0),(65,9)] {
            s.box(x,y,2,43,0x527c57); s.box(x,y,1,43,0x729761)
            for yy in stride(from: y+6, through: 38, by: 9) {
                s.box(x-1,yy,4,1,0xa2b884)
                s.polygon([(x+1,yy),(x+10,yy-4),(x+6,yy+1)],0x608652)
                s.polygon([(x,yy+3),(x-7,yy-1),(x-4,yy+4)],0x496f4e)
            }
        }
        s.box(23,45,28,3,0x5e7d56)
        s.box(24,31,25,13,0xe1dfb8); s.box(28,28,17,18,0xe1dfb8)
        s.box(23,35,6,10,0x384e42); s.box(44,35,6,10,0x384e42)
        s.box(28,43,7,4,0x384e42); s.box(40,43,7,4,0x384e42)
        s.box(23,16,8,9,0x344b40); s.box(43,16,8,9,0x344b40)
        s.box(25,23,24,12,0xece5c4); s.box(29,20,16,17,0xece5c4)
        s.box(28,25,6,6,0x3c5145); s.box(40,25,6,6,0x3c5145)
        s.box(30,26,2,2,0xece5c4); s.box(41,26,2,2,0xece5c4)
        s.box(35,31,4,2,0x344b40); s.box(36,33,2,2,0x7c8160)
        s.box(46,29,2,16,0x5b834f); s.polygon([(47,33),(55,28),(52,34)],0x416b48)
        s.box(9,47,5,1,0xb6bf85); s.box(56,49,7,1,0xb6bf85)
        result["CTU"] = s
        // Tokyo journey: snow-capped Fuji, still water and a cherry branch.
        s = SouvenirScene(); s.box(0,0,72,54,0xc8c7b0)
        s.box(52,6,9,9,0xd49a83); s.box(50,8,13,5,0xd49a83)
        s.cloud(7,10,0xe6dfc2)
        s.polygon([(5,37),(32,12),(39,12),(65,37)],0x788e8b)
        s.polygon([(32,12),(39,12),(48,22),(42,21),(39,24),(34,21),(29,23),(23,23)],0xebe5cb)
        s.polygon([(35,24),(39,25),(51,37),(38,37)],0x657f7f)
        s.box(0,36,72,18,0x829f98); s.box(0,43,72,11,0x678c88)
        s.polygon([(24,39),(45,39),(39,43),(31,43)],0xaebcb0)
        s.box(29,45,13,1,0xb5c3ad); s.box(12,49,16,1,0x9fb5a2); s.box(50,46,17,1,0x9fb5a2)
        s.polygon([(0,34),(9,30),(18,32),(25,37),(0,40)],0x536f58)
        s.polygon([(57,36),(67,30),(72,31),(72,40)],0x536f58)
        s.polygon([(0,0),(4,0),(6,8),(18,14),(17,16),(4,11)],0x6e6551)
        s.box(15,12,13,2,0x6e6551)
        for (x,y) in [(4,5),(10,10),(19,11),(25,13),(2,14)] {
            s.box(x,y,5,3,0xcd9a8d); s.box(x+1,y-1,3,5,0xdab3a0); s.box(x+2,y+1,1,1,0xeee0bd)
        }
        result["NRT"] = s
        return result
    }()
}

struct SouvenirSceneView: View {
    let cityID: String
    var body: some View {
        Canvas { context, size in
            guard let scene = SouvenirScene.cities[cityID] else { return }
            let unit = max(1, floor(min(size.width / 72, size.height / 54)))
            let origin = CGPoint(x: floor((size.width - 72*unit)/2), y: floor((size.height - 54*unit)/2))
            context.withCGContext { cg in
                cg.setShouldAntialias(false)
                for y in 0..<54 {
                    for x in 0..<72 {
                        let rgb = scene.pixels[y*72+x]
                        cg.setFillColor(CGColor(red: CGFloat((rgb >> 16) & 255)/255, green: CGFloat((rgb >> 8) & 255)/255, blue: CGFloat(rgb & 255)/255, alpha: 1))
                        cg.fill(CGRect(x: origin.x+CGFloat(x)*unit, y: origin.y+CGFloat(y)*unit, width: unit, height: unit))
                    }
                }
            }
        }.accessibilityHidden(true)
    }
}
