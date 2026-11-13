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
        // Dalian (大连 · 星海湾大桥与帆船): Xinghai Bay cross-sea suspension bridge, deep Bohai sea, sleek white yacht sailboat under sunset glow.
        var s = SouvenirScene()
        s.gradientV(0, 0, 72, 34, 0x2b5278, 0xf59e0b) // sunset sea sky
        s.gradientV(0, 34, 72, 20, 0x162c45, 0x0c1929) // deep Bohai sea
        for (wx, wy, ww): (Int, Int, Int) in [(4, 38, 16), (26, 44, 24), (54, 40, 14), (12, 50, 26)] {
            s.box(wx, wy, ww, 1, 0xeb984e) // sunset golden ripples
        }
        // Distant Xinghai Bay cross-sea bridge double-deck span
        s.line(0, 32, 72, 32, 0x475569); s.line(0, 34, 72, 34, 0x334155)
        for px in [16, 26, 50, 60] {
            s.line(px, 24, px, 34, 0x64748b) // bridge towers
            s.line(px - 5, 32, px, 24, 0x94a3b8); s.line(px + 5, 32, px, 24, 0x94a3b8) // stay cables
        }
        // Modern sleek white racing sailboat (星海湾大帆船)
        s.line(38, 6, 38, 38, 0xd1d5db) // tall aluminum mast
        s.polygon([(37, 8), (37, 34), (18, 34)], 0xf8fafc) // mainsail
        s.polygon([(36, 12), (36, 32), (24, 32)], 0xffffff)
        s.line(22, 34, 37, 16, 0x2563eb) // blue sail stripe
        s.polygon([(39, 12), (54, 34), (39, 34)], 0xf1f5f9) // jib sail
        s.polygon([(16, 36), (56, 36), (50, 42), (22, 42)], 0x1e293b) // navy hull
        s.line(18, 36, 54, 36, 0xdc2626) // waterline red pinstripe
        s.box(50, 40, 6, 2, 0xffffff); s.box(54, 38, 4, 2, 0xffffff) // bow wave foam
        result["DLC"] = s
        // Beijing (北京 · 天安门城楼): Imperial Tiananmen Gate, double-eaved yellow glazed tile roof, vermilion palace wall, five arched gateways and white marble Jinshui bridges.
        s = SouvenirScene()
        s.gradientV(0, 0, 72, 30, 0x3b82f6, 0x93c5fd) // crisp Beijing autumn blue sky
        s.cloud(6, 6, 0xffffff); s.cloud(48, 4, 0xffffff)
        // White marble stepped terrace & Jinshui bridges (汉白玉金水桥与台基)
        s.box(0, 42, 72, 12, 0xe5e7eb)
        s.line(0, 42, 72, 42, 0xd1d5db)
        for bx in [14, 25, 36, 47, 58] {
            s.box(bx - 2, 42, 4, 4, 0xffffff) // bridge balustrade posts
            s.box(bx - 1, 46, 2, 8, 0x9ca3af) // arch shadow
        }
        // Red palace wall podium (红墙城台)
        s.box(6, 26, 60, 16, 0xb91c1c)
        // Five arched gateway portals (五座拱券门洞)
        for gx in [15, 23, 31, 41, 49] {
            let gw = (gx == 31) ? 10 : 8 // central gateway is wider
            s.box(gx, 34, gw, 8, 0x450a0a)
            s.circle(gx + gw / 2, 34, gw / 2, 0x450a0a)
        }
        s.box(34, 30, 4, 4, 0x7f1d1d) // central portrait frame
        // Wooden palace gallery on terrace (城楼木构重檐殿宇)
        s.box(14, 18, 44, 8, 0x991b1b)
        for cx in stride(from: 16, through: 56, by: 4) {
            s.line(cx, 18, cx, 26, 0x7f1d1d) // red pavilion columns
        }
        // Imperial double-eave golden yellow glazed tile roof (重檐歇山顶)
        s.polygon([(8, 20), (20, 14), (52, 14), (64, 20)], 0xf59e0b) // lower eave
        s.polygon([(14, 14), (24, 7), (48, 7), (58, 14)], 0xfcd34d)  // upper eave
        s.polygon([(22, 7), (36, 3), (50, 7)], 0xf59e0b)        // ridge roof
        s.line(22, 7, 50, 7, 0xd97706) // main ridge line with kissing beasts
        result["PEK"] = s
        // Shanghai (上海 · 东方明珠与外滩夜景): Oriental Pearl Tower with magenta jewel spheres, twilight Huangpu River, Lujiazui skyline and waterfront reflections.
        s = SouvenirScene()
        s.gradientV(0, 0, 72, 34, 0x1e1b4b, 0x4338ca) // Lujiazui twilight sky
        s.gradientV(0, 34, 72, 20, 0x0f172a, 0x1e293b) // Huangpu River waters
        for (wx, wy, ww): (Int, Int, Int) in [(6, 38, 14), (24, 44, 24), (52, 40, 16), (12, 50, 26)] {
            s.box(wx, wy, ww, 1, 0xec4899) // neon pink river reflections
        }
        // Lujiazui skyscrapers silhouettes
        for (bx, by, bw, bh): (Int, Int, Int, Int) in [(4, 20, 8, 14), (14, 16, 7, 18), (48, 14, 9, 20), (59, 18, 10, 16)] {
            s.box(bx, by, bw, bh, 0x1e293b)
            for wy in stride(from: by + 2, through: by + bh - 3, by: 4) {
                s.box(bx + 2, wy, 2, 1, 0xfef08a) // golden office lights
            }
        }
        // Oriental Pearl Tower (东方明珠广播电视塔)
        s.line(31, 34, 26, 40, 0x94a3b8); s.line(41, 34, 46, 40, 0x94a3b8)
        s.line(36, 28, 36, 34, 0x94a3b8)
        s.circle(36, 27, 6, 0xdb2777) // lower magenta ruby jewel sphere
        s.circle(36, 27, 4, 0xf472b6)
        s.box(34, 25, 2, 2, 0xffffff) // specular highlight
        s.box(35, 15, 2, 8, 0x94a3b8)
        s.circle(36, 15, 4, 0xdb2777) // upper sphere
        s.circle(36, 15, 2, 0xf472b6)
        s.box(35, 14, 1, 1, 0xffffff)
        s.circle(36, 8, 2, 0xdb2777) // space cabin sphere
        s.line(36, 1, 36, 6, 0xffffff) // antenna needle
        s.box(35, 0, 2, 1, 0xef4444) // red aircraft warning light
        result["PVG"] = s
        // Chengdu (成都 · 基地大熊猫竹林): Giant panda nestled in lush Sichuan misty bamboo grove, eating fresh green bamboo shoots on mossy log.
        s = SouvenirScene()
        s.gradientV(0, 0, 72, 32, 0x14532d, 0x166534) // dense misty bamboo grove
        s.gradientV(0, 32, 72, 22, 0x3f6212, 0x1e3a0a) // mossy forest floor
        for bx in [6, 14, 56, 64] {
            s.box(bx, 0, 3, 44, 0x22c55e); s.line(bx, 0, bx, 44, 0x86efac)
            for by in stride(from: 6, through: 40, by: 10) {
                s.box(bx - 1, by, 5, 2, 0x15803d) // bamboo joint rings
                s.polygon([(bx + 3, by), (bx + 10, by - 3), (bx + 6, by + 2)], 0x4ade80) // bamboo leaf
            }
        }
        s.polygon([(12, 44), (60, 44), (56, 50), (16, 50)], 0x451a03) // sitting log
        s.box(16, 43, 40, 2, 0x65a30d) // green velvet moss
        s.circle(36, 32, 13, 0xf8fafc)  // fluffy white body
        s.circle(24, 40, 5, 0x09090b); s.circle(48, 40, 5, 0x09090b) // hind legs
        s.box(25, 28, 22, 5, 0x09090b) // black shoulder band
        s.circle(26, 31, 4, 0x09090b); s.circle(46, 31, 4, 0x09090b) // front paws
        s.circle(36, 21, 10, 0xffffff) // panda head
        s.circle(28, 13, 4, 0x09090b); s.circle(44, 13, 4, 0x09090b) // round ears
        s.polygon([(30, 18), (34, 20), (32, 24), (28, 22)], 0x09090b) // eye patch left
        s.box(31, 20, 1, 1, 0xffffff)
        s.polygon([(42, 18), (38, 20), (40, 24), (44, 22)], 0x09090b) // eye patch right
        s.box(41, 20, 1, 1, 0xffffff)
        s.box(35, 25, 2, 2, 0x09090b) // black nose
        s.line(28, 30, 44, 24, 0x4ade80); s.box(36, 26, 3, 2, 0x86efac) // fresh bamboo shoot
        result["CTU"] = s
        // Tokyo/Narita (东京/成田 · 富士山与樱花): Symmetrical snow-capped Mount Fuji, serene Lake Kawaguchiko, pink cherry blossom branch (Sakura).
        s = SouvenirScene()
        s.gradientV(0, 0, 72, 34, 0x38bdf8, 0xbfdbfe) // clear Fuji morning sky
        s.circle(58, 8, 7, 0xfef08a) // rising sun
        s.gradientV(0, 34, 72, 20, 0x0284c7, 0x075985) // Lake Kawaguchiko water
        for (wx, wy, ww): (Int, Int, Int) in [(8, 38, 16), (26, 44, 22), (54, 40, 14)] {
            s.box(wx, wy, ww, 1, 0x7dd3fc)
        }
        s.polygon([(4, 34), (36, 10), (68, 34)], 0x1e3a5f) // deep indigo mountain body
        s.polygon([(26, 18), (36, 10), (46, 18)], 0xf8fafc) // snow cap
        for (sx, sy): (Int, Int) in [(28, 22), (32, 24), (36, 25), (40, 24), (44, 22)] {
            s.line(sx, 18, sx, sy, 0xf8fafc) // jagged snow fingers
        }
        s.polygon([(16, 34), (36, 44), (56, 34)], 0x172554) // inverted Fuji reflection
        s.polygon([(30, 34), (36, 38), (42, 34)], 0x93c5fd)
        // Cherry blossom (Sakura) bough framing the top-left
        s.line(0, 2, 18, 14, 0x451a03); s.line(18, 14, 28, 18, 0x451a03)
        for (px, py): (Int, Int) in [(8, 4), (14, 8), (18, 16), (24, 14), (28, 20), (6, 10), (12, 16)] {
            s.circle(px, py, 2, 0xfbcfe8)
            s.circle(px, py, 1, 0xf43f5e)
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
            // Lisbon Pastel de Nata (里斯本葡式蛋挞): Fábrica Pastéis de Belém; golden flaky puff pastry crust with blistered dark caramelised spots on traditional blue-and-white Portuguese tin-glazed Azulejo ceramic tiles, dusted with Ceylon cinnamon.
            s.gradientV(0, 0, 72, 54, 0xededeb, 0xd4d4ce)
            // Portuguese Azulejo 17th-century cobalt blue ceramic tiles with corner rosettes
            for y in stride(from: 0, through: 48, by: 12) {
                for x in stride(from: 0, through: 60, by: 12) {
                    s.box(x, y, 12, 1, 0x3d618f); s.box(x, y, 1, 12, 0x3d618f)
                    s.circle(x+6, y+6, 2, 0x2e517d); s.box(x+5, y+5, 2, 2, 0xf7f7fa)
                }
            }
            // Traditional white porcelain bakery plate with cobalt rim
            s.circle(36, 30, 16, 0xf5f5fa); s.circle(36, 30, 14, 0xffffff)
            s.circle(36, 30, 13, 0x2e517d); s.circle(36, 30, 12, 0xffffff)
            // Warm flaky puff pastry cup (laminated butter dough spirals)
            s.circle(36, 30, 11, 0xc98634)
            s.circle(36, 30, 9, 0xe0a843)
            // Rich egg yolk custard cream center
            s.circle(36, 30, 7, 0xf7cf54)
            // Signature high-heat blistered black caramelised patches (maillard spots)
            s.circle(34, 28, 2, 0x2b170c); s.box(34, 28, 2, 2, 0x542d17)
            s.circle(38, 32, 2, 0x2b170c); s.box(38, 31, 2, 1, 0x542d17)
            s.box(32, 33, 2, 1, 0x452413); s.box(37, 26, 2, 1, 0x452413)
            // Powdered brown cinnamon sprinkles
            for (cx, cy) in [(31, 27), (35, 33), (40, 29), (36, 25), (33, 31)] {
                s.box(cx, cy, 1, 1, 0x73381a)
            }
            return s
        case "MUC":
            // Munich Bavarian Pretzel (慕尼黑碱水面包 / Brezel): freshly baked mahogany lye pretzel with crossed knot arms, deep golden scoring cut, coarse crystalline rock salt crystals on rustic Bavarian pine beer hall table.
            s.gradientV(0, 0, 72, 54, 0x382618, 0x1f140c)
            // Rustic Bavarian beer garden pine table with knots
            s.gradientV(0, 8, 72, 46, 0xa37b52, 0x6e4e31)
            for y in [18, 28, 38, 48] { s.box(0, y, 72, 1, 0x4a321d) }
            // Thick bottom belly arch of the pretzel (laugengebäck crust: deep mahogany brown #6E3211)
            s.box(18, 28, 36, 12, 0x693112)
            s.polygon([(16, 28), (56, 28), (52, 38), (20, 38)], 0x7a3a16)
            // Slit score across bottom belly revealing soft pale yellow dough
            s.box(24, 32, 24, 3, 0xf7e1a8); s.box(26, 33, 20, 1, 0xfff0c7)
            // Two upper symmetrical loops
            s.circle(28, 22, 9, 0x7a3a16); s.circle(28, 22, 5, 0x8f6a43) // left loop window
            s.circle(44, 22, 9, 0x7a3a16); s.circle(44, 22, 5, 0x8f6a43) // right loop window
            // Intertwined pretzel arms crossed in prayer / knot in the center
            s.line(26, 16, 42, 28, 0x5e2a0f); s.line(27, 16, 43, 28, 0x7a3a16)
            s.line(46, 16, 30, 28, 0x5e2a0f); s.line(45, 16, 29, 28, 0x7a3a16)
            s.box(34, 24, 4, 4, 0x693112) // center crossover
            // Coarse white pretzel rock salt crystals (Hagelsalz) sparkling on crust
            for (sx, sy) in [(20, 30), (28, 35), (36, 35), (44, 35), (52, 30), (22, 20), (50, 20), (32, 16), (40, 16)] {
                s.box(sx, sy, 2, 2, 0xffffff); s.box(sx, sy, 1, 1, 0xdedede)
            }
            return s
        case "TSN":
            // Tianjin Mahua (天津大麻花 / 十八街麻花): authentic Guifaxiang Mahua with 3 twisted strands (crisp golden dough rope, white sesame seed strand, candied green plum & rock sugar fruit stuffing core).
            s.gradientV(0, 0, 72, 54, 0xc8d6c7, 0x9eb09e)
            s.box(0, 34, 72, 20, 0x7a5a40) // mahogany display counter
            // White porcelain octagonal platter with blue rim
            s.polygon([(8, 34), (64, 34), (58, 48), (14, 48)], 0xf2ede4)
            s.polygon([(10, 36), (62, 36), (56, 46), (16, 46)], 0xffffff)
            // Huge crisp golden fried Mahua braids resting diagonally on platter
            for (i, mx) in [16, 28, 40].enumerated() {
                let my = 20 + i * 2
                // Crispy golden braided dough ropes (fried to rich amber #C97E24)
                s.box(mx, my, 18, 6, 0xc27a23)
                s.box(mx+2, my+1, 14, 4, 0xdb9437)
                // White sesame seeds encrusted on surface
                for sx in stride(from: mx+1, through: mx+16, by: 3) {
                    s.box(sx, my+2, 1, 1, 0xfff8e8)
                }
                // Candied stuffing core (osmanthus, green plum, shredded melon, rock sugar)
                s.box(mx+4, my+3, 2, 2, 0x3d7a38) // preserved green plum
                s.box(mx+10, my+3, 2, 2, 0xd43d31) // red hawthorn preserve
                s.box(mx+7, my+2, 2, 2, 0xffffff) // rock sugar crystal
            }
            // Traditional red ribbon packaging seal band around center
            s.box(33, 18, 6, 16, 0xb8231a); s.box(34, 20, 4, 12, 0xd4a52c)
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
            // Nanjing Yunjin Brocade (南京云锦): "Crouching Dragon, Soaring Phoenix" imperial dragon robe silk panel; crimson pure silk ground, genuine gold peacock-feather thread jacquard with swirling auspicious cloud patterns.
            s.gradientV(0, 0, 72, 54, 0x8a1c17, 0x4f0f0c)
            s.box(4, 4, 64, 46, 0x1f1412); s.box(6, 6, 60, 42, 0x9c241e) // dark rosewood framing
            // Swirling five-color auspicious cloud motifs (五彩祥云) woven in gold thread
            for (cx, cy) in [(18, 16), (54, 16), (36, 27), (18, 38), (54, 38)] {
                s.polygon([(cx-6, cy), (cx+6, cy), (cx+4, cy+4), (cx-4, cy+4)], 0xd9a838) // gold cloud tail
                s.circle(cx-3, cy-1, 3, 0xf5cf54); s.circle(cx+3, cy-1, 3, 0xf5cf54)
                s.circle(cx, cy-3, 3, 0xffe27a) // cloud crest
                s.box(cx-1, cy-2, 2, 2, 0x2475ab) // blue silk gradient accent inside cloud
            }
            // Central coiled golden imperial dragon medallion (团龙纹)
            s.circle(36, 27, 9, 0xf5cf54); s.circle(36, 27, 7, 0x8a1c17)
            s.circle(36, 27, 4, 0xf5cf54) // flaming pearl
            s.box(35, 26, 2, 2, 0xffffff) // pearl fire core
            return s
        case "HFE":
            // Huizhou She Inkstone & Huizhou Inkstick (徽墨与歙砚): Huangshan black slate fish-scale inkstone with carved water well, pool of glossy black pine-soot ink, and gold-leaf stamped cylindrical pine-soot inkstick.
            s.gradientV(0, 0, 72, 54, 0xd4cebd, 0x9c9484)
            s.box(0, 36, 72, 18, 0x5e4531) // scholar desk
            // Shexian black slate inkstone (歙砚: fine black metamorphic slate with gold veins)
            s.polygon([(10, 20), (44, 14), (48, 42), (14, 46)], 0x30363b)
            s.polygon([(12, 21), (42, 16), (46, 40), (16, 44)], 0x1e2226) // excavated ink pool
            // Glossy black liquid ink pool reflecting light
            s.circle(28, 28, 8, 0x0a0c0d)
            s.box(25, 26, 6, 2, 0xffffff) // glossy white surface reflection
            // Gold star / gold thread mineral veins in the natural slate
            s.box(16, 24, 2, 1, 0xd4a838); s.box(36, 36, 3, 1, 0xd4a838)
            // Hu Kaiwen pine-soot inkstick (徽墨锭): rectangular block of black ink with gold embossed characters
            s.polygon([(46, 12), (60, 20), (52, 44), (38, 36)], 0x141517)
            s.polygon([(48, 14), (58, 20), (52, 42), (42, 36)], 0x26292b) // beveled edge
            s.box(46, 24, 4, 10, 0xd9ab3b) // gold stamped calligraphy
            return s
        case "SZX":
            // Shenzhen Dameisha coastal lighthouse (深圳灯塔): rocky headland jutting into Mirs Bay with rotating luminous Fresnel lantern beam sweeping across the South China Sea.
            s.gradientV(0, 0, 72, 36, 0x1a2b3d, 0x476378)
            s.gradientV(0, 36, 72, 18, 0x102838, 0x081621)
            // Distant Hong Kong New Territories mountain ridgeline across Mirs Bay
            s.polygon([(0, 36), (20, 30), (44, 34), (72, 29), (72, 38), (0, 38)], 0x1c3040)
            // Granite rocky cliff headland
            s.polygon([(0, 48), (24, 38), (34, 44), (18, 54), (0, 54)], 0x424a4d)
            // Lighthouse tower: conical white-and-red nautical daymark
            s.polygon([(12, 40), (22, 40), (20, 16), (14, 16)], 0xf0f3f5)
            s.polygon([(13, 34), (21, 34), (20, 28), (14, 28)], 0xc42a1b) // red daymark band
            s.polygon([(14, 22), (20, 22), (19, 18), (15, 18)], 0xc42a1b)
            // Black cast-iron lantern room and gallery railing
            s.box(13, 13, 8, 3, 0x24282b)
            s.circle(17, 12, 3, 0xfff099) // incandescent Fresnel beacon
            s.polygon([(14, 10), (17, 6), (20, 10)], 0x24282b) // copper dome roof
            // Wide luminous sweeping beacon light beam cutting across night sky
            s.polygon([(20, 12), (72, 4), (72, 22)], 0xfff0aa)
            s.polygon([(20, 12), (72, 7), (72, 18)], 0xffffff) // bright beam core
            return s
        case "XMN":
            // Xiamen Gulangyu Piano (鼓浪屿钢琴岛): Shuzhuang Garden Piano Museum; ebony concert grand piano on sea-facing veranda overlooking Sunlight Rock and ocean waves.
            s.gradientV(0, 0, 72, 34, 0x4a7594, 0xaecdd9)
            s.gradientV(0, 34, 72, 20, 0x205266, 0x12313d)
            // Gulangyu Sunlight Rock (日光岩) granite dome and banyan tree foliage in background
            s.polygon([(0, 34), (16, 22), (28, 22), (40, 34)], 0x7a8287)
            s.polygon([(10, 34), (18, 24), (24, 34)], 0x2b5433) // banyan canopy
            // Victorian red-brick arcade veranda floor
            s.box(0, 32, 72, 4, 0x8a382c); s.box(0, 36, 72, 18, 0x5e231b)
            // Ebony black concert grand piano with curved rim & open lid prop
            s.polygon([(18, 28), (56, 26), (54, 34), (18, 34)], 0x141617) // body rim
            s.polygon([(20, 27), (32, 12), (58, 24)], 0x1f2224) // raised prop lid
            s.line(32, 12, 34, 27, 0xbfa352) // golden brass lid prop stick
            s.box(20, 29, 32, 3, 0xf7f7fa)  // 88 white piano keys
            for x in stride(from: 22, through: 50, by: 3) { s.box(x, 29, 2, 2, 0x121314) } // black keys
            // Turned mahogany piano legs & golden pedals
            s.box(20, 34, 2, 10, 0x141617); s.box(50, 34, 2, 10, 0x141617)
            s.box(34, 40, 3, 2, 0xd4af37) // brass lyre pedals
            return s
        case "TPE":
            // Taipei Pingxi Sky Lantern (平溪天灯 / 十分天灯): night launch along old railway track; glowing rice-paper sky lantern ascending into misty mountain valley with handwritten calligraphy wishes.
            s.gradientV(0, 0, 72, 54, 0x141f2e, 0x2e3a47)
            // Jilong mountain valley dark ridgeline
            s.polygon([(0, 44), (22, 36), (48, 42), (72, 35), (72, 54), (0, 54)], 0x18241c)
            // Old Pingxi single-track railway sleepers
            for x in stride(from: 0, through: 70, by: 6) { s.box(x, 50, 4, 2, 0x453527) }
            s.box(0, 49, 72, 1, 0x85939e); s.box(0, 52, 72, 1, 0x85939e) // steel rails
            // Distant sky lanterns floating high up like orange stars
            for (sx, sy) in [(10, 12), (18, 8), (58, 14), (64, 22), (52, 6)] {
                s.circle(sx, sy, 2, 0xf08235); s.box(sx, sy, 1, 1, 0xfff0b8)
            }
            // Main foreground ascending sky lantern (4-sided oiled bamboo-paper lantern)
            let lx = 36, ly = 22
            s.polygon([(lx-8, ly-10), (lx+8, ly-10), (lx+11, ly+6), (lx-11, ly+6)], 0xd9382b) // crimson paper
            s.polygon([(lx-6, ly-8), (lx+6, ly-8), (lx+8, ly+4), (lx-8, ly+4)], 0xf59838) // inner paper glow
            s.circle(lx, ly, 4, 0xffe88a) // center kerosene fire core
            s.box(lx-9, ly+6, 18, 2, 0x543823) // circular bamboo wire rim base
            s.circle(lx, ly+6, 1, 0xffffff)    // kerosene flame drop
            // Black brush ink calligraphy blessing on the lantern face ("平安幸福")
            s.box(lx-2, ly-6, 4, 1, 0x24110e); s.box(lx-1, ly-4, 2, 2, 0x24110e)
            s.box(lx-2, ly+1, 4, 1, 0x24110e)
            return s
        case "KIX":
            // Osaka Dotonbori Takoyaki (大阪章鱼烧): wooden boat tray, 4 sizzling golden-brown octopus balls basted in dark Worcestershire glaze, Kewpie mayonnaise stripes, green aonori seaweed & dancing bonito flakes.
            s.gradientV(0, 0, 72, 54, 0x422f28, 0x211714)
            s.box(0, 32, 72, 22, 0x7d5a42) // cypress izakaya counter
            // Thin shaved wooden balsa boat tray (舟皿)
            s.polygon([(10, 32), (62, 32), (56, 46), (16, 46)], 0xd9ba82)
            s.polygon([(12, 33), (60, 33), (54, 44), (18, 44)], 0xedce95)
            // 4 golden crisp spheroidal Takoyaki balls (round dashi-batter balls)
            for (i, tx) in [22, 31, 40, 49].enumerated() {
                let ty = (i % 2 == 0) ? 28 : 26
                s.circle(tx, ty, 6, 0xc77e34) // golden crisp batter
                s.circle(tx, ty, 4, 0xdb9446) // tender core
                // Thick glossy dark-brown savory takoyaki sauce
                s.box(tx-3, ty-4, 6, 3, 0x3d1c10)
                // Zig-zag criss-cross Kewpie mayonnaise squiggles (creamy white)
                s.line(tx-4, ty-2, tx+4, ty+2, 0xfffcf0)
                s.line(tx-4, ty+2, tx+4, ty-2, 0xfffcf0)
                // Green aonori seaweed flakes & dried shaved bonito flakes (Katsuobushi) curled up
                s.box(tx-1, ty-1, 2, 2, 0x2e6629) // aonori
                s.box(tx+2, ty-5, 3, 2, 0xbaa48f) // dancing bonito petal
            }
            // Pair of bamboo pick skewers stuck into a ball
            s.line(42, 24, 52, 10, 0xdec89e); s.line(44, 25, 54, 12, 0xdec89e)
            return s
        case "DEL":
            // Delhi Red Fort (德里红堡 / Lal Qila): Lahore Gate monumental red sandstone ramparts, Mughal central archway with white marble cupolas (chhatris) and brass finials under Indian sky.
            s.gradientV(0, 0, 72, 34, 0x4f7899, 0xb8d2e3)
            s.gradientV(0, 34, 72, 20, 0x8a7050, 0x473926)
            // Massive octagonal red sandstone bastions and crenellated curtain walls
            s.box(8, 20, 56, 18, 0x9c3228)
            s.polygon([(12, 20), (36, 12), (60, 20)], 0xb33d32) // central gatehouse pediment
            // Flame-shaped decorative crenellations along parapet
            for x in stride(from: 8, through: 62, by: 4) { s.box(x, 18, 2, 2, 0x7d241c) }
            // Grand central recessed cusped archway (Lahore Gate)
            s.box(30, 24, 12, 14, 0x3d100d)
            s.polygon([(30, 24), (36, 18), (42, 24)], 0x3d100d) // Mughal pointed cusped arch
            s.box(32, 30, 8, 8, 0x1f0604) // inner gate passage
            // 3 white marble domed pavilion kiosks (chhatris) crowning the ramparts
            for (cx, cy) in [(18, 14), (36, 7), (54, 14)] {
                s.box(cx-4, cy+3, 8, 3, 0xf0ece4) // marble pillars
                s.polygon([(cx-5, cy+3), (cx, cy-2), (cx+5, cy+3)], 0xffffff) // white fluted bulbous dome
                s.line(cx, cy-2, cx, cy-5, 0xd4a52c) // brass kalasa spire
            }
            return s
        case "YNT":
            // Yantai Folk Window Paper-cut (烟台剪纸): Jiaodong folk paper-cut on traditional white rice-paper lattice window; crimson Chinese red double-happiness & twin phoenix medallion.
            s.gradientV(0, 0, 72, 54, 0x543825, 0x2b1c12) // dark wood lattice window frame
            s.box(6, 6, 60, 42, 0xf7f4eb) // translucent mulberry window paper
            // Square wooden mullion grid of northern Chinese window
            for x in [20, 36, 52] { s.box(x, 6, 1, 42, 0x6e4931) }
            for y in [16, 27, 38] { s.box(6, y, 60, 1, 0x6e4931) }
            // Intricate Jiaodong crimson paper-cut silhouette medallion (#C7231A)
            s.circle(36, 27, 15, 0xb81d14)
            s.circle(36, 27, 13, 0xf7f4eb) // outer hollow cut ring
            s.circle(36, 27, 11, 0xb81d14) // inner medallion
            // Auspicious symmetric paper-cut cutouts (phoenix tails & floral petals)
            for (px, py) in [(36, 19), (36, 35), (28, 27), (44, 27)] {
                s.circle(px, py, 2, 0xf7f4eb)
            }
            // Center Chinese character "春" / "福" cutout silhouette
            s.box(33, 23, 6, 2, 0xf7f4eb); s.box(35, 22, 2, 10, 0xf7f4eb)
            s.box(31, 28, 10, 2, 0xf7f4eb)
            return s
        case "WEH":
            // Weihai Seaweed Thatched Cottage (威海海草房): Jiaodong coastal fishing village; ancient house built with natural granite rubble stones and thick triangular roof thatched with wild eelgrass (Zostera marina).
            s.gradientV(0, 0, 72, 34, 0x5a829e, 0xc7dbe6)
            s.gradientV(0, 34, 72, 20, 0x3d7054, 0x1f4230)
            // Yellow Sea coastline and sandbank
            s.box(0, 32, 72, 4, 0xd4c294)
            // Coastal granite cobblestone house walls
            s.box(16, 28, 40, 14, 0x7d7b77)
            for y in stride(from: 30, through: 40, by: 4) {
                for x in stride(from: 18, through: 52, by: 6) { s.box(x, y, 4, 2, 0x5c5954) }
            }
            s.box(32, 32, 8, 10, 0x38281d) // wooden door
            s.box(20, 32, 6, 6, 0xebd396); s.box(46, 32, 6, 6, 0xebd396) // windows
            // Massive triangular steep roof thatched with wild brown-grey dried seaweed (海草苫顶)
            s.polygon([(10, 29), (36, 9), (62, 29)], 0x4f4943) // deep sea-kelp thatch
            s.polygon([(14, 28), (36, 11), (58, 28)], 0x6e655d)
            // Ridge cap covered with protective fishing net and yellow clay ridge
            s.line(12, 28, 36, 10, 0x38332d); s.line(60, 28, 36, 10, 0x38332d)
            s.box(34, 8, 4, 3, 0x9c8360) // clay chimney atop roof
            return s
        case "TNA":
            // Jinan Baotu Spring (济南趵突泉): "First Spring Under Heaven"; carved white marble balustrade pool, three churning white water spouts surging from deep jade spring, Luoxu Pavilion in weeping willows.
            s.gradientV(0, 0, 72, 30, 0x4d7594, 0xb8d4de)
            s.gradientV(0, 30, 72, 24, 0x1a7369, 0x0a423c) // deep emerald spring water
            // Surrounding carved white marble pool balustrades
            s.box(6, 28, 60, 4, 0xf0ede6); s.box(6, 32, 60, 2, 0xc7c2b7)
            for x in stride(from: 8, through: 64, by: 8) { s.box(x, 26, 2, 4, 0xf0ede6) } // baluster posts
            // Weeping willow branches framing pool with emerald green foliage
            s.polygon([(0, 0), (22, 0), (14, 22), (0, 18)], 0x3e7a36)
            s.polygon([(72, 0), (50, 0), (58, 20), (72, 16)], 0x3e7a36)
            for y in [10, 16, 22] { s.line(14, y, 10, y+8, 0x529947); s.line(58, y, 62, y+8, 0x529947) }
            // Three continuous surging artesian spring spouts (三股涌泉: "泉源上奋，浪花翻滚")
            for sx in [24, 36, 48] {
                // Frothing white bubbling fountain head
                s.circle(sx, 36, 4, 0xffffff)
                s.circle(sx, 35, 2, 0xe0f7fa)
                // Underwater bubbling column surging upward
                s.box(sx-1, 39, 3, 10, 0x82ded2)
                s.circle(sx, 44, 2, 0xffffff) // underwater air bubble
            }
            return s
        case "SJW":
            // Shijiazhuang Zhaozhou Bridge (赵州桥 / 安济桥): Sui Dynasty master stone bridge; 1400-year-old open-spandrel limestone segmental arch over Xiaohe River with decorative dragon relief panels.
            s.gradientV(0, 0, 72, 34, 0x5a7d96, 0xbdd4df)
            s.gradientV(0, 34, 72, 20, 0x2b5763, 0x12313b)
            // Reeds and willow trees on Xiaohe riverbank
            s.polygon([(0, 34), (16, 30), (0, 44)], 0x3b6947)
            s.polygon([(72, 34), (56, 30), (72, 44)], 0x3b6947)
            // Stone arch road deck with carved marble post railing
            s.box(0, 24, 72, 3, 0xbdb7ab)
            for x in stride(from: 4, through: 68, by: 4) { s.box(x, 22, 1, 2, 0xd4cebf) } // railing posts
            // Segmental flat arch (shallow radius arch built with 28 parallel stone arch ribs)
            s.polygon([(6, 27), (66, 27), (56, 36), (16, 36)], 0x999386)
            s.polygon([(14, 36), (36, 30), (58, 36)], 0x2b5763) // river water arch opening
            // Open spandrels (敞肩圆拱: 4 auxiliary small arches on bridge shoulders to release floodwaters)
            s.circle(18, 29, 3, 0x244a54); s.circle(18, 29, 2, 0x142b30) // left spandrel arches
            s.circle(54, 29, 3, 0x244a54); s.circle(54, 29, 2, 0x142b30) // right spandrel arches
            // Ancient central dragon relief keystone (吸水兽 / 龙形浮雕)
            s.circle(36, 29, 2, 0xd9d3c5)
            return s
        case "HRB":
            // Harbin Ice and Snow World (哈尔滨冰雪大世界): nocturnal wonderland on Songhua River; crystalline ice towers, translucent ice crenellations illuminated from within by rainbow LED neon tubes against deep subzero winter sky.
            s.gradientV(0, 0, 72, 38, 0x0f1726, 0x1f2e47)
            s.gradientV(0, 38, 72, 16, 0x4a6582, 0xd4e2ed) // frozen packed snow ground
            // Glowing neon ice palace towers (carved from Songhua River crystal clear ice blocks)
            // Central grand ice cathedral tower
            s.box(26, 8, 20, 32, 0x82dbf5)
            s.box(28, 10, 16, 30, 0x54c4e8) // internal cyan-blue LED backlight
            s.polygon([(26, 8), (36, 1), (46, 8)], 0xa8edff) // gothic ice spire
            s.line(36, 1, 36, 8, 0xffffff) // spire edge highlight
            // Left & right flanked ice turrets
            s.box(12, 18, 12, 22, 0x82f5b8) // green-cyan neon illumination
            s.box(14, 20, 8, 20, 0x54e89b)
            s.polygon([(12, 18), (18, 11), (24, 18)], 0xb3ffdc)
            s.box(48, 18, 12, 22, 0xd982f5) // violet-magenta neon illumination
            s.box(50, 20, 8, 20, 0xc454e8)
            s.polygon([(48, 18), (54, 11), (60, 18)], 0xf0b3ff)
            // Ice block mortar lines & transparent crystal facets
            for y in [16, 24, 32] {
                s.box(26, y, 20, 1, 0xffffff)
                s.box(12, y+4, 12, 1, 0xffffff); s.box(48, y+4, 12, 1, 0xffffff)
            }
            // Ice arched gate entrance with internal golden light
            s.polygon([(32, 34), (36, 30), (40, 34)], 0xfff0aa)
            s.box(32, 34, 8, 6, 0xffea85)
            return s
        case "HET":
            // Hohhot Morin Khuur (呼和浩特马头琴): Hulunbuir / Xilingol boundless steppe; carved horse-head scroll, trapezoidal resonance box with sheepskin face, twin horsehair strings & bow on prairie.
            s.gradientV(0, 0, 72, 34, 0x4a7c9e, 0xbad4e3)
            s.gradientV(0, 34, 72, 20, 0x3d7a36, 0x1f471a) // Inner Mongolian steppe grass
            // Yurt smoke in distant grassland horizon
            s.polygon([(8, 34), (16, 30), (24, 34)], 0xf2ede4)
            // Morin Khuur upright on wooden stand
            // Carved horse head scroll (traditional stallion head with flowing mane)
            s.polygon([(34, 4), (40, 2), (43, 6), (37, 8)], 0x6e381b) // snout & forehead
            s.box(37, 2, 2, 2, 0x6e381b) // upright ears
            s.polygon([(36, 6), (34, 12), (37, 12)], 0x8a4722) // arched neck
            // Pegbox with 4 long tuning pegs
            s.box(34, 9, 7, 2, 0x42200e)
            // Long slender mahogany fingerboard neck
            s.box(35, 12, 3, 16, 0x542912)
            // Two horsehair strings (male: 130 hairs of stallion; female: 105 hairs of mare)
            s.line(36, 10, 36, 44, 0xf0efe6); s.line(37, 10, 37, 44, 0xf0efe6)
            // Trapezoidal wooden soundbox (wider at bottom, covered in parchment skin)
            s.polygon([(30, 28), (42, 28), (46, 46), (26, 46)], 0xa85d2d)
            s.polygon([(32, 29), (40, 29), (44, 44), (28, 44)], 0xd99a62) // cream sheepskin soundboard
            // Twin soundholes / traditional bat-shaped f-holes
            s.box(32, 34, 2, 4, 0x381908); s.box(40, 34, 2, 4, 0x381908)
            s.box(35, 38, 4, 2, 0x47220d) // wooden bridge
            // Horsehair bow leaning across instrument
            s.line(20, 48, 54, 24, 0xc49a45) // bamboo bow stick
            s.line(21, 49, 55, 25, 0xfffcf0) // white horsehair
            return s
        case "NNG":
            // Nanning Zhuang Embroidered Silk Ball (南宁壮族绣球): Guangxi Zhuang folk craft; 12-petal polyhedral silk sphere embroidered with flowers, auspicious birds, twin rings & cascading colored silk tassels.
            s.gradientV(0, 0, 72, 54, 0xd9d0bf, 0x9c9484)
            // Top hanging braided silk cord & jade peace ring
            s.box(35, 2, 2, 10, 0xd4a52c)
            s.circle(36, 12, 3, 0x529968); s.circle(36, 12, 1, 0xd9d0bf) // green jade bi ring
            // 12-petal polyhedral sphere (geometric Zhuang silk embroidery)
            s.circle(36, 26, 14, 0xb8231a) // crimson silk ground
            // 12 triangular/petal-shaped silk panels stitched together with gold cord
            s.polygon([(36, 14), (46, 20), (46, 32), (36, 38), (26, 32), (26, 20)], 0xd4a52c) // gold outline
            // Center embroidered floral motif (peony & magpie in colorful silk floss)
            s.circle(36, 26, 8, 0x2475ab) // blue silk facet
            s.circle(36, 26, 5, 0xf5cf54) // golden blossom core
            s.circle(36, 26, 2, 0xffffff)
            // Side colorful embroidered triangular petals
            s.polygon([(26, 20), (36, 14), (28, 14)], 0x2b8f44) // emerald green petal
            s.polygon([(46, 20), (36, 14), (44, 14)], 0x85298f) // royal purple petal
            s.polygon([(26, 32), (36, 38), (28, 38)], 0xf58220) // warm orange petal
            // Bottom hanging bell cap and cascading multi-colored silk tassel fringe
            s.box(34, 38, 4, 3, 0xd4a52c) // brass cap
            for (tx, tc): (Int, UInt32) in [(31, 0xb8231a), (33, 0xf5cf54), (35, 0x2475ab), (37, 0x2b8f44), (39, 0xb8231a), (41, 0x85298f)] {
                s.line(tx, 41, tx, 52, tc)
            }
            return s
        case "LXA":
            // Lhasa Tibetan Prayer Wheel (拉萨转经筒): Potala Palace barkhor pilgrim route; chased gold & copper cylindrical prayer wheel engraved with Om Mani Padme Hum, red coral, turquoise beads & spinning counterweight on Yak-bone handle.
            s.gradientV(0, 0, 72, 54, 0x3d312a, 0x1a1410)
            // Hand-held turned wooden / yak-bone handle
            s.box(34, 34, 4, 18, 0x593a20)
            s.box(33, 33, 6, 2, 0xd4a838); s.box(33, 50, 6, 2, 0xd4a838) // brass ferrules
            // Golden cylindrical drum (Mani wheel containing thousands of printed mantras inside)
            s.box(24, 12, 24, 20, 0xd4a838) // gilded embossed copper
            s.box(22, 10, 28, 3, 0x9c741e); s.box(22, 30, 28, 3, 0x9c741e) // chased lotus rims
            // Conical brass umbrella top cap with crystal jewel finial (Norbu)
            s.polygon([(24, 10), (36, 3), (48, 10)], 0xedd04a)
            s.circle(36, 3, 2, 0x2b8f8f) // turquoise jewel finial
            // Central repoussé band with Tibetan Six Syllable Mantra (ༀམཎིཔདྨེཧཱུྃ)
            s.box(24, 18, 24, 8, 0x8a1c17) // dark cinnabar red lacquer ground
            for x in stride(from: 26, through: 44, by: 4) {
                s.box(x, 20, 2, 4, 0xffe27a) // golden embossed Tibetan glyphs
            }
            // Inlaid Tibetan precious stones (alternating Mediterranean red coral & Himalayan sky-blue turquoise)
            s.circle(28, 14, 2, 0xc72c21); s.circle(36, 14, 2, 0x249999); s.circle(44, 14, 2, 0xc72c21)
            // Weighted lead pendulum ball suspended by brass link chain (counterweight for spinning)
            s.line(48, 22, 58, 26, 0xd4a838) // link chain swinging outwards
            s.circle(60, 28, 3, 0x8f6f26); s.circle(60, 28, 1, 0xc72c21) // weighted metal ball with coral bead
            return s
        case "HKG":
            // Hong Kong Star Ferry (天星小轮): crossing Victoria Harbour between Tsim Sha Tsui and Central; classic dark bottle-green and ivory two-deck ferry with white star on smokestack, IFC & ICC skyscrapers in backdrop.
            s.gradientV(0, 0, 72, 34, 0x3d5a73, 0x9eb8c9)
            s.gradientV(0, 34, 72, 20, 0x1f5c6e, 0x0f2e38)
            // Victoria Harbour backdrop: Central skyscrapers (IFC Two, Bank of China tower geometric triangles)
            s.box(8, 10, 8, 24, 0x4f6a7d); s.polygon([(20, 34), (26, 8), (32, 34)], 0x5e798c) // BOC tower
            s.box(48, 12, 10, 22, 0x4f6a7d); s.box(60, 16, 8, 18, 0x4f6a7d)
            // Star Ferry double-ended double-deck hull (1898 heritage nautical design)
            // Lower hull (signature dark marine bottle green)
            s.polygon([(10, 38), (62, 38), (56, 44), (16, 44)], 0x1c4728)
            s.box(14, 43, 44, 1, 0xb8251f) // red antifouling waterline stripe
            // Upper passenger deck (classic cream / ivory white with teak wooden bench windows)
            s.box(14, 30, 44, 8, 0xf7f5ec)
            for x in stride(from: 18, through: 52, by: 5) {
                s.box(x, 32, 3, 4, 0x2b3d47) // open sliding window bays
            }
            // Teak wooden boat roof canopy with rounded bow/stern ends
            s.polygon([(12, 30), (60, 30), (56, 28), (16, 28)], 0x294f31)
            // Central green funnel / smokestack with white five-pointed star emblem
            s.box(34, 22, 5, 6, 0x1c4728)
            s.box(35, 24, 3, 2, 0xffffff) // White Star of the Star Ferry
            // Twin wooden boarding gangways and foaming white harbour wake
            for (wx, wy, ww) in [(6, 43, 12), (58, 43, 10), (22, 46, 28)] {
                s.box(wx, wy, ww, 1, 0x73b3c7)
            }
            return s
        case "HIJ":
            // Hiroshima Peace Crane (广岛千羽鹤 / 折纸鹤): Sadako Sasaki memorial; vibrant Japanese Chiyogami washi paper origami crane with raised angular wings, folded tail & beak on cypress altar.
            s.gradientV(0, 0, 72, 54, 0xdfd8c7, 0xa69d8a)
            s.box(0, 38, 72, 16, 0x694e36) // cypress wood memorial altar
            // Folded washi paper crane (Orizuru) with authentic origami crease facets
            // Upward soaring left wing
            s.polygon([(36, 26), (12, 10), (28, 22)], 0xc9382e) // vermilion red top wing
            s.polygon([(36, 26), (12, 10), (22, 28)], 0xa8271e) // shaded underside wing
            // Upward soaring right wing (in perspective)
            s.polygon([(36, 26), (56, 8), (44, 20)], 0xe04a3f)
            s.polygon([(36, 26), (56, 8), (48, 26)], 0xb82e25)
            // Slender origami crane neck & folded pointed beak
            s.line(36, 26, 48, 16, 0xc9382e); s.line(35, 27, 47, 17, 0xa8271e)
            s.polygon([(48, 16), (56, 14), (52, 18)], 0xa8271e) // downturned folded head
            // Slender origami tail pointing backwards
            s.polygon([(36, 26), (20, 32), (32, 34)], 0xa8271e)
            // Gold foil floral chiyogami speckles on folded paper
            s.box(26, 18, 2, 2, 0xf0cf5d); s.box(42, 16, 2, 2, 0xf0cf5d); s.box(34, 28, 2, 2, 0xf0cf5d)
            return s
        case "NGO":
            // Nagoya Castle Golden Shachihoko (名古屋城金鯱): mythical tiger-headed carp roof ornament gilded in 18K gold foil atop dark green copper castle gables under blue Owari sky.
            s.gradientV(0, 0, 72, 34, 0x3d6685, 0x96b8cf)
            s.gradientV(0, 34, 72, 20, 0x2b4233, 0x16241a) // oxidized green copper castle roof
            // Multi-tiered curved Japanese castle gable eaves (Irimoya-zukuri)
            s.polygon([(4, 46), (36, 36), (68, 46), (68, 54), (4, 54)], 0x2a4030)
            s.box(4, 45, 64, 2, 0x476350) // copper ridge beam
            // Gilded Golden Shachihoko (Kinshachi): arched dorsal tail curved high over tiger head
            // Curving fish body covered in golden scales
            s.polygon([(26, 44), (28, 24), (36, 12), (44, 18), (38, 30), (46, 44)], 0xd4a52c)
            s.polygon([(28, 42), (30, 26), (36, 14), (42, 19), (38, 28), (44, 42)], 0xffe266) // brilliant gold gleam
            // Fan-shaped tail fin pointing skyward
            s.polygon([(36, 12), (32, 4), (40, 4)], 0xf2be38)
            // Ferocious tiger head facing outward: gaping fanged jaws & fierce round eye
            s.box(24, 38, 8, 7, 0xd4a52c)
            s.circle(27, 40, 2, 0x1a1a1c); s.circle(27, 40, 1, 0xffffff) // tiger eye
            s.box(22, 42, 3, 2, 0xffffff) // sharp white fangs
            // Serrated dorsal fin spikes along arched back
            for (sx, sy) in [(34, 18), (38, 24), (42, 30), (45, 36)] {
                s.box(sx, sy, 3, 2, 0xd4a52c)
            }
            return s
        case "OKA":
            // Okinawa Shisa Guardian Lion (冲绳风狮爷): Ryukyu red clay Kawara roof tile; terracotta open-mouthed male Shisa warding off evil spirits with bared fangs, bulging eyes & hibiscus blossoms.
            s.gradientV(0, 0, 72, 32, 0x3d7a9c, 0xaed2e0)
            s.gradientV(0, 32, 72, 22, 0x334d3b, 0x14241a)
            // Traditional Ryukyu red clay roof tiles (Akagawara) with white lime mortar plaster
            s.polygon([(6, 44), (36, 34), (66, 44), (66, 54), (6, 54)], 0xa8452e)
            for x in stride(from: 10, through: 62, by: 8) {
                s.line(x, 44, x+3, 54, 0xf0eee4) // white lime mortar seams
            }
            // Terracotta open-mouthed Shisa lion sitting on roof ridge (traditional unglazed red pottery: Yachimun)
            s.box(24, 20, 24, 18, 0xb84b30) // muscular body
            s.circle(36, 16, 9, 0xc7573a)    // roaring lion head
            // Bulging fierce round eyes with dark pupils
            s.circle(31, 14, 3, 0xf0ede1); s.circle(31, 14, 1, 0x1f1410)
            s.circle(41, 14, 3, 0xf0ede1); s.circle(41, 14, 1, 0x1f1410)
            // Roaring gaping mouth (open to swallow good fortune / ward off evil)
            s.box(30, 20, 12, 5, 0x24110b)
            s.box(31, 20, 2, 2, 0xffffff); s.box(39, 20, 2, 2, 0xffffff) // upper fangs
            s.box(33, 23, 6, 2, 0xd43826) // red tongue
            // Swirling clay mane curls & pointed upright ears
            s.box(26, 8, 3, 4, 0x99371e); s.box(43, 8, 3, 4, 0x99371e)
            // Vivid red tropical Hawaiian/Okinawan hibiscus on side
            s.circle(16, 40, 5, 0xd92929); s.circle(16, 40, 2, 0xf5c72a)
            return s
        case "ULN":
            // Ulaanbaatar Mongolian Ger (蒙古包 / Yurt): endless blue sky over undulating green steppe; circular white felt yurt with carved vermilion wooden door, crown wheel (Toono) & stovepipe smoke.
            s.gradientV(0, 0, 72, 34, 0x3d759e, 0xaecde0)
            s.gradientV(0, 34, 72, 20, 0x487d3b, 0x244a19) // Mongolian steppe grassland
            // Undulating steppe hill horizon
            s.polygon([(0, 34), (28, 28), (52, 32), (72, 26), (72, 38), (0, 38)], 0x3d6e30)
            // White wool-felt circular Ger (nomadic yurt)
            // Cylindrical lower lattice wall (Khana) covered in white felt & horsehair ropes
            s.box(16, 28, 40, 14, 0xf5f3ea)
            s.box(16, 32, 40, 1, 0x543f2e); s.box(16, 37, 40, 1, 0x543f2e) // woven tension bands
            // Conical sloping roof (Uni poles covered in white canvas)
            s.polygon([(14, 28), (36, 16), (58, 28)], 0xded8c8)
            // Circular central crown skylight ring (Toono: vermilion wooden wheel)
            s.box(33, 14, 6, 3, 0xc73822)
            // Iron wood-stove stovepipe protruding through crown with thin smoke
            s.box(35, 7, 2, 8, 0x3d4347)
            s.line(36, 7, 39, 2, 0xd4d8db) // stove smoke
            // Carved vermilion south-facing wooden door frame (Khaalga)
            s.box(32, 32, 8, 10, 0xc73822)
            s.box(34, 34, 4, 6, 0x2475ab) // blue traditional endless knot pattern on door
            return s
        case "HAN":
            // Hanoi Conical Bamboo Hat & Pink Lotus (河内斗笠与莲花): view from West Lake (Hồ Tây); conical woven latania palm leaf Nón lá hat resting beside blooming sacred pink lotus blossom and green lily pads.
            s.gradientV(0, 0, 72, 32, 0x4d758f, 0xaec4d1)
            s.gradientV(0, 32, 72, 22, 0x1f5c54, 0x0f2e2a) // tranquil West Lake water
            // Circular green lotus leaves / lily pads (Lá sen) floating on water
            s.circle(52, 40, 10, 0x2d6b38); s.circle(52, 40, 8, 0x3d8247)
            s.box(51, 39, 2, 2, 0x1f4724) // leaf center
            // Sacred pink lotus flower (Hoa sen: Vietnam national flower)
            s.circle(54, 32, 6, 0xeb6a8f) // outer petals
            s.circle(54, 32, 4, 0xf79cb5) // inner soft pink petals
            s.circle(54, 32, 2, 0xfff07a) // golden seed pod center
            // Vietnamese conical leaf hat (Nón lá: 16 bamboo concentric rings covered in young palm leaves)
            s.polygon([(10, 34), (32, 12), (54, 34)], 0xe6cf9a) // woven palm leaf thatch
            s.polygon([(14, 33), (32, 14), (50, 33)], 0xf5e3b8) // sunny side
            // Concentric circular bamboo stitch rings
            for y in [18, 23, 28] { s.line(32 - (y-12), y, 32 + (y-12), y, 0xbfa367) }
            // Violet silk chin strap (quai nón) trailing down
            s.line(32, 34, 28, 48, 0x73388a); s.line(34, 34, 38, 46, 0x73388a)
            return s
        case "MNL":
            // Manila Jeepney (马尼拉吉普尼): iconic Philippine public transit; brightly painted chrome jeepney with horses on hood, colorful hand-painted livery, route lettering & destination board.
            s.gradientV(0, 0, 72, 34, 0x4d738f, 0xbad2e0)
            s.gradientV(0, 34, 72, 20, 0x4a4d52, 0x242629) // Manila asphalt street
            // Manila tropical city palm trees in background
            s.polygon([(4, 34), (7, 18), (10, 34)], 0x2b542c)
            // Vibrant hand-painted Jeepney bus (King of the Philippine Road)
            // Long rectangular stainless-steel body with chrome plating & racing stripes
            s.box(10, 20, 52, 18, 0xd42a1c) // bright red lower body
            s.box(10, 16, 46, 4, 0xf5cf38)  // yellow hood & roof cap
            s.box(8, 28, 56, 3, 0x2475ab)   // royal blue side accent stripe
            // Chrome grille & front hood with winged chrome horse hood ornament
            s.box(8, 22, 6, 12, 0xd4dee3)   // vertical chrome slatted grille
            s.circle(10, 18, 2, 0xfff8d4)    // chrome horse figurine
            // Open air passenger window bays with decorative tassels
            s.box(24, 20, 36, 7, 0x1f2224)  // open window opening
            for x in stride(from: 26, through: 56, by: 6) { s.box(x, 20, 1, 7, 0xd4dee3) } // chrome pillars
            // Twin heavy off-road tires with chrome hubcaps
            s.circle(20, 38, 5, 0x1c1e21); s.circle(20, 38, 2, 0xd4dee3)
            s.circle(50, 38, 5, 0x1c1e21); s.circle(50, 38, 2, 0xd4dee3)
            // Front bumper & round headlights
            s.box(6, 32, 6, 4, 0xd4dee3)
            s.circle(8, 25, 2, 0xffea78) // glowing yellow headlight
            return s
        case "CGK":
            // Jakarta Indonesian Batik (爪哇印尼蜡染 / Batik Tulis): UNESCO heritage canting wax-resist dyed textile; intricate Parang & Kawung geometric interlocking rosettes in natural indigo and soga brown dye.
            s.gradientV(0, 0, 72, 54, 0x422617, 0x1f110a) // dark mahogany loom frame
            s.box(4, 4, 64, 46, 0x6e432a); s.box(6, 6, 60, 42, 0xf0e6d3) // unbleached cotton ground
            // Deep brown (Soga) and indigo blue wax-dyed floral/geometric patterns
            for y in stride(from: 8, through: 42, by: 10) {
                for x in stride(from: 8, through: 58, by: 12) {
                    // Kawung 4-lobed palm-fruit elliptical rosettes
                    s.circle(x+5, y+3, 3, 0x73381a)
                    s.circle(x+5, y+7, 3, 0x73381a)
                    s.circle(x+2, y+5, 3, 0x73381a)
                    s.circle(x+8, y+5, 3, 0x73381a)
                    s.circle(x+5, y+5, 2, 0x1c2e4a) // deep indigo center dot
                    s.box(x+4, y+4, 2, 2, 0xf5edd8) // crackle wax fissure
                }
            }
            return s
        case "PNH":
            // Phnom Penh Royal Palace Silver Pagoda (金边王宫与银殿莲花塔): golden Khmer tiered stupa, nagas (serpent balustrades), soaring flame-shaped chofa finials glittering under Cambodian tropical sky.
            s.gradientV(0, 0, 72, 34, 0x477899, 0xb5d0df)
            s.gradientV(0, 34, 72, 20, 0x547a45, 0x28471e)
            // Elevated Italian marble terrace of Wat Preah Keo (Silver Pagoda)
            s.box(10, 36, 52, 6, 0xd9d3c5); s.box(12, 40, 48, 2, 0xb8b09f)
            // Tiered Khmer lotus-bud stupa (Chedi)
            // Slender multi-ringed spire crowned with gold lotus bud finial
            s.box(35, 2, 2, 10, 0xfff0aa)
            s.polygon([(34, 12), (38, 12), (40, 20), (32, 20)], 0xd4a52c) // fluted bell
            // Tiered octagonal plinth with carved Khmer bas-relief garudas
            s.box(28, 20, 16, 4, 0xedd04a)
            s.box(24, 24, 24, 6, 0xd4a52c)
            s.box(20, 30, 32, 6, 0xb8891d)
            // Multi-headed Naga serpent balustrades guarding the stairway
            s.box(12, 34, 4, 4, 0x247552); s.circle(13, 32, 2, 0xd4a52c)
            s.box(56, 34, 4, 4, 0x247552); s.circle(57, 32, 2, 0xd4a52c)
            return s
        case "KTM":
            // Kathmandu Thangka Mandala (加德满都唐卡): Tibetan Buddhist cosmic mandala painting on silk scroll; gold wheel of life, concentric circles, Bodhisattva deity and silk brocade mount.
            s.gradientV(0, 0, 72, 54, 0x731a14, 0x3d0b07) // Tibetan dark red brocade mounting
            s.box(12, 4, 48, 46, 0x1f3d6b) // deep lapis blue silk border
            s.box(14, 6, 44, 42, 0xd9a83b) // gold inner border
            s.box(16, 8, 40, 38, 0x1a212e) // central canvas ground
            // Sacred cosmic geometric mandala: concentric circles of fire, vajras & lotus petals
            s.circle(36, 27, 16, 0xc72c21) // outer ring of wisdom fire
            s.circle(36, 27, 13, 0x2b8f44) // ring of vajras (indestructibility)
            s.circle(36, 27, 10, 0xf0c03a) // golden ring of lotus petals
            // Square cosmic palace with four gates (T-shaped portals in 4 directions)
            s.box(29, 20, 14, 14, 0xffffff)
            s.box(31, 22, 10, 10, 0x2475ab) // blue palace courtyard
            // Central Buddha / Bodhisattva deity on lotus throne
            s.circle(36, 27, 3, 0xf5cf54)
            s.box(35, 26, 2, 2, 0xffffff)
            return s
        case "BOM":
            // Mumbai Gateway of India (孟买印度门): Apollo Bunder waterfront basalt ceremonial arch facing Arabian Sea, Indo-Saracenic main arch, turrets, dome and ocean waves.
            s.gradientV(0, 0, 72, 34, 0x4a6b82, 0xf09369) // sunset glow sky
            s.gradientV(0, 34, 72, 20, 0x244252, 0x162833) // Arabian Sea water
            for (wx, wy, ww): (Int, Int, Int) in [(4, 38, 14), (24, 42, 22), (52, 37, 16), (10, 48, 26), (46, 49, 20)] {
                s.box(wx, wy, ww, 1, 0xdf8f63) // sunset reflection ripples
            }
            // Stone promenade quay
            s.box(6, 32, 60, 4, 0x5a524a); s.box(10, 31, 52, 1, 0x8a7f74)
            // Gateway of India basalt stone structure
            s.box(16, 14, 40, 18, 0xd19b62) // yellow basalt body
            s.box(14, 12, 44, 2, 0xebd298)  // upper cornice beam
            s.box(18, 10, 36, 2, 0xba854d)
            // Central grand Indo-Saracenic archway
            s.box(28, 18, 16, 14, 0x1f1f24) // arch void
            s.circle(36, 18, 8, 0x1f1f24)
            s.line(28, 18, 36, 10, 0x8a5b32); s.line(44, 18, 36, 10, 0x8a5b32) // pointed arch top
            // Side pierced arch windows
            s.box(20, 20, 5, 8, 0x3d2a1b); s.circle(22, 20, 2, 0x3d2a1b)
            s.box(47, 20, 5, 8, 0x3d2a1b); s.circle(49, 20, 2, 0x3d2a1b)
            // Four corner minaret turrets with carved jali domes
            for tx in [16, 25, 46, 53] {
                s.box(tx, 6, 3, 6, 0xd19b62)
                s.circle(tx + 1, 5, 2, 0xebd298) // miniature cupolas
            }
            // Central decorative dome
            s.circle(36, 8, 4, 0xd19b62); s.line(36, 2, 36, 4, 0xba854d)
            return s
        case "DOH":
            // Doha Pearl Monument (多哈珍珠贝): Iconic open oyster shell fountain on Doha Corniche, giant glowing pearl, turquoise Persian Gulf and West Bay skyscrapers.
            s.gradientV(0, 0, 72, 32, 0x6aa3c9, 0xbee1eb) // Persian Gulf sky
            // Distant Doha West Bay skyline
            for (bx, by, bw, bh): (Int, Int, Int, Int) in [(4, 18, 6, 14), (12, 14, 5, 18), (19, 16, 7, 16), (50, 15, 6, 17), (58, 19, 8, 13)] {
                s.box(bx, by, bw, bh, 0x8ca8b8)
            }
            s.gradientV(0, 32, 72, 22, 0x1c8394, 0x0e4f5c) // crystal turquoise water
            s.box(0, 32, 72, 1, 0x5cd6e0)
            // Open oyster shell upper valve
            s.polygon([(18, 30), (24, 12), (36, 9), (48, 12), (54, 30)], 0xd4c2af) // outer shell
            s.polygon([(22, 28), (28, 15), (36, 12), (44, 15), (50, 28)], 0xede4d8) // iridescent mother-of-pearl inner
            for rx in stride(from: 26, through: 46, by: 4) {
                s.line(36, 30, rx, 14, 0xbda897) // radial shell ribs
            }
            // Lower shell basin
            s.polygon([(20, 30), (52, 30), (46, 40), (26, 40)], 0xbda897)
            s.polygon([(24, 30), (48, 30), (44, 37), (28, 37)], 0xede4d8)
            // Giant glowing iridescent pearl
            s.circle(36, 28, 6, 0xfffef7)
            s.circle(35, 27, 4, 0xffffff)
            s.box(34, 25, 2, 2, 0xffffff) // specular highlight
            s.line(38, 29, 39, 30, 0x91d9db) // cyan/pink pearl luster
            // Water fountain spray around shell base
            for fx in stride(from: 22, through: 50, by: 4) {
                s.box(fx, 38, 2, 3, 0xffffff)
            }
            return s
        case "MCT":
            // Muscat Frankincense Burner (马斯喀特乳香炉): Iconic giant white Mabkhara monument in Riyam Park atop a craggy desert mountain overlooking Muttrah harbor.
            s.gradientV(0, 0, 72, 32, 0x243b59, 0xd17847) // dramatic twilight sky
            // Craggy desert coastal mountain
            s.polygon([(0, 32), (18, 22), (36, 19), (54, 24), (72, 30), (72, 54), (0, 54)], 0x403632)
            s.polygon([(14, 34), (28, 26), (36, 24), (46, 28), (62, 36), (72, 44), (72, 54), (14, 54)], 0x261e1b)
            // Grand white Mabkhara monument
            s.box(28, 12, 16, 9, 0xf7f5f0) // white central chamber
            s.box(26, 10, 20, 2, 0xd4a833) // upper gold mosaic band
            s.box(30, 15, 12, 2, 0x2d8a8e) // turquoise mosaic accent
            // Arched pavilion openings
            s.box(31, 14, 3, 5, 0x1f2933); s.box(38, 14, 3, 5, 0x1f2933)
            // Scalloped burner bowl crown
            s.polygon([(24, 10), (48, 10), (44, 4), (28, 4)], 0xf7f5f0)
            for cx in stride(from: 26, through: 46, by: 4) {
                s.line(cx, 4, cx + 1, 1, 0xd4a833) // golden burner spires
            }
            // Rising ethereal frankincense smoke trails
            for (sx, sy): (Int, Int) in [(34, 1), (36, -2), (33, -5), (38, -4)] {
                s.circle(sx, sy + 4, 2, 0xe8e4dc)
            }
            // Plinth base stairs
            s.box(25, 21, 22, 3, 0xd4cdc5)
            s.box(22, 24, 28, 2, 0xb8b0a5)
            return s
        case "ATH":
            // Athens Parthenon (雅典帕特农神庙柱): Doric marble columns of the Acropolis glowing under golden Mediterranean twilight on the sacred rock.
            s.gradientV(0, 0, 72, 34, 0x3a6ca8, 0xf2cb85) // Attic sky into golden sunset
            // Acropolis limestone plateau rock
            s.polygon([(0, 38), (14, 34), (32, 33), (56, 35), (72, 38), (72, 54), (0, 54)], 0x6e5c4d)
            s.polygon([(0, 44), (22, 40), (48, 41), (72, 45), (72, 54), (0, 54)], 0x47392c)
            // Parthenon stone stepped stylobate base
            s.box(10, 33, 52, 2, 0xd4bea0)
            s.box(8, 35, 56, 2, 0xb39d7f)
            // Doric fluted marble columns glowing in warm amber
            for cx in stride(from: 12, through: 58, by: 6) {
                s.box(cx, 16, 4, 17, 0xedd6a6) // column shaft
                s.line(cx + 1, 16, cx + 1, 32, 0xfff5dc) // sunlit column flute highlight
                s.line(cx + 3, 16, cx + 3, 32, 0xb09973) // shaded groove
                s.box(cx - 1, 15, 6, 1, 0xfaf1db) // Doric echinus capital
            }
            // Classical architrave & entablature beam
            s.box(10, 12, 52, 3, 0xedd6a6)
            s.box(10, 11, 52, 1, 0xc7ab75) // triglyph frieze shadow
            // Triangular pediment
            s.polygon([(10, 11), (36, 4), (62, 11)], 0xedd6a6)
            s.polygon([(14, 11), (36, 6), (58, 11)], 0x947c5d) // pediment interior shadow with sculpted relief
            return s
        case "MXP":
            // Milan Duomo Rose Window & Spire (米兰大教堂玫瑰窗): Candoglia pink-white Gothic marble facade, soaring spires, intricate tracery rose window glowing with jewel glass.
            s.gradientV(0, 0, 72, 54, 0x222a38, 0x48586e) // dramatic dusk sky
            // Gothic cathedral marble facade
            s.box(12, 14, 48, 40, 0xded2c6)
            // Flying buttresses & towering marble spires
            for (sx, sh): (Int, Int) in [(10, 24), (20, 34), (52, 34), (62, 24)] {
                s.box(sx, 54 - sh, 3, sh, 0xeddcd0)
                s.polygon([(sx, 54 - sh), (sx + 1, 54 - sh - 8), (sx + 3, 54 - sh)], 0xffffff) // spire tip
            }
            // Central grand Gothic gable
            s.polygon([(18, 14), (36, 2), (54, 14)], 0xded2c6)
            s.polygon([(22, 14), (36, 4), (50, 14)], 0xbaab9e)
            // Grand Rose Window (stained glass with stone tracery spokes)
            s.circle(36, 26, 13, 0x574a43) // stone frame
            s.circle(36, 26, 11, 0x1e438c) // deep sapphire outer ring
            s.circle(36, 26, 8, 0x9e1b29)  // ruby red ring
            s.circle(36, 26, 5, 0xe8a92a)  // golden amber center
            s.circle(36, 26, 2, 0xffffff)  // bright crystal core
            // Stone tracery radiating spokes
            for (dx, dy): (Int, Int) in [(0, 10), (0, -10), (10, 0), (-10, 0), (7, 7), (-7, 7), (7, -7), (-7, -7)] {
                s.line(36, 26, 36 + dx, 26 + dy, 0xded2c6)
            }
            // Lower cathedral portal with Gothic pointed arch
            s.box(30, 42, 12, 12, 0x3d332c)
            s.line(30, 42, 36, 37, 0xbaa99c); s.line(42, 42, 36, 37, 0xbaa99c)
            return s
        case "FRA":
            // Frankfurt Apfelwein (法兰克福苹果酒): Grey stoneware Bembel pitcher with cobalt blue floral patterns beside diamond-ribbed Geripptes glass tumbler with amber cider and apples.
            s.gradientV(0, 0, 72, 34, 0x523d2d, 0x2b1e15) // rustic wooden tavern wall
            s.gradientV(0, 34, 72, 20, 0x7a5332, 0x472f1a) // dark oak wooden table
            s.box(0, 33, 72, 1, 0x96683f) // table edge highlight
            // Traditional grey stoneware Bembel jug
            s.box(14, 16, 18, 20, 0xb8bcc2)
            s.circle(23, 24, 9, 0xb8bcc2) // rounded belly
            s.box(18, 12, 10, 5, 0x9ea2a8) // neck & spout
            s.box(16, 10, 14, 2, 0x7e8287) // glazed rim
            // Bembel cobalt blue floral motif (hand-painted traditional swirl)
            s.circle(23, 24, 4, 0x1d3c78)
            s.box(22, 23, 2, 2, 0x5077bf)
            for (fx, fy): (Int, Int) in [(20, 20), (26, 20), (20, 28), (26, 28)] {
                s.box(fx, fy, 2, 2, 0x1d3c78)
            }
            // Curved ceramic handle on left
            s.line(14, 15, 10, 20, 0x7e8287); s.line(10, 20, 10, 28, 0x7e8287); s.line(10, 28, 14, 32, 0x7e8287)
            // Classic diamond-ribbed "Geripptes" glass tumbler
            s.box(44, 18, 14, 20, 0xd1e8ed) // glass body
            s.box(45, 22, 12, 15, 0xebba34) // golden apple cider
            s.box(45, 20, 12, 2, 0xfcf3c7)  // cider foam head
            // Diamond lozenge cut-glass facets
            for gx in stride(from: 46, through: 56, by: 3) {
                s.line(gx, 22, gx + 1, 36, 0xffffff)
            }
            // Fresh crisp German red-and-green apple on table
            s.circle(36, 38, 5, 0xc72c21); s.box(34, 36, 2, 3, 0x6e9c2c)
            s.line(36, 33, 37, 31, 0x3d2716) // apple stem
            return s
        case "ZRH":
            // Zurich Swiss Pocket Watch (苏黎世精密怀表): Luxury 18K yellow gold open mechanical pocket watch, white porcelain dial, blued hands and exposed ruby jewel balance wheel on velvet.
            s.gradientV(0, 0, 72, 54, 0x0f172a, 0x1e293b) // dark royal blue velvet
            // Top fluted winding crown and chain bow ring
            s.circle(36, 4, 3, 0xba8826); s.circle(36, 4, 1, 0x0f172a)
            s.box(34, 6, 4, 3, 0xedd268) // crown
            // 18K yellow gold circular watch case
            s.circle(36, 30, 21, 0xba8826) // gold bevel
            s.circle(36, 30, 19, 0xedd268) // bright gold ring
            s.circle(36, 30, 17, 0xd4af37)
            // Pristine white enamel dial
            s.circle(36, 30, 15, 0xfaf8f2)
            // Roman numeral hour markers on dial
            for (hx, hy): (Int, Int) in [(36, 17), (47, 23), (49, 30), (47, 37), (36, 43), (25, 37), (23, 30), (25, 23)] {
                s.box(hx, hy, 1, 2, 0x141416)
            }
            // Blued steel Breguet hands pointing to 10:10
            s.line(36, 30, 28, 22, 0x1d4ed8) // hour hand
            s.line(36, 30, 44, 20, 0x1d4ed8) // minute hand
            s.circle(36, 30, 1, 0xedd268)    // central gold pinion
            // Exposed skeleton sub-dial with ruby jewel and brass gears
            s.circle(36, 37, 4, 0x242426)
            s.circle(36, 37, 2, 0xd4a028)    // brass balance wheel
            s.box(36, 37, 1, 1, 0xbe123c)    // synthetic ruby pivot jewel
            return s
        case "VIE":
            // Vienna Golden Hall & Notes (维也纳金色音乐之都): Golden treble clef, sheet music staves, grand piano keys and imperial crimson opera velvet draping.
            s.gradientV(0, 0, 72, 54, 0x4a0a14, 0x1a0206) // imperial crimson velvet
            // Gilded baroque architectural molding at top
            s.box(0, 0, 72, 4, 0xd4af37); s.box(0, 4, 72, 1, 0x8a6d1c)
            for gx in stride(from: 4, through: 68, by: 8) {
                s.circle(gx, 2, 2, 0xffe073)
            }
            // Sheet music manuscript scroll angled across
            s.polygon([(6, 14), (66, 10), (64, 38), (4, 42)], 0xfaf8f0)
            // Five horizontal black music staff lines
            for ly in [18, 21, 24, 27, 30] {
                s.line(10, ly, 60, ly - 3, 0x3d3b38)
            }
            // Gilded ornate Treble Clef (高音谱号)
            s.circle(18, 24, 4, 0xd4af37); s.circle(18, 24, 2, 0xfaf8f0)
            s.line(18, 14, 18, 34, 0xd4af37)
            s.circle(17, 35, 2, 0xd4af37) // bottom loop
            // Musical notes (eighth and sixteenth notes with beamed bars)
            s.circle(28, 22, 2, 0x141416); s.line(30, 22, 30, 15, 0x141416)
            s.circle(38, 20, 2, 0x141416); s.line(40, 20, 40, 13, 0x141416)
            s.line(30, 15, 40, 13, 0x141416) // connecting beam
            s.circle(50, 19, 2, 0x141416); s.line(52, 19, 52, 12, 0x141416)
            // Grand concert piano keyboard at bottom
            s.box(0, 44, 72, 10, 0x111116) // ebony piano lip
            s.box(4, 45, 64, 8, 0xffffff)   // white ivory keys
            for kx in stride(from: 4, through: 68, by: 4) {
                s.line(kx, 45, kx, 53, 0x949494)
            }
            for bx in [6, 10, 18, 22, 26, 34, 38, 46, 50, 54, 62] {
                s.box(bx, 45, 2, 5, 0x0a0a0d) // black keys
            }
            return s
        case "PRG":
            // Prague Astronomical Clock (布拉格天文钟): 1410 Old Town Hall Orloj dial, Gothic stone masonry, blue/terracotta celestial ring, gold zodiac arm and golden sun.
            s.gradientV(0, 0, 72, 54, 0x3b3834, 0x1c1a18) // medieval dark stone wall
            // Gothic pointed stone arch niche
            s.box(10, 6, 52, 44, 0x57524b)
            s.line(10, 12, 36, 2, 0x7d776d); s.line(62, 12, 36, 2, 0x7d776d)
            // Astronomical outer 24-hour ring (Bohemian Gothic numerals)
            s.circle(36, 27, 20, 0x171614)
            s.circle(36, 27, 18, 0xd4af37) // gold chapter ring
            // Day/Night astrolabe dial plate (celestial blue day, terracotta dawn/dusk, black night)
            s.circle(36, 27, 16, 0x1d4e8f) // celestial daylight blue
            s.polygon([(20, 27), (52, 27), (48, 38), (24, 38)], 0x8f3c2c) // dawn/dusk terracotta orange
            s.circle(36, 34, 8, 0x0f172a)  // night black zone
            // Zodiac ecliptic ring (offset circle with golden constellations)
            s.circle(33, 25, 10, 0xd4af37); s.circle(33, 25, 8, 0x1d4e8f)
            for zx in stride(from: 25, through: 41, by: 4) {
                s.box(zx, 25, 1, 1, 0xffe073)
            }
            // Golden Sun hand & Silver Moon hand
            s.line(36, 27, 46, 17, 0xd4af37)
            s.circle(46, 17, 3, 0xffdd54) // golden blazing sun
            s.line(36, 27, 26, 32, 0xd1d5db)
            s.circle(26, 32, 2, 0xffffff) // silver moon
            s.circle(36, 27, 2, 0xd4af37) // central golden pivot
            // Flanking stone statues (Apostles and Vanity/Death)
            s.box(12, 16, 4, 12, 0x8f877b); s.box(56, 16, 4, 12, 0x8f877b)
            return s
        case "BCN":
            // Barcelona Sagrada Família (巴塞罗那圣家堂尖塔): Antoni Gaudí's Nativity Facade soaring towers, honeycomb stone perforations and vibrant ceramic mosaic pinnacles under Catalan sky.
            s.gradientV(0, 0, 72, 54, 0x2b6cb0, 0x7cb9e8) // vibrant Mediterranean blue sky
            // Flanking Nativity towers (4 soaring stone spires)
            for (tx, tw, th): (Int, Int, Int) in [(10, 11, 42), (23, 12, 49), (37, 12, 49), (51, 11, 42)] {
                s.box(tx, 54 - th, tw, th, 0xb8926a) // warm Montjuïc sandstone
                s.line(tx + 2, 54 - th, tx + 2, 53, 0x8a6642) // vertical stone flutes
                s.line(tx + tw - 3, 54 - th, tx + tw - 3, 53, 0x8a6642)
                // Distinctive honeycomb lancet window perforations
                for wy in stride(from: 54 - th + 10, through: 48, by: 6) {
                    s.box(tx + 4, wy, tw - 8, 3, 0x2e1e12)
                }
                // Gaudí's Trencadís mosaic pinnacles (colorful Venetian glass & ceramic spheres)
                let py = 54 - th - 7
                s.polygon([(tx + 1, 54 - th), (tx + tw / 2, py), (tx + tw - 1, 54 - th)], 0xd97736)
                s.circle(tx + tw / 2, py + 1, 3, 0xd93838) // red ceramic sphere
                s.circle(tx + tw / 2 - 2, py + 3, 2, 0xf0c738) // yellow mosaic
                s.circle(tx + tw / 2 + 2, py + 3, 2, 0x2da862) // green mosaic
                s.box(tx + tw / 2, py - 3, 1, 3, 0xffffff)   // white stone cross finial
            }
            // Connecting Gothic bridge galleries
            s.box(21, 28, 4, 4, 0xb8926a); s.box(35, 24, 4, 4, 0xb8926a); s.box(49, 28, 4, 4, 0xb8926a)
            return s
        case "HEL":
            // Helsinki Finnish Sauna (赫尔辛基桑拿勺与木桶): Warm Finnish pine log walls, coopered pine Kiulu bucket with curved wooden ladle, and hot basalt stones rising steam.
            s.gradientV(0, 0, 72, 32, 0x78532f, 0x54391e) // horizontal sauna pine timber planks
            for ly in stride(from: 6, through: 30, by: 6) {
                s.line(0, ly, 72, ly, 0x3d2712) // log seams
            }
            s.gradientV(0, 32, 72, 22, 0x9c7247, 0x694827) // wooden sauna bench
            // Traditional coopered pine bucket (Kiulu)
            s.box(12, 24, 22, 18, 0xd6aa76) // pine staves
            for sy in [28, 38] {
                s.box(12, sy, 22, 2, 0x3b2413) // dark birch bark binding hoops
            }
            for sx in stride(from: 14, through: 32, by: 4) {
                s.line(sx, 24, sx, 41, 0xba8c59) // vertical wood stave grooves
            }
            s.box(10, 20, 3, 12, 0xd6aa76) // raised bucket ear handle
            // Curved Finnish pine ladle (Kippo) resting inside
            s.line(22, 26, 36, 12, 0xedd6b4) // long wooden handle
            s.circle(38, 11, 4, 0xedd6b4)   // carved wooden scoop
            s.circle(38, 11, 2, 0x8a623a)
            // Hot basalt rocks (Kiuas) in stainless steel basket
            s.box(46, 26, 22, 18, 0x474c54) // stove metal grate
            for rx in stride(from: 48, through: 64, by: 5) {
                s.circle(rx, 26, 3, 0x2b2d30) // rounded dark volcanic peridotite stones
            }
            s.box(48, 38, 18, 2, 0xd9431e) // glowing red electric heating elements below
            // Rising löyly steam clouds
            for (cx, cy): (Int, Int) in [(52, 18), (58, 13), (50, 8), (62, 7), (56, 3)] {
                s.circle(cx, cy, 3, 0xf0edf2)
            }
            return s
        case "OSL":
            // Oslo Viking Longship (奥斯陆维京船): Oseberg oak clinker-built longship, magnificent spiral serpent prow, colourful wooden shields, sailing cold fjord waters under Nordic sky.
            s.gradientV(0, 0, 72, 34, 0x546b82, 0x9eb1c2) // cold stormy Nordic sky
            s.gradientV(0, 34, 72, 20, 0x1b2b38, 0x0d1720) // deep Oslofjord waters
            for (wx, wy, ww): (Int, Int, Int) in [(4, 38, 16), (28, 44, 22), (54, 40, 14), (16, 50, 26)] {
                s.box(wx, wy, ww, 1, 0x4d687d) // fjord wave crests
            }
            // Clinker-built dark oak hull
            s.polygon([(6, 28), (66, 28), (58, 38), (14, 38)], 0x3b281c)
            s.line(8, 31, 64, 31, 0x21140c) // overlapping oak strake planks
            s.line(11, 34, 61, 34, 0x21140c)
            // Magnificent high carved serpent prow (Drakkar spiral head)
            s.line(64, 28, 69, 14, 0x3b281c); s.line(65, 28, 70, 14, 0x543c2d)
            s.circle(68, 12, 3, 0x543c2d); s.circle(68, 12, 1, 0x1b2b38) // spiral carving
            // Row of colorful Viking round shields along the gunwale
            for (sx, sc): (Int, UInt32) in [(16, 0xb53526), (23, 0xdeb847), (30, 0xb53526), (37, 0xdeb847), (44, 0xb53526), (51, 0xdeb847)] {
                s.circle(sx, 28, 4, sc)
                s.circle(sx, 28, 1, 0xd1d5db) // iron shield boss
            }
            // Wooden oars dipping into the water
            for ox in stride(from: 18, through: 54, by: 7) {
                s.line(ox, 34, ox - 4, 42, 0x8a6b47)
            }
            // Pine mast and striped wool sail
            s.line(34, 4, 34, 28, 0x543c2d)
            s.polygon([(22, 8), (46, 8), (44, 22), (24, 22)], 0xd95738)
            s.line(34, 8, 34, 22, 0xf5eedc) // sail stripe
            return s
        case "DUB":
            // Dublin Irish Shamrock (都柏林三叶草): Close-up photographic emerald green 3-leaf shamrock with heart-shaped leaves, dew drops and lush moss background.
            s.gradientV(0, 0, 72, 54, 0x123316, 0x25522b) // deep lush Irish moss garden
            // Moss texture specks
            for (mx, my): (Int, Int) in [(8, 12), (18, 42), (58, 14), (64, 38), (12, 28), (52, 46)] {
                s.circle(mx, my, 2, 0x3d7a44)
            }
            // Slender curved shamrock stem
            s.line(36, 30, 36, 48, 0x47a858)
            s.line(37, 30, 39, 48, 0x247a33)
            // Left heart-shaped leaflet (two overlapping circles + stem wedge)
            s.circle(26, 22, 7, 0x2bb849)
            s.circle(26, 29, 7, 0x2bb849)
            s.polygon([(26, 22), (26, 29), (35, 26)], 0x2bb849)
            s.line(22, 26, 35, 26, 0x6eeb88) // central leaflet vein
            // Right heart-shaped leaflet
            s.circle(46, 22, 7, 0x2bb849)
            s.circle(46, 29, 7, 0x2bb849)
            s.polygon([(46, 22), (46, 29), (37, 26)], 0x2bb849)
            s.line(50, 26, 37, 26, 0x6eeb88)
            // Top central heart-shaped leaflet
            s.circle(32, 17, 7, 0x2bb849)
            s.circle(40, 17, 7, 0x2bb849)
            s.polygon([(32, 17), (40, 17), (36, 26)], 0x2bb849)
            s.line(36, 12, 36, 26, 0x6eeb88)
            // Glistening morning dew drops on leaves
            s.circle(28, 20, 2, 0xffffff); s.circle(44, 25, 2, 0xffffff); s.circle(35, 14, 1, 0xffffff)
            return s
        case "NBO":
            // Nairobi Acacia Savanna Sunset (内罗毕金合欢树): Iconic flat-topped umbrella acacia tree silhouetted against brilliant flaming African dusk with walking giraffes.
            s.gradientV(0, 0, 72, 38, 0x3b1028, 0xf78828) // fiery African sunset (purple to burning gold)
            s.box(0, 24, 72, 14, 0xf5a438)
            // Giant glowing orange sun on the horizon
            s.circle(20, 28, 10, 0xffe885); s.circle(20, 28, 8, 0xffffff)
            // Flat Maasai Mara grassland savannah silhouette
            s.box(0, 38, 72, 16, 0x140c06)
            // Classic Umbrella Acacia tree silhouette
            s.polygon([(46, 38), (48, 38), (48, 22), (46, 24)], 0x1a0f08) // main trunk
            s.line(47, 26, 36, 18, 0x1a0f08) // left branch fork
            s.line(47, 24, 58, 17, 0x1a0f08) // right branch fork
            // Flat-topped spreading acacia foliage canopy
            s.box(30, 16, 34, 3, 0x140c06)
            s.box(34, 14, 26, 2, 0x140c06)
            s.box(28, 17, 38, 2, 0x140c06)
            // Distant giraffe silhouette strolling across savannah
            s.line(12, 38, 12, 33, 0x1a0f08); s.line(15, 38, 15, 33, 0x1a0f08) // legs
            s.box(11, 31, 6, 3, 0x1a0f08) // body
            s.line(16, 31, 18, 22, 0x1a0f08) // long neck
            s.box(18, 21, 2, 2, 0x1a0f08)  // head & ossicones
            return s
        case "CPT":
            // Cape Town Table Mountain (开普敦桌山): Monumental 1000m flat sandstone massif with the famous fluffy white "tablecloth" cloud cascading over cliffs into Atlantic ocean.
            s.gradientV(0, 0, 72, 24, 0x3d74a6, 0x90c2e3) // clear South African blue sky
            // Table Mountain sandstone massif
            s.polygon([(4, 36), (16, 18), (56, 18), (68, 36)], 0x695e55) // cliffs
            for cx in stride(from: 18, through: 54, by: 4) {
                s.line(cx, 18, cx, 36, 0x4a413a) // sheer vertical couloirs and crevices
            }
            // Green fynbos lower mountain slopes
            s.polygon([(0, 36), (72, 36), (72, 44), (0, 44)], 0x3a5433)
            // Atlantic Ocean deep blue bay
            s.gradientV(0, 44, 72, 10, 0x1e496e, 0x10283d)
            for (wx, wy, ww): (Int, Int, Int) in [(6, 46, 16), (34, 49, 24), (54, 47, 12)] {
                s.box(wx, wy, ww, 1, 0x6aa3c9) // waves
            }
            // Famous white "Tablecloth" cloud layer cascading over the flat summit
            s.box(14, 15, 44, 4, 0xffffff)
            s.circle(20, 15, 3, 0xffffff); s.circle(32, 14, 4, 0xffffff); s.circle(44, 14, 4, 0xffffff); s.circle(54, 15, 3, 0xffffff)
            // Cascading mist waterfall down the cliff face
            for (mx, my, mh): (Int, Int, Int) in [(24, 18, 5), (36, 18, 7), (46, 18, 6)] {
                s.box(mx, my, 3, mh, 0xf0f5fa)
            }
            return s
        case "AKL":
            // Auckland New Zealand Silver Fern (奥克兰银蕨): Native unfurling spiral Koru shoot and lush green frond displaying its iconic silvery-white underside.
            s.gradientV(0, 0, 72, 54, 0x0f2413, 0x1b3b20) // dense native rainforest understory
            // Sacred Maori Koru (unfurling young fern spiral)
            s.line(16, 50, 16, 26, 0x4fa840) // stem
            s.circle(20, 22, 6, 0x4fa840); s.circle(20, 22, 3, 0x0f2413)
            s.circle(18, 22, 2, 0x76db65) // spiral heart
            // Main Silver Fern frond angling across diagonally
            s.line(12, 46, 64, 10, 0x3b8535) // rachis central stalk
            // Pinnae leaflets along the frond
            for (fx, fy, fl): (Int, Int, Int) in [(20, 40, 8), (28, 34, 10), (36, 28, 11), (44, 22, 10), (52, 16, 8), (58, 12, 6)] {
                // Top deep green leaflets
                s.line(fx, fy, fx - fl / 2, fy - fl, 0x266927)
                // Bottom leaflets flipped showing brilliant silvery-white underside (银蕨银白色反面)
                s.line(fx, fy, fx + fl / 2, fy + fl, 0xebf2ed)
                s.line(fx + 1, fy, fx + fl / 2 + 1, fy + fl, 0xd0ded3)
            }
            // Ambient dewdrops
            s.circle(48, 12, 1, 0xffffff); s.circle(24, 20, 1, 0xffffff)
            return s
        case "NAN":
            // Nadi Fijian Tanoa Kava Bowl (斐济卡瓦碗): Carved dark native Vesi hardwood 4-legged shallow bowl filled with earthy kava, with coconut shell Bilo cup and white frangipani.
            s.gradientV(0, 0, 72, 54, 0xb89d6e, 0x8a7046) // woven coconut palm mat (magimagi)
            // Mat woven diamond texture
            for mx in stride(from: 4, through: 68, by: 8) {
                s.line(mx, 0, mx + 8, 54, 0xa18456)
            }
            // Traditional 4-legged Tanoa bowl (vesi hardwood)
            s.box(16, 42, 4, 8, 0x2e1a0e); s.box(52, 42, 4, 8, 0x2e1a0e) // legs
            s.polygon([(10, 24), (62, 24), (54, 42), (18, 42)], 0x422614) // bowl outer profile
            s.polygon([(14, 24), (58, 24), (52, 38), (20, 38)], 0x826950) // earthy kava liquid
            s.circle(36, 24, 22, 0x54331d); s.circle(36, 24, 20, 0x8a7259) // bowl lip
            // Coconut shell Bilo cup floating in kava
            s.circle(44, 28, 5, 0x2e1a0e); s.circle(44, 28, 4, 0x755d47)
            // Fresh white and golden Frangipani / Plumeria blossom (五瓣鸡蛋花)
            for (px, py): (Int, Int) in [(24, 22), (28, 19), (28, 25), (21, 26), (20, 20)] {
                s.circle(px, py, 3, 0xffffff)
            }
            s.circle(24, 22, 2, 0xfad02c) // yellow fragrant center
            return s
        case "YYZ":
            // Toronto CN Tower & Lake Ontario (多伦多CN电视塔): Sleek 553m concrete spire with revolving SkyPod observation pod, glowing red needle beacon and Lake Ontario sunset.
            s.gradientV(0, 0, 72, 34, 0x26496b, 0xdb7d5a) // dusky sunset sky
            s.gradientV(0, 34, 72, 20, 0x162c40, 0x0c1924) // Lake Ontario water
            for (wx, wy, ww): (Int, Int, Int) in [(4, 38, 14), (26, 44, 20), (52, 40, 16), (14, 49, 28)] {
                s.box(wx, wy, ww, 1, 0x6e96b8) // water reflections
            }
            // Toronto downtown waterfront skyline silhouettes
            for (bx, by, bw, bh): (Int, Int, Int, Int) in [(6, 22, 8, 12), (16, 20, 7, 14), (46, 21, 9, 13), (57, 24, 8, 10)] {
                s.box(bx, by, bw, bh, 0x213342)
                s.box(bx + 2, by + 3, 1, bh - 5, 0xf0dfa8) // window light slivers
            }
            // CN Tower soaring needle spire
            s.box(35, 2, 2, 32, 0xd4d8de) // slender tower column
            s.line(36, 1, 36, 6, 0xffffff)  // top antenna needle
            s.box(35, 1, 2, 1, 0xef4444)   // red flashing aircraft warning beacon
            // SkyPod main observation sphere & revolving 360 restaurant
            s.box(30, 16, 12, 5, 0x9ca3af) // 7-storey main pod
            s.box(32, 18, 8, 2, 0x1e293b)  // observation glass band
            s.box(33, 11, 6, 3, 0xb0b7c2)  // upper Space Deck
            // Flared tripod base meeting the ground
            s.line(35, 28, 30, 34, 0xd4d8de); s.line(36, 28, 41, 34, 0xd4d8de)
            return s
        case "MEX":
            // Mexico Street Tacos al Pastor (墨西哥街头玉米饼): Warm toasted corn tortillas, spit-roasted pastor pork, diced white onion, cilantro, grilled pineapple, lime wedge and molcajete salsa roja.
            s.gradientV(0, 0, 72, 34, 0x8f3c2c, 0x541e15) // rustic Mexican terracotta wall
            s.gradientV(0, 34, 72, 20, 0xb85b40, 0x783422) // ceramic tabletop
            s.box(0, 33, 72, 1, 0xd47559)
            // Two overlapping warm yellow corn tortillas
            s.circle(28, 29, 13, 0xedd074); s.circle(28, 29, 11, 0xebd98e)
            s.circle(46, 28, 13, 0xedd074); s.circle(46, 28, 11, 0xebd98e)
            // Charred grill spots on tortillas
            for (gx, gy): (Int, Int) in [(20, 24), (24, 36), (54, 23), (40, 35)] {
                s.box(gx, gy, 2, 1, 0x9e752b)
            }
            // Succulent roasted al pastor pork chunks (marinated in achiote)
            for (px, py): (Int, Int) in [(25, 26), (28, 30), (32, 27), (43, 25), (48, 29), (50, 24)] {
                s.circle(px, py, 3, 0xba3220)
                s.box(px, py, 2, 2, 0x821c0f) // crispy charred edges
            }
            // Diced sweet white onions & fresh green cilantro
            for (ox, oy): (Int, Int) in [(23, 28), (30, 25), (46, 27), (51, 31)] {
                s.box(ox, oy, 2, 2, 0xffffff)
            }
            for (cx, cy): (Int, Int) in [(26, 32), (33, 30), (44, 30), (48, 23)] {
                s.box(cx, cy, 2, 2, 0x2b8036)
            }
            // Juicy caramelized pineapple tidbit
            s.box(29, 23, 3, 3, 0xf5b827)
            // Fresh cut Mexican green lime half
            s.circle(12, 38, 6, 0x6ab82e); s.circle(12, 38, 4, 0x9de060)
            s.circle(12, 38, 1, 0xffffff)
            // Volcanic stone Molcajete bowl with roasted chili salsa
            s.circle(60, 38, 7, 0x1f1f21)
            s.circle(60, 37, 5, 0x9c1313) // salsa roja
            s.box(59, 36, 2, 2, 0x3d0707)
            return s
        case "CUN":
            // Cancun Chichen Itza El Castillo (坎昆玛雅金字塔阶梯): Monumental 9-terrace stepped limestone pyramid rising above Yucatan jungle under turquoise Caribbean sky.
            s.gradientV(0, 0, 72, 36, 0x3891b8, 0x8bd4eb) // clear Caribbean cyan sky
            // Yucatan tropical jungle canopy background
            s.box(0, 36, 72, 18, 0x1f4724)
            for jx in stride(from: 2, through: 70, by: 6) {
                s.circle(jx, 36, 4, 0x2e6635)
            }
            // Stepped Pyramid 9 terraces (El Castillo)
            for tier in 0..<8 {
                let tw = 58 - tier * 6
                let ty = 36 - tier * 3
                s.box(36 - tw / 2, ty, tw, 3, 0xd9cfb8) // sunlit limestone
                s.line(36 - tw / 2, ty + 2, 36 + tw / 2, ty + 2, 0x9c8f74) // terrace shadow line
            }
            // Central monumental stairway flanked by balustrades
            s.polygon([(32, 38), (40, 38), (38, 12), (34, 12)], 0xc4b79b)
            for sy in stride(from: 14, through: 36, by: 3) {
                s.line(33, sy, 39, sy, 0x786e58) // stone steps
            }
            // Equinox Serpent undulating shadow along stairway balustrade
            for (sx, sy): (Int, Int) in [(32, 34), (33, 28), (34, 22), (35, 16)] {
                s.circle(sx, sy, 2, 0x473f32)
            }
            // Upper Temple Sanctuary at the pyramid apex
            s.box(31, 7, 10, 6, 0xd9cfb8)
            s.box(33, 9, 6, 4, 0x2b251d) // temple portal
            s.box(30, 6, 12, 1, 0xede6d4) // temple roof cornice
            return s
        case "GRU":
            // Sao Paulo Samba Surdo Drum (圣保罗桑巴鼓): Authentic Brazilian carnival bass drum with green & gold shell, goatskin head, chrome tension lugs and wooden mallet on party confetti.
            s.gradientV(0, 0, 72, 54, 0x1c1729, 0x321a42) // festive Carnival night
            // Carnival party confetti specks
            for (cx, cy, cc): (Int, Int, UInt32) in [(8, 10, 0x22d3ee), (18, 48, 0xfacc15), (60, 12, 0xf43f5e), (64, 42, 0x4ade80), (12, 30, 0xa855f7), (56, 26, 0xf97316)] {
                s.circle(cx, cy, 1, cc)
            }
            // Surdo cylindrical drum body (green & gold Brazilian colors)
            s.box(16, 18, 40, 24, 0x197035) // forest green metal shell
            s.box(16, 27, 40, 6, 0xebb823)  // golden central band
            // Chrome tension rods & tuning brackets along the shell
            for rx in [19, 27, 36, 45, 52] {
                s.line(rx, 18, rx, 41, 0xd9dee3)
                s.box(rx - 1, 28, 3, 3, 0xffffff) // chrome bracket
            }
            // Upper goatskin drumhead & chrome rim
            s.box(14, 16, 44, 3, 0xd9dee3) // top chrome hoop
            s.circle(36, 17, 21, 0xd9dee3)
            s.circle(36, 17, 19, 0xf5f0e1) // white natural skin head
            // Brazilian green-and-yellow festive ribbon draped across
            s.line(14, 38, 26, 48, 0x197035); s.line(15, 38, 27, 48, 0xebb823)
            // Wooden drum beater mallet with padded red felt head
            s.line(48, 8, 36, 22, 0xa67444)  // wooden handle
            s.circle(36, 22, 4, 0xc92828)     // padded red mallet head
            s.circle(36, 22, 2, 0xe84a4a)
            // Bottom chrome rim & rubber feet
            s.box(14, 41, 44, 3, 0xd9dee3)
            return s
        case "GIG":
            // Rio de Janeiro Sugarloaf Mountain (里约面包山与缆车): Iconic granite dome rising from Guanabara Bay, suspended Bondinho cable car, Atlantic rainforest and golden dusk.
            s.gradientV(0, 0, 72, 32, 0x3a6b94, 0xf79854) // golden hour sunset glow
            s.gradientV(0, 32, 72, 22, 0x193b59, 0x0f2336) // Guanabara Bay deep water
            for (wx, wy, ww): (Int, Int, Int) in [(4, 36, 16), (28, 42, 22), (54, 38, 14), (12, 48, 28)] {
                s.box(wx, wy, ww, 1, 0xeb9154) // sunset reflection ripples
            }
            // Sugarloaf Mountain (Pão de Açúcar) massive monolithic granite dome
            s.polygon([(14, 32), (22, 10), (32, 7), (44, 12), (54, 32)], 0x524841) // granite dome
            s.polygon([(26, 9), (34, 7), (44, 12), (54, 32), (36, 32)], 0x3d3530) // shaded side
            for fx in [26, 34, 42] {
                s.line(fx, 12, fx + 2, 30, 0x2e2724) // vertical rock crevices
            }
            // Lush Atlantic rainforest greenery clinging to the slopes
            s.polygon([(10, 32), (18, 24), (26, 32)], 0x244222)
            s.polygon([(46, 32), (56, 22), (68, 32)], 0x244222)
            // Aerial cable car (Bondinho) steel cable wire
            s.line(0, 24, 72, 12, 0xd1d5db)
            // Red Bondinho cable car suspended in mid-air
            s.box(26, 17, 7, 5, 0xcc2929) // red car body
            s.box(27, 18, 5, 2, 0xbae6fd) // panoramic glass window
            s.line(29, 15, 29, 17, 0x475569) // suspension hanger
            return s
        case "BOG":
            // Bogota Colombian Emerald (波哥大祖母绿): Faceted step-cut Muzo emerald gemstone glowing with intense crystal fire on dark matrix rock with golden pyrite flecks.
            s.gradientV(0, 0, 72, 54, 0x14171c, 0x252a33) // dark mineral rock matrix
            // Natural matrix stone texture & golden pyrite crystals (愚人金黄铁矿)
            for (px, py): (Int, Int) in [(10, 16), (20, 44), (58, 12), (62, 40), (14, 34), (52, 46)] {
                s.box(px, py, 2, 2, 0xd1a238) // sparkling gold pyrite crystals
            }
            // Step-cut rectangular Muzo emerald gemstone
            s.box(22, 14, 28, 26, 0x0a5c27) // outer bevel facet
            s.box(25, 17, 22, 20, 0x0f8a3c) // main emerald body
            // Emerald cut geometric facet step lines
            s.polygon([(22, 14), (25, 17), (47, 17), (50, 14)], 0x22c55e) // sunlit top bevel facet
            s.polygon([(22, 14), (25, 17), (25, 37), (22, 40)], 0x16a34a) // left side facet
            s.polygon([(50, 14), (47, 17), (47, 37), (50, 40)], 0x054019) // deep shadow facet
            s.polygon([(22, 40), (25, 37), (47, 37), (50, 40)], 0x032b11) // bottom facet
            // Flat central table facet (table of the emerald)
            s.box(28, 20, 16, 14, 0x15803d)
            // Internal crystalline light reflections & glow (祖母绿内部火彩)
            s.line(29, 21, 35, 27, 0x86efac); s.box(30, 22, 3, 2, 0xffffff) // specular brilliance
            s.box(38, 28, 4, 3, 0x4ade80)
            return s
        case "CTS":
            // Sapporo Yuki-Akari Snow Lantern (札幌雪灯): Hand-carved translucent snow dome lantern with glowing amber candle flame inside, snowy pine boughs and winter dusk.
            s.gradientV(0, 0, 72, 32, 0x1e2c40, 0x3d546e) // cold Hokkaido winter twilight
            // Snow-covered ground with blue dusk shadows
            s.gradientV(0, 32, 72, 22, 0xc7d6e3, 0xa3b8c9)
            // Fresh puffy snowdrifts
            s.polygon([(0, 38), (24, 34), (48, 36), (72, 33), (72, 54), (0, 54)], 0xe6eef5)
            // Translucent hand-sculpted snow lantern dome (雪灯笼)
            s.circle(36, 32, 14, 0xf0f7fa)
            s.circle(36, 32, 12, 0xfef08a) // warm candle glow permeating translucent snow
            // Hollow lantern cave opening
            s.box(30, 28, 12, 10, 0x451a03) // dark interior
            s.circle(36, 28, 6, 0x451a03)
            // Glowing candle flame
            s.circle(36, 31, 4, 0xf59e0b) // warm orange flame halo
            s.circle(36, 31, 2, 0xffedd5) // brilliant white candle flame core
            s.box(35, 34, 2, 3, 0xffffff)   // white wax candle pillar
            // Snow-dusted evergreen pine branch in foreground
            s.line(4, 18, 22, 26, 0x1b4324)
            for px in stride(from: 6, through: 20, by: 3) {
                s.line(px, 20, px - 2, 25, 0x2d6a3b)
                s.box(px - 1, 19, 2, 1, 0xffffff) // snow on needles
            }
            // Falling crystalline snowflakes in the dusk air
            for (sx, sy): (Int, Int) in [(12, 8), (28, 14), (54, 10), (64, 22), (46, 6)] {
                s.box(sx, sy, 1, 1, 0xffffff)
            }
            return s
        case "HGH":
            // Hangzhou West Lake Longjing Tea (杭州西湖龙井茶): Tall clear glass tumbler, pale jade green infusion with tender "two leaves and a bud" tea shoots floating and dancing, misty lake willow background.
            s.gradientV(0, 0, 72, 54, 0xb8cbc0, 0xdde6df) // misty West Lake spring morning
            // Silhouette of weeping willow branches in the morning mist
            s.line(64, 0, 58, 24, 0x5d7865); s.line(58, 6, 52, 28, 0x5d7865)
            for wy in stride(from: 6, through: 24, by: 4) {
                s.line(58, wy, 56, wy + 3, 0x6e8a76)
            }
            // Tall cylindrical clear glass tumbler
            s.box(22, 10, 28, 38, 0xedf5f0) // glass body
            s.box(24, 14, 24, 32, 0xbfe3b8) // pale jade-green Longjing tea liquor
            s.box(24, 26, 24, 20, 0xa3d499) // deeper golden-green liquor depth
            // Glass tumbler rim and wall reflections
            s.box(22, 10, 28, 2, 0xffffff)
            s.line(23, 12, 23, 46, 0xffffff)  // left highlight line
            s.line(48, 12, 48, 46, 0xd0e0d6)  // right shadow line
            s.box(24, 46, 24, 3, 0xd4e6da)  // heavy glass base
            // Tender Longjing flat tea shoots dancing vertically (一芽二叶，旗枪挺立)
            for (tx, ty): (Int, Int) in [(28, 22), (36, 18), (42, 25), (32, 34), (39, 36), (44, 40)] {
                s.line(tx, ty, tx, ty + 6, 0x3d702b) // tea shoot stem
                s.line(tx, ty, tx - 1, ty + 4, 0x5ba840) // unfolded leaf 1
                s.line(tx, ty, tx + 1, ty + 4, 0x5ba840) // unfolded leaf 2
            }
            // Rising micro-bubbles in hot spring water
            for (bx, by): (Int, Int) in [(26, 20), (34, 28), (40, 32), (37, 42)] {
                s.box(bx, by, 1, 1, 0xffffff)
            }
            return s
        case "WUH":
            // Wuhan Hot Dry Noodles (武汉热干面): Blue-and-white porcelain bowl filled with yellow alkaline noodles coated in rich roasted sesame paste, spicy chili oil, sour cowpeas and pickled radish.
            s.gradientV(0, 0, 72, 34, 0x6e2418, 0x3b100a) // traditional red lacquered Chinese dining table
            s.gradientV(0, 34, 72, 20, 0x8a3222, 0x4a180f)
            s.box(0, 33, 72, 1, 0xab4532)
            // Porcelain bowl (blue and white motif)
            s.polygon([(14, 26), (58, 26), (50, 44), (22, 44)], 0x1d4ed8) // cobalt blue rim
            s.polygon([(16, 26), (56, 26), (48, 42), (24, 42)], 0xffffff) // porcelain white bowl body
            s.box(28, 44, 16, 3, 0x1d4ed8) // bowl foot ring
            // Chinese blue cloud & dragon motifs on bowl exterior
            s.circle(30, 35, 3, 0x1d4ed8); s.circle(42, 35, 3, 0x1d4ed8)
            // Steaming yellow alkaline noodles (热干面圆面条)
            s.circle(36, 26, 18, 0xf0c054)
            for ny in stride(from: 20, through: 32, by: 3) {
                s.line(20, ny, 52, ny, 0xcca03d)
            }
            // Thick roasted brown sesame paste coating (香浓芝麻酱)
            s.circle(36, 24, 12, 0x87532a)
            s.box(30, 22, 12, 5, 0x6b3f1e)
            // Crimson chili oil drizzle (香辣红油)
            s.line(24, 25, 38, 26, 0xc72c1c); s.line(34, 27, 48, 25, 0xc72c1c)
            // Pickled sour cowpeas & yellow radish cubes (酸豆角与辣萝卜丁)
            for (px, py): (Int, Int) in [(28, 22), (36, 20), (44, 24), (32, 26)] {
                s.box(px, py, 2, 2, 0x697833) // green sour cowpeas
            }
            for (rx, ry): (Int, Int) in [(26, 25), (40, 23), (35, 24), (45, 21)] {
                s.box(rx, ry, 2, 2, 0xdb9323) // yellow crunchy radish cubes
            }
            // Fresh chopped scallions (葱花)
            for (sx, sy): (Int, Int) in [(30, 20), (38, 22), (42, 26)] {
                s.box(sx, sy, 2, 1, 0x389e3a)
            }
            // Pair of red lacquer chopsticks resting across bowl
            s.line(12, 22, 56, 18, 0x8f1919)
            return s
        case "TAO":
            // Qingdao Shell Carving (青岛贝雕): Exquisite mother-of-pearl iridescent seashell carving of coastal pavilion and crashing waves inlaid on dark ebony lacquer screen.
            s.gradientV(0, 0, 72, 54, 0x1c1714, 0x2e241f) // polished ebony lacquer screen
            // Carved rosewood screen frame with gold trim
            s.box(6, 4, 60, 46, 0x422d22)
            s.box(8, 6, 56, 42, 0xd4af37) // gold border line
            s.box(10, 8, 52, 38, 0x14100e) // deep black lacquer center panel
            // Mother-of-pearl coastal pavilion (螺钿贝雕楼阁)
            s.box(28, 24, 16, 12, 0xf7f5eb) // iridescent white conch shell walls
            s.polygon([(24, 24), (36, 16), (48, 24)], 0xf2bfcb) // pink-hued mother-of-pearl roof
            s.line(22, 24, 26, 22, 0xd4af37); s.line(50, 24, 46, 22, 0xd4af37) // flying upturned eaves
            s.box(33, 28, 6, 8, 0x14100e) // pavilion door
            // Abalone shell breaking ocean waves (鲍贝蓝绿海浪)
            s.polygon([(10, 36), (28, 30), (44, 34), (62, 32), (62, 46), (10, 46)], 0x429988) // blue-green abalone nacre
            // Iridescent white foam crests along waves
            for (wx, wy): (Int, Int) in [(14, 35), (28, 29), (44, 33), (56, 31)] {
                s.circle(wx, wy, 2, 0xffffff)
                s.line(wx, wy + 2, wx + 6, wy + 2, 0xbae6fd)
            }
            // Conch shell flying seagulls in sky
            s.line(18, 14, 20, 16, 0xf7f5eb); s.line(20, 16, 22, 14, 0xf7f5eb)
            s.line(48, 12, 50, 14, 0xf7f5eb); s.line(50, 14, 52, 12, 0xf7f5eb)
            return s
        case "ICN":
            // Incheon Hanok Taegeuk Fan (首尔仁川韩屋扇): Mulberry Hanji paper folding fan with tri-color Sam-Taegeuk swirling medallion (red, blue, yellow), bamboo ribs and Hanok tile eaves.
            s.gradientV(0, 0, 72, 34, 0xb8c9d4, 0xdce6eb) // clear Korean autumn sky
            // Hanok tiled roof eaves (기와 처마)
            s.box(0, 8, 72, 4, 0x333b47); s.line(0, 8, 72, 8, 0x1f242c)
            s.line(0, 12, 72, 12, 0x47515e) // concave roof tile curves
            s.gradientV(0, 34, 72, 20, 0x8a6e54, 0x5c4533) // wooden courtyard deck
            // Folding fan Hanji paper spread
            s.polygon([(36, 42), (8, 18), (20, 10), (36, 8), (52, 10), (64, 18)], 0xf7f5ee)
            s.polygon([(36, 42), (12, 21), (22, 14), (36, 12), (50, 14), (60, 21)], 0xede8d8)
            // Radiating split bamboo fan ribs
            for bx in [16, 24, 32, 40, 48, 56] {
                s.line(36, 42, bx, 12, 0xc4a478)
            }
            // Traditional Sam-Taegeuk tri-color swirling medallion (三太极纹)
            s.circle(36, 22, 8, 0xcc2929) // red section (Heaven)
            s.polygon([(36, 22), (44, 22), (42, 30), (36, 30)], 0x1d4ed8) // blue section (Earth)
            s.circle(33, 22, 4, 0xfacc15) // yellow section (Humanity)
            s.circle(36, 22, 2, 0xcc2929)
            // Carved bamboo handle & red silk Norigae tassel knot
            s.box(34, 40, 4, 6, 0x543622)
            s.line(36, 46, 36, 53, 0xcc2929); s.circle(36, 47, 2, 0xcc2929)
            return s
        case "LHR":
            // London Big Ben & Elizabeth Tower (伦敦大本钟): Illuminated Gothic clock face glowing at twilight, neo-Gothic stone tracery, spire, Westminster Palace and Thames reflection.
            s.gradientV(0, 0, 72, 38, 0x1e2736, 0x3b4d66) // London twilight sky
            s.gradientV(0, 38, 72, 16, 0x141b24, 0x0a0e14) // River Thames water
            for (wx, wy, ww): (Int, Int, Int) in [(8, 42, 18), (28, 47, 26), (54, 44, 14)] {
                s.box(wx, wy, ww, 1, 0xdbb058) // golden clock tower reflection
            }
            // Elizabeth Tower main stone shaft
            s.box(26, 16, 20, 24, 0xbfa073) // golden limestone
            for px in [28, 32, 40, 44] {
                s.line(px, 16, px, 39, 0x8c6f47) // vertical Gothic buttress grooves
            }
            // Illuminated Big Ben clock face (opal glass dial glowing)
            s.circle(36, 25, 7, 0x1f242b) // black cast iron outer ring
            s.circle(36, 25, 6, 0xfef3c7) // warm glowing opal glass face
            s.circle(36, 25, 5, 0xfffbeb)
            // Clock hands pointing to 10:10
            s.line(36, 25, 33, 21, 0x111827) // hour hand
            s.line(36, 25, 40, 21, 0x111827) // minute hand
            s.circle(36, 25, 1, 0x111827)
            // Belfry stone arcade below roof
            s.box(28, 12, 16, 4, 0x8c6f47)
            for bx in [30, 34, 38, 42] {
                s.box(bx, 13, 2, 3, 0x1e242c) // belfry louver openings
            }
            // Soaring pyramidal belfry spire
            s.polygon([(26, 12), (36, 2), (46, 12)], 0x3a4b57) // slate iron roof
            s.line(36, 0, 36, 3, 0xfacc15) // gilded cross & lantern spire
            // Westminster Palace lower roofline
            s.box(10, 30, 16, 10, 0x5a6575); s.box(46, 30, 18, 10, 0x5a6575)
            return s
        case "SHE":
            // Shenyang Mukden Palace Dazheng Hall (沈阳故宫大政殿): Octagonal imperial hall, yellow glazed tile pyramid roof with flying eaves, vermilion columns coiled with golden dragons.
            s.gradientV(0, 0, 72, 32, 0x3a6b94, 0x85b5d9) // clear northern sky
            // White stone octagonal plinth base
            s.box(12, 36, 48, 6, 0xe5e7eb)
            s.box(10, 40, 52, 4, 0xd1d5db)
            s.box(8, 43, 56, 3, 0x9ca3af)
            // Octagonal pavilion body (vermilion wooden columns & carved doors)
            s.box(20, 22, 32, 15, 0xb91c1c) // imperial vermilion
            s.box(31, 26, 10, 11, 0x3a1210) // central throne chamber doors
            // Two grand front columns coiled with Golden Relief Dragons (金龙盘柱)
            s.box(22, 22, 4, 15, 0xfacc15); s.box(46, 22, 4, 15, 0xfacc15)
            s.line(22, 24, 25, 34, 0xb45309); s.line(46, 24, 49, 34, 0xb45309) // dragon coiling details
            // Double-eaved imperial roof with brilliant yellow glazed tiles (金黄琉璃瓦八角攒尖顶)
            s.polygon([(14, 23), (24, 17), (48, 17), (58, 23)], 0xf59e0b) // lower eave
            s.box(14, 23, 44, 1, 0x15803d) // green glazed tile border (绿剪边)
            s.polygon([(18, 17), (26, 11), (46, 11), (54, 17)], 0xfcd34d) // upper eave
            s.polygon([(24, 11), (36, 3), (48, 11)], 0xf59e0b)       // top pyramid roof
            s.circle(36, 3, 3, 0xfacc15) // gilded bronze pagoda finial (宝顶)
            return s
        case "CGQ":
            // Changchun Vintage Tram Line 54 (长春54路有轨电车): Heritage forest-green and cream electric tramcar on lush green rail track avenue with overhead catenary wire.
            s.gradientV(0, 0, 72, 30, 0x5a8ab5, 0xaed3ed) // autumn northern sky
            // Tree-lined avenue foliage (green poplars and golden ginkgos)
            for ax in stride(from: 2, through: 70, by: 12) {
                s.circle(ax, 20, 8, 0x2e6635)
                s.circle(ax + 4, 18, 6, 0xebb823) // yellow autumn leaves
            }
            // Grass-covered track bed (草坪轨道)
            s.gradientV(0, 30, 72, 24, 0x3b662b, 0x224217)
            // Shining twin steel rail tracks
            s.line(0, 46, 72, 46, 0xd1d5db); s.line(0, 47, 72, 47, 0x64748b)
            s.line(0, 51, 72, 51, 0xd1d5db); s.line(0, 52, 72, 52, 0x64748b)
            // Overhead electrical wire & tram pantograph
            s.line(0, 8, 72, 8, 0x475569)
            s.line(36, 8, 30, 16, 0x334155); s.line(36, 8, 42, 16, 0x334155) // diamond pantograph
            // Classic vintage tramcar body
            s.box(14, 16, 44, 26, 0x14532d) // heritage dark bottle-green lower hull
            s.box(14, 16, 44, 12, 0xfef3c7) // vintage warm cream upper half
            s.box(14, 27, 44, 2, 0xca8a04)  // golden waist stripe
            // Front & side passenger glass windows with warm interior glow
            for wx in [18, 26, 34, 42, 50] {
                s.box(wx, 18, 6, 7, 0xfde68a)
                s.line(wx, 18, wx + 6, 18, 0xffffff)
            }
            // Chrome rounded front bumper & headlights
            s.circle(20, 36, 3, 0xffffff); s.circle(52, 36, 3, 0xffffff)
            s.box(12, 40, 48, 2, 0x94a3b8) // chrome bumper
            return s
        case "CGO":
            // Shaolin Temple Bronze Zen Bell (郑州少林禅钟): Ancient cast bronze temple bell engraved with lotus and sutras, suspended from red pine timber frame with Mount Songshan peak.
            s.gradientV(0, 0, 72, 34, 0x4b5866, 0x8a99a8) // misty Mount Songshan (嵩山)
            s.polygon([(0, 34), (20, 18), (36, 14), (54, 22), (72, 30), (72, 54), (0, 54)], 0x38444f) // mountain silhouette
            // Ancient pine timber temple frame (红松木钟架)
            s.box(8, 6, 56, 5, 0x662417); s.box(6, 4, 60, 2, 0x42150d)
            s.box(12, 11, 6, 38, 0x662417); s.box(54, 11, 6, 38, 0x662417)
            // Heavy bronze hanging loop (蒲牢龙纽)
            s.box(34, 10, 4, 4, 0x3d3324)
            // Grand Shaolin Bronze Bell (少林千斤青铜禅钟)
            s.polygon([(26, 14), (46, 14), (52, 38), (20, 38)], 0x61523a) // bronze bell body
            s.polygon([(28, 14), (44, 14), (50, 38), (38, 38)], 0x4a3d29) // shaded bronze half
            // Embossed lotus petals & Buddhist sutra bands (莲花纹与铭文钟带)
            s.box(22, 22, 28, 2, 0xb89d67)
            s.box(20, 30, 32, 2, 0xb89d67)
            for mx in stride(from: 24, through: 48, by: 4) {
                s.box(mx, 26, 2, 2, 0xb89d67) // lotus bosses
            }
            // Scalloped wave bell lip at bottom (波浪形钟口)
            s.box(18, 38, 36, 3, 0x3d3324)
            // Wooden striking log (撞钟圆木) suspended by red cord
            s.line(56, 24, 66, 32, 0xb91c1c) // red cord
            s.box(46, 30, 18, 4, 0x854d0e)  // oak striking log
            return s
        case "KMG":
            // Kunming Yunnan Camellia Blossom (昆明滇山茶): Magnificent scarlet-crimson double camellia flower with golden yellow stamen cluster and glossy waxy leaves.
            s.gradientV(0, 0, 72, 54, 0x2b72a8, 0x7ab6db) // crisp Yunnan high-plateau sky
            // Glossy deep green serrated camellia leaves
            s.polygon([(10, 42), (24, 22), (32, 40)], 0x14532d) // left leaf
            s.line(16, 36, 24, 28, 0x4ade80)
            s.polygon([(62, 42), (48, 22), (40, 40)], 0x14532d) // right leaf
            s.line(56, 36, 48, 28, 0x4ade80)
            s.polygon([(30, 16), (36, 4), (42, 16)], 0x166534)  // top leaf
            // Outer Layer of Velvet Crimson Petals (重瓣大红茶花)
            s.circle(36, 28, 17, 0x991b1b) // deep crimson shadow base
            for (px, py): (Int, Int) in [(24, 22), (48, 22), (22, 34), (50, 34), (36, 40), (36, 17)] {
                s.circle(px, py, 9, 0xb91c1c) // crimson petals
            }
            // Mid Layer of Scarlet Rose Petals
            for (px, py): (Int, Int) in [(28, 24), (44, 24), (28, 32), (44, 32), (36, 22)] {
                s.circle(px, py, 7, 0xdc2626) // bright scarlet
            }
            // Inner Petal Ruffles with delicate pink highlights
            s.circle(36, 28, 7, 0xef4444)
            s.box(33, 26, 6, 4, 0xf87171)
            // Dense golden-yellow stamen crown (金黄花蕊丛)
            s.circle(36, 28, 4, 0xfacc15)
            for (sx, sy): (Int, Int) in [(34, 27), (38, 27), (35, 29), (37, 29), (36, 26)] {
                s.box(sx, sy, 1, 1, 0xf59e0b) // orange pollen anthers
            }
            return s
        case "CSX":
            // Changsha Hunan Silk Embroidery (长沙湘绣双面绣鲤鱼): Polished rosewood circular frame, translucent silk gauze with swimming red and black koi carps, and flowing fins.
            s.gradientV(0, 0, 72, 54, 0xcfc4b0, 0xded5c5) // traditional scholar study wall
            // Carved rosewood frame display stand at bottom
            s.box(26, 46, 20, 6, 0x42261a)
            s.box(22, 50, 28, 3, 0x2e180f)
            // Circular polished rosewood embroidery hoop
            s.circle(36, 23, 21, 0x42261a) // outer rosewood rim
            s.circle(36, 23, 19, 0xd4af37) // brass inner ring
            s.circle(36, 23, 18, 0xfaf9f5) // translucent white silk gauze ground
            // Water ripples on silk gauze (淡蓝丝线水纹)
            s.circle(36, 23, 13, 0xe0f2fe); s.circle(36, 23, 11, 0xfaf9f5)
            // Vibrant Red & Gold Koi Carp (红锦鲤)
            s.polygon([(24, 23), (32, 17), (32, 27)], 0xe11d48) // body
            s.circle(32, 22, 4, 0xf97316) // golden head
            s.box(34, 21, 1, 1, 0x111827) // carp eye
            // Translucent flowing silk fins (湘绣轻纱鱼鳍)
            s.line(24, 23, 18, 20, 0xfecdd3); s.line(24, 23, 18, 26, 0xfecdd3) // tail fin
            s.line(28, 20, 26, 16, 0xfecdd3) // dorsal fin
            // Ink-Black & Slate Koi Carp (墨锦鲤)
            s.polygon([(48, 23), (40, 29), (40, 19)], 0x1e293b)
            s.circle(40, 24, 4, 0x334155)
            s.box(38, 25, 1, 1, 0xffffff)
            s.line(48, 23, 54, 20, 0x94a3b8); s.line(48, 23, 54, 26, 0x94a3b8)
            // Tiny floating pink lotus petal on water
            s.circle(28, 31, 2, 0xf43f5e)
            return s
        case "HAK":
            // Haikou Carved Coconut Teapot (海口椰雕茶具): Polished dark coconut shell teapot carved with sea relief, buffalo horn spout and handle, tropical palm by turquoise sea.
            s.gradientV(0, 0, 72, 30, 0x4cbbe3, 0xa5e4f7) // tropical Hainan sky
            s.gradientV(0, 30, 72, 24, 0x0ea5e9, 0x0369a1) // turquoise South China Sea
            s.polygon([(0, 42), (72, 36), (72, 54), (0, 54)], 0xfde047) // golden sandy beach
            // Tall swaying coconut palm tree on right
            s.line(62, 42, 60, 14, 0x78350f); s.line(63, 42, 61, 14, 0x451a03) // trunk
            for (dx, dy): (Int, Int) in [(-8, 3), (-5, -5), (4, -5), (8, 2)] {
                s.line(61, 14, 61 + dx, 14 + dy, 0x15803d) // palm fronds
            }
            // Traditional Hainan Carved Coconut Shell Teapot (海南椰雕茶壶)
            s.circle(30, 36, 12, 0x3e2314) // dark coconut shell body
            s.circle(30, 36, 10, 0x522e1b) // warm polished coconut timber
            // Carved coconut shell relief (雕刻海浪与海燕纹)
            s.line(22, 36, 38, 36, 0x8a5836)
            s.circle(30, 33, 4, 0x8a5836)
            // Polished black buffalo horn handle on left (水牛角把手)
            s.line(18, 32, 13, 34, 0x18181b); s.line(13, 34, 13, 40, 0x18181b); s.line(13, 40, 19, 42, 0x18181b)
            // Polished black buffalo horn curved pouring spout on right (水牛角壶嘴)
            s.line(40, 38, 48, 32, 0x18181b); s.line(48, 32, 48, 29, 0x18181b)
            // Carved coconut shell lid with rounded finial knob (壶盖)
            s.box(25, 24, 10, 3, 0x3e2314); s.circle(30, 22, 2, 0x78350f)
            return s
        case "URC":
            // Urumqi Kazakh Dombra (乌鲁木齐冬不拉): Handcrafted spruce & walnut two-stringed lute with carved rosette, resting on colorful geometric Kazakh felt carpet (Syrmak).
            s.gradientV(0, 0, 72, 54, 0x7f1d1d, 0x450a0a) // traditional Kazakh red felt rug
            // Syrmak geometric ram-horn felt appliqué border (哈萨克羊角纹花毡)
            for y in stride(from: 4, through: 50, by: 10) {
                s.box(4, y, 4, 4, 0x1e3a8a); s.box(64, y, 4, 4, 0x1e3a8a)
                s.box(5, y + 1, 2, 2, 0xfacc15)
            }
            // Dombra pear-shaped wooden body (梨形琴体)
            s.polygon([(30, 26), (42, 26), (46, 46), (26, 46)], 0xd97706) // warm resonant pine body
            s.polygon([(32, 26), (40, 26), (44, 44), (28, 44)], 0xfde68a) // pale spruce soundboard
            // Central carved geometric soundhole rosette (出音孔花纹)
            s.circle(36, 35, 4, 0x451a03); s.circle(36, 35, 2, 0xfde68a)
            // Slender elongated hardwood neck
            s.box(35, 6, 2, 20, 0x451a03) // dark walnut neck
            for ty in stride(from: 10, through: 24, by: 3) {
                s.line(34, ty, 37, ty, 0xd4af37) // tied gut frets
            }
            // Headstock & tuning pegs (琴头弦轴)
            s.box(34, 3, 4, 4, 0x78350f)
            s.line(32, 4, 39, 4, 0x18181b) // wooden tuning pegs
            // Two nylon/gut strings running straight down to bridge
            s.line(35, 4, 35, 45, 0xffffff)
            s.line(36, 4, 36, 45, 0xffffff)
            s.box(33, 43, 6, 2, 0x451a03) // wooden bridge
            return s
        case "PUS":
            // Busan Haeundae Scallop Shell (釜山海云贝): Coral-pink fan scallop seashell resting on glistening wet beach sand, breaking turquoise surf and Gwangan Bridge silhouette.
            s.gradientV(0, 0, 72, 28, 0x3b82a6, 0x93c5fd) // Korean East Sea sky
            // Distant Gwangan Diamond suspension bridge towers
            s.line(16, 22, 16, 28, 0x475569); s.line(26, 22, 26, 28, 0x475569)
            s.line(12, 24, 30, 24, 0x475569); s.line(16, 22, 26, 22, 0x64748b)
            // Breaking turquoise sea waves & white surf
            s.gradientV(0, 28, 72, 8, 0x0284c7, 0x06b6d4)
            s.box(0, 34, 72, 3, 0xffffff) // foaming wave crest
            for wx in stride(from: 4, through: 68, by: 8) {
                s.box(wx, 33, 4, 1, 0xffffff)
            }
            // Wet glistening Haeundae beach sand
            s.gradientV(0, 36, 72, 18, 0xbfa87a, 0xddc99f)
            // Haeundae Scallop fan seashell (海云台扇贝)
            s.polygon([(20, 50), (24, 36), (36, 33), (48, 36), (52, 50)], 0xfbcfe8) // coral pink fan
            s.polygon([(22, 49), (26, 38), (36, 35), (46, 38), (50, 49)], 0xfdf2f8) // inner pearlescent nacre
            // Radiating shell ribs and texture
            for rx in stride(from: 26, through: 46, by: 4) {
                s.line(36, 51, rx, 36, 0xe11d48) // pink-red radial grooves
            }
            // Scallop shell ear hinge at base
            s.box(30, 50, 12, 3, 0xdb2777)
            // Cast shadow of shell on wet sand
            s.box(22, 52, 28, 2, 0x854d0e)
            return s
        case "FUK":
            // Fukuoka Hakata Tonkotsu Ramen (福冈博多豚骨拉面): Rich ivory pork bone broth, thin straight yellow noodles, rolled chashu, ajitsuke tamago half with molten yolk, nori & scallions.
            s.gradientV(0, 0, 72, 34, 0x292524, 0x1c1917) // dark ramen counter
            s.gradientV(0, 34, 72, 20, 0x44403c, 0x292524)
            // Traditional black ceramic ramen bowl with red vermilion rim
            s.polygon([(12, 24), (60, 24), (52, 44), (20, 44)], 0xdc2626) // red rim
            s.polygon([(14, 25), (58, 25), (50, 42), (22, 42)], 0x18181b) // black bowl exterior
            s.box(28, 44, 16, 3, 0x09090b) // foot ring
            // Rich cloudy ivory tonkotsu broth (浓白豚骨汤)
            s.circle(36, 25, 19, 0xfef3c7)
            s.circle(36, 25, 17, 0xffedd5)
            // Rendered golden pork fat droplets floating on surface
            for (gx, gy): (Int, Int) in [(24, 22), (32, 18), (42, 20), (48, 24)] {
                s.circle(gx, gy, 1, 0xfde68a)
            }
            // Bundles of thin straight Hakata noodles
            for ny in stride(from: 22, through: 30, by: 3) {
                s.line(20, ny, 52, ny, 0xfbbf24)
            }
            // Rolled Chashu pork belly slice (叉烧肉卷)
            s.circle(26, 25, 6, 0x9a3412); s.circle(26, 25, 4, 0xfed7aa)
            s.circle(26, 25, 2, 0x7c2d12)
            // Soft-boiled Ajitsuke Tamago half with molten orange yolk (流心溏心蛋)
            s.circle(46, 24, 5, 0xffffff)  // egg white
            s.circle(46, 24, 3, 0xf97316)  // molten orange yolk
            s.box(45, 23, 1, 1, 0xfef08a)  // yolk shine
            // Crisp dark green Nori seaweed sheet standing at back
            s.box(32, 12, 8, 10, 0x14532d)
            // Black wood-ear fungus strips (木耳丝) & green scallions (葱花)
            s.box(36, 24, 4, 2, 0x0f172a)
            for sx in [38, 41, 44] {
                s.box(sx, 28, 2, 2, 0x16a34a)
            }
            // Red pickled ginger threads (红姜丝)
            s.line(28, 30, 32, 31, 0xef4444)
            return s
        case "SGN":
            // Saigon Vietnamese Phin Drip Coffee (胡志明市滴漏咖啡): Stainless steel Phin filter dripping robusta coffee over thick sweetened condensed milk and ice cubes.
            s.gradientV(0, 0, 72, 54, 0xfef08a, 0xca8a04) // sunny Saigon cafe wall
            // French colonial green shutter window accent
            s.box(4, 4, 12, 36, 0x15803d)
            for wy in stride(from: 6, through: 36, by: 6) {
                s.line(4, wy, 16, wy, 0x166534)
            }
            // Clear faceted glass tumbler
            s.box(24, 24, 24, 26, 0xf1f5f9) // glass outer
            // Bottom layer of creamy sweetened condensed milk (炼乳层)
            s.box(25, 42, 22, 7, 0xfffbeb)
            // Deep dark Vietnamese Robusta coffee layer
            s.box(25, 26, 22, 16, 0x3b1a0a)
            // Crystal ice cubes floating in coffee
            s.box(28, 28, 6, 6, 0xe2e8f0); s.box(37, 31, 7, 7, 0xe2e8f0)
            // Glass reflections & rim
            s.line(24, 24, 24, 49, 0xffffff); s.line(47, 24, 47, 49, 0xcbd5e1)
            s.box(24, 49, 24, 2, 0x94a3b8) // heavy glass base
            // Stainless steel Phin drip filter (越南滴漏壶)
            s.box(20, 22, 32, 2, 0x94a3b8) // filter saucer base plate
            s.box(26, 12, 20, 10, 0xd1d5db) // cylindrical filter chamber
            s.box(24, 10, 24, 2, 0x94a3b8)  // filter lid
            s.circle(36, 8, 2, 0x475569)     // lid knob
            // Falling coffee drops from filter into glass
            s.box(35, 23, 2, 3, 0x451a03)
            return s
        case "DPS":
            // Bali Wood Carving Barong Mask (巴厘岛木雕面具): Intricate sacred sandalwood Barong mask with bulging protective eyes, ivory fangs, gold headdress and frangipani.
            s.gradientV(0, 0, 72, 54, 0x27272a, 0x3f3f46) // dark volcanic temple stone
            // Carved Sandalwood Barong Mask (巴厘岛神兽巴龙面具)
            s.circle(36, 28, 17, 0x78350f) // rich teak base
            s.circle(36, 28, 15, 0x9a3412) // warm sandalwood face
            // Large protruding round protective eyes (怒目圆睁)
            s.circle(28, 24, 5, 0xffffff); s.circle(44, 24, 5, 0xffffff)
            s.circle(28, 24, 2, 0x09090b); s.circle(44, 24, 2, 0x09090b)
            s.circle(28, 24, 6, 0xfacc15); s.circle(44, 24, 6, 0xfacc15) // gold eye rings
            // Open snarling mouth with red tongue
            s.box(30, 33, 12, 5, 0xdc2626)
            s.box(32, 36, 8, 5, 0xb91c1c) // protruding tongue
            // Fierce curved ivory fangs (尖锐獠牙)
            s.polygon([(26, 33), (29, 33), (27, 40)], 0xffedd5) // left fang
            s.polygon([(46, 33), (43, 33), (45, 40)], 0xffedd5) // right fang
            // Tiered golden ceremonial headdress crown (金叶王冠)
            s.polygon([(24, 16), (36, 4), (48, 16)], 0xfacc15)
            s.circle(36, 12, 3, 0xdc2626) // ruby gemstone in crown
            for cx in [28, 36, 44] {
                s.line(cx, 16, cx, 8, 0xd97706)
            }
            // Fragrant white-and-yellow Frangipani blossom behind right ear
            for (px, py): (Int, Int) in [(53, 20), (56, 17), (59, 21), (58, 26), (53, 25)] {
                s.circle(px, py, 2, 0xffffff)
            }
            s.circle(56, 22, 2, 0xfacc15)
            return s
        case "CMB":
            // Ceylon Black Tea (科伦坡锡兰红茶): Embossed forest-green tin with golden lion crest, bone china cup filled with ruby-red tea, and misty Nuwara Eliya tea plantation.
            s.gradientV(0, 0, 72, 34, 0x166534, 0x15803d) // misty tea hill plantation
            for ty in stride(from: 10, through: 32, by: 6) {
                s.line(0, ty, 72, ty + 2, 0x14532d) // contour tea bush terraces
            }
            s.gradientV(0, 34, 72, 20, 0x78350f, 0x451a03) // polished mahogany table
            // Vintage Ceylon Tea Tin (锡兰高地红茶铁罐)
            s.box(10, 16, 22, 24, 0x14532d) // British racing green tin
            s.box(8, 14, 26, 3, 0xd4af37)  // golden tin lid
            s.box(12, 18, 18, 20, 0x0f3d1c)
            // Golden Lion of Sri Lanka crest on tin (斯里兰卡金狮持剑图腾)
            s.box(17, 24, 8, 8, 0xfacc15)
            s.line(23, 22, 26, 24, 0xfde047) // golden sword
            // Fine bone china teacup and saucer
            s.polygon([(40, 42), (64, 42), (62, 45), (42, 45)], 0xffffff) // saucer
            s.polygon([(42, 26), (62, 26), (58, 40), (46, 40)], 0xffffff) // teacup
            s.box(42, 26, 20, 1, 0xd4af37) // gold cup rim
            // Translucent bright ruby-red Ceylon tea infusion (红润透亮锡兰红茶)
            s.polygon([(44, 28), (60, 28), (56, 38), (48, 38)], 0x991b1b)
            s.box(46, 29, 6, 2, 0xf87171) // tea surface reflection
            // Curved teacup handle
            s.line(62, 28, 66, 32, 0xffffff); s.line(66, 32, 62, 36, 0xffffff)
            // Fresh two-leaf-and-a-bud green tea sprig on table
            s.line(32, 44, 38, 42, 0x4ade80); s.circle(38, 41, 2, 0x22c55e)
            return s
        case "MLE":
            // Maldives Turquoise Lagoon & Shell (马累马尔代夫珊瑚贝): Spiral nautilus shell on powdery sand spit, crystalline turquoise-to-sapphire Indian Ocean and overwater bungalows.
            s.gradientV(0, 0, 72, 22, 0x38bdf8, 0xbae6fd) // tropical sunny sky
            // Multi-tone Indian Ocean lagoon gradient (从蒂芙尼蓝到深海蓝)
            s.gradientV(0, 22, 72, 14, 0x0284c7, 0x06b6d4)
            s.gradientV(0, 36, 72, 18, 0x0891b2, 0x22d3ee)
            // Distant overwater stilt bungalows (水上屋木屋剪影)
            for bx in [8, 16, 24, 54, 62] {
                s.box(bx, 20, 5, 3, 0x78350f)
                s.polygon([(bx - 1, 20), (bx + 2, 17), (bx + 6, 20)], 0x9a3412) // thatched roof
                s.line(bx + 1, 23, bx + 1, 26, 0x451a03); s.line(bx + 4, 23, bx + 4, 26, 0x451a03) // stilts
            }
            s.line(6, 24, 28, 24, 0x78350f) // wooden boardwalk
            // Powdery white coral sandbank in foreground (纯白珊瑚沙洲)
            s.polygon([(0, 42), (48, 38), (72, 46), (72, 54), (0, 54)], 0xfefce8)
            // Spiral Nautilus seashell (鹦鹉螺贝壳)
            s.circle(32, 46, 8, 0xfbcfe8)
            s.circle(30, 46, 6, 0xfde047)
            // Tiger-stripe terracotta curved bands on shell
            for (sx, sy): (Int, Int) in [(28, 42), (34, 43), (35, 48), (30, 49)] {
                s.box(sx, sy, 2, 2, 0xc2410c)
            }
            s.circle(28, 46, 2, 0xffffff) // pearlescent center
            // Branching pink sea coral (粉色鹿角珊瑚)
            s.line(52, 50, 52, 42, 0xf43f5e)
            s.line(52, 46, 48, 42, 0xf43f5e); s.line(52, 45, 56, 41, 0xf43f5e)
            return s
        case "AMS":
            // Amsterdam Zaanse Schans Windmill (阿姆斯特丹风车与郁金香): Octagonal wooden thatched windmill with cross sails, canal water reflections and blooming scarlet/gold tulips.
            s.gradientV(0, 0, 72, 30, 0x64748b, 0x94a3b8) // moody Dutch cloudscape
            s.cloud(14, 8, 0xe2e8f0); s.cloud(46, 6, 0xe2e8f0)
            // Canal water reflecting sky
            s.gradientV(0, 30, 72, 12, 0x334155, 0x1e293b)
            s.box(0, 30, 72, 1, 0x64748b)
            // Green canal dyke bank
            s.box(0, 40, 72, 14, 0x15803d)
            // Historic Dutch octagonal windmill
            s.polygon([(30, 32), (33, 14), (39, 14), (42, 32)], 0x451a03) // timber body
            s.polygon([(32, 14), (36, 8), (40, 14)], 0x18181b)       // thatched rotating cap
            s.box(29, 24, 14, 2, 0x78350f) // wooden gallery staging
            // Four large rotating lattice sails (十字风车翼)
            s.line(22, 4, 50, 24, 0xf8fafc)  // diagonal spar 1
            s.line(22, 24, 50, 4, 0xf8fafc)  // diagonal spar 2
            s.circle(36, 14, 2, 0x09090b)    // sail axle hub
            // Lattice canvas sail flaps
            s.box(24, 6, 8, 2, 0xd1d5db); s.box(40, 20, 8, 2, 0xd1d5db)
            s.box(24, 20, 8, 2, 0xd1d5db); s.box(40, 6, 8, 2, 0xd1d5db)
            // Rows of vibrant Dutch blooming tulips in foreground
            for (tx, tc): (Int, UInt32) in [(4, 0xdc2626), (10, 0xfacc15), (16, 0xdc2626), (22, 0x9333ea), (50, 0xfacc15), (56, 0xdc2626), (62, 0x9333ea), (68, 0xdc2626)] {
                s.line(tx, 46, tx, 52, 0x166534) // green tulip stem
                s.circle(tx, 45, 3, tc)          // colorful tulip cup
                s.box(tx - 1, 43, 3, 2, tc)
            }
            return s
        case "MAD":
            // Madrid Spanish Lace Fan & Carnations (马德里折扇与红康乃馨): Handcrafted black lace Abanico fan with carved ebony ribs and two passionate ruffled red carnations.
            s.gradientV(0, 0, 72, 54, 0x4a044e, 0x2e0854) // rich royal Castilian velvet
            // Abanico black lace fan spread (西班牙黑蕾丝折扇)
            s.polygon([(36, 42), (8, 16), (20, 8), (36, 6), (52, 8), (64, 16)], 0x18181b) // lace mesh
            s.polygon([(36, 42), (12, 19), (22, 12), (36, 10), (50, 12), (60, 19)], 0x27272a)
            // Delicate floral lace filigree perforations (镂空花纹)
            for (lx, ly): (Int, Int) in [(20, 16), (28, 12), (36, 10), (44, 12), (52, 16), (36, 16), (28, 22), (44, 22)] {
                s.circle(lx, ly, 2, 0x09090b)
                s.box(lx, ly, 1, 1, 0x52525b)
            }
            // Carved ebony fan ribs radiating from base
            for rx in [16, 24, 32, 40, 48, 56] {
                s.line(36, 42, rx, 10, 0x09090b)
            }
            // Brass pivot rivet & red silk tassel knot
            s.circle(36, 42, 2, 0xd4af37)
            s.line(36, 44, 34, 52, 0xdc2626); s.circle(34, 52, 2, 0xdc2626)
            // Two passionate red carnations (西班牙红康乃馨 - Claveles)
            // Left carnation
            s.circle(18, 42, 7, 0x991b1b)
            s.circle(18, 42, 5, 0xdc2626)
            s.circle(18, 42, 2, 0xf87171) // ruffled petal highlights
            s.line(18, 49, 14, 54, 0x15803d) // green stem
            // Right carnation
            s.circle(54, 40, 7, 0x991b1b)
            s.circle(54, 40, 5, 0xdc2626)
            s.circle(54, 40, 2, 0xf87171)
            s.line(54, 47, 58, 54, 0x15803d)
            return s
        case "KEF":
            // Reykjavik Northern Lights (雷克雅未克极光与雪山): Swirling curtains of neon emerald & magenta Aurora Borealis dancing over snow-capped volcanic peak and Arctic fjord.
            s.gradientV(0, 0, 72, 34, 0x050811, 0x0f172a) // Arctic midnight sky
            // Twinkling cold northern stars
            for (sx, sy): (Int, Int) in [(8, 6), (22, 4), (42, 8), (62, 5), (68, 14), (14, 18), (56, 12)] {
                s.box(sx, sy, 1, 1, 0xffffff)
            }
            // Ethereal Aurora Borealis curtains (极光绚丽帷幔)
            // Vibrant neon emerald-green ribbon waves
            s.polygon([(0, 14), (16, 6), (34, 12), (52, 4), (72, 10), (72, 16), (50, 11), (32, 18), (14, 12), (0, 18)], 0x22c55e)
            s.polygon([(4, 16), (20, 8), (38, 14), (58, 6), (68, 11), (68, 14), (56, 9), (36, 16), (18, 11), (4, 18)], 0x4ade80)
            // Upper glowing magenta-violet aurora fringe (紫红色极光边缘)
            s.polygon([(10, 8), (24, 3), (40, 9), (56, 2), (68, 7), (68, 9), (54, 4), (38, 11), (22, 5), (10, 10)], 0xc084fc)
            // Snow-capped pyramid volcanic mountain (Snæfellsjökull / Kirkjufell)
            s.polygon([(8, 38), (34, 18), (60, 38)], 0x1e293b) // dark volcanic rock
            s.polygon([(26, 24), (34, 18), (42, 24)], 0xf8fafc) // snow-draped peak
            s.line(34, 18, 34, 38, 0xf8fafc)                    // snow arête ridge
            // Calm icy fjord water reflecting green aurora light
            s.gradientV(0, 38, 72, 16, 0x09141f, 0x030712)
            for (wx, wy, ww): (Int, Int, Int) in [(10, 42, 16), (36, 46, 22), (54, 44, 14), (20, 50, 26)] {
                s.box(wx, wy, ww, 1, 0x15803d) // green aurora reflection on water
            }
            return s
        case "CAI":
            // Cairo Great Pyramids of Giza (开罗金字塔): Monumental Pyramid of Khufu with capstone, neighboring pyramid, sun-baked Sahara dunes and Bedouin camel caravan.
            s.gradientV(0, 0, 72, 34, 0xfde047, 0xfef08a) // blazing Sahara desert sky
            s.circle(58, 10, 8, 0xffffff); s.circle(58, 10, 6, 0xfffbeb) // blinding desert sun
            // Great Pyramid of Khufu (吉萨大金字塔)
            s.polygon([(10, 36), (32, 12), (54, 36)], 0xd97706) // sunlit limestone face
            s.polygon([(32, 12), (43, 36), (54, 36)], 0x92400e) // deep shadow face
            // Surviving original smooth limestone casing capstone at apex (顶端原装平滑石灰石)
            s.polygon([(29, 15), (32, 12), (35, 15)], 0xfde68a)
            // Second Pyramid of Khafre in distance
            s.polygon([(42, 36), (56, 20), (70, 36)], 0xb45309)
            s.polygon([(56, 20), (63, 36), (70, 36)], 0x78350f)
            // Rolling wind-carved Sahara sand dunes
            s.polygon([(0, 36), (30, 34), (72, 38), (72, 54), (0, 54)], 0xd97706)
            s.polygon([(0, 44), (36, 40), (72, 46), (72, 54), (0, 54)], 0xb45309)
            // Bedouin dromedary camel silhouette on dune ridge
            s.box(16, 40, 5, 3, 0x451a03) // camel body
            s.box(18, 38, 3, 2, 0x451a03) // single hump
            s.line(20, 40, 22, 34, 0x451a03) // long neck
            s.box(22, 33, 2, 2, 0x451a03)   // head
            s.line(17, 43, 17, 47, 0x451a03); s.line(20, 43, 20, 47, 0x451a03) // legs
            return s
        case "CMN":
            // Casablanca Moroccan Fanoos Lantern (卡萨布兰卡镂空铜提灯): Handcrafted pierced brass lantern with jewel stained glass, casting starburst light rays on Zellige mosaic wall.
            s.gradientV(0, 0, 72, 54, 0x0369a1, 0x0c4a6e) // Moroccan cobalt blue Zellige tile wall
            // Zellige geometric star mosaic tile patterns (摩洛哥星形马赛克)
            for (zx, zy): (Int, Int) in [(8, 8), (64, 8), (8, 46), (64, 46), (12, 26), (60, 26)] {
                s.box(zx, zy, 4, 4, 0xb45309)
                s.box(zx + 1, zy + 1, 2, 2, 0xfacc15)
            }
            // Brass suspension chain and hanging loop
            s.box(35, 2, 2, 8, 0xd97706); s.circle(36, 3, 2, 0xfacc15)
            // Pierced brass onion dome cap (镂空铜穹顶)
            s.polygon([(28, 14), (44, 14), (40, 10), (32, 10)], 0xb45309)
            s.polygon([(30, 10), (36, 6), (42, 10)], 0xfacc15)
            // Hexagonal lantern body with jewel stained glass panes
            s.polygon([(26, 14), (46, 14), (50, 36), (22, 36)], 0xd97706) // brass frame
            s.polygon([(28, 16), (44, 16), (47, 34), (25, 34)], 0x1e3a8a) // sapphire stained glass
            // Central glowing amber candle flame inside
            s.circle(36, 25, 6, 0xfef08a); s.circle(36, 25, 3, 0xffffff)
            // Delicate geometric fretwork pierced holes casting light
            for (lx, ly): (Int, Int) in [(30, 20), (42, 20), (36, 16), (36, 30), (31, 28), (41, 28)] {
                s.box(lx, ly, 2, 2, 0xfffbeb) // bright projected star light
            }
            // Lower pierced brass skirt & drop finial
            s.polygon([(24, 36), (48, 36), (42, 42), (30, 42)], 0xb45309)
            s.circle(36, 44, 2, 0xfacc15) // brass finial ball
            return s
        case "JNB":
            // Johannesburg Zulu Beaded Collar (约翰内斯堡祖鲁串珠彩领): Traditional circular collar of glass seed beads with sacred geometric chevrons in red, turquoise, yellow and white.
            s.gradientV(0, 0, 72, 54, 0x18181b, 0x27272a) // dark obsidian fabric
            // Outer circular beaded collar ring
            s.circle(36, 27, 22, 0x09090b)
            // Concentric bands of tiny glass seed beads (祖鲁传统彩色珠绣)
            s.circle(36, 27, 21, 0xffffff) // outer white bead rim
            s.circle(36, 27, 19, 0xdc2626) // scarlet red ring
            s.circle(36, 27, 16, 0x06b6d4) // turquoise blue ring
            s.circle(36, 27, 13, 0xfacc15) // sunshine yellow ring
            s.circle(36, 27, 10, 0x18181b) // inner neck aperture
            // Sacred Zulu geometric chevron triangles (爱之信物几何角纹)
            for (tx, ty): (Int, Int) in [(24, 27), (36, 15), (48, 27), (36, 39)] {
                s.polygon([(tx - 4, ty), (tx, ty - 5), (tx + 4, ty)], 0xffffff)
                s.circle(tx, ty - 1, 2, 0xdc2626)
            }
            // Traditional white seed bead fringe loops along the outer edge
            for fx in stride(from: 18, through: 54, by: 4) {
                s.circle(fx, 48, 2, 0xffffff)
            }
            return s
        case "MEL":
            // Melbourne Flat White Latte Art (墨尔本澳白拉花): Ceramic cup on rustic wooden cafe table, rich hazelnut crema with delicate microfoam Rosetta fern latte art and espresso beans.
            s.gradientV(0, 0, 72, 30, 0x271003, 0x451a03) // reclaimed rustic cafe timber
            s.gradientV(0, 30, 72, 24, 0x451a03, 0x271003)
            s.line(0, 30, 72, 30, 0x5c2b09) // wood plank groove
            // Ceramic flat white coffee cup & saucer
            s.circle(36, 27, 22, 0xe2e8f0) // ceramic saucer rim
            s.circle(36, 27, 18, 0xcbd5e1) // ceramic cup lip
            s.circle(36, 27, 17, 0xf1f5f9)
            // Rich golden-hazelnut espresso crema
            s.circle(36, 27, 15, 0x78350f)
            s.circle(36, 27, 14, 0x9a3412)
            // Silky microfoam Rosetta fern latte art (精湛压纹罗塞塔拉花)
            s.line(36, 15, 36, 38, 0xfffbeb) // central stem line
            for (ly, lw): (Int, Int) in [(18, 3), (21, 5), (24, 6), (27, 7), (30, 6), (33, 4)] {
                s.box(36 - lw, ly, lw * 2 + 1, 2, 0xfffbeb)
                s.circle(36 - lw, ly + 1, 1, 0xfffbeb); s.circle(36 + lw, ly + 1, 1, 0xfffbeb)
            }
            s.circle(36, 15, 2, 0xfffbeb) // top heart tip
            // Cup handle on right
            s.line(54, 22, 59, 25, 0xcbd5e1); s.line(59, 25, 59, 30, 0xcbd5e1); s.line(59, 30, 54, 33, 0xcbd5e1)
            // Roasted espresso beans scattered on wooden counter
            for (bx, by): (Int, Int) in [(10, 16), (14, 38), (62, 42), (58, 12)] {
                s.circle(bx, by, 2, 0x1c0d06)
                s.line(bx, by - 1, bx, by + 1, 0x3d1d0c) // coffee bean cleft
            }
            return s
        case "CHC":
            // Christchurch Southern Alps & Lake Tekapo (基督城雪峰与特卡波湖): Mount Cook (Aoraki) glacial snow peaks, milky turquoise lake water, and blooming purple Russell lupins.
            s.gradientV(0, 0, 72, 24, 0x3b82f6, 0x93c5fd) // crisp Canterbury blue sky
            s.cloud(14, 6, 0xffffff); s.cloud(50, 4, 0xffffff)
            // Massive snow-capped Mount Cook (Aoraki) pyramid peaks
            s.polygon([(0, 32), (24, 8), (48, 32)], 0x334155) // dark slate peak
            s.polygon([(18, 16), (24, 8), (32, 18)], 0xf8fafc) // snow cap
            s.line(24, 8, 24, 32, 0xf8fafc)                    // knife-edge snow ridge
            s.polygon([(26, 32), (50, 12), (72, 32)], 0x1e293b) // neighboring peak
            s.polygon([(44, 18), (50, 12), (58, 20)], 0xf8fafc)
            // Milky turquoise glacial waters of Lake Tekapo
            s.gradientV(0, 32, 72, 22, 0x2dd4bf, 0x0d9488)
            for (wx, wy, ww): (Int, Int, Int) in [(6, 36, 16), (32, 42, 22), (54, 38, 14)] {
                s.box(wx, wy, ww, 1, 0x99f6e4) // glacial water ripples
            }
            // Wild blooming Russell lupins on the shoreline (特卡波湖畔鲁冰花海)
            for (lx, lc): (Int, UInt32) in [(4, 0x8b5cf6), (8, 0xec4899), (14, 0xa855f7), (20, 0x8b5cf6), (56, 0xec4899), (62, 0x8b5cf6), (68, 0xa855f7)] {
                s.line(lx, 44, lx, 52, 0x15803d) // lupin stem
                s.polygon([(lx - 1, 50), (lx, 42), (lx + 1, 50)], lc) // flower spike
                s.circle(lx, 43, 1, 0xffffff)
            }
            return s
        case "HNL":
            // Honolulu Hawaiian Koa Ukulele (檀香山相思木尤克里里): Polished flamed Koa wood concert ukulele with four strings and bridge, white plumeria lei on Waikiki beach with Diamond Head.
            s.gradientV(0, 0, 72, 26, 0x38bdf8, 0xbae6fd) // bright Hawaiian blue sky
            // Diamond Head volcanic crater silhouette in distance
            s.polygon([(46, 26), (52, 16), (64, 16), (72, 26)], 0x3f3f46)
            s.gradientV(0, 26, 72, 10, 0x0284c7, 0x0ea5e9) // azure Waikiki bay
            s.polygon([(0, 36), (72, 34), (72, 54), (0, 54)], 0xfef08a) // warm sand
            // Hawaiian Koa wood ukulele body (经典相思木葫芦琴体)
            s.circle(28, 42, 11, 0xd97706) // lower bout
            s.circle(28, 30, 8, 0xd97706)  // upper bout
            s.polygon([(22, 30), (34, 30), (38, 42), (18, 42)], 0xb45309) // flamed wood waist
            // Soundhole with abalone rosette inlay (鲍贝镶嵌音孔)
            s.circle(28, 35, 4, 0x18181b)
            s.circle(28, 35, 5, 0x22d3ee) // turquoise abalone ring
            // Rosewood bridge
            s.box(25, 46, 6, 2, 0x451a03)
            // Slender neck, headstock & 4 nylon strings
            s.box(27, 10, 2, 20, 0x78350f)
            s.box(26, 6, 4, 5, 0xd97706) // headstock
            s.line(24, 7, 31, 7, 0xffffff) // tuning pegs
            for sx in stride(from: 27, through: 28, by: 1) {
                s.line(sx, 7, sx, 46, 0xffffff) // nylon strings
            }
            // Fragrant Hawaiian Plumeria flower lei (五瓣鸡蛋花花环)
            for (px, py): (Int, Int) in [(46, 38), (52, 42), (58, 46)] {
                s.circle(px, py, 3, 0xffffff)
                s.circle(px, py, 1, 0xfacc15)
            }
            return s
        case "LAX":
            // Los Angeles Hollywood Clapperboard & 35mm Film (洛杉矶电影胶片): Vintage black & white striped director's clapperboard, curling 35mm celluloid film reel, Hollywood dusk glow.
            s.gradientV(0, 0, 72, 54, 0x3b0764, 0x7c2d12) // dramatic Hollywood Hills dusk
            // Distant Hollywood Hills ridge silhouette
            s.polygon([(0, 38), (24, 30), (52, 34), (72, 28), (72, 54), (0, 54)], 0x18181b)
            // Director's Clapperboard (导演场记板)
            s.box(8, 14, 38, 28, 0x18181b) // board body
            s.box(10, 26, 34, 14, 0x27272a) // slate chalk area
            s.line(10, 32, 44, 32, 0xffffff)  // chalk grid lines
            // Hinged clapper stick with black & white chevron stripes (黑白斑马纹打板夹)
            s.polygon([(8, 8), (46, 8), (44, 14), (8, 14)], 0xffffff)
            for sx in stride(from: 10, through: 42, by: 8) {
                s.polygon([(sx, 8), (sx + 4, 8), (sx + 2, 14), (sx - 2, 14)], 0x18181b)
            }
            // White chalk text: "SCENE 1 / TAKE 1"
            s.box(14, 28, 6, 2, 0xffffff); s.box(28, 28, 6, 2, 0xffffff)
            // Curling 35mm celluloid film strip (35毫米电影胶片)
            s.polygon([(46, 12), (68, 6), (64, 46), (42, 48)], 0x78350f)
            // Rectangular film frames & white sprocket sprocket perforations
            for fy in stride(from: 14, through: 42, by: 8) {
                s.box(48, fy, 14, 6, 0x1c1917) // film exposure frame
                s.box(44, fy + 1, 2, 2, 0xffffff) // left sprocket hole
                s.box(64, fy + 1, 2, 2, 0xffffff) // right sprocket hole
            }
            return s
        case "YVR":
            // Vancouver Canadian Red Maple Leaf (温哥华枫叶与温带雨林): Brilliant autumn scarlet sugar maple leaf with intricate veins, wet cedar bark and deep evergreen fir needles.
            s.gradientV(0, 0, 72, 54, 0x181008, 0x291c10) // wet Pacific Northwest cedar bark
            // Cedar tree bark deep vertical fissures
            for bx in stride(from: 6, through: 66, by: 12) {
                s.line(bx, 0, bx, 54, 0x0f0a05)
            }
            // Evergreen Douglas fir needles in background (常绿花旗松针叶)
            for fx in [10, 58] {
                s.line(fx, 48, fx, 22, 0x14532d)
                for fy in stride(from: 24, through: 46, by: 4) {
                    s.line(fx, fy, fx - 4, fy - 2, 0x15803d)
                    s.line(fx, fy, fx + 4, fy - 2, 0x15803d)
                }
            }
            // Iconic 11-pointed Canadian Sugar Maple Leaf (加拿大赤红枫叶)
            // Central main leaf body & 3 main palmate lobes
            s.polygon([(36, 10), (44, 22), (56, 18), (50, 30), (56, 38), (40, 36), (36, 44), (32, 36), (16, 38), (22, 30), (16, 18), (28, 22)], 0xdc2626) // scarlet red
            s.polygon([(36, 14), (42, 24), (50, 22), (46, 30), (40, 34), (36, 40), (32, 34), (26, 30), (22, 22), (30, 24)], 0xef4444) // bright crimson core
            // Intricate palmate leaf veins (清晰金红叶脉)
            s.line(36, 44, 36, 12, 0xfca5a5) // central main vein
            s.line(36, 34, 52, 20, 0xfca5a5) // right lobe vein
            s.line(36, 34, 20, 20, 0xfca5a5) // left lobe vein
            // Curved red leaf petiole stem
            s.line(36, 44, 34, 52, 0x991b1b)
            return s
        case "SCL":
            // Santiago Andes Snow Cordillera (圣地亚哥安第斯雪岭): Sheer granite wall of snow-capped Andes mountains towering over Santiago skyline and Gran Torre skyscraper.
            s.gradientV(0, 0, 72, 28, 0x2563eb, 0x93c5fd) // crisp high-altitude Andean sky
            // Towering Andes Mountain Cordillera (安第斯山脉巨型雪壁)
            s.polygon([(0, 32), (18, 6), (36, 32)], 0x1e293b) // massive granite peak
            s.polygon([(14, 14), (18, 6), (24, 16)], 0xffffff) // perpetual glacier snow cap
            s.line(18, 6, 18, 32, 0xffffff)                    // knife snow couloir
            s.polygon([(24, 32), (48, 4), (72, 32)], 0x0f172a) // second colossal peak
            s.polygon([(42, 12), (48, 4), (56, 14)], 0xffffff)
            s.line(48, 4, 48, 32, 0xffffff)
            // Santiago modern city skyline in foreground
            s.box(0, 32, 72, 22, 0x475569) // urban buildings base
            for (bx, by, bw, bh): (Int, Int, Int, Int) in [(6, 28, 8, 16), (18, 24, 7, 20), (44, 25, 8, 19), (56, 27, 10, 17)] {
                s.box(bx, by, bw, bh, 0x334155)
                s.box(bx + 2, by + 2, 1, bh - 4, 0xfef08a) // office window lights
            }
            // Gran Torre Santiago (Costanera Center - South America's tallest skyscraper)
            s.box(31, 14, 8, 30, 0xd1d5db) // glass tower
            s.line(35, 10, 35, 14, 0xffffff) // spire tip
            s.box(32, 16, 6, 26, 0x38bdf8)  // sky-reflecting curtain glass
            return s
        case "EZE":
            // Buenos Aires Argentine Tango in La Boca (布宜诺斯艾利斯探戈): Dramatic tango dancers with fedora & scarlet slit gown on cobblestones before vibrant Caminito tin walls.
            // Caminito colorful painted corrugated tin walls (博卡区卡米尼托七彩铁皮屋)
            s.box(0, 0, 36, 38, 0x1d4ed8) // vibrant cobalt blue wall
            s.box(36, 0, 36, 38, 0xfacc15) // sunflower yellow wall
            for wy in stride(from: 4, through: 36, by: 4) {
                s.line(0, wy, 72, wy, 0x0f172a) // corrugated metal horizontal seams
            }
            // Old San Telmo cobblestone street pavement
            s.gradientV(0, 38, 72, 16, 0x44403c, 0x292524)
            for cx in stride(from: 4, through: 68, by: 6) {
                s.box(cx, 44, 3, 1, 0x78716c)
            }
            // Wrought-iron vintage streetlamp on left casting warm glow
            s.line(8, 6, 8, 38, 0x18181b); s.circle(8, 6, 3, 0xfef08a)
            // Passionate Argentine Tango Dancers (阿根廷探戈舞者)
            // Male Lead: black tailored suit & fedora hat (黑西装与礼帽)
            s.polygon([(30, 22), (40, 22), (42, 48), (34, 48)], 0x09090b) // suit
            s.circle(36, 15, 3, 0xfbbf24) // head
            s.box(33, 13, 7, 2, 0x09090b); s.line(33, 14, 40, 14, 0xffffff) // fedora hat & white band
            // Female Partner: dramatic dip in scarlet-red slit gown (绯红高开叉探戈长裙)
            s.polygon([(38, 24), (48, 32), (42, 48)], 0xdc2626) // red gown
            s.circle(44, 18, 3, 0xfbbf24) // female head
            s.line(42, 38, 46, 48, 0x09090b) // fishnet leg in high-heel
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
