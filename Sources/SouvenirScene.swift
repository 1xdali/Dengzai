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
    mutating func circle(_ cx: Int, _ cy: Int, _ r: Int, _ color: UInt32) {
        guard r >= 0 else { return }
        for dy in -r...r {
            for dx in -r...r where dx*dx + dy*dy <= r*r {
                box(cx + dx, cy + dy, 1, 1, color)
            }
        }
    }
    mutating func line(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ color: UInt32) {
        var x = x0, y = y0
        let dx = abs(x1 - x0), sx = x0 < x1 ? 1 : -1
        let dy = -abs(y1 - y0), sy = y0 < y1 ? 1 : -1
        var err = dx + dy
        while true {
            box(x, y, 1, 1, color)
            if x == x1 && y == y1 { break }
            let e2 = 2 * err
            if e2 >= dy { err += dy; x += sx }
            if e2 <= dx { err += dx; y += sy }
        }
    }
    mutating func gradientV(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ from: UInt32, _ to: UInt32) {
        guard h > 0 else { return }
        let r0 = Double((from >> 16) & 255), g0 = Double((from >> 8) & 255), b0 = Double(from & 255)
        let r1 = Double((to >> 16) & 255), g1 = Double((to >> 8) & 255), b1 = Double(to & 255)
        for i in 0..<h {
            let t = Double(i) / Double(max(1, h - 1))
            let r = UInt32(round(r0 + (r1 - r0) * t))
            let g = UInt32(round(g0 + (g1 - g0) * t))
            let b = UInt32(round(b0 + (b1 - b0) * t))
            let c = (r << 16) | (g << 8) | b
            box(x, y + i, w, 1, c)
        }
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

    private static func customScene(for cityID: String) -> SouvenirScene? {
        var s = SouvenirScene()
        switch cityID {
        case "XIY":
            // Terracotta Warriors pit: archaeological earthen partition walls, wooden beam shadows, 4 ranks of armored terracotta warriors.
            s.gradientV(0, 0, 72, 54, 0x3d3128, 0x241d18)
            // Ceiling beams & steel hangar truss
            s.box(0, 0, 72, 4, 0x5e4f42); s.box(0, 4, 72, 1, 0x2b221a)
            for x in stride(from: 8, through: 64, by: 14) { s.box(x, 0, 2, 8, 0x4a3d31) }
            // Earthen baulks (tamped earth partition walls dividing the trenches)
            s.box(0, 8, 7, 46, 0x826d57); s.box(5, 8, 2, 46, 0x635240)
            s.box(65, 8, 7, 46, 0x826d57); s.box(65, 8, 2, 46, 0x635240)
            s.box(33, 8, 6, 46, 0x826d57); s.box(37, 8, 2, 46, 0x635240)
            // Tamped clay pit floor with brick paving lines
            for y in [18, 28, 38, 48] {
                s.box(7, y, 26, 1, 0x3d3126); s.box(39, y, 26, 1, 0x3d3126)
            }
            // 4 rows of Terracotta Warriors standing in trench columns
            for row in 0..<4 {
                let y = 10 + row * 10
                let clayH: UInt32 = row == 3 ? 0xbaa186 : (row == 2 ? 0xaa9075 : (row == 1 ? 0x967e65 : 0x7d6750))
                let clayS: UInt32 = row == 3 ? 0x7a634e : (row == 2 ? 0x695440 : (row == 1 ? 0x544332 : 0x403224))
                let armor: UInt32 = row == 3 ? 0x574435 : (row == 2 ? 0x4a3a2d : (row == 1 ? 0x3d2f23 : 0x2e2319))
                for trench in 0..<2 {
                    let baseX = trench == 0 ? 9 : 41
                    for col in 0..<3 {
                        let x = baseX + col * 8
                        // Cast shadow beneath warrior
                        s.box(x-1, y+8, 7, 2, 0x1a1410)
                        // Topknot tilted to right side (Qin dynasty military style)
                        s.box(x+2, y, 2, 1, clayH)
                        // Head & face
                        s.box(x+1, y+1, 3, 2, clayH); s.box(x+2, y+2, 1, 1, clayS)
                        // Torso with layered stone/leather armor plates
                        s.box(x, y+3, 5, 4, armor)
                        s.box(x+1, y+3, 1, 1, clayH); s.box(x+3, y+3, 1, 1, clayH)
                        s.box(x+2, y+5, 1, 1, 0xc98242) // ribbon / knot
                        // Arms clasped forward holding weapon shaft
                        s.box(x, y+4, 1, 3, clayS); s.box(x+4, y+4, 1, 3, clayS)
                        // Skirt of tunic and armored leggings
                        s.box(x+1, y+7, 3, 2, clayS)
                        if col == 1 { s.box(x+5, y+1, 1, 8, 0x382c21) } // Bronze spear shaft
                    }
                }
            }
            return s
        case "IST":
            // Cappadocia sunrise over Goreme: dawn gradient, tuff volcanic fairy chimneys, 5 hot air balloons drifting at various depths.
            s.gradientV(0, 0, 72, 34, 0x486487, 0xf0b889)
            // Distant soft morning sun glow
            s.circle(52, 28, 6, 0xffe2a8); s.circle(52, 28, 3, 0xfff3d4)
            // Fairy chimneys (honeycomb volcanic rock formations of Cappadocia)
            s.gradientV(0, 32, 72, 22, 0xc79873, 0x825435)
            s.polygon([(0, 36), (16, 26), (32, 34), (52, 24), (72, 32), (72, 54), (0, 54)], 0xb3825f)
            for (fx, fw, fh) in [(6, 7, 18), (17, 6, 14), (46, 8, 20), (58, 6, 15)] {
                s.polygon([(fx, 48), (fx+1, 48-fh), (fx+fw-1, 48-fh), (fx+fw, 48)], 0xba8863)
                // Basalt dark "cap" rock atop chimney
                s.box(fx-1, 48-fh-2, fw+2, 3, 0x5e412d)
                // Cave dwelling windows carved into tuff
                s.box(fx+2, 48-fh+4, 2, 2, 0x3d2719)
            }
            // Hot air balloons at varying distances (realistic striped envelopes + burners + baskets)
            let balloons: [(Int, Int, Int, UInt32, UInt32, UInt32)] = [
                (24, 15, 7, 0xd43f2c, 0xf0c04a, 0x2e6b94), // foreground large balloon
                (45, 9, 5, 0x2b8096, 0xf0e8cc, 0xd95938),  // mid-range balloon
                (60, 20, 4, 0x8a4b8a, 0xf0c85b, 0x3d825c), // mid-range right
                (12, 8, 3, 0xd9753b, 0x477d9c, 0xf2d677),  // distant small balloon
                (36, 25, 3, 0x4f8752, 0xf0b043, 0xc94038)  // low valley balloon
            ]
            for (bx, by, r, c1, c2, c3) in balloons {
                s.circle(bx, by, r, c1)
                // Vertical patterned stripes
                s.box(bx-r/2, by-r+1, r, 2*r-2, c2)
                s.box(bx-1, by-r, 2, 2*r, c3)
                // Tapered skirt
                s.polygon([(bx-r/2, by+r-1), (bx+r/2, by+r-1), (bx+2, by+r+2), (bx-2, by+r+2)], c1)
                // Burner glow
                s.box(bx, by+r+2, 1, 1, 0xfff0aa)
                // Suspension cables & wicker basket
                s.box(bx-2, by+r+3, 1, 2, 0x38281d); s.box(bx+1, by+r+3, 1, 2, 0x38281d)
                s.box(bx-2, by+r+4, 4, 2, 0x734827)
            }
            return s
        case "CDG":
            // Paris Eiffel Tower (巴黎铁塔): view from Champ de Mars / Trocadéro across Seine; wrought-iron lattice puddle iron tower, open arch base, double observation decks & beacon against twilight Parisian sky.
            s.gradientV(0, 0, 72, 38, 0x485e78, 0xd4a582)
            s.gradientV(0, 38, 72, 16, 0x243e4f, 0x14232c)
            // Distant Paris Haussmannian zinc rooftops and stone facades
            for bx in [2, 10, 18, 50, 58, 66] { s.box(bx, 32, 6, 8, 0x475661) }
            // Seine riverbank quays & green chestnut tree line
            s.polygon([(0, 40), (22, 36), (50, 36), (72, 40)], 0x3d5c43)
            // Eiffel Tower: wrought-iron lattice architecture (authentic proportions)
            // Spire, pinnacle & rotating beacon light
            s.box(35, 2, 2, 8, 0xd4a85b)
            s.box(34, 10, 4, 3, 0x6e5237) // 3rd level observation deck (sommet)
            // Top slender tower section tapering down
            s.polygon([(34, 13), (38, 13), (40, 22), (32, 22)], 0x8a6847)
            s.box(30, 22, 12, 2, 0x523c27) // 2nd level platform
            // Mid lattice section
            s.polygon([(31, 24), (41, 24), (45, 33), (27, 33)], 0x8a6847)
            s.box(24, 33, 24, 3, 0x523c27) // 1st level broad platform
            // Bottom 4 pillar legs spread wide & monumental ground arch
            s.polygon([(24, 36), (30, 36), (22, 44), (16, 44)], 0x6e5237) // west leg
            s.polygon([(42, 36), (48, 36), (56, 44), (50, 44)], 0x6e5237) // east leg
            // Ground level open archway (characteristic semi-circular arch between legs)
            s.polygon([(26, 44), (36, 37), (46, 44)], 0xd4a582) // sky showing through arch
            // Cross-lattice girder details
            for y in [16, 20, 26, 30] { s.box(33, y, 6, 1, 0x38281a) }
            // Seine reflection of golden floodlit tower
            for y in stride(from: 42, through: 52, by: 2) { s.box(32, y, 8, 1, 0xc49b56) }
            return s
        case "SYD":
            // Sydney Opera House (悉尼歌剧院): view from Circular Quay across Sydney Harbour; white precast concrete spherical chevron shells, glass curtain walls & dark granite podium.
            s.gradientV(0, 0, 72, 30, 0x5a829e, 0xbfd8e6)
            s.gradientV(0, 30, 72, 24, 0x1f5469, 0x0f2e3a)
            // Sydney Harbour Bridge steel arch shadow in distant left background
            s.line(0, 22, 12, 14, 0x425e6e); s.line(12, 14, 20, 22, 0x425e6e)
            // Monumental dark pink-granite podium platform (Bennelong Point)
            s.box(8, 30, 58, 6, 0x736960); s.box(10, 33, 54, 3, 0x544c45)
            // 3 interlocking vaulted shell pairs (Concert Hall & Opera Theatre sails)
            // Left pair (smaller drama theatre shell)
            s.polygon([(12, 30), (22, 16), (30, 30)], 0xf2efe4)
            s.polygon([(22, 16), (26, 30), (30, 30)], 0xd6d2c4) // shaded sail facet
            // Central main shells (highest Concert Hall ridge)
            s.polygon([(24, 30), (36, 11), (46, 30)], 0xf7f5eb)
            s.polygon([(36, 11), (41, 30), (46, 30)], 0xd9d5c7)
            // Right shell cluster
            s.polygon([(42, 30), (52, 18), (60, 30)], 0xf2efe4)
            s.polygon([(52, 18), (56, 30), (60, 30)], 0xd6d2c4)
            // Tinted French bronze glass curtain walls filling shell openings
            s.polygon([(18, 25), (22, 17), (26, 25)], 0x4d636e)
            s.polygon([(30, 23), (36, 12), (40, 23)], 0x4d636e)
            s.polygon([(48, 24), (52, 19), (56, 24)], 0x4d636e)
            // Shimmering harbour water & white shell reflections
            for (x, y, w) in [(10, 39, 14), (28, 41, 20), (52, 40, 12), (18, 47, 24), (44, 49, 16)] {
                s.box(x, y, w, 1, 0x78a8ba)
            }
            return s
        case "SFO":
            // San Francisco Golden Gate Bridge (旧金山金门桥): view looking towards Marin Headlands across Golden Gate strait; International Orange suspension towers, catenary main cables & characteristic Pacific coastal fog bank.
            s.gradientV(0, 0, 72, 34, 0x5a7e94, 0xb8ced6)
            s.gradientV(0, 34, 72, 20, 0x2b5466, 0x143442)
            // Marin Headlands rugged coastal hills
            s.polygon([(0, 34), (16, 22), (32, 26), (46, 19), (60, 28), (72, 32), (72, 36), (0, 36)], 0x4f634b)
            // Iconic rolling white Pacific summer fog bank rolling through strait
            s.cloud(4, 22, 0xe8eef2); s.cloud(36, 20, 0xdfe8ed); s.cloud(54, 24, 0xe8eef2)
            // South & North Art Deco suspension towers (International Orange: #C0362C)
            for tx in [18, 52] {
                // Tapered tower shaft with portal strut cutouts
                s.box(tx, 8, 4, 28, 0xba3220)
                // 4 portal cross-struts (Art Deco stepped bracing)
                for y in [13, 19, 25, 31] { s.box(tx, y, 4, 1, 0x8a2012) }
                // Tower top saddle & finials
                s.box(tx-1, 7, 6, 2, 0xba3220)
            }
            // Roadway truss deck crossing entire channel
            s.box(0, 30, 72, 3, 0xba3220)
            s.box(0, 33, 72, 1, 0x781d11) // shadow under deck
            // Two sweeping catenary main suspension cables
            s.line(0, 24, 18, 8, 0xba3220)
            s.line(52, 8, 72, 26, 0xba3220)
            for x in stride(from: 19, through: 51, by: 2) {
                let d = Double(x - 35)
                let cy = Int(round(8.0 + (d * d) / 32.0))
                s.box(x, cy, 1, 1, 0xba3220)
                // Vertical wire rope suspenders hanging from cable to road deck
                if x % 3 == 0 && cy < 30 {
                    s.line(x, cy+1, x, 30, 0xa32817)
                }
            }
            return s
        case "DDG":
            // Dandong Broken Bridge (鸭绿江断桥): Sino-Korean Friendship Bridge in background, Yalu River waters, grey steel Pratt truss spans with severed twisted girders and bullet hole scars ending mid-river.
            s.gradientV(0, 0, 72, 30, 0x829ba8, 0xcfdce0)
            s.gradientV(0, 30, 72, 24, 0x3d6878, 0x1f3c47)
            // Distant North Korean Sinuiju bank (far side)
            s.polygon([(0, 28), (24, 25), (48, 26), (72, 27), (72, 30), (0, 30)], 0x5a6e60)
            // Sino-Korean Friendship Bridge (modern running bridge) parallel behind
            s.box(0, 24, 72, 2, 0x596469)
            // Granite stone piers in Yalu River (solid masonry cutwaters)
            for px in [10, 26, 42] {
                s.box(px, 28, 6, 12, 0x5e5a52)
                s.box(px+1, 27, 4, 13, 0x827d73) // pier highlight
            }
            // Severed stone pier (the 4th pier where the American bomb destroyed the bridge spans)
            s.box(58, 30, 6, 10, 0x47433c)
            // Steel Pratt truss spans of the Broken Bridge (4 intact truss spans from Dandong bank to mid-river)
            s.box(0, 26, 48, 3, 0x2b3136) // bridge road deck
            s.box(0, 16, 46, 2, 0x384047) // top steel chord
            // Vertical & diagonal steel truss cross-bracing
            for x in stride(from: 2, through: 44, by: 6) {
                s.box(x, 17, 1, 9, 0x384047)
                s.line(x, 26, x+6, 17, 0x24282c)
            }
            // Twisted, torn, ruptured steel girders at the explosion break point (end of 4th span)
            s.line(46, 16, 52, 22, 0xd47348) // rusted bent steel flange
            s.line(48, 26, 54, 30, 0xa34e29) // downward hanging severed beam into river
            s.box(46, 18, 3, 2, 0x873e20)
            // Viewing platform red lanterns & national flag on Dandong bridgehead
            s.box(45, 23, 2, 3, 0xc72c1e)
            // Rippling river currents around stone piers
            for (x, y, w) in [(6, 41, 14), (22, 42, 16), (38, 43, 14), (54, 42, 12), (14, 48, 20)] {
                s.box(x, y, w, 1, 0x7da4b3)
            }
            return s
        case "FCO":
            // Rome Colosseum (罗马斗兽场): view from Via dei Fori Imperiali; golden travertine amphitheatre with four tiered arcades (Doric, Ionic, Corinthian), damaged outer perimeter wall revealing interior brick corridors under Roman sun.
            s.gradientV(0, 0, 72, 34, 0x4d7594, 0xd9c5a0)
            s.gradientV(0, 34, 72, 20, 0x8a7a5e, 0x544733)
            // Stone piazza ground with cobblestones
            for y in stride(from: 38, through: 52, by: 4) { s.box(0, y, 72, 1, 0x6e6049) }
            // Colosseum massive travertine structure
            // Intact high outer wall on left (4 storeys) stepping down to broken lower tiers on right
            s.polygon([(8, 38), (8, 14), (46, 14), (64, 25), (64, 38)], 0xcfb88f)
            // Shadow of inner hollow interior visible through collapsed right side
            s.polygon([(46, 14), (64, 25), (60, 38), (42, 38)], 0x735a40)
            // 4 horizontal travertine entablature cornices
            s.box(8, 13, 38, 2, 0xe0cca6) // attic top cornice
            s.box(8, 20, 48, 2, 0xe0cca6) // 3rd storey cornice
            s.box(8, 26, 54, 2, 0xe0cca6) // 2nd storey cornice
            s.box(8, 32, 56, 2, 0xe0cca6) // 1st storey cornice
            // Arcaded openings (open round Roman arches with deep shadows)
            for tier in [15, 22, 28] {
                let maxX = tier == 15 ? 42 : (tier == 22 ? 52 : 58)
                for x in stride(from: 10, through: maxX, by: 5) {
                    s.box(x, tier, 3, 4, 0x3d2f21) // open archway shadow
                    s.box(x, tier, 3, 1, 0x241a12) // arch keystone
                }
            }
            // Ground tier entrance arches
            for x in stride(from: 10, through: 58, by: 5) {
                s.box(x, 34, 3, 4, 0x302317)
            }
            // Iconic Roman umbrella pines (Pinus pinea) on left and right foreground
            s.box(4, 28, 2, 10, 0x473223); s.circle(5, 26, 5, 0x2b4f2c)
            s.box(67, 30, 2, 8, 0x473223); s.circle(68, 28, 4, 0x2b4f2c)
            return s
        case "CAN":
            // Cantonese Dim Sum: bamboo table, double-tiered bamboo steamer baskets, plump translucent Har Gow (shrimp dumplings) & Siu Mai.
            s.gradientV(0, 0, 72, 54, 0xdfd4c0, 0xb89d7d)
            // Cantonese teahouse wooden table with plank grain
            s.box(0, 32, 72, 22, 0x8a5d3b)
            for y in [38, 45, 51] { s.box(0, y, 72, 1, 0x6e4526) }
            // Bottom bamboo steamer tier
            s.box(14, 28, 44, 14, 0xc49b63); s.box(16, 40, 40, 2, 0x9c7440)
            s.box(15, 27, 42, 2, 0xe0bc82)
            // Top bamboo steamer tier (open lid angled behind)
            s.polygon([(46, 12), (64, 18), (60, 28), (42, 22)], 0xb88e58)
            s.box(14, 20, 44, 10, 0xc49b63); s.box(16, 21, 40, 8, 0x4a3728) // dark interior
            s.box(15, 19, 42, 2, 0xe0bc82)
            // Steamer paper liner
            s.box(18, 22, 36, 6, 0xf5f0e1)
            // 3 Har Gow (crystal shrimp dumplings: translucent pleated wheat-starch skin showing pink shrimp)
            for (gx, gy) in [(22, 23), (32, 22), (42, 24)] {
                s.circle(gx+2, gy+1, 4, 0xf5ede1)
                s.box(gx+1, gy, 3, 2, 0xe88f82) // shrimp pink glow
                s.box(gx, gy-1, 4, 1, 0xd9c2ad)  // pleats
            }
            // Celadon porcelain teacup with fragrant Jasmine tea
            s.circle(58, 40, 7, 0x8fae9d); s.circle(58, 40, 5, 0xc2a65b)
            s.circle(58, 40, 2, 0xebd578)
            // Rising fragrant tea and dumpling steam
            for (x, y) in [(25, 11), (34, 7), (43, 10)] {
                s.line(x, y+6, x+2, y, 0xf2efe4); s.line(x+2, y, x, y-3, 0xe8e4d8)
            }
            return s
        case "CKG":
            // Chongqing Hotpot: heavy brass jiugongge / yuan-yang pot boiling with deep chili oil, star anise, dried red peppers & bone broth.
            s.gradientV(0, 0, 72, 54, 0x3d2c28, 0x1f1412)
            s.box(0, 32, 72, 22, 0x54392c)
            for y in [38, 45, 52] { s.box(0, y, 72, 1, 0x38231a) }
            // Heavy copper hotpot outer rim & handles
            s.circle(36, 28, 18, 0xb87f3b); s.circle(36, 28, 15, 0xd49b4b)
            // Brass handles on sides
            s.box(14, 26, 4, 6, 0x8f5f24); s.box(54, 26, 4, 6, 0x8f5f24)
            // Half spicy crimson beef tallow broth, half milky white bone broth
            s.circle(36, 28, 14, 0x9e1e14) // spicy base
            s.box(36, 14, 14, 28, 0xebdcc7) // bone broth right half
            // S-curve brass divider
            s.box(35, 14, 2, 28, 0xb87f3b)
            // Floating Sichuan ingredients: dried facing-heaven chilies, Sichuan peppercorns, scallions
            s.box(25, 20, 4, 2, 0x5e0802); s.box(28, 27, 5, 2, 0x5e0802); s.box(24, 34, 4, 2, 0x5e0802)
            s.circle(30, 22, 1, 0x2e110b); s.circle(24, 28, 1, 0x2e110b)
            s.box(42, 22, 4, 3, 0xd47228); s.box(44, 30, 4, 2, 0x3d7a3d) // jujube date & scallion
            // Boiling broth bubbles & rising spicy steam
            s.circle(28, 24, 2, 0xd94334); s.circle(41, 26, 2, 0xfff4db)
            for (x, y) in [(28, 6), (36, 4), (44, 7)] {
                s.line(x, y+6, x+1, y+2, 0xf0e6db); s.line(x+1, y+2, x-1, y-2, 0xded2c3)
            }
            return s
        case "BOS":
            // Boston Lobster: boiled bright-scarlet North Atlantic lobster on weathered New England pine dock, with melted butter & lemon wedge.
            s.gradientV(0, 0, 72, 54, 0x7a99a8, 0x3d5966)
            // Weathered wooden dock planks with salt crust
            s.box(0, 20, 72, 34, 0x7d6a57)
            for y in stride(from: 25, through: 50, by: 6) { s.box(0, y, 72, 1, 0x47392c) }
            // Lobster body: carapace, tail segments, flipper fans
            s.box(31, 18, 10, 16, 0xc72c1e) // carapace
            s.box(33, 16, 6, 3, 0xa82013)  // head & rostrum
            // Tail with 4 articulate segments
            for (i, ty) in [34, 38, 42, 45].enumerated() {
                let w = 8 - i
                s.box(36 - w/2, ty, w, 3, 0xb82518)
            }
            // Tail fan (uropods)
            s.polygon([(30, 48), (42, 48), (45, 52), (27, 52)], 0xc72c1e)
            // Huge crusher & pincher claws (Boston lobster signature)
            s.polygon([(23, 15), (31, 20), (27, 24), (20, 18)], 0xd93829)
            s.circle(18, 13, 5, 0xc72c1e); s.box(15, 12, 3, 2, 0x7d6a57) // claw gap
            s.polygon([(49, 15), (41, 20), (45, 24), (52, 18)], 0xd93829)
            s.circle(54, 13, 5, 0xc72c1e); s.box(54, 12, 3, 2, 0x7d6a57)
            // Long scarlet antennae
            s.line(34, 16, 22, 6, 0x8a150c); s.line(38, 16, 50, 6, 0x8a150c)
            // Small ramekin of golden melted clarified butter
            s.circle(58, 38, 5, 0xedebe4); s.circle(58, 38, 3, 0xf0c83e)
            // Fresh cut yellow lemon wedge
            s.polygon([(14, 38), (22, 38), (18, 44)], 0xedd63b); s.polygon([(15, 39), (21, 39), (18, 43)], 0xf7e868)
            return s
        case "CJU":
            // Jeju Dol Hareubang (济州岛石头爷爷): porous black volcanic basalt grandfather statue, wide round bulging eyes, broad flat nose, mushroom cap hat, hands resting on belly, surrounded by golden Jeju Hallabong mandarins.
            s.gradientV(0, 0, 72, 34, 0x5a7e94, 0xabc8d4)
            s.gradientV(0, 34, 72, 20, 0x4d7547, 0x2e4f2b)
            // Basalt statue standing in Jeju tangerine grove
            // Hat: brimmed volcanic stone cap (mushroom / phallic traditional shape)
            s.box(22, 10, 28, 4, 0x24282b); s.box(25, 7, 22, 4, 0x363b40)
            // Head & face (chiseled dark porous basalt with vesicular texture)
            s.box(24, 14, 24, 16, 0x43494f)
            // Huge protruding round eyes with thick stone eyelids (signature feature)
            s.circle(30, 18, 4, 0x24282b); s.circle(30, 18, 2, 0x616970)
            s.circle(42, 18, 4, 0x24282b); s.circle(42, 18, 2, 0x616970)
            // Broad flat nose with flaring nostrils
            s.box(34, 20, 4, 5, 0x2b3036); s.box(33, 23, 6, 2, 0x1f2326)
            // Subtle slight grin / mouth carved in stone
            s.box(32, 27, 8, 2, 0x24282b)
            // Body with hands resting on torso: one hand higher, one lower (peace / civil official posture)
            s.box(22, 30, 28, 18, 0x3d434a)
            // Left hand raised to chest level
            s.box(25, 33, 8, 4, 0x59626b); s.box(31, 33, 2, 4, 0x24282b)
            // Right hand resting on lower belly
            s.box(37, 39, 8, 4, 0x59626b); s.box(37, 39, 2, 4, 0x24282b)
            // Porous basalt stone pits (vesicles)
            for (px, py) in [(26, 15), (44, 16), (28, 28), (40, 28), (24, 42), (46, 44)] {
                s.box(px, py, 1, 1, 0x1a1c1e)
            }
            // Jeju Hallabong mandarins (济州岛丑橘 / 凸顶柑) with distinct protruding stem knob and green leaf
            for (ox, oy) in [(10, 40), (58, 41), (18, 45)] {
                s.circle(ox, oy, 5, 0xe87a1a) // orange fruit
                s.box(ox-1, oy-6, 3, 2, 0xe87a1a) // Hallabong protruding knob
                s.box(ox, oy-7, 1, 2, 0x3d6e2e)  // green stem
                s.box(ox+1, oy-7, 2, 1, 0x548f3e) // fresh leaf
                s.box(ox-2, oy-2, 2, 2, 0xf5a442) // bright rind highlight
            }
            return s
        case "ARN":
            // Sweden Dala Horse (瑞典达拉木马): view from Dalarna workshop; handcrafted pine horse painted brilliant Falun red with traditional white, blue and yellow kurbits floral saddle ornamentation.
            s.gradientV(0, 0, 72, 54, 0xd4dbde, 0x9eabb0)
            s.box(0, 36, 72, 18, 0x735740) // Swedish pine workbench
            for y in [42, 48] { s.box(0, y, 72, 1, 0x4f3a29) }
            // Horse body: classic stylized Scandinavian carved wooden silhouette in bright Falun red (#C8281C)
            s.box(24, 22, 24, 13, 0xc42a1b) // torso
            s.polygon([(24, 22), (24, 11), (31, 14), (31, 22)], 0xc42a1b) // upright arched neck
            s.box(18, 11, 8, 6, 0xc42a1b)   // head & muzzle
            s.box(23, 7, 3, 5, 0xc42a1b); s.box(27, 8, 3, 5, 0xc42a1b) // pointed pricked ears
            // 4 stout rounded carved pine legs standing squarely
            s.box(24, 34, 5, 11, 0xc42a1b); s.box(30, 34, 4, 10, 0xa82013)
            s.box(40, 34, 4, 10, 0xa82013); s.box(44, 34, 5, 11, 0xc42a1b)
            // Mane: white and blue comb pattern running down crest
            for my in stride(from: 10, through: 20, by: 3) {
                s.box(29, my, 3, 2, 0xf2ece1); s.box(31, my+1, 2, 1, 0x2b548a)
            }
            // Traditional "Kurbits" folk-art harness & saddle (curved floral swirls in white, royal blue and gold)
            s.box(31, 23, 11, 8, 0xf5f2eb) // white saddle base
            s.circle(36, 27, 3, 0x255b9e)   // blue central rosette
            s.circle(36, 27, 1, 0xf5c738)   // yellow pistil
            s.line(26, 17, 32, 24, 0xf5c738) // golden breast-strap
            s.circle(21, 13, 1, 0x1f1f21)     // black eye dot
            return s
        case "LIM":
            // Peru Alpaca (秘鲁羊驼): view at Machu Picchu citadel against sheer green peak of Huayna Picchu; fluffy cream woolly alpaca wearing handwoven Andean rainbow pom-poms & chullo harness.
            s.gradientV(0, 0, 72, 34, 0x5a829e, 0xb5d2de)
            s.gradientV(0, 34, 72, 20, 0x3d7338, 0x21471d)
            // Huayna Picchu iconic sugarloaf emerald green mountain peak in background
            s.polygon([(10, 34), (28, 8), (46, 34)], 0x3d6639)
            s.polygon([(28, 8), (38, 19), (46, 34)], 0x2d4d29) // shaded mountain ridge
            s.polygon([(36, 34), (54, 14), (72, 34)], 0x487542)
            // Inca granite agricultural terraces in foreground
            s.box(0, 32, 72, 3, 0x8a8479); s.box(0, 42, 72, 3, 0x736c63)
            // Fluffy white/cream Huacaya alpaca standing proudly on terrace
            s.circle(34, 30, 9, 0xf5f0e4); s.circle(42, 30, 8, 0xf2ede1) // rounded barrel body
            s.box(28, 14, 7, 17, 0xf5f0e4) // long slender upright neck
            s.circle(28, 13, 5, 0xf7f4eb)   // cute round head with fluffy fleece
            s.box(25, 9, 2, 4, 0xded8cb); s.box(29, 9, 2, 4, 0xded8cb) // spear-shaped ears
            s.circle(26, 13, 1, 0x261e1a)   // large dark gentle eye
            s.box(22, 14, 4, 3, 0xded6c5); s.box(22, 16, 2, 1, 0x261e1a) // black muzzle tip
            // 4 slender woolly legs
            s.box(27, 38, 3, 9, 0xe8e0d1); s.box(33, 38, 3, 9, 0xd4ccbd)
            s.box(40, 38, 3, 9, 0xd4ccbd); s.box(45, 38, 3, 9, 0xe8e0d1)
            // Colorful Andean woven saddle blanket (Aguayo) with geometric stripes
            s.box(33, 26, 11, 7, 0xc72c2c) // red stripe
            s.box(33, 28, 11, 2, 0xf5c72a) // yellow gold stripe
            s.box(33, 30, 11, 2, 0x2475ab) // cyan blue stripe
            // Hanging rainbow wool pom-poms around neck (traditional Peruvian decoration)
            for (px, py, pc): (Int, Int, UInt32) in [(25, 23, 0xd92929), (27, 24, 0xeb9e23), (29, 24, 0x2b8f44), (31, 23, 0x85298f)] {
                s.circle(px, py, 1, pc)
            }
            return s
        case "BNE":
            // Brisbane Koala (布里斯班考拉): Lone Pine Koala Sanctuary; fluffy grey marsupial with round white-tufted ears & leathery black oval nose, wedged in the fork of a smooth bark gum tree eating eucalyptus leaves.
            s.gradientV(0, 0, 72, 54, 0x6e96a8, 0xbad0d9)
            // Eucalyptus / gum tree trunk and branching fork
            s.box(44, 0, 10, 54, 0xd4cec5) // smooth white/cream gum tree bark
            s.box(42, 0, 2, 54, 0x8a8479)  // trunk shadow
            s.polygon([(16, 24), (44, 36), (44, 42), (16, 30)], 0xbab2a6) // lateral bough
            // Koala round cuddly body curled into the fork
            s.circle(34, 30, 10, 0x787d82); s.circle(34, 30, 8, 0x8f959c) // ash grey back
            s.circle(30, 32, 6, 0xe8ecef)   // white fluffy chest bib
            // Round head with chubby cheeks
            s.circle(28, 20, 8, 0x8f959c)
            // Large signature fluffy ears with white interior tufts
            s.circle(22, 15, 5, 0x6e7378); s.circle(22, 15, 3, 0xf2f5f7)
            s.circle(35, 16, 5, 0x6e7378); s.circle(35, 16, 3, 0xf2f5f7)
            // Large black leathery oval nose (dominant koala feature)
            s.box(26, 20, 5, 7, 0x1f2224)
            s.circle(23, 19, 1, 0x121314); s.circle(33, 19, 1, 0x121314) // dark beady eyes
            // Paws gripping tree bark with strong curved black claws
            s.box(38, 33, 5, 4, 0x6e7378); s.box(42, 34, 2, 2, 0x1a1a1c) // claws
            // Fresh eucalyptus leaves (sickle-shaped blue-green gum leaves)
            for (lx, ly) in [(10, 16), (18, 12), (24, 8), (52, 20), (56, 30), (50, 42)] {
                s.polygon([(lx, ly), (lx+8, ly-3), (lx+12, ly+2), (lx+4, ly+4)], 0x486b4f)
                s.line(lx, ly, lx+10, ly, 0x739c7a) // central leaf vein
            }
            return s
        case "PER":
            // Perth Black Swan (珀斯黑天鹅): sailing on Swan River with Perth CBD modern glass skyline reflected across blue waters; jet-black plumage, elegant S-curved neck & vivid coral-red bill with white bar.
            s.gradientV(0, 0, 72, 30, 0x547996, 0xbad0de)
            s.gradientV(0, 30, 72, 24, 0x1f576e, 0x0f2e3a)
            // Perth skyline across river (Central Park tower & glass high-rises)
            for (bx, bw, bh) in [(4, 7, 14), (13, 9, 18), (24, 8, 15), (52, 10, 16), (64, 6, 12)] {
                s.box(bx, 30-bh, bw, bh, 0x446073)
                s.box(bx+1, 31-bh, bw-2, 2, 0x8fbdd4) // glass roof highlight
            }
            // Western Australia Black Swan (Cygnus atratus) gliding on water
            // Ruffled buoyant body feathers with raised curled wing primaries
            s.polygon([(20, 34), (46, 34), (48, 40), (22, 40)], 0x1a1c1e)
            s.circle(32, 35, 7, 0x242729); s.circle(36, 34, 6, 0x141517)
            // Slender, graceful upright S-curved neck
            s.line(42, 36, 44, 24, 0x1a1c1e); s.line(43, 36, 45, 24, 0x1a1c1e)
            s.line(44, 24, 46, 18, 0x1a1c1e); s.line(45, 24, 47, 18, 0x1a1c1e)
            // Sleek black head & red eye
            s.circle(47, 17, 3, 0x1a1c1e)
            s.circle(46, 16, 1, 0xd42a2a) // red iris eye
            // Vivid bright coral-red bill with white subterminal band (key black swan trait)
            s.polygon([(49, 17), (56, 18), (49, 20)], 0xd92b23) // scarlet bill
            s.box(52, 17, 2, 2, 0xf5f5fa) // distinct white bar across beak
            // Clean bow wave and rippling water wake
            for (rx, ry, rw) in [(14, 42, 22), (24, 45, 18), (38, 43, 16), (48, 41, 10)] {
                s.box(rx, ry, rw, 1, 0x68a2b8)
            }
            return s
        case "CPH":
            // Copenhagen Little Mermaid (哥本哈根小美人鱼): Edvard Eriksen bronze statue sitting melancholically on granite boulder at Langelinie promenade with Copenhagen port waters and historic wind turbine.
            s.gradientV(0, 0, 72, 34, 0x4f708a, 0xadc4d1)
            s.gradientV(0, 34, 72, 20, 0x244f63, 0x142e3b)
            // Distant Refshaleøen industrial harbour & modern white wind turbine
            s.box(62, 10, 1, 16, 0xd4dee3) // turbine mast
            s.line(62, 10, 56, 6, 0xd4dee3); s.line(62, 10, 68, 6, 0xd4dee3); s.line(62, 10, 62, 17, 0xd4dee3) // blades
            // Natural weathered granite boulders jutting out of the shallow shoreline
            s.polygon([(20, 44), (28, 33), (48, 33), (56, 44)], 0x63696e) // main rock
            s.polygon([(22, 44), (30, 35), (46, 35), (54, 44)], 0x7c858c) // sunlit face
            s.box(14, 41, 12, 6, 0x4d5357) // side boulder
            // Bronze sculpture with aged greenish verdigris patina & bronze highlights
            // Head with hair tied back, looking downwards toward water
            s.circle(36, 16, 3, 0x42544a)
            s.box(34, 18, 2, 3, 0x38453d) // neck tilted
            // Slender human torso & arms resting on stone
            s.box(34, 21, 5, 8, 0x4f6156)
            s.box(35, 23, 2, 3, 0x8a7a59) // warm bronze rub highlight on shoulder/arm
            s.line(33, 22, 30, 30, 0x38453d) // left arm supporting weight on boulder
            // Lower body transitioning into fish tail & double fins draped over the stone
            s.polygon([(34, 29), (42, 29), (46, 37), (38, 37)], 0x38453d) // tail
            s.polygon([(44, 36), (50, 35), (48, 39)], 0x2b3630) // tail fluke
            // Gentle Baltic harbour tide washing over base of boulder
            for (wx, wy, ww) in [(16, 46, 18), (34, 45, 22), (52, 47, 14)] {
                s.box(wx, wy, ww, 1, 0x8bb8c7)
            }
            return s
        case "SIN":
            // Singapore Merlion spouting water arc into Marina Bay with Marina Bay Sands towers in background.
            s.gradientV(0, 0, 72, 34, 0x4a738c, 0xaecdd9)
            s.gradientV(0, 34, 72, 20, 0x2b6378, 0x143947)
            // Marina Bay Sands hotel 3 towers & skypark surfboard rooftop across bay
            for tx in [40, 50, 60] { s.box(tx, 14, 5, 20, 0x6e8894) }
            s.polygon([(36, 13), (68, 11), (67, 14), (37, 15)], 0x546e7a)
            // Merlion statue (white mythical creature: lion head & scaly fish body)
            s.box(14, 18, 14, 22, 0xf0ede1) // body
            s.box(12, 14, 16, 7, 0xf2efe6)  // lion mane & head
            s.circle(23, 17, 2, 0x3d4145)     // eye
            s.polygon([(18, 40), (28, 40), (25, 46), (15, 46)], 0xd9d5c5) // fish tail
            // Pedestal terrace
            s.box(10, 44, 22, 4, 0x8a9194)
            // Graceful continuous water spout arching from lion mouth across bay into water
            for (wx, wy) in [(28, 18), (32, 19), (36, 21), (40, 24), (43, 28), (45, 33), (46, 38)] {
                s.box(wx, wy, 2, 2, 0xffffff)
                s.box(wx, wy+1, 2, 2, 0xbfe8f5)
            }
            // Water splash & ripples at splashdown
            s.box(43, 40, 8, 2, 0xedf7fa)
            s.box(40, 42, 14, 1, 0x82b9c7)
            return s
        case "DXB":
            // Dubai Burj Khalifa: world tallest stepped skyscraper reflecting desert sunset gold into Arabian Gulf.
            s.gradientV(0, 0, 72, 54, 0x2e4259, 0xd48750)
            s.gradientV(0, 42, 72, 12, 0x1a3344, 0x0f222e)
            // Glowing sunset reflection on water
            for y in stride(from: 43, through: 52, by: 2) { s.box(30, y, 12, 1, 0xe8a864) }
            // Burj Khalifa Y-shaped tiered architecture with 26 stepped setbacks and stainless steel spire
            s.box(35, 2, 2, 40, 0xdcebf2) // top spire & pinnacle
            s.box(34, 10, 4, 32, 0xb8cdd9)
            s.box(33, 18, 6, 24, 0x9cb5c4)
            s.box(31, 26, 10, 16, 0x819eaf)
            s.box(29, 32, 14, 10, 0x678799)
            s.box(27, 37, 18, 5, 0x517385)
            // Left & right wing setbacks reflecting orange sunset light
            s.box(31, 26, 2, 16, 0xf0c07d); s.box(39, 30, 2, 12, 0x517385)
            // Downtown Dubai low-rise skyline shadows
            for (bx, bw, bh) in [(6, 12, 10), (18, 8, 14), (46, 10, 12), (58, 10, 8)] {
                s.box(bx, 42-bh, bw, bh, 0x3d4f5c)
                s.box(bx+2, 44-bh, 2, 2, 0xf2d98d) // illuminated window
            }
            return s
        case "KUL":
            // Kuala Lumpur Petronas Twin Towers: Islamic 8-point geometric floorplate, stainless steel multi-faceted facade & double-decker skybridge.
            s.gradientV(0, 0, 72, 54, 0x253545, 0x597287)
            s.box(0, 42, 72, 12, 0x1a2630)
            // Twin towers side-by-side
            for tx in [20, 43] {
                // Pinnacle spires
                s.box(tx+4, 3, 1, 9, 0xf0f5fa)
                s.box(tx+3, 12, 3, 4, 0xcddde6)
                // Multi-tiered cylinder & setbacks
                s.box(tx+2, 16, 5, 26, 0xa8c0cc)
                s.box(tx+1, 23, 7, 19, 0x8ba6b3)
                s.box(tx, 30, 9, 12, 0x73909e)
                // Stainless steel highlights and horizontal rings
                for y in [18, 22, 26, 31, 36, 40] {
                    s.box(tx, y, 9, 1, 0xffffff)
                }
            }
            // Double-decker Skybridge connecting towers on floors 41 and 42 (Y=26..29)
            s.box(28, 26, 16, 3, 0xd4e2e8)
            s.line(29, 29, 32, 34, 0x8ba6b3); s.line(43, 29, 40, 34, 0x8ba6b3) // V-shaped support struts
            // Lush KLCC park greenery in foreground
            s.polygon([(0, 54), (16, 44), (36, 48), (56, 44), (72, 54)], 0x224a2f)
            return s
        case "BKK":
            // Bangkok Wat Phra Kaew & Grand Palace (曼谷大皇宫与玉佛寺金色舍利塔): Phra Sri Rattana Chedi bell-shaped stupa covered in thousands of real gold-leaf glass tiles glittering under tropical Thai sun.
            s.gradientV(0, 0, 72, 34, 0x487a99, 0xb8d4e0)
            s.gradientV(0, 34, 72, 20, 0x6e8a60, 0x3d5435)
            // Grand Palace marble courtyard platform & carved balustrade
            s.box(10, 36, 52, 6, 0xded8cc); s.box(12, 40, 48, 2, 0xb5ad9e)
            // Golden bell stupa (Chedi)
            // Slender spire (ringed spire + lotus bud spire finial)
            s.box(35, 3, 2, 8, 0xfff0aa) // topmost crystal drop
            for sy in [6, 8, 10] { s.box(34, sy, 4, 1, 0xedd04a) }
            // Octagonal high pedestal ring
            s.box(32, 11, 8, 3, 0xd4a52c)
            // Bulbous golden bell (Anda / bell dome)
            s.polygon([(30, 14), (42, 14), (48, 28), (24, 28)], 0xf2be38)
            s.polygon([(32, 14), (40, 14), (44, 28), (28, 28)], 0xffdb59) // central golden sheen
            s.box(22, 28, 28, 4, 0xd4a52c) // lower mouldings
            s.box(18, 32, 36, 4, 0xb8891d) // stepped octagonal base
            // Gilded guardian Yaksha (demon guardian giant) standing by stairs on left
            s.box(14, 28, 4, 8, 0x247a38); s.box(15, 26, 2, 2, 0xe8b835) // green demon face & gold crown
            s.box(17, 30, 1, 6, 0xbaa247) // club
            // Red and gold tiered Thai temple roofs (Prasat) flanking on right
            s.polygon([(48, 32), (58, 22), (68, 32)], 0xc43125) // orange-red glazed tiles
            s.box(48, 31, 20, 2, 0xedd04a) // golden eaves trim with chofah bird horn
            s.line(68, 31, 70, 27, 0xedd04a) // soaring chofah skyward hook
            return s
        case "JFK":
            // New York Statue of Liberty (自由女神像): Liberty Island harbor view looking up from Upper New York Bay; copper verdigris patina, 7-spike radiate crown, tabula ansata tablet & gilded flame blazing gold.
            s.gradientV(0, 0, 72, 34, 0x3d5a75, 0x9fbcd4)
            s.gradientV(0, 34, 72, 20, 0x22485e, 0x0f2b3b)
            // Fort Wood 11-pointed star-shaped granite fortress base & pedestal
            s.box(22, 34, 28, 8, 0x827c73); s.box(24, 32, 24, 3, 0x9c968c)
            // Classical Greek neoclassical copper statue (oxidized sea green #649B88)
            // Flowing draped stola & palla robe
            s.polygon([(26, 24), (38, 24), (42, 34), (22, 34)], 0x588f7b)
            s.box(28, 22, 12, 12, 0x67a18d)
            // Left arm cradling the Declaration tablet (JULY IV MDCCLXXVI)
            s.box(22, 24, 4, 6, 0x528271)
            // Head and classical facial features facing harbour
            s.circle(32, 18, 3, 0x73ab97)
            // 7-ray radiate crown (symbolizing 7 seas and 7 continents)
            for (rx, ry) in [(28, 14), (30, 13), (32, 12), (34, 13), (36, 14)] {
                s.line(32, 18, rx, ry, 0x88c2ad)
            }
            // Raised right arm holding torch aloft towards Manhattan
            s.line(38, 22, 46, 11, 0x67a18d); s.line(39, 22, 47, 11, 0x588f7b)
            s.box(45, 9, 4, 3, 0x3d352b) // copper torch balcony
            // Pure 24-karat gold leaf flame (restored 1986 gilded torch) gleaming bright
            s.circle(47, 7, 3, 0xf5c727)
            s.box(46, 5, 2, 2, 0xfff3a8) // incandescent flame core
            s.line(47, 4, 48, 2, 0xf5b027) // flame tip
            return s
        case "SEA":
            // Seattle Space Needle & snowy Mount Rainier (西雅图太空针塔与雷尼尔雪山): view from Kerry Park on Queen Anne Hill; massive glaciated volcanic peak rising above Puget Sound with 605-ft flying saucer Space Needle.
            s.gradientV(0, 0, 72, 34, 0x4f7087, 0xb8cee0)
            s.gradientV(0, 34, 72, 20, 0x224a5c, 0x142f3b)
            // Massive snow-capped Mount Rainier (active stratovolcano, 14,411 ft) in distant background
            s.polygon([(0, 34), (24, 12), (48, 34)], 0x6e7b8a)
            s.polygon([(16, 22), (24, 12), (32, 22)], 0xf5f8fa) // snow dome peak
            s.polygon([(24, 12), (36, 26), (48, 34)], 0x546270) // shaded glacier crevasses
            // Kerry Park Queen Anne hill evergreen fir trees in middleground
            for px in [4, 12, 60, 66] { s.polygon([(px, 34), (px+3, 24), (px+6, 34)], 0x1f3823) }
            // Space Needle (1962 World's Fair icon)
            // Central aircraft warning beacon needle
            s.box(47, 2, 1, 8, 0xd4dee3)
            // Flying saucer observation deck (Halos of the Needle + rotating restaurant)
            s.polygon([(36, 12), (58, 12), (54, 16), (40, 16)], 0xf0f3f5)
            s.box(38, 13, 18, 2, 0x24333b) // panoramic observation window strip
            s.box(42, 10, 10, 2, 0xd95938) // "Astronaut Red" / "Orbital Olive" roof saucer ring
            // 3 tripod steel legs curving inwards to narrow waist and flaring out to concrete base
            s.line(42, 16, 45, 26, 0xc2cfd6); s.line(45, 26, 43, 38, 0xc2cfd6)
            s.line(52, 16, 49, 26, 0xc2cfd6); s.line(49, 26, 51, 38, 0xc2cfd6)
            s.box(46, 16, 2, 22, 0x8f9ea6) // central core elevator shaft (high-speed glass elevators)
            return s
        case "ORD":
            // Chicago Cloud Gate ("The Bean" 云门): Millennium Park AT&T Plaza; seamless liquid-mercury polished stainless steel elliptical sculpture reflecting Chicago's Michigan Avenue historic cliff skyline and blue sky.
            s.gradientV(0, 0, 72, 34, 0x486b87, 0xaec9de)
            s.gradientV(0, 34, 72, 20, 0x7a838a, 0x474e54)
            // Historic Michigan Avenue streetwall skyscrapers in background (The Heritage, Crain Communications)
            for (bx, bw, bh) in [(4, 8, 18), (14, 10, 24), (26, 8, 20), (44, 9, 26), (55, 12, 19)] {
                s.box(bx, 34-bh, bw, bh, 0x455663)
                for wy in stride(from: 34-bh+3, through: 31, by: 4) { s.box(bx+2, wy, bw-4, 1, 0xebd388) }
            }
            // Plaza paving stones
            s.box(0, 34, 72, 20, 0x6e767d)
            for y in stride(from: 37, through: 52, by: 4) { s.box(0, y, 72, 1, 0x565d63) }
            // Cloud Gate / The Bean (Anish Kapoor mirror-polished stainless steel legume)
            // Outer smooth curved elliptical dome
            s.polygon([(16, 36), (22, 22), (36, 18), (50, 22), (56, 36), (46, 36), (36, 31), (26, 36)], 0xcad7e0)
            // High curvature mirrored reflection of Chicago blue sky on top surface
            s.polygon([(26, 22), (36, 19), (46, 22), (40, 26), (32, 26)], 0x618da8)
            // Distorted reflection of skyline along mid-belly of The Bean
            s.box(22, 25, 28, 3, 0x3d4a54)
            s.box(25, 24, 22, 2, 0xf0f7fa) // brilliant white specular sun glare
            // 12-ft concave underbelly arch (the "omphalos" where visitors walk underneath)
            s.polygon([(28, 36), (36, 31), (44, 36)], 0x1f262b) // deep shadowy concave center
            s.box(34, 33, 4, 2, 0x8fa3b0) // visitors reflected upside down
            return s
        case "LIS":
            // Pastel de Nata on blue-white Portuguese azulejo tile.
            s.box(0,0,72,54,0xe8e6dc)
            for y in stride(from: 0, through: 48, by: 12) {
                for x in stride(from: 0, through: 60, by: 12) {
                    s.box(x+4,y+4,4,4,0x567ba6)
                }
            }
            s.circle(36,30,14,0xf5f3eb)
            s.polygon([(24,28),(48,28),(44,38),(28,38)],0xc98b44)
            s.box(25,25,22,5,0xe6b55c); s.box(29,26,5,3,0x59341d); s.box(38,27,6,2,0x59341d)
            return s
        case "MUC":
            // Bavarian pretzel with coarse salt on wooden board.
            s.box(0,0,72,54,0xd6cbb8); s.box(10,10,52,36,0x9c724c)
            s.circle(28,24,9,0x9e592b); s.circle(28,24,5,0x9c724c)
            s.circle(44,24,9,0x9e592b); s.circle(44,24,5,0x9c724c)
            s.box(22,30,28,6,0xb36937); s.box(34,20,4,14,0x8a4b22)
            for (sx,sy) in [(25,18),(43,17),(29,32),(41,32),(36,24)] { s.box(sx,sy,2,2,0xf5f2ea) }
            return s
        case "TSN":
            // Tianjin crispy twisted Mahua braids on porcelain plate.
            s.box(0,0,72,54,0xc8d4c6); s.box(0,36,72,18,0x8a6949)
            s.circle(36,31,15,0xf0ede2); s.circle(36,31,12,0xd8d6c8)
            for (mx,my) in [(26,26),(32,24),(38,27)] {
                s.box(mx,my,12,4,0xc98336); s.box(mx+2,my+1,3,2,0xebba65); s.box(mx+7,my+1,3,2,0xebba65)
            }
            return s
        case "JNZ":
            // Jinzhou BBQ (锦州烧烤): realistic stainless steel table, iron skewer trough, charcoal fire bed, grilled lamb skewers, chicken wings & garlic eggplant with chili powder and ground cumin.
            s.gradientV(0, 0, 72, 54, 0x242022, 0x141213)
            // Stainless steel night market table top
            s.gradientV(0, 26, 72, 28, 0x8a9296, 0x545b61)
            for y in [34, 42, 50] { s.box(0, y, 72, 1, 0x9ca3a8) }
            // Long rectangular stainless barbecue trough / grill
            s.box(4, 20, 64, 12, 0x3d4347)
            s.box(6, 21, 60, 9, 0x1a1a1c) // charcoal pit
            // Glowing charcoal embers (red-hot lump charcoal)
            for cx in stride(from: 8, through: 60, by: 5) {
                s.box(cx, 24, 4, 4, 0x8a150c)
                s.box(cx+1, 25, 2, 2, 0xe84b1a)
                s.box(cx+1, 25, 1, 1, 0xf7a93b) // white-hot ash glow
            }
            // Steel wire grate
            for gx in stride(from: 6, through: 64, by: 4) { s.box(gx, 21, 1, 9, 0x6e7880) }
            // 4 real metal flat skewers of lamb meat (羊肉串): alternating lean meat, fat cube, charred edges, dusted with red chili and cumin
            for (i, sx) in [12, 22, 32, 42].enumerated() {
                // Stainless flat skewer needle & handle
                s.line(sx+2, 10, sx+2, 34, 0xd4dee3)
                s.box(sx+1, 32, 3, 5, 0x99aab3) // handle grip
                // Skewered meat chunks: char-grilled lamb cubes
                for cy in stride(from: 14, through: 28, by: 4) {
                    let isFat = (cy == 18 && i % 2 == 1) || (cy == 22 && i % 2 == 0)
                    let baseC: UInt32 = isFat ? 0xcc9662 : 0x732918
                    let charC: UInt32 = isFat ? 0x96683e : 0x381008
                    s.box(sx, cy, 5, 4, baseC)
                    s.box(sx, cy+2, 5, 1, charC) // charred grill mark
                    // Cumin seeds & red pepper flakes
                    s.box(sx+1, cy+1, 1, 1, 0xd4a537) // cumin
                    s.box(sx+3, cy+2, 1, 1, 0xc9180c) // chili flake
                }
            }
            // Whole grilled eggplant with minced garlic & scallion (烤茄子) on right
            s.box(54, 18, 14, 15, 0x381e30) // purple eggplant skin
            s.box(56, 19, 10, 13, 0xd4c28c) // tender eggplant meat
            // Minced golden fried garlic & chopped fresh green scallions
            for gy in stride(from: 20, through: 30, by: 3) {
                s.box(57, gy, 3, 2, 0xbaa14a); s.box(62, gy+1, 3, 2, 0xbaa14a)
                s.box(60, gy, 2, 2, 0x3d823d); s.box(58, gy+2, 2, 1, 0xc42718)
            }
            // Real barbecue smoke rising in wisps
            for (wx, wy) in [(18, 8), (28, 5), (38, 7), (48, 6)] {
                s.line(wx, wy+6, wx+2, wy+2, 0x8a8482); s.line(wx+2, wy+2, wx-1, wy-2, 0x595554)
            }
            return s
        case "NKG":
            // Nanjing Yunjin cloud brocade: crimson silk with gold cloud motifs.
            s.box(0,0,72,54,0x8f2d2b); s.box(6,6,60,42,0xa63835); s.box(8,8,56,38,0x8f2d2b)
            for (cx,cy) in [(22,18),(48,18),(35,30),(20,38),(50,38)] {
                s.box(cx-4,cy,9,3,0xebd078); s.box(cx-2,cy-2,5,2,0xf5df93); s.box(cx+2,cy+2,4,2,0x5c8fa6)
            }
            return s
        case "HFE":
            // Huizhou Inkstone & Inkstick: dark slate stone, pooled black ink, gold-embossed inkstick.
            s.box(0,0,72,54,0xd6cbb5); s.box(0,36,72,18,0x9e7d58)
            s.box(14,18,30,22,0x42474a); s.box(17,21,24,16,0x272a2c); s.box(19,22,20,8,0x191b1c)
            s.box(46,12,10,28,0x242629); s.box(49,16,4,14,0xd9b35b)
            return s
        case "SZX":
            // Shenzhen coastal lighthouse with sweeping yellow beam.
            s.box(0,0,72,54,0x455a6e); s.box(0,36,72,18,0x336275)
            s.polygon([(0,38),(16,30),(32,38)],0x595e5c)
            s.polygon([(20,12),(72,4),(72,22)],0xebdc8d)
            s.box(15,15,6,18,0xf0ede2); s.box(15,20,6,4,0xc94a38); s.box(15,28,6,4,0xc94a38)
            s.box(14,12,8,3,0xe8c45a); s.polygon([(14,12),(18,7),(22,12)],0xc94a38)
            return s
        case "XMN":
            // Gulangyu Grand Piano on warm stage.
            s.box(0,0,72,54,0x495361); s.box(0,36,72,18,0x7d5840)
            s.polygon([(18,24),(28,10),(54,22),(54,26),(18,26)],0x24272b)
            s.box(18,24,36,10,0x2c3036); s.box(19,31,26,3,0xf2efe4)
            for x in stride(from: 21, through: 42, by: 3) { s.box(x,31,1,2,0x1d1f22) }
            s.box(21,34,2,8,0x24272b); s.box(49,34,2,8,0x24272b)
            return s
        case "TPE":
            // Pingxi glowing sky lanterns floating into starry night sky.
            s.box(0,0,72,54,0x2b364a); s.polygon([(0,42),(24,35),(48,40),(72,34),(72,54),(0,54)],0x212936)
            for (x,y) in [(10,8),(24,5),(58,7),(65,18),(15,24)] { s.box(x,y,1,1,0xe8e2c5) }
            for (lx,ly,lw,lh) in [(30,14,12,15),(14,22,8,10),(50,18,9,11)] {
                s.polygon([(lx+2,ly),(lx+lw-2,ly),(lx+lw,ly+lh-3),(lx+lw-2,ly+lh),(lx+2,ly+lh),(lx,ly+lh-3)],0xe87b43)
                s.box(lx+3,ly+3,lw-6,lh-5,0xf7c865); s.box(lx+lw/2-1,ly+lh-2,2,2,0xfff2b2)
            }
            return s
        case "KIX":
            // Osaka Takoyaki: boat tray with 4 golden octopus balls, sauce & bonito.
            s.box(0,0,72,54,0xd9ceb8); s.box(0,35,72,19,0x8f6645)
            s.polygon([(12,30),(60,30),(52,40),(20,40)],0xc49c66)
            for (tx,ty) in [(22,26),(31,25),(40,26),(49,25)] {
                s.circle(tx,ty,5,0xd99b4e); s.box(tx-3,ty-3,6,2,0x593122); s.box(tx-2,ty-4,4,1,0xebd89b)
            }
            s.box(34,18,3,3,0xc9413b); s.box(25,19,4,2,0xe8c4a6)
            return s
        case "DEL":
            // Delhi Red Fort: Mughal red sandstone walls, central arch & white domes.
            s.box(0,0,72,54,0xc7d1bf); s.box(0,38,72,16,0x6e8c5e)
            s.box(10,22,52,18,0xa64d3c); s.box(26,16,20,24,0xb85a47)
            s.box(32,26,8,14,0x3d2822); s.box(33,24,6,2,0x3d2822)
            for dx in [16,36,56] {
                s.box(dx-3,15,6,5,0xf0ece1); s.polygon([(dx-4,15),(dx,9),(dx+4,15)],0xf0ece1)
            }
            return s
        case "YNT":
            // Yantai red folk paper-cut medallion on lattice window.
            s.box(0,0,72,54,0xdfd8c5); s.box(6,6,60,42,0x7d5c3e); s.box(9,9,54,36,0xf2ece0)
            s.circle(36,27,14,0xc93832); s.circle(36,27,9,0xf2ece0); s.circle(36,27,5,0xc93832)
            for (px,py) in [(36,11),(36,41),(20,27),(50,27)] { s.box(px-1,py-1,3,3,0xf2ece0) }
            return s
        case "WEH":
            // Weihai seaweed-thatched stone cottage by the sea.
            s.box(0,0,72,54,0xb3cdd1); s.box(0,32,72,22,0x49848f); s.box(0,38,72,16,0x7da174)
            s.box(20,27,32,14,0x969185); s.polygon([(14,29),(24,14),(48,14),(58,29)],0x6e6456)
            s.box(33,31,6,10,0x594230); s.box(23,31,5,5,0xebd494); s.box(44,31,5,5,0xebd494)
            return s
        case "TNA":
            // Jinan Baotu Spring: 3 bubbling white water jets in stone pool with willow.
            s.box(0,0,72,54,0xc2d4c2); s.box(0,30,72,24,0x4d8a87); s.box(10,30,52,3,0x9c988c)
            for wx in [25,36,47] {
                s.box(wx-1,24,3,13,0xeef5f2); s.circle(wx,23,3,0xffffff); s.box(wx-4,36,9,2,0xb3ded8)
            }
            s.box(6,6,3,26,0x634b35); s.polygon([(2,12),(18,8),(14,24),(2,22)],0x63915a)
            return s
        case "SJW":
            // Zhaozhou Bridge: ancient single-span stone arch with open spandrels.
            s.box(0,0,72,54,0xc8d1bf); s.box(0,34,72,20,0x528287)
            s.box(4,24,64,6,0xb5ab96); s.box(4,22,64,2,0x9c927e)
            s.polygon([(12,35),(24,27),(48,27),(60,35)],0x528287)
            s.circle(16,28,3,0xc8d1bf); s.circle(56,28,3,0xc8d1bf)
            return s
        case "HRB":
            // Harbin glowing translucent ice castle against winter night sky.
            s.box(0,0,72,54,0x27354a); s.box(0,40,72,14,0xd9e8ed)
            for (x,y) in [(10,8),(22,5),(54,9),(63,16)] { s.box(x,y,1,1,0xf0f4f7) }
            s.box(18,22,36,18,0x7fc4d9); s.box(28,14,16,26,0x99d9eb)
            s.polygon([(17,22),(21,12),(25,22)],0xb3e8f5); s.polygon([(47,22),(51,12),(55,22)],0xb3e8f5)
            s.polygon([(28,14),(36,5),(44,14)],0xc7f2fc); s.box(33,31,6,9,0x3c6985)
            return s
        case "HET":
            // Hohhot Morin Khuur (horse-head fiddle) over green grassland.
            s.box(0,0,72,54,0xc2d6c4); s.box(0,34,72,20,0x6e9c63)
            s.box(30,24,12,16,0xa66138); s.box(32,26,8,12,0xd9b37c)
            s.box(35,10,2,15,0x7d4425); s.polygon([(33,10),(37,6),(41,9),(37,13)],0x7d4425)
            s.box(22,32,28,1,0xe8e2d0)
            return s
        case "NNG":
            // Nanning Zhuang embroidered silk ball (Xiuqiu) with tassels.
            s.box(0,0,72,54,0xc8d4c2); s.box(35,4,2,10,0xd9b35b)
            s.circle(36,24,11,0xc9423b); s.box(27,22,18,4,0x528f78); s.box(34,15,4,18,0xebd06b)
            s.box(34,35,4,4,0xebd06b); s.box(32,39,2,9,0xc9423b); s.box(35,39,2,10,0xebd06b); s.box(38,39,2,9,0xc9423b)
            return s
        case "LXA":
            // Lhasa golden Tibetan prayer wheel.
            s.box(0,0,72,54,0xcac4ab); s.box(34,34,4,14,0x6e472b)
            s.box(26,12,20,22,0xd9a83e); s.box(24,10,24,3,0xb88628); s.box(24,33,24,3,0xb88628)
            s.box(28,18,16,8,0xa63a33); s.box(30,20,12,4,0xf2cf66)
            s.box(46,20,6,2,0x8f6b32); s.circle(53,21,3,0xd9a83e)
            return s
        case "HKG":
            // Hong Kong green-and-white Star Ferry crossing Victoria Harbour.
            s.box(0,0,72,54,0x9fb8c2); s.box(0,30,72,24,0x3b7687)
            for (bx,by,bw) in [(4,14,8),(14,10,9),(26,16,7),(46,12,8),(58,15,9)] { s.box(bx,by,bw,16,0x5a7078) }
            s.box(18,26,36,6,0xf2efe4); s.box(16,32,40,5,0x3c7856); s.box(34,22,4,4,0xd9b35b)
            for x in stride(from: 21, through: 49, by: 5) { s.box(x,28,3,2,0x496670) }
            return s
        case "HIJ":
            // Hiroshima Origami Paper Crane.
            s.box(0,0,72,54,0xcad6cc); s.box(0,38,72,16,0xa8b5a6)
            s.polygon([(22,30),(36,16),(46,30)],0xf5f2e8); s.polygon([(36,16),(46,30),(54,18)],0xe0dcd0)
            s.polygon([(22,30),(14,16),(28,24)],0xe8e4d8); s.polygon([(44,28),(54,14),(58,17),(48,29)],0xf5f2e8)
            s.box(58,16,3,2,0xd95f48)
            return s
        case "NGO":
            // Nagoya Golden Shachihoko on castle roof tiles.
            s.box(0,0,72,54,0xaec4cc); s.box(0,38,72,16,0x3f494d)
            s.polygon([(26,38),(28,22),(36,12),(44,18),(38,28),(46,38)],0xe3b33d)
            s.box(33,14,5,5,0xf5cf64); s.box(31,15,2,2,0x3a2f26)
            return s
        case "OKA":
            // Okinawa Shisa guardian lion on red tile roof.
            s.box(0,0,72,54,0x9ec4cf); s.box(0,32,72,22,0x3d7c8f)
            s.polygon([(14,42),(36,34),(58,42),(58,54),(14,54)],0xb84a39)
            s.box(26,20,20,16,0xc9684b); s.box(24,14,24,9,0xd97a5b)
            s.box(29,17,3,3,0xf2ece0); s.box(40,17,3,3,0xf2ece0); s.box(32,21,8,3,0x4a2920)
            return s
        case "ULN":
            // Ulaanbaatar white Mongolian Ger (yurt) on green steppe.
            s.box(0,0,72,54,0xaec9cf); s.box(0,34,72,20,0x739c5e)
            s.box(18,26,36,14,0xf0ede2); s.polygon([(16,26),(36,15),(56,26)],0xe3dfd2)
            s.box(33,30,6,10,0xc95b35); s.box(20,30,32,2,0x4b7ca6)
            return s
        case "HAN":
            // Hanoi conical bamboo hat (Nón lá) & pink lotus flower.
            s.box(0,0,72,54,0xc2d4c2); s.box(0,34,72,20,0x498482)
            s.polygon([(16,32),(36,14),(56,32)],0xdec283); s.box(26,26,20,2,0xb89656)
            s.circle(54,42,6,0x558a58); s.circle(54,39,4,0xe88ca2)
            return s
        case "MNL":
            // Manila colorful Philippine Jeepney.
            s.box(0,0,72,54,0xb8d1cc); s.box(0,38,72,16,0x78746d)
            s.box(14,20,44,18,0xd94b3b); s.box(16,18,34,4,0xebd059); s.box(18,22,12,7,0xaec9d4)
            s.box(32,22,22,6,0x4988a6); s.box(14,31,44,3,0xebd059)
            s.circle(23,39,4,0x2b2d30); s.circle(49,39,4,0x2b2d30)
            return s
        case "CGK":
            // Jakarta Indonesian Batik patterned cloth.
            s.box(0,0,72,54,0x5c3e2b); s.box(6,6,60,42,0x8c5938)
            for y in stride(from: 10, through: 38, by: 10) {
                for x in stride(from: 10, through: 54, by: 12) {
                    s.polygon([(x+4,y),(x+8,y+4),(x+4,y+8),(x,y+4)],0xebd089)
                    s.box(x+3,y+3,2,2,0x354d63)
                }
            }
            return s
        case "PNH":
            // Phnom Penh golden lotus-bud stupa on stepped terrace.
            s.box(0,0,72,54,0xc9b89c); s.box(0,38,72,16,0x688c5e)
            s.box(18,34,36,6,0xd9d2c2); s.box(24,28,24,6,0xe3dcd0)
            s.polygon([(28,28),(36,8),(44,28)],0xd9a83e)
            return s
        case "KTM":
            // Kathmandu Thangka mandala scroll.
            s.box(0,0,72,54,0x8f332c); s.box(14,6,44,42,0x3b4d78); s.box(18,10,36,34,0xd9a848)
            s.circle(36,27,13,0xa63832); s.circle(36,27,9,0x4b8a78); s.circle(36,27,5,0xf2cf66)
            return s
        case "BOM":
            // Mumbai Gateway of India basalt arch by the sea.
            s.box(0,0,72,54,0xc9b59c); s.box(0,36,72,18,0x498291)
            s.box(14,16,44,22,0xc49c66); s.box(28,20,16,18,0x498291); s.circle(36,22,8,0xc9b59c)
            s.box(14,10,6,6,0xb38b56); s.box(52,10,6,6,0xb38b56); s.box(32,10,8,6,0xb38b56)
            return s
        case "DOH":
            // Doha open oyster shell with glowing white pearl.
            s.box(0,0,72,54,0xb8d4cc); s.box(0,34,72,20,0xdfd0a8)
            s.polygon([(20,34),(26,18),(36,15),(46,18),(52,34)],0xd9b3a3)
            s.polygon([(22,34),(50,34),(46,42),(26,42)],0xc49a89)
            s.circle(36,32,5,0xf7f5ee); s.box(34,29,2,2,0xffffff)
            return s
        case "MCT":
            // Muscat Omani frankincense burner (Mabkhara) with rising smoke.
            s.box(0,0,72,54,0xd6c6ab); s.box(0,38,72,16,0x9e7852)
            s.polygon([(24,22),(48,22),(42,32),(30,32)],0xc99c66)
            s.polygon([(30,32),(42,32),(46,40),(26,40)],0xb38550)
            s.box(31,19,10,3,0xd95f3b)
            for (x,y) in [(32,12),(38,9),(34,6)] { s.box(x,y,3,4,0xf0ece2) }
            return s
        case "ATH":
            // Athens Parthenon marble columns & pediment.
            s.box(0,0,72,54,0xaec7cf); s.box(0,38,72,16,0x8f8a78)
            s.polygon([(14,18),(36,9),(58,18)],0xf0ede2); s.box(16,18,40,3,0xe0dcd0)
            for x in stride(from: 18, through: 52, by: 6) { s.box(x,21,3,17,0xf2efe4) }
            s.box(14,38,44,3,0xd5d2c5)
            return s
        case "MXP":
            // Milan Gothic stained-glass rose window.
            s.box(0,0,72,54,0x3d424a)
            s.circle(36,27,18,0x595e66); s.circle(36,27,15,0x496ea6)
            s.circle(36,27,10,0xc94b45); s.circle(36,27,5,0xf2cf66)
            for (px,py) in [(36,14),(36,38),(23,27),(47,27)] { s.box(px-1,py-1,3,3,0x66a688) }
            return s
        case "FRA":
            // Frankfurt Bembel stoneware jug & ribbed glass of golden Apfelwein.
            s.box(0,0,72,54,0xcfc6b4); s.box(0,36,72,18,0x8a6949)
            s.box(18,16,16,22,0x8c9aa6); s.box(21,12,10,4,0x788691); s.box(22,22,8,8,0x4b6a8c)
            s.box(44,23,10,15,0xd9e3e6); s.box(45,26,8,10,0xe3b84f)
            return s
        case "ZRH":
            // Zurich gold pocket watch with Roman dial & chain.
            s.box(0,0,72,54,0x3b4856); s.box(34,9,4,4,0xd9a83e)
            s.circle(36,28,15,0xd9a83e); s.circle(36,28,12,0xf5f2e6)
            s.box(35,20,2,8,0x2b2d30); s.box(35,27,6,2,0x2b2d30)
            for x in stride(from: 10, through: 34, by: 4) { s.box(x,10,2,2,0xd9a83e) }
            return s
        case "VIE":
            // Vienna music sheet with treble clef & eighth notes.
            s.box(0,0,72,54,0x453d38); s.box(12,8,48,38,0xf2ece0)
            for y in [18,23,28,33] { s.box(16,y,40,1,0x8c8478) }
            s.box(22,16,2,18,0x2b2d30); s.circle(23,28,3,0x2b2d30)
            s.box(34,20,2,12,0x2b2d30); s.circle(33,32,2,0x2b2d30)
            s.box(44,17,2,12,0x2b2d30); s.circle(43,29,2,0x2b2d30); s.box(34,20,12,2,0x2b2d30)
            return s
        case "PRG":
            // Prague Astronomical Clock (Orloj) zodiac dial.
            s.box(0,0,72,54,0xb89c72); s.box(12,6,48,42,0x967e5b)
            s.circle(36,27,16,0x364d73); s.circle(36,27,10,0xd9a83e); s.circle(36,27,5,0x4982a6)
            s.box(35,15,2,12,0xf2cf66)
            return s
        case "BCN":
            // Barcelona Sagrada Familia four sculpted spires.
            s.box(0,0,72,54,0xaec7cf); s.box(0,38,72,16,0x7d996e)
            for (sx,sh) in [(20,26),(29,32),(39,32),(48,26)] {
                s.polygon([(sx,38),(sx+2,38-sh),(sx+4,38)],0xc9ab7c)
                s.box(sx+1,38-sh-2,2,2,0xf2cf66)
            }
            s.box(22,26,28,12,0xb89668); s.circle(36,30,3,0x496ea6)
            return s
        case "HEL":
            // Helsinki wooden sauna bucket & ladle with steam.
            s.box(0,0,72,54,0x8f6b4d); s.box(0,36,72,18,0xb88f66)
            s.polygon([(24,24),(48,24),(45,38),(27,38)],0xc99c66)
            s.box(25,28,22,2,0x594230); s.box(26,34,20,2,0x594230)
            s.polygon([(40,24),(52,12),(54,14),(42,24)],0xd9b37c)
            for (x,y) in [(28,12),(35,9),(42,13)] { s.box(x,y,2,4,0xf0ece2) }
            return s
        case "OSL":
            // Oslo Viking longship with striped sail & round shields.
            s.box(0,0,72,54,0x9eb8bf); s.box(0,32,72,22,0x3c6978)
            s.box(35,10,2,24,0x593e2b); s.box(24,13,22,14,0xc94238); s.box(30,13,6,14,0xf0ece2)
            s.polygon([(14,32),(58,32),(50,38),(22,38)],0x6e472b)
            s.box(12,26,3,6,0x6e472b); s.box(10,25,3,3,0xd9a83e)
            for sx in stride(from: 24, through: 46, by: 6) { s.circle(sx,34,2,0xd9a83e) }
            return s
        case "DUB":
            // Dublin vivid emerald-green three-leaf shamrock.
            s.box(0,0,72,54,0xc2d6c4); s.box(0,38,72,16,0x6a965e)
            s.circle(36,17,7,0x3c914b); s.circle(27,25,7,0x3c914b); s.circle(45,25,7,0x3c914b)
            s.box(35,25,2,14,0x2e733b)
            return s
        case "NBO":
            // Nairobi flat-topped Acacia tree against golden savanna sunset.
            s.box(0,0,72,54,0xe38a4b); s.box(0,0,72,18,0xd9683b); s.circle(54,22,7,0xf5d478)
            s.box(0,36,72,18,0x4a382b)
            s.box(34,22,4,15,0x33251d); s.box(16,18,40,4,0x2e4a2b); s.box(22,15,28,3,0x3a5c35)
            return s
        case "CPT":
            // Cape Town flat-topped Table Mountain with white cloud tablecloth.
            s.box(0,0,72,54,0xaec9d4); s.box(0,36,72,18,0x3b7687)
            s.polygon([(8,36),(20,18),(52,18),(64,36)],0x6e7875)
            s.box(19,16,34,4,0xf2f4f0); s.box(23,20,26,2,0xe2e6e0)
            return s
        case "AKL":
            // Auckland silver-green fern frond.
            s.box(0,0,72,54,0x2c4738)
            s.box(18,38,36,2,0xc7d6c7)
            for i in 0..<6 {
                let x = 22 + i * 5
                s.box(x,38-10+i,2,10-i,0xd9e6d9); s.box(x,38,2,8-i,0xaec2ae)
            }
            return s
        case "NAN":
            // Fiji wooden kava bowl (Tanoa) on woven mat.
            s.box(0,0,72,54,0xc2d4c2); s.box(0,36,72,18,0xc9b382)
            s.polygon([(18,24),(54,24),(46,35),(26,35)],0x7d4c2d)
            s.box(22,22,28,3,0xb59c6b); s.box(26,35,3,5,0x5c371f); s.box(43,35,3,5,0x5c371f)
            return s
        case "YYZ":
            // Toronto CN Tower over Lake Ontario.
            s.box(0,0,72,54,0x9fb8c7); s.box(0,38,72,16,0x3b7387)
            s.box(35,4,2,35,0xb8c2c7); s.box(30,15,12,4,0x7d8a91); s.box(33,10,6,2,0xd95f48)
            return s
        case "MEX":
            // Mexico golden tacos with salsa & guacamole.
            s.box(0,0,72,54,0xd9ceb8); s.box(0,36,72,18,0xa65c42)
            s.circle(36,32,15,0xf2efe4)
            for tx in [24,36,48] {
                s.circle(tx,29,6,0xebb74b); s.box(tx-4,29,8,6,0xf2efe4)
                s.box(tx-4,24,4,2,0x599649); s.box(tx,24,4,2,0xc94238)
            }
            return s
        case "CUN":
            // Cancun Mayan stepped pyramid (El Castillo).
            s.box(0,0,72,54,0xb3cdd1); s.box(0,38,72,16,0x588a4e)
            for tier in 0..<5 {
                let w = 44 - tier * 6
                s.box(36 - w/2, 34 - tier * 4, w, 4, 0xc7ba9b)
            }
            s.box(31,12,10,5,0xb3a688); s.polygon([(31,38),(34,17),(38,17),(41,38)],0x9e9278)
            return s
        case "GRU":
            // Sao Paulo Brazilian green-and-gold samba drum & sticks.
            s.box(0,0,72,54,0xd6c7a8); s.box(0,38,72,16,0x8f6b4d)
            s.box(22,20,28,20,0x3c914b); s.box(20,18,32,3,0xd9cfc2); s.box(20,39,32,3,0xd9cfc2)
            s.polygon([(24,21),(36,38),(48,21)],0xebd04b)
            s.box(16,10,16,2,0xb88649); s.box(40,10,16,2,0xb88649)
            return s
        case "GIG":
            // Rio de Janeiro Sugarloaf Mountain rising from Guanabara Bay.
            s.box(0,0,72,54,0xaec9d4); s.box(0,34,72,20,0x3c7d8c)
            s.polygon([(18,35),(24,14),(34,11),(44,18),(52,35)],0x6a786e)
            s.polygon([(46,35),(56,26),(66,35)],0x4f7854)
            return s
        case "BOG":
            // Bogota vivid Colombian Emerald gem on dark velvet.
            s.box(0,0,72,54,0x2e353b); s.box(14,35,44,10,0x4a3538)
            s.polygon([(36,10),(50,20),(44,34),(28,34),(22,20)],0x2e9e5b)
            s.polygon([(36,10),(44,20),(36,34),(28,20)],0x6be094)
            return s
        case "CTS":
            // Sapporo glowing snow lantern (yuki-akari) in winter snow.
            s.box(0,0,72,54,0x2e3d4f); s.box(0,34,72,20,0xdce8ed)
            s.circle(36,29,9,0xeef5f7); s.box(32,26,8,7,0xf2b84b); s.box(34,28,4,3,0xfff2a6)
            return s
        case "HGH":
            // Hangzhou Longjing tea: tall glass tumbler showing floating tender green tea shoots.
            s.box(0,0,72,54,0xc8d6c7); s.box(0,36,72,18,0x8f7052)
            s.box(25,12,22,30,0xdfebdf); s.box(26,14,20,27,0xbdd4be)
            s.box(27,20,18,20,0x9dbd8c)
            for (tx,ty) in [(30,24),(35,28),(41,23),(32,32),(38,34)] {
                s.box(tx,ty,2,6,0x4f7d3a); s.box(tx+1,ty-1,2,3,0x679c4a)
            }
            s.box(24,41,24,2,0xcad4ca)
            for (x,y) in [(31,8),(39,6)] { s.box(x,y,2,4,0xf2efe4) }
            return s
        case "WUH":
            // Wuhan Hot Dry Noodles: blue-and-white porcelain bowl with golden noodles, sesame paste & chopped scallions.
            s.box(0,0,72,54,0xd9d0bf); s.box(0,35,72,19,0x8a6344)
            s.polygon([(16,24),(56,24),(48,40),(24,40)],0x3b5c7d)
            s.box(20,23,32,4,0xf0ece1)
            s.box(22,22,28,6,0xd4a559); s.box(24,21,24,4,0x9c6838)
            for x in stride(from: 25, through: 45, by: 4) {
                s.box(x,20,2,2,0x4f8742); s.box(x+2,22,2,2,0xbd4232)
            }
            s.box(42,12,24,2,0x5c3d28); s.box(44,16,22,2,0x5c3d28)
            return s
        case "TAO":
            // Qingdao Shell Carving: iridescent nautilus shell inlaid on rosewood screen.
            s.box(0,0,72,54,0x422f28); s.box(8,6,56,42,0x634235); s.box(12,10,48,34,0x291d19)
            s.circle(36,27,13,0xdedac5); s.circle(34,26,10,0xb2cfc5); s.circle(33,26,7,0xd5b0ba)
            s.box(32,25,4,4,0xf0ebd8)
            for r in stride(from: 14, through: 48, by: 7) { s.box(r,36,4,2,0xebd5a0) }
            return s
        case "ICN":
            // Incheon traditional Hanok folding fan with red/blue Taegeuk yin-yang medallion.
            s.box(0,0,72,54,0xc8d2c6); s.box(0,38,72,16,0x8a6e54)
            s.polygon([(36,38),(10,18),(22,10),(36,8),(50,10),(62,18)],0xf0eada)
            s.polygon([(36,38),(16,22),(26,15),(36,13),(46,15),(56,22)],0xdfd4bc)
            s.circle(36,22,7,0xc43c33); s.box(36,22,7,7,0x2e5987); s.box(33,22,4,4,0xc43c33)
            s.box(34,36,4,7,0x543622)
            return s
        case "LHR":
            // London Big Ben (Elizabeth Tower) with illuminated clock face and Gothic spire.
            s.box(0,0,72,54,0x4f6475); s.box(0,40,72,14,0x354a59)
            s.box(29,18,14,24,0xb89c74); s.polygon([(28,18),(36,4),(44,18)],0x45555c)
            s.box(35,1,2,5,0xd9ab48)
            s.circle(36,25,5,0xf5ebd0); s.box(35,22,2,4,0x2b2e30); s.box(35,24,4,2,0x2b2e30)
            s.box(10,32,19,10,0x695945); s.box(43,30,22,12,0x695945)
            return s
        case "SHE":
            // Shenyang Mukden Palace Dazheng Hall: octagonal red imperial hall with flying eaves.
            s.box(0,0,72,54,0xc4cca5); s.box(0,36,72,18,0x7d8a63)
            s.box(20,24,32,14,0xa64535); s.box(26,14,20,12,0xb85642)
            s.polygon([(14,16),(24,10),(48,10),(58,16),(52,19),(20,19)],0xd9aa3e)
            s.polygon([(20,26),(28,21),(44,21),(52,26)],0xd9aa3e)
            s.box(33,29,6,9,0x422d25); s.box(34,26,4,3,0x422d25)
            s.box(14,38,44,3,0xd9d3b8)
            return s
        case "CGQ":
            // Changchun Red Flag green vintage tramcar on steel rails.
            s.box(0,0,72,54,0xb0c7b8); s.box(0,34,72,20,0x5f7a65)
            s.box(0,32,72,3,0x78736d); s.box(0,34,72,1,0x9e988e)
            s.box(12,18,48,14,0x2f6b47); s.box(10,24,52,4,0xebd263)
            s.box(32,10,8,8,0x4f5254)
            for x in [16,26,36,46] { s.box(x,20,7,5,0xc7dbe0) }
            s.circle(20,33,3,0x282a2b); s.circle(52,33,3,0x282a2b)
            return s
        case "CGO":
            // Shaolin Temple bronze temple bell hung from temple timber frame.
            s.box(0,0,72,54,0xc8c3ab); s.box(0,38,72,16,0x6e785b)
            s.box(12,8,48,5,0x4f3523); s.box(14,13,5,26,0x4f3523); s.box(53,13,5,26,0x4f3523)
            s.polygon([(26,16),(46,16),(50,33),(22,33)],0x826f49)
            s.box(21,32,30,4,0x615233); s.box(30,20,12,2,0xb0985f); s.box(30,25,12,2,0xb0985f)
            s.box(48,27,18,3,0x875d38)
            return s
        case "KMG":
            // Kunming vibrant Yunnan Camellia bloom with glossy emerald leaves.
            s.box(0,0,72,54,0xd9d2bf); s.box(0,38,72,16,0x759469)
            s.polygon([(18,34),(32,22),(28,40)],0x336136); s.polygon([(54,34),(40,22),(44,40)],0x336136)
            s.circle(36,24,13,0xc93a43); s.circle(36,24,9,0xd94e57); s.circle(36,24,5,0xeb7a83)
            s.circle(36,24,3,0xf2cf61)
            return s
        case "CSX":
            // Changsha Hunan Silk Embroidery: circular embroidery hoop with pair of colorful carps.
            s.box(0,0,72,54,0xd6ccb4); s.box(34,38,4,12,0x6e4e35)
            s.circle(36,22,18,0xb89265); s.circle(36,22,16,0xf2ece1)
            s.polygon([(26,20),(34,16),(32,24)],0xd94d3b); s.circle(32,18,3,0xd94d3b); s.box(24,20,4,2,0xf0ebd8)
            s.polygon([(44,24),(36,28),(38,20)],0x2b2e30); s.circle(38,26,3,0x2b2e30); s.box(43,23,4,2,0xf0ebd8)
            return s
        case "HAK":
            // Haikou carved coconut shell teapot with palm tree by tropical sea.
            s.box(0,0,72,54,0x9ec7cf); s.box(0,28,72,26,0x438694); s.box(0,38,72,16,0xdfd1a1)
            s.box(58,18,3,20,0x664932); s.polygon([(59,18),(47,12),(54,20)],0x3e7a46); s.polygon([(60,18),(69,11),(64,20)],0x3e7a46)
            s.circle(28,34,9,0x472f1e); s.circle(28,34,7,0x5c3e29)
            s.box(16,32,4,3,0x3b2516); s.box(37,30,5,8,0x3b2516); s.box(26,23,4,3,0x6e4a32)
            return s
        case "URC":
            // Urumqi Kazakh Dombra long-necked string instrument.
            s.box(0,0,72,54,0xcfd1b4); s.box(0,36,72,18,0x7d945f)
            s.box(35,4,2,24,0x593822); s.box(33,4,6,4,0x784f32)
            s.polygon([(30,28),(42,28),(46,44),(26,44)],0x995c33)
            s.box(31,30,10,12,0xd49b65); s.box(35,27,2,18,0xeae6d8)
            return s
        case "PUS":
            // Busan Haeundae colorful clam seashell on sandy beach with breaking waves.
            s.box(0,0,72,54,0x9dbec7); s.box(0,24,72,14,0x387787); s.box(0,36,72,18,0xe3d3ab)
            s.polygon([(20,38),(27,21),(36,18),(45,21),(52,38)],0xdea999)
            s.box(31,21,3,17,0xc78271); s.box(38,21,3,17,0xc78271)
            s.polygon([(26,38),(46,38),(42,43),(30,43)],0xb56a57)
            for (x,y,w) in [(6,36,18),(48,35,16)] { s.box(x,y,w,2,0xf0f5f7) }
            return s
        case "FUK":
            // Fukuoka Hakata Tonkotsu Ramen: rich milky broth, tender chashu, nori & ajitsuke tamago.
            s.box(0,0,72,54,0xd4c7b2); s.box(0,34,72,20,0x7d573c)
            s.polygon([(18,24),(54,24),(46,40),(26,40)],0x2b2e30)
            s.box(21,23,30,4,0xc9453a)
            s.circle(36,25,12,0xf0e7cf)
            s.box(26,24,7,7,0xb5734e); s.box(27,25,5,5,0xd9966f)
            s.circle(44,25,4,0xebd578); s.circle(44,25,2,0xd98632)
            s.box(32,18,6,7,0x2b382d)
            s.box(40,12,24,2,0x543622)
            return s
        case "SGN":
            // Saigon Vietnamese Phin drip coffee: metal filter dripping dark coffee over condensed milk layer.
            s.box(0,0,72,54,0xc4cfbd); s.box(0,36,72,18,0x82644b)
            s.box(28,26,16,16,0xdfebed); s.box(30,27,12,14,0x3b2216); s.box(30,37,12,4,0xf5f0dc)
            s.box(25,24,22,3,0xa3adb0); s.box(28,14,16,11,0xb8c4c7); s.box(27,12,18,3,0x939fa3)
            s.box(35,26,2,3,0x3b2216)
            for (x,y) in [(33,9),(39,7)] { s.box(x,y,2,3,0xf0eee4) }
            return s
        case "DPS":
            // Bali intricate wooden floral carving (Balinese floral relief).
            s.box(0,0,72,54,0x543825); s.box(6,6,60,42,0x7a4f32); s.box(9,9,54,36,0x9c6541)
            s.circle(36,27,11,0xd4935f); s.circle(36,27,6,0x7a4f32); s.circle(36,27,2,0xf0d099)
            for (cx,cy) in [(20,18),(52,18),(20,36),(52,36)] {
                s.circle(cx,cy,5,0xb87b4b); s.circle(cx,cy,2,0x543825)
            }
            return s
        case "CMB":
            // Ceylon Tea: tin of Ceylon black tea with blooming golden lion crest and teacup.
            s.box(0,0,72,54,0xbcc9ba); s.box(0,36,72,18,0x755c47)
            s.box(16,14,20,26,0x28593a); s.box(18,16,16,22,0x1f472d); s.box(23,22,6,7,0xd9ab3b)
            s.box(15,12,22,3,0xd9ab3b)
            s.polygon([(44,26),(62,26),(58,38),(48,38)],0xf0ebe1); s.box(46,27,14,3,0x873e27)
            return s
        case "MLE":
            // Maldives turquoise lagoon, coral reef & branching pink coral.
            s.box(0,0,72,54,0x9dd4d6); s.box(0,22,72,32,0x2b9ea8); s.box(0,38,72,16,0x1b747d)
            s.box(34,30,4,16,0xe36d75)
            s.polygon([(34,36),(24,28),(26,26),(34,32)],0xe36d75); s.box(22,26,4,3,0xf08d94)
            s.polygon([(36,34),(46,26),(48,28),(38,36)],0xe36d75); s.box(46,24,4,3,0xf08d94)
            s.box(33,26,6,5,0xf08d94)
            for (x,y) in [(12,28),(54,32),(20,44)] { s.circle(x,y,3,0x38b8c2) }
            return s
        case "AMS":
            // Amsterdam classic thatched windmill by canal with vibrant tulips.
            s.box(0,0,72,54,0xb0cdd6); s.cloud(10,8,0xebf2f5)
            s.box(0,34,72,20,0x3b717d); s.box(0,30,72,6,0x5a8a57)
            s.polygon([(29,32),(33,14),(39,14),(43,32)],0x7a4e37)
            s.polygon([(32,14),(36,9),(40,14)],0x3b2b23)
            s.box(22,14,28,2,0xf0ece1); s.box(35,3,2,24,0xf0ece1)
            for tx in stride(from: 4, through: 24, by: 5) {
                s.box(tx,27,3,4,0xd93b3b); s.box(tx+1,30,1,3,0x3f7a3f)
            }
            return s
        case "MAD":
            // Madrid Spanish lace fan with vibrant red and gold carnations.
            s.box(0,0,72,54,0xdfd4be); s.box(0,38,72,16,0x8c664b)
            s.polygon([(36,38),(10,18),(22,10),(36,8),(50,10),(62,18)],0x2b2927)
            s.polygon([(36,38),(16,22),(26,15),(36,13),(46,15),(56,22)],0xc4352b)
            s.circle(36,20,5,0xd9a838); s.circle(28,22,4,0xd9a838); s.circle(44,22,4,0xd9a838)
            s.box(34,36,4,6,0x543622)
            return s
        case "KEF":
            // Reykjavik Northern Lights (Aurora Borealis) waving green & violet over snow-covered volcanic peaks.
            s.box(0,0,72,54,0x1b2333)
            s.polygon([(0,14),(18,8),(38,16),(56,7),(72,13),(72,20),(54,15),(34,22),(16,15),(0,20)],0x4ee396)
            s.polygon([(8,17),(26,11),(46,18),(68,12),(68,17),(46,22),(24,16),(8,21)],0x9e6be3)
            for (x,y) in [(12,5),(32,4),(50,6),(64,8)] { s.box(x,y,1,1,0xffffff) }
            s.polygon([(0,36),(18,24),(36,36)],0x384752); s.polygon([(26,36),(48,20),(70,36)],0x2f3d47)
            s.box(0,36,72,18,0xd4e2e8)
            return s
        case "CAI":
            // Cairo Great Pyramids of Giza with glowing desert dunes and camel.
            s.box(0,0,72,54,0xdfc596); s.circle(56,12,7,0xf2b94e)
            s.box(0,36,72,18,0xd4a559); s.box(0,44,72,10,0xb88842)
            s.polygon([(10,38),(28,15),(46,38)],0xd9aa5b); s.polygon([(28,15),(37,38),(46,38)],0xad7e39)
            s.polygon([(38,38),(51,21),(64,38)],0xd49f50)
            s.box(16,42,4,3,0x543d2c); s.box(19,39,2,6,0x543d2c); s.box(14,44,2,4,0x543d2c)
            return s
        case "CMN":
            // Casablanca pierced brass lantern (Fanoos) with intricate light patterns.
            s.box(0,0,72,54,0x2b313b); s.box(0,40,72,14,0x403730)
            s.box(35,5,2,8,0xd9ab41); s.box(31,12,10,4,0x99722b)
            s.polygon([(28,16),(44,16),(48,32),(24,32)],0xd49f39)
            s.polygon([(24,32),(48,32),(44,38),(28,38)],0x99722b)
            s.box(33,20,6,8,0xffebb0)
            for (x,y) in [(14,18),(20,28),(52,22),(58,30)] { s.box(x,y,2,2,0xf2cf6d) }
            return s
        case "JNB":
            // Johannesburg Zulu beaded collar with vivid geometric triangles.
            s.box(0,0,72,54,0x383533); s.box(0,38,72,16,0x594a43)
            s.circle(36,26,17,0xd9aa38); s.circle(36,26,14,0xc4372b); s.circle(36,26,11,0x2d6899); s.circle(36,26,7,0x383533)
            for x in stride(from: 24, through: 48, by: 6) {
                s.polygon([(x,26),(x+3,21),(x+6,26)],0xf2ece1)
            }
            return s
        case "MEL":
            // Melbourne flat white ceramic coffee cup with delicate latte art rosetta on wooden cafe table.
            s.box(0,0,72,54,0xbaa691); s.box(0,32,72,22,0x6e4e35)
            s.circle(36,27,15,0xede8dc); s.circle(36,27,13,0x73482b)
            s.box(35,16,2,18,0xf5f0e4)
            for y in [18,22,26,30] {
                s.box(31,y,10,2,0xf5f0e4)
            }
            s.box(50,23,5,8,0xede8dc); s.box(51,25,3,4,0x6e4e35)
            return s
        case "CHC":
            // Christchurch snow-covered Southern Alps reflected in crystal Lake Tekapo.
            s.box(0,0,72,54,0x9ec0d1); s.cloud(14,8,0xeff5f7)
            s.polygon([(0,34),(18,14),(36,34)],0x526c7d); s.polygon([(14,19),(18,14),(23,21)],0xf2f7f7)
            s.polygon([(26,34),(46,10),(68,34)],0x455f70); s.polygon([(40,16),(46,10),(54,18)],0xf2f7f7)
            s.box(0,34,72,20,0x3b8599); s.box(0,34,72,2,0x6ab2c4)
            s.polygon([(18,34),(36,44),(0,44)],0x2d6d7d)
            return s
        case "HNL":
            // Honolulu Hawaiian Koa wood Ukulele on sandy beach with hibiscus.
            s.box(0,0,72,54,0x99cbcf); s.box(0,26,72,14,0x3b8996); s.box(0,38,72,16,0xdfd2a6)
            s.box(35,6,2,18,0x6e4529); s.box(33,4,6,4,0x875734)
            s.circle(36,28,8,0x875734); s.circle(36,38,10,0x875734)
            s.circle(36,33,4,0x382214)
            s.box(35,8,2,30,0xe8e6db)
            s.circle(18,44,5,0xd93847); s.circle(18,44,2,0xf5d061)
            return s
        case "LAX":
            // Los Angeles vintage 35mm Hollywood film strip and director clapperboard.
            s.box(0,0,72,54,0x292b30)
            s.polygon([(10,14),(62,6),(64,42),(12,38)],0x40454f)
            s.box(16,18,40,18,0x1b1c1f)
            for x in stride(from: 14, through: 56, by: 8) {
                s.box(x,10,4,3,0xf2ece1); s.box(x,36,4,3,0xf2ece1)
            }
            s.box(22,22,12,10,0x7d94a8); s.box(38,22,12,10,0xa87d8a)
            return s
        case "YVR":
            // Vancouver brilliant red Canadian Maple leaf against evergreen pines.
            s.box(0,0,72,54,0xb4cbcf); s.box(0,36,72,18,0x4d6649)
            for px in [8,58] { s.polygon([(px,36),(px+4,18),(px+8,36)],0x2b422a) }
            s.polygon([(36,8),(44,18),(54,16),(48,25),(52,32),(39,30),(36,38),(33,30),(20,32),(24,25),(18,16),(28,18)],0xc72c2c)
            s.box(35,30,2,12,0x692424)
            return s
        case "SCL":
            // Santiago snow-crested Andes mountains looming over cityscape.
            s.box(0,0,72,54,0x9dbec9)
            s.polygon([(0,34),(20,11),(40,34)],0x4c5d6e); s.polygon([(15,17),(20,11),(26,19)],0xf2f7f7)
            s.polygon([(28,34),(50,8),(72,34)],0x3d4d5c); s.polygon([(44,14),(50,8),(58,16)],0xf2f7f7)
            s.box(0,34,72,20,0x7d776f)
            for (bx,by,bw,bh) in [(4,30,8,12),(16,26,7,16),(28,24,9,18),(42,27,8,15),(56,25,8,17)] {
                s.box(bx,by,bw,bh,0x4f5459)
                for wy in stride(from: by+2, through: by+bh-3, by: 3) { s.box(bx+2,wy,2,1,0xebdc96) }
            }
            return s
        case "EZE":
            // Buenos Aires Argentine Tango dancers under vintage La Boca streetlamp.
            s.box(0,0,72,54,0x333b47); s.box(0,38,72,16,0x54473e)
            s.box(16,8,2,32,0x24282e); s.box(14,8,6,3,0x24282e); s.box(15,11,4,4,0xf2cf61)
            s.polygon([(30,26),(44,26),(48,42),(34,42)],0x1c2026) // leader
            s.circle(36,18,3,0xd9a882); s.box(34,15,6,2,0x1c2026)
            s.polygon([(40,28),(48,35),(42,42)],0xc4333b)       // follower red dress
            s.circle(44,22,3,0xd9a882)
            return s
        default:
            return nil
        }
    }

    private static func generated(for city: FlightCity) -> SouvenirScene {
        if let custom = customScene(for: city.id) { return custom }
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
            s.circle(36,18,8,dusk ? 0xd97d8a : 0xe39aa4)
            s.circle(36,18,3,0xf2d079)
            s.circle(17,22,5,0xe8b2ba); s.circle(17,22,2,0xf2d079)
            s.circle(55,20,5,0xe8b2ba); s.circle(55,20,2,0xf2d079)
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
            s.cloud(10,9,0xedeadd); s.cloud(48,14,0xedeadd)
            s.box(0,38,72,16,0x7da174)
            s.polygon([(0,38),(18,31),(36,38),(54,29),(72,38)],0x96b385)
            s.circle(34,17,8,0xd1614b); s.box(32,9,4,16,0xebb75c)
            s.polygon([(29,22),(39,22),(36,27),(32,27)],0xd1614b)
            s.box(32,27,1,2,0x5c3e2b); s.box(35,27,1,2,0x5c3e2b); s.box(32,29,4,3,0x6e4b35)
            s.circle(55,21,5,0x588c8a); s.box(54,16,2,10,0xe8d59a); s.box(53,27,4,3,0x6e4b35)
        case .clock:
            s.box(0,0,72,54,dusk ? 0x6b7c8a : 0xb4c7c9)
            s.box(0,38,72,16,0x596b69)
            s.box(29,15,14,25,0xb89c72); s.polygon([(28,15),(36,4),(44,15)],0x45575c)
            s.circle(36,24,5,0xf2ebd5); s.box(35,20,2,4,0x2f383d); s.box(35,23,4,2,0x2f383d)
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
            s.circle(36,36,3,0xf7f4eb)
            s.box(14,42,5,2,0xd97d6c); s.box(16,40,1,6,0xd97d6c)
        case .film:
            s.box(0,0,72,54,0x2e3540)
            s.polygon([(14,14),(58,6),(60,44),(14,36)],0x465261)
            s.box(20,20,26,18,0x242930); s.box(22,22,22,14,0xd9ccb2)
            s.box(22,16,22,4,0xefe8d8); s.box(26,16,3,4,0x242930); s.box(34,16,3,4,0x242930)
            s.circle(54,28,5,0x8b99a8); s.circle(54,28,2,0x242930)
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
