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
        for city in FlightCity.all where result[city.id] == nil {
            result[city.id] = generated(for: city)
        }
        return result
    }()

    private static func generated(for city: FlightCity) -> SouvenirScene {
        let kind = FlightSouvenir.entries[city.id]?.kind ?? .gem
        let hash = abs(city.id.unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) })
        let warm = (hash % 3) == 0
        let dusk = (hash % 3) == 1
        var s = SouvenirScene()
        switch kind {
        case .boat:
            let sky: UInt32 = dusk ? 0xc2b7a3 : (warm ? 0xc4d3bd : 0xb3cec1)
            let sunX = 12 + (hash % 45)
            s.box(0,0,72,54,sky)
            s.box(sunX,6,7,7,dusk ? 0xe4b27c : 0xe9da9b); s.box(sunX-2,8,11,3,dusk ? 0xe4b27c : 0xe9da9b)
            s.cloud((sunX+26)%52,8,0xe6e5ca)
            s.box(0,26,72,28,0x4f8484); s.box(0,35,72,19,0x376f73); s.box(0,45,72,9,0x2e5b61)
            s.polygon([(0,26),(11,20),(24,26)],0x618771)
            s.polygon([(49,26),(62,19),(72,22),(72,27)],0x597e69)
            let bx = 22 + (hash % 24)
            s.box(bx+8,13,1,21,0x354b47)
            s.polygon([(bx+7,15),(bx+7,30),(bx-4,30)],0xf0e7be)
            s.polygon([(bx+10,19),(bx+19,30),(bx+10,30)],0xd5d8a9)
            s.polygon([(bx,32),(bx+18,32),(bx+15,36),(bx+3,36)],0xa6664a)
            for (x,y,w) in [(5,32,10),(48,33,12),(14,42,14),(44,47,16),(6,49,9)] { s.box(x,y,w,1,0x8cb8a8) }
        case .gate:
            s.box(0,0,72,54,warm ? 0xcacaa3 : 0xbcc7a9)
            s.box(54,6,8,8,0xe6bc78); s.cloud(9,7,0xe4e1c2)
            s.box(0,35,72,19,0x8d9971)
            s.box(0,33,12,8,0x5f7755); s.box(60,32,12,9,0x5a7352)
            s.box(22,22,28,16,0xa05e47); s.box(27,13,18,10,0xb37452)
            s.polygon([(22,14),(28,10),(44,10),(50,14),(47,16),(25,16)],0x4f5f49)
            s.polygon([(14,24),(20,20),(52,20),(58,24),(54,26),(18,26)],0x485844)
            s.box(24,25,24,2,0xd3af6d); s.box(33,31,6,7,0x5d4839)
            s.box(14,39,44,3,0xcfc9a2); s.box(9,43,54,4,0xb7b38e); s.box(4,48,64,4,0xd6cea8)
        case .panda:
            s.box(0,0,72,54,0xc2d5b8)
            s.box(0,36,72,18,0x7da36b); s.box(0,44,72,10,0x638956)
            for (bx,bw) in [(7,3),(15,2),(54,3),(62,2)] {
                s.box(bx,4,bw,36,0x4c7954); s.box(bx-2,14,bw+4,2,0x679468); s.box(bx-1,24,bw+3,2,0x679468)
            }
            s.box(27,27,18,15,0xf2f0e4); s.box(28,15,16,13,0xf2f0e4)
            s.box(26,12,5,5,0x2f3533); s.box(41,12,5,5,0x2f3533)
            s.box(30,19,4,4,0x2f3533); s.box(38,19,4,4,0x2f3533)
            s.box(35,23,2,2,0x2f3533); s.box(25,30,5,9,0x2f3533); s.box(42,30,5,9,0x2f3533)
            s.box(28,39,6,5,0x2f3533); s.box(38,39,6,5,0x2f3533)
        case .mountain:
            let sky: UInt32 = warm ? 0xcfcbb1 : (dusk ? 0xbabcc2 : 0xc0cbb9)
            s.box(0,0,72,54,sky)
            s.box(50 - (hash % 36),6,8,8,dusk ? 0xdda286 : 0xe8d59a)
            s.cloud(8 + (hash % 30),9,0xe6e3cc)
            s.polygon([(0,36),(19,17),(38,36)],0x6d8582)
            s.polygon([(24,36),(46,12),(68,36)],0x5b7675)
            s.polygon([(46,12),(55,21),(49,21),(45,24),(41,21),(37,22)],0xebe7d1)
            s.polygon([(19,17),(25,23),(20,23),(17,25),(13,23)],0xe8e4ce)
            s.box(0,36,72,18,0x7d9b95); s.box(0,44,72,10,0x5f8481)
            s.polygon([(0,36),(8,31),(16,36)],0x496652); s.polygon([(56,36),(65,30),(72,34),(72,38)],0x496652)
            for (x,y,w) in [(16,41,14),(39,40,18),(25,47,16),(8,50,12)] { s.box(x,y,w,1,0xaec0b3) }
        case .tower:
            let sky: UInt32 = dusk ? 0x627380 : 0x9eb2b3
            let win: UInt32 = dusk ? 0xebd38b : 0xd5cba0
            s.box(0,0,72,54,sky); s.box(0,22,72,17,dusk ? 0x556775 : 0x90a3a5)
            s.box(54 - (hash % 38),6,6,6,dusk ? 0xe8dcb3 : 0xe5cf9c)
            let bColor: UInt32 = dusk ? 0x3b4d59 : 0x546b6c
            let bDark: UInt32 = dusk ? 0x2f3f49 : 0x455a5c
            for (x,y,w) in [(2,24,8),(12,18,7),(21,26,8),(31,11,9),(42,20,8),(52,15,8),(62,23,8)] {
                s.box(x,y,w,39-y,bColor)
            }
            s.box(35,5,1,6,bDark); s.box(33,15,5,24,bDark)
            for x in [14,33,44,54] {
                for y in stride(from: 20, through: 35, by: 4) { s.box(x,y,2,1,win) }
            }
            s.box(0,39,72,15,dusk ? 0x324c58 : 0x4b7077); s.box(0,39,72,2,dusk ? 0x5d7a82 : 0x7c9791)
            for (x,y,w) in [(12,44,10),(32,46,12),(52,43,9),(20,50,14)] { s.box(x,y,w,1,win) }
        case .teacup:
            s.box(0,0,72,54,warm ? 0xd9d2be : 0xc8d4c4)
            s.box(0,35,72,19,0x8b6b4d); s.box(0,35,72,2,0xa58361)
            s.box(14,37,44,4,0x634832)
            s.polygon([(22,22),(50,22),(45,36),(27,36)],0x7fa394)
            s.box(24,22,24,3,0xd8e0cf); s.box(27,23,18,2,0x829c64)
            s.box(49,25,5,7,0x7fa394); s.box(50,27,3,3,warm ? 0xd9d2be : 0xc8d4c4)
            for (x,y) in [(29,14),(36,11),(42,15)] {
                s.box(x,y,2,4,0xeef0e2); s.box(x+1,y-3,2,3,0xeef0e2)
            }
        case .bowl:
            s.box(0,0,72,54,warm ? 0xdfd0b8 : 0xd5cbb8)
            s.box(0,34,72,20,0x996b4d); s.box(10,38,52,12,0x754e37)
            s.polygon([(18,24),(54,24),(47,39),(25,39)],dusk ? 0x46636b : 0xb35c44)
            s.box(20,23,32,3,0xf0ead8); s.box(22,24,28,2,0xd99b52)
            s.box(25,21,8,3,0xe8d59a); s.box(38,20,7,4,0x5f8556); s.box(33,22,6,2,0xc45645)
            s.box(42,12,20,2,0x5c3d28); s.box(44,16,18,2,0x5c3d28)
            for (x,y) in [(26,11),(34,9),(40,12)] {
                s.box(x,y,2,5,0xf3efe4); s.box(x+1,y-4,2,4,0xf3efe4)
            }
        case .lantern:
            s.box(0,0,72,54,0x33404d); s.box(0,0,72,10,0x27313b)
            s.box(0,38,72,16,0x49545c)
            s.box(35,4,2,8,0xd9b36c); s.box(29,11,14,3,0x3a2d28)
            s.box(23,14,26,20,0xc94a38); s.box(26,16,20,16,0xe37648); s.box(30,18,12,12,0xf2b863)
            s.box(29,34,14,3,0x3a2d28); s.box(34,37,4,9,0xd49b4b); s.box(32,44,8,4,0xc94a38)
            for (x,y) in [(10,8),(16,16),(58,10),(62,21)] { s.box(x,y,1,1,0xebd89b) }
        case .fan:
            s.box(0,0,72,54,warm ? 0xd9ceb8 : 0xc6d0c2)
            s.box(0,37,72,17,0x8c6d53)
            s.polygon([(36,38),(11,18),(22,11),(36,9),(50,11),(61,18)],0xede4cc)
            s.polygon([(36,38),(17,22),(26,16),(36,14),(46,16),(55,22)],0xdfd2b4)
            s.polygon([(20,21),(28,15),(36,18),(44,14),(51,21)],0x7e9985)
            s.box(34,36,4,6,0x5c3e2b); s.box(25,18,4,3,0xc7645c); s.box(43,16,3,3,0xc7645c)
        case .scroll:
            s.box(0,0,72,54,0xc8bfa8)
            s.box(17,6,38,42,0x8b6b4a); s.box(20,9,32,36,0xefe7cf)
            s.box(14,5,44,3,0x4d3a2c); s.box(14,46,44,3,0x4d3a2c)
            s.polygon([(22,36),(30,22),(37,30),(44,19),(50,36)],0x6a7f78)
            s.box(24,13,2,9,0x3a3f3d); s.box(28,13,2,7,0x3a3f3d)
            s.box(44,36,4,4,0xb84339)
        case .bell:
            s.box(0,0,72,54,warm ? 0xcac6ad : 0xb8c4b8)
            s.box(0,38,72,16,0x768566)
            s.box(14,9,44,4,0x5b3f2e); s.box(16,13,4,26,0x5b3f2e); s.box(52,13,4,26,0x5b3f2e)
            s.box(34,13,4,4,0x7c6443)
            s.polygon([(27,17),(45,17),(49,33),(23,33)],0x8d794e)
            s.box(22,32,28,3,0x6d5c3b); s.box(30,21,12,2,0xb39b64); s.box(30,26,12,2,0xb39b64)
        case .bridge:
            s.box(0,0,72,54,dusk ? 0xcbb6a6 : 0xb3cbbf)
            s.box(53,7,7,7,0xe7c78b); s.cloud(9,9,0xe6e4cb)
            s.box(0,32,72,22,0x4a7b80); s.box(0,42,72,12,0x36626a)
            s.box(0,30,72,2,0x3b4d4f)
            s.box(19,14,2,20,0x9c5545); s.box(50,14,2,20,0x9c5545)
            s.polygon([(0,30),(19,15),(21,15),(35,30),(32,30),(20,17),(4,30)],0x7d4c43)
            s.polygon([(35,30),(50,15),(52,15),(72,30),(68,30),(51,17),(38,30)],0x7d4c43)
            for (x,y,w) in [(8,38,12),(31,37,15),(52,44,12),(17,47,16)] { s.box(x,y,w,1,0x89b3a7) }
        case .music:
            s.box(0,0,72,54,0x3d4856); s.box(0,36,72,18,0x6b4d3b)
            s.polygon([(22,0),(50,0),(60,36),(12,36)],0x515f6e)
            s.box(28,22,16,14,0xb87648); s.box(31,24,10,10,0x8f5634); s.box(34,27,4,4,0x36241a)
            s.box(35,10,2,14,0x4c3324); s.box(33,8,6,3,0xd6b06b)
            s.box(12,41,48,8,0xede7d8)
            for x in [16,22,32,38,44,54] { s.box(x,41,3,5,0x2c2f33) }
        case .flower:
            s.box(0,0,72,54,warm ? 0xd9d2c3 : 0xc3d6cf)
            s.box(0,38,72,16,0x7da174)
            s.box(34,24,3,16,0x4f784c); s.box(29,30,6,2,0x5f8c58); s.box(36,28,6,2,0x5f8c58)
            s.box(28,12,15,14,dusk ? 0xd97d8a : 0xe39aa4)
            s.box(25,15,21,8,dusk ? 0xd97d8a : 0xe39aa4)
            s.box(32,16,7,6,0xf2d079)
            s.box(13,20,8,7,0xe8b2ba); s.box(51,18,8,7,0xe8b2ba)
        case .leaf:
            s.box(0,0,72,54,warm ? 0xd9cbb0 : 0xc8d1be)
            s.box(0,36,72,18,0x9b7e58)
            s.polygon([(36,10),(44,18),(52,16),(46,25),(50,31),(38,29),(36,36),(34,29),(22,31),(26,25),(20,16),(28,18)],warm ? 0xc85a3a : 0xd4963d)
            s.box(35,28,2,11,0x6e472d)
            s.box(12,14,5,4,0xd97c43); s.box(56,28,5,4,0xc44f37)
        case .palm:
            s.box(0,0,72,54,dusk ? 0xd9b38c : 0xb8d8c2)
            s.box(32,12,10,10,dusk ? 0xe7986d : 0xebd78e)
            s.box(0,28,72,26,0x499491); s.box(0,37,72,17,0x35787b)
            s.polygon([(10,36),(34,30),(56,36)],0xdcc791)
            s.box(18,22,2,14,0x6e543f); s.box(19,22,2,14,0x5a4332)
            s.polygon([(19,21),(8,18),(13,23)],0x47774f)
            s.polygon([(19,21),(11,13),(19,17)],0x598d59)
            s.polygon([(20,21),(31,18),(25,23)],0x47774f)
            s.polygon([(20,21),(28,13),(21,17)],0x598d59)
            for (x,y,w) in [(6,42,13),(45,41,15),(24,48,18)] { s.box(x,y,w,1,0x91c2b2) }
        case .gem:
            s.box(0,0,72,54,0x34424d)
            s.box(12,35,48,11,0x6b454b); s.box(16,33,40,4,0x82555c)
            let mainC: UInt32 = warm ? 0xd98a3f : (dusk ? 0x5ea8a2 : 0x6f9fd6)
            let hiC: UInt32 = warm ? 0xf2c379 : (dusk ? 0xa3e0d8 : 0xb3d6f5)
            s.polygon([(36,10),(50,20),(44,34),(28,34),(22,20)],mainC)
            s.polygon([(36,10),(44,20),(36,34),(28,20)],hiC)
            for (x,y) in [(16,12),(55,14),(58,28)] { s.box(x,y,2,2,0xf0e9cf) }
        case .windmill:
            s.box(0,0,72,54,0xb8d0c7); s.cloud(12,8,0xeae8d5)
            s.box(0,34,72,20,0x6e9c63); s.box(0,42,72,12,0xc7695c); s.box(0,46,72,8,0xd9a84e)
            s.polygon([(30,36),(33,18),(39,18),(42,36)],0x8f5543)
            s.polygon([(32,18),(36,12),(40,18)],0x4d433c)
            s.box(22,17,28,2,0xefe8d5); s.box(35,5,2,26,0xefe8d5)
            s.box(22,14,10,3,0xd9cfb4); s.box(40,19,10,3,0xd9cfb4)
        case .pyramid:
            s.box(0,0,72,54,0xd9c298); s.box(52,7,8,8,0xebbc6a)
            s.box(0,35,72,19,0xc79e65); s.box(0,43,72,11,0xb58a52)
            s.polygon([(10,36),(28,15),(46,36)],0xcf9b55)
            s.polygon([(28,15),(37,36),(46,36)],0xa8763b)
            s.polygon([(38,36),(51,21),(64,36)],0xc4904d)
            s.box(10,30,2,8,0x5f4733); s.box(7,28,8,3,0x557d4c)
        case .balloon:
            s.box(0,0,72,54,warm ? 0xd8c3aa : 0xb5cdd1)
            s.cloud(10,10,0xedeadd); s.cloud(48,14,0xedeadd)
            s.box(0,38,72,16,0x9e7d60)
            s.polygon([(0,38),(18,30),(36,38),(54,28),(72,38)],0xb58d6b)
            s.box(28,10,16,14,0xd1614b); s.box(31,10,10,14,0xebb75c); s.box(34,10,4,14,0x588c8a)
            s.box(34,27,4,4,0x6e4b35)
            s.box(52,16,9,8,0x588c8a); s.box(55,26,3,2,0x6e4b35)
        case .clock:
            s.box(0,0,72,54,dusk ? 0x6b7c8a : 0xb4c7c9)
            s.box(0,38,72,16,0x596b69)
            s.box(29,15,14,25,0xb89c72); s.polygon([(28,15),(36,4),(44,15)],0x45575c)
            s.box(31,19,10,10,0xf2ebd5); s.box(35,21,2,4,0x2f383d); s.box(35,24,4,2,0x2f383d)
            s.box(12,28,17,12,0x967e5b); s.box(43,26,18,14,0x967e5b)
        case .cup:
            s.box(0,0,72,54,0xcfc2af); s.box(0,35,72,19,0x7d5c43)
            s.box(20,37,32,3,0xeae3d2)
            s.box(26,23,20,14,0xf2ece0); s.box(28,23,16,3,0x6e4730)
            s.box(46,26,5,7,0xf2ece0); s.box(47,28,3,3,0xcfc2af)
            for (x,y) in [(31,15),(37,12),(41,16)] { s.box(x,y,2,4,0xf0ece2) }
        case .train:
            s.box(0,0,72,54,0xb8ccbe); s.cloud(14,8,0xe6e5d2)
            s.polygon([(0,32),(22,18),(44,32)],0x6a8576); s.polygon([(34,32),(56,16),(72,28),(72,32)],0x597366)
            s.box(0,34,72,20,0x75946d)
            s.box(0,31,72,5,0x8f7e6a); s.box(16,24,38,7,0x49666e); s.box(18,26,6,3,0xebd491); s.box(28,26,6,3,0xebd491); s.box(38,26,6,3,0xebd491)
            s.box(46,20,4,5,0x3c4d52); s.cloud(40,11,0xe3e4da)
        case .snow:
            s.box(0,0,72,54,0x6e8494)
            s.box(0,34,72,20,0xe6ece8); s.box(0,43,72,11,0xc9d7d4)
            s.polygon([(18,34),(29,22),(40,34)],0x8d5747)
            s.box(21,34,16,8,0xa66e56); s.box(27,36,4,4,0xf0d284)
            s.polygon([(48,35),(54,20),(60,35)],0x496e5d); s.polygon([(56,36),(62,23),(68,36)],0x3d5c4e)
            for (x,y) in [(10,9),(24,14),(42,8),(58,13),(16,22),(38,19),(64,20)] { s.box(x,y,1,1,0xf4f7f5) }
        case .shell:
            s.box(0,0,72,54,0xb9d4cc)
            s.box(0,25,72,14,0x589191); s.box(0,37,72,17,0xdfd0a8)
            s.polygon([(24,38),(28,24),(36,21),(44,24),(48,38)],0xe8b4a2)
            s.box(33,24,2,12,0xd49683); s.box(37,24,2,12,0xd49683)
            s.box(34,36,4,4,0xf7f4eb)
            s.box(14,42,5,2,0xd97d6c); s.box(16,40,1,6,0xd97d6c)
        case .film:
            s.box(0,0,72,54,0x2e3540)
            s.polygon([(14,14),(58,6),(60,44),(14,36)],0x465261)
            s.box(20,20,26,18,0x242930); s.box(22,22,22,14,0xd9ccb2)
            s.box(22,16,22,4,0xefe8d8); s.box(26,16,3,4,0x242930); s.box(34,16,3,4,0x242930)
            s.box(50,24,8,8,0x8b99a8); s.box(53,27,2,2,0x242930)
        case .flame:
            s.box(0,0,72,54,0x3d2f2e)
            s.box(0,38,72,16,0x593e36)
            s.polygon([(26,38),(30,22),(36,12),(42,22),(46,38)],0xd95f3b)
            s.polygon([(30,38),(33,26),(36,19),(39,26),(42,38)],0xeb9b46)
            s.polygon([(33,38),(36,28),(39,38)],0xf5dc7f)
            s.box(24,38,24,3,0x6e4a35); s.box(28,41,16,2,0x4f3425)
        case .aurora:
            s.box(0,0,72,54,0x2b3e47)
            s.polygon([(0,12),(18,7),(38,14),(58,6),(72,11),(72,18),(54,13),(34,20),(16,14),(0,18)],0x5ca88a)
            s.polygon([(8,15),(26,10),(48,16),(68,10),(68,15),(46,20),(24,14),(8,19)],0x87d1a3)
            for (x,y) in [(11,4),(29,3),(52,4),(64,7)] { s.box(x,y,1,1,0xe7e7c8) }
            s.box(0,33,72,21,0xcad7cf); s.box(0,41,72,13,0xa9beb8)
            s.polygon([(18,35),(28,25),(38,35)],0x9b5a49)
            s.box(20,35,16,7,0xb86f58); s.box(26,37,4,3,0xebd38b)
            s.polygon([(49,36),(54,24),(59,36)],0x426659); s.polygon([(57,37),(62,27),(67,37)],0x35554a)
        }
        return s
    }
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
