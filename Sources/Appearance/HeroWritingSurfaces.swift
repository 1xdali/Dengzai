import SwiftUI

/// Full-bleed architectural backdrop for Iron Man (brushed titanium Stark HUD) and Sun Wukong (mythic gilded silk & clouds).
/// Keeps the full writing canvas open, luminous, and calm while giving every surface authentic physical materiality.
struct HeroBackdrop: View {
    let skin: HeroSkin
    let palette: ThemePalette
    let texture: PaperGrain.Key

    var body: some View {
        Group {
            switch skin {
            case .ironMan:
                ironManBackdrop
            case .wukong:
                wukongBackdrop
            case .batman:
                batmanBackdrop
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private var ironManBackdrop: some View {
        let dark = palette.isDark
        let hud = dark ? skin.display : Color(hex: 0x167D9E)
        let gold = skin.foil
        let crimson = Color(hex: 0xC41E26)
        return ZStack {
            // 1. Anodized milled titanium base with anisotropic diagonal reflection sweep
            LinearGradient(
                stops: dark
                    ? [
                        .init(color: Color(hex: 0x1E2D44), location: 0.0),
                        .init(color: Color(hex: 0x0D1522), location: 0.34),
                        .init(color: Color(hex: 0x1A2940), location: 0.56),
                        .init(color: Color(hex: 0x09101A), location: 1.0)
                    ]
                    : [
                        .init(color: Color(hex: 0xF5F8FC), location: 0.0),
                        .init(color: Color(hex: 0xDBE4EE), location: 0.34),
                        .init(color: Color(hex: 0xEFF4FA), location: 0.58),
                        .init(color: Color(hex: 0xCDD8E6), location: 1.0)
                    ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Broad soft anisotropic specular band across the brushed chassis
            LinearGradient(
                colors: dark
                    ? [.clear, Color.white.opacity(0.055), .clear]
                    : [.clear, Color.white.opacity(0.45), .clear],
                startPoint: UnitPoint(x: 0.10, y: 0.0),
                endPoint: UnitPoint(x: 0.85, y: 1.0)
            )

            // 2. Cached seamless horizontal brushed-titanium grain (direct alpha, 100% opaque window backing)
            CollabTextureView(kind: .brushedTitanium(dark: dark))
                .equatable()
                .opacity(dark ? 0.72 : 0.78)

            // 3. Subtle holographic core radiance from the right-center projection origin
            RadialGradient(
                colors: dark
                    ? [hud.opacity(0.18), crimson.opacity(0.05), crimson.opacity(0)]
                    : [hud.opacity(0.12), gold.opacity(0.06), gold.opacity(0)],
                center: UnitPoint(x: 0.80, y: 0.58),
                startRadius: 8,
                endRadius: 210
            )

            // 4. CNC-machined seams, corner hex fasteners, sculpted metallic flanks & J.A.R.V.I.S. 3D projection
            Canvas { context, size in
                let w = size.width
                let h = size.height

                // CNC-machined recessed armor panel seam grooves (1px shadow + 1px metallic silver catchlight)
                var seam = Path()
                seam.move(to: CGPoint(x: 0, y: 46)); seam.addLine(to: CGPoint(x: 24, y: 46)); seam.addLine(to: CGPoint(x: 34, y: 56))
                seam.move(to: CGPoint(x: w, y: 46)); seam.addLine(to: CGPoint(x: w - 24, y: 46)); seam.addLine(to: CGPoint(x: w - 34, y: 56))
                seam.move(to: CGPoint(x: 0, y: h - 48)); seam.addLine(to: CGPoint(x: 22, y: h - 48)); seam.addLine(to: CGPoint(x: 32, y: h - 58))
                context.stroke(seam, with: .color(Color.black.opacity(dark ? 0.48 : 0.15)), lineWidth: 1.1)
                var hiCtx = context
                hiCtx.translateBy(x: 0, y: 1)
                hiCtx.stroke(seam, with: .color(Color.white.opacity(dark ? 0.14 : 0.78)), lineWidth: 0.85)

                // Four miniature CNC hex bolts tucked neatly into the outer chassis corners
                for (bx, by) in [
                    (CGFloat(11), CGFloat(11)),
                    (w - 11, CGFloat(11)),
                    (CGFloat(11), h - 11),
                    (w - 11, h - 11)
                ] {
                    let r: CGFloat = 2.4
                    var hex = Path()
                    for i in 0..<6 {
                        let a = CGFloat(i) * (.pi / 3)
                        let pt = CGPoint(x: bx + cos(a) * r, y: by + sin(a) * r)
                        if i == 0 { hex.move(to: pt) } else { hex.addLine(to: pt) }
                    }
                    hex.closeSubpath()
                    context.fill(
                        hex,
                        with: .linearGradient(
                            Gradient(colors: dark ? [Color(hex: 0x3D5272), Color(hex: 0x162234)] : [Color(hex: 0xFFFFFF), Color(hex: 0x8FA0B5)]),
                            startPoint: CGPoint(x: bx - r, y: by - r),
                            endPoint: CGPoint(x: bx + r, y: by + r)
                        )
                    )
                    context.stroke(hex, with: .color(Color.black.opacity(dark ? 0.50 : 0.25)), lineWidth: 0.6)
                }

                // Subtle telemetry scanlines confined to the right projection field
                var grid = Path()
                for y in stride(from: CGFloat(58), to: h - 46, by: 28) {
                    grid.move(to: CGPoint(x: w * 0.60, y: y))
                    grid.addLine(to: CGPoint(x: w - 12, y: y))
                }
                context.stroke(grid, with: .color(hud.opacity(dark ? 0.05 : 0.045)), lineWidth: 0.6)

                // J.A.R.V.I.S. concentric holographic rings
                let origin = CGPoint(x: w * 0.82, y: h * 0.58)
                let radii: [(CGFloat, [CGFloat], Double, CGFloat, Color)] = [
                    (156, [44, 14, 10, 14], dark ? 0.21 : 0.16, 1.3, hud),
                    (126, [18, 8], dark ? 0.17 : 0.13, 0.9, hud),
                    (96, [60, 18, 6, 18], dark ? 0.25 : 0.20, 1.4, gold),
                    (66, [24, 10], dark ? 0.28 : 0.21, 1.1, hud),
                    (38, [], dark ? 0.21 : 0.15, 0.9, hud)
                ]
                for (r, dash, alpha, lw, col) in radii {
                    let circle = Path(ellipseIn: CGRect(x: origin.x - r, y: origin.y - r, width: r * 2, height: r * 2))
                    if dash.isEmpty {
                        context.stroke(circle, with: .color(col.opacity(alpha)), lineWidth: lw)
                    } else {
                        context.stroke(circle, with: .color(col.opacity(alpha)), style: StrokeStyle(lineWidth: lw, dash: dash))
                    }
                }

                // Perspective-tilted 3D holographic orbital ellipses
                for (angle, rx, ry, col, alpha) in [
                    (0.42, CGFloat(138), CGFloat(52), hud, dark ? 0.24 : 0.16),
                    (-0.56, CGFloat(112), CGFloat(40), gold, dark ? 0.22 : 0.18)
                ] {
                    var tilt = context
                    tilt.translateBy(x: origin.x, y: origin.y)
                    tilt.rotate(by: .radians(angle))
                    tilt.stroke(
                        Path(ellipseIn: CGRect(x: -rx, y: -ry, width: rx * 2, height: ry * 2)),
                        with: .color(col.opacity(alpha)),
                        style: StrokeStyle(lineWidth: 1.0, dash: [22, 8])
                    )
                }

                // Luminous segmented Arc energy wedges
                for seg in [0, 2, 5, 7] {
                    let a0 = Angle.degrees(Double(seg) * 45 - 12)
                    let a1 = Angle.degrees(Double(seg) * 45 + 16)
                    var wedge = Path()
                    wedge.addArc(center: origin, radius: 52, startAngle: a0, endAngle: a1, clockwise: false)
                    context.stroke(wedge, with: .color(hud.opacity(dark ? 0.34 : 0.24)), lineWidth: 3.8)
                }

                // Radial degree tick ring
                var ticks = Path()
                for i in 0..<36 {
                    let a = CGFloat(i) * (.pi * 2 / 36)
                    let r0: CGFloat = i.isMultiple(of: 3) ? 105 : 109
                    let r1: CGFloat = 115
                    ticks.move(to: CGPoint(x: origin.x + cos(a) * r0, y: origin.y + sin(a) * r0))
                    ticks.addLine(to: CGPoint(x: origin.x + cos(a) * r1, y: origin.y + sin(a) * r1))
                }
                context.stroke(ticks, with: .color(hud.opacity(dark ? 0.24 : 0.18)), lineWidth: 0.85)

                // Holographic telemetry callout leader & glowing node
                let nodePt = CGPoint(x: origin.x - 118, y: origin.y - 68)
                var leader = Path()
                leader.move(to: CGPoint(x: origin.x - 66, y: origin.y - 38))
                leader.addLine(to: nodePt)
                leader.addLine(to: CGPoint(x: nodePt.x - 32, y: nodePt.y))
                context.stroke(leader, with: .color(gold.opacity(dark ? 0.34 : 0.28)), lineWidth: 0.9)
                context.fill(
                    Path(ellipseIn: CGRect(x: nodePt.x - 2.5, y: nodePt.y - 2.5, width: 5, height: 5)),
                    with: .color(hud.opacity(dark ? 0.65 : 0.45))
                )

                var axis = Path()
                axis.move(to: CGPoint(x: origin.x - 168, y: origin.y))
                axis.addLine(to: CGPoint(x: origin.x - 48, y: origin.y))
                axis.move(to: CGPoint(x: origin.x, y: origin.y - 168))
                axis.addLine(to: CGPoint(x: origin.x, y: origin.y - 48))
                context.stroke(axis, with: .color(hud.opacity(dark ? 0.16 : 0.13)), style: StrokeStyle(lineWidth: 0.8, dash: [6, 4]))

                // Sculpted metallic crimson-gold side flank plates with specular metallic gradient
                var leftFlank = Path()
                leftFlank.move(to: CGPoint(x: 0, y: h * 0.22))
                leftFlank.addLine(to: CGPoint(x: 6, y: h * 0.25))
                leftFlank.addLine(to: CGPoint(x: 6, y: h * 0.72))
                leftFlank.addLine(to: CGPoint(x: 0, y: h * 0.75))
                leftFlank.closeSubpath()
                context.fill(
                    leftFlank,
                    with: .linearGradient(
                        Gradient(colors: [Color(hex: 0xEF4B4E).opacity(0.85), crimson, Color(hex: 0x6E0E14)]),
                        startPoint: CGPoint(x: 0, y: h * 0.22),
                        endPoint: CGPoint(x: 6, y: h * 0.75)
                    )
                )
                context.stroke(leftFlank, with: .color(gold.opacity(dark ? 0.88 : 0.92)), lineWidth: 1.0)

                var rightFlank = Path()
                rightFlank.move(to: CGPoint(x: w, y: h * 0.16))
                rightFlank.addLine(to: CGPoint(x: w - 5, y: h * 0.19))
                rightFlank.addLine(to: CGPoint(x: w - 5, y: h * 0.36))
                rightFlank.addLine(to: CGPoint(x: w, y: h * 0.39))
                rightFlank.closeSubpath()
                context.fill(
                    rightFlank,
                    with: .linearGradient(
                        Gradient(colors: [Color(hex: 0xFFF2B2), gold, Color(hex: 0x9C6818)]),
                        startPoint: CGPoint(x: w - 5, y: h * 0.16),
                        endPoint: CGPoint(x: w, y: h * 0.39)
                    )
                )

                // Crisp HUD target reticles
                var reticles = Path()
                reticles.move(to: CGPoint(x: 10, y: h - 22)); reticles.addLine(to: CGPoint(x: 10, y: h - 10)); reticles.addLine(to: CGPoint(x: 22, y: h - 10))
                reticles.move(to: CGPoint(x: w - 22, y: 10)); reticles.addLine(to: CGPoint(x: w - 10, y: 10)); reticles.addLine(to: CGPoint(x: w - 10, y: 22))
                context.stroke(reticles, with: .color(hud.opacity(dark ? 0.38 : 0.26)), lineWidth: 1.0)
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: dark
                            ? [hud.opacity(0.36), gold.opacity(0.28), crimson.opacity(0.32)]
                            : [crimson.opacity(0.24), gold.opacity(0.42), hud.opacity(0.26)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
                .padding(0.5)
        }
    }

    private var wukongBackdrop: some View {
        let dark = palette.isDark
        let gold = skin.foil
        let brightGold = Color(hex: 0xFFF2B2)
        let cinnabar = Color(hex: 0xB8251C)
        return ZStack {
            // 1. Radiant 24K Gilded Gold-Leaf Silk / Royal Lacquer Base (鎏金宣锦 / 黑漆洒金)
            LinearGradient(
                stops: dark
                    ? [
                        .init(color: Color(hex: 0x281C11), location: 0.0),
                        .init(color: palette.paper, location: 0.35),
                        .init(color: Color(hex: 0x22170D), location: 0.65),
                        .init(color: Color(hex: 0x100B07), location: 1.0)
                    ]
                    : [
                        .init(color: Color(hex: 0xFFF9E6), location: 0.0),
                        .init(color: Color(hex: 0xF7E7BE), location: 0.36),
                        .init(color: Color(hex: 0xFDF4D9), location: 0.66),
                        .init(color: Color(hex: 0xEED7A0), location: 1.0)
                    ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // 2. Cached seamless imperial silk weave + scattered 24K gold-leaf flecks (洒金)
            CollabTextureView(kind: .gildedSilk(dark: dark))
                .equatable()
                .opacity(dark ? 0.58 : 0.65)

            // 3. Volumetric Heavenly Golden Radiance fanning from upper-right (天宫金光)
            RadialGradient(
                colors: dark
                    ? [Color(hex: 0xFFE073).opacity(0.22), Color(hex: 0xE58E22).opacity(0.08), Color(hex: 0xE58E22).opacity(0)]
                    : [Color(hex: 0xFFE88A).opacity(0.45), Color(hex: 0xF5BE3D).opacity(0.16), Color(hex: 0xF5BE3D).opacity(0)],
                center: UnitPoint(x: 0.84, y: 0.14),
                startRadius: 8,
                endRadius: 270
            )

            // 4. Mythic celestial cloud mist, gilded ruyi cloud filigree, flowing scarlet-gold silk ribbons,
            // and mist-veiled 3D Ruyi Jingu Bang
            Canvas { context, size in
                let w = size.width
                let h = size.height

                // Volumetric diagonal golden sunbeams from upper-right
                for i in 0..<4 {
                    let spread = CGFloat(i) * 0.14
                    var ray = Path()
                    ray.move(to: CGPoint(x: w, y: 0))
                    ray.addLine(to: CGPoint(x: w * (0.14 + spread), y: h))
                    ray.addLine(to: CGPoint(x: w * (0.24 + spread), y: h))
                    ray.closeSubpath()
                    context.fill(ray, with: .color(brightGold.opacity(dark ? 0.042 : 0.12)))
                }

                // Ethereal celestial mist pools (fade to matching-hue 0-alpha so no gray fringes appear)
                let mistColor = dark ? Color(hex: 0xE8B44C) : Color(hex: 0xFFFDF5)
                for (cx, cy, r, a) in [
                    (w * 0.78, h * 0.86, CGFloat(130), dark ? 0.08 : 0.36),
                    (w * 0.45, h * 0.94, CGFloat(120), dark ? 0.06 : 0.30),
                    (w * 0.88, h * 0.52, CGFloat(110), dark ? 0.05 : 0.24)
                ] {
                    context.fill(
                        Path(ellipseIn: CGRect(x: cx - r, y: cy - r * 0.7, width: r * 2, height: r * 1.4)),
                        with: .radialGradient(
                            Gradient(colors: [mistColor.opacity(a), mistColor.opacity(0)]),
                            center: CGPoint(x: cx, y: cy),
                            startRadius: 4,
                            endRadius: r
                        )
                    )
                }

                // Slender flowing Scarlet-Gold Silk Ribbons (大圣红绫飘带) dancing along right flank
                for idx in 0..<2 {
                    let shift = CGFloat(idx) * 14
                    var ribbon = Path()
                    ribbon.move(to: CGPoint(x: w * 0.82 + shift * 0.4, y: 0))
                    ribbon.addCurve(
                        to: CGPoint(x: w * 0.92 - shift * 0.3, y: h * 0.48),
                        control1: CGPoint(x: w * 0.99, y: h * 0.16),
                        control2: CGPoint(x: w * 0.78, y: h * 0.34)
                    )
                    ribbon.addCurve(
                        to: CGPoint(x: w * 0.58 + shift, y: h),
                        control1: CGPoint(x: w * 0.98, y: h * 0.68),
                        control2: CGPoint(x: w * 0.78, y: h * 0.86)
                    )
                    context.stroke(
                        ribbon,
                        with: .linearGradient(
                            Gradient(colors: [
                                cinnabar.opacity(dark ? 0.42 : 0.24),
                                gold.opacity(dark ? 0.48 : 0.36),
                                cinnabar.opacity(dark ? 0.32 : 0.18)
                            ]),
                            startPoint: CGPoint(x: w * 0.8, y: 0),
                            endPoint: CGPoint(x: w * 0.6, y: h)
                        ),
                        style: StrokeStyle(lineWidth: idx == 0 ? 3.2 : 1.6, lineCap: .round)
                    )
                }

                // Radiant Immortal Sun-Halo (大圣烈焰金轮) behind Ruyi Jingu Bang
                let sunCenter = CGPoint(x: w * 0.74, y: h * 0.66)
                context.fill(
                    Path(ellipseIn: CGRect(x: sunCenter.x - 76, y: sunCenter.y - 76, width: 152, height: 152)),
                    with: .radialGradient(
                        Gradient(colors: [
                            Color(hex: 0xFFE680).opacity(dark ? 0.18 : 0.28),
                            cinnabar.opacity(dark ? 0.08 : 0.06),
                            cinnabar.opacity(0)
                        ]),
                        center: sunCenter, startRadius: 6, endRadius: 76
                    )
                )
                context.stroke(
                    Path(ellipseIn: CGRect(x: sunCenter.x - 56, y: sunCenter.y - 56, width: 112, height: 112)),
                    with: .color(gold.opacity(dark ? 0.30 : 0.34)),
                    style: StrokeStyle(lineWidth: 1.1, dash: [24, 10])
                )

                // 3D-shaded Diagonal Ruyi Jingu Bang suspended in mist
                var rodCtx = context
                rodCtx.translateBy(x: w * 0.72, y: h * 0.67)
                rodCtx.rotate(by: .radians(-0.62))
                let rodLen: CGFloat = 224
                let rodW: CGFloat = 11
                let shaft = Path(roundedRect: CGRect(x: -rodLen / 2, y: -rodW / 2, width: rodLen, height: rodW), cornerRadius: 4.5)
                rodCtx.fill(
                    shaft,
                    with: .linearGradient(
                        Gradient(colors: [
                            Color(hex: 0xE63D2C).opacity(dark ? 0.48 : 0.34),
                            cinnabar.opacity(dark ? 0.38 : 0.24),
                            Color(hex: 0x5E0E08).opacity(dark ? 0.42 : 0.26)
                        ]),
                        startPoint: CGPoint(x: 0, y: -rodW / 2),
                        endPoint: CGPoint(x: 0, y: rodW / 2)
                    )
                )
                rodCtx.stroke(shaft, with: .color(gold.opacity(dark ? 0.48 : 0.42)), lineWidth: 0.9)
                for capX in [-rodLen / 2, rodLen / 2 - 38] {
                    let cap = Path(roundedRect: CGRect(x: capX, y: -rodW / 2 - 1.3, width: 38, height: rodW + 2.6), cornerRadius: 3.5)
                    rodCtx.fill(
                        cap,
                        with: .linearGradient(
                            Gradient(colors: [
                                Color(hex: 0xFFF5BC).opacity(dark ? 0.64 : 0.58),
                                gold.opacity(dark ? 0.52 : 0.46),
                                Color(hex: 0x8F5D10).opacity(dark ? 0.48 : 0.40)
                            ]),
                            startPoint: CGPoint(x: capX, y: -7),
                            endPoint: CGPoint(x: capX, y: 7)
                        )
                    )
                    rodCtx.stroke(cap, with: .color(brightGold.opacity(dark ? 0.66 : 0.60)), lineWidth: 0.95)
                }

                // Multi-lobed luminous golden-ivory auspicious cloud wisp gently veiling lower-middle of staff
                var wispCtx = context
                wispCtx.translateBy(x: w * 0.56, y: h * 0.72)
                wispCtx.scaleBy(x: 1.55, y: 1.45)
                let cloudFillColor = dark ? Color(hex: 0x2F2316) : Color(hex: 0xFFFDF2)
                var puffCloud = Path()
                puffCloud.addEllipse(in: CGRect(x: 6, y: -4, width: 38, height: 14))
                puffCloud.addEllipse(in: CGRect(x: 18, y: -9, width: 28, height: 14))
                puffCloud.addEllipse(in: CGRect(x: 34, y: -5, width: 22, height: 11))
                wispCtx.fill(puffCloud, with: .color(cloudFillColor.opacity(dark ? 0.28 : 0.46)))
                wispCtx.stroke(HeroPaths.auspiciousCloud, with: .color((dark ? brightGold : gold).opacity(dark ? 0.26 : 0.42)), style: StrokeStyle(lineWidth: 0.95, lineCap: .round, lineJoin: .round))

                // Traditional Chinese Ruyi Auspicious Cloud-Scroll Filigree (鎏金祥云纹) in quiet corners
                let cloudStroke = (dark ? brightGold : gold).opacity(dark ? 0.30 : 0.44)
                let cloudCorners: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
                    (12, h - 12, 1.0, 1.0),
                    (w - 14, h - 14, -1.0, 1.0),
                    (w - 14, 52, -0.85, -0.85)
                ]
                for (tx, ty, sx, sy) in cloudCorners {
                    var cc = context
                    cc.translateBy(x: tx, y: ty)
                    cc.scaleBy(x: sx, y: sy)
                    cc.stroke(HeroPaths.auspiciousCloud, with: .color(cloudStroke), style: StrokeStyle(lineWidth: 1.15, lineCap: .round, lineJoin: .round))
                }

                // Floating immortal golden spirit-motes (金尘仙气)
                for (ex, ey, er) in [
                    (sunCenter.x - 56, sunCenter.y + 38, CGFloat(2.2)),
                    (sunCenter.x - 28, sunCenter.y + 52, CGFloat(1.6)),
                    (sunCenter.x + 48, sunCenter.y - 44, CGFloat(2.4)),
                    (sunCenter.x + 24, sunCenter.y - 62, CGFloat(1.7)),
                    (w * 0.86, h * 0.24, CGFloat(1.8))
                ] {
                    context.fill(
                        Path(ellipseIn: CGRect(x: ex - er, y: ey - er, width: er * 2, height: er * 2)),
                        with: .color(brightGold.opacity(dark ? 0.52 : 0.56))
                    )
                }
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [gold.opacity(dark ? 0.38 : 0.56), cinnabar.opacity(dark ? 0.30 : 0.28), gold.opacity(dark ? 0.32 : 0.50)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
                .padding(0.5)
        }
    }

    private var batmanBackdrop: some View {
        let dark = palette.isDark
        let gold = skin.foil
        let steel = Color(hex: 0x6A7A92)
        return ZStack {
            LinearGradient(
                stops: dark
                    ? [
                        .init(color: Color(hex: 0x161B24), location: 0.0),
                        .init(color: palette.paper, location: 0.36),
                        .init(color: Color(hex: 0x131820), location: 0.66),
                        .init(color: Color(hex: 0x07090D), location: 1.0)
                    ]
                    : [
                        .init(color: Color(hex: 0xC3CBD6), location: 0.0),
                        .init(color: Color(hex: 0xDCE1E8), location: 0.30),
                        .init(color: Color(hex: 0xE9ECF1), location: 0.62),
                        .init(color: Color(hex: 0xD6DCE4), location: 1.0)
                    ],
                startPoint: .top,
                endPoint: .bottom
            )

            CollabTextureView(kind: .carbonKevlar(dark: dark))
                .equatable()
                .opacity(dark ? 0.26 : 0.14)

            // Night: the Bat-Signal thrown from a Gotham rooftop. Day: an overcast Gotham with no signal.
            Canvas { context, size in
                let w = size.width
                let h = size.height
                let skyline = GothamSkyline(width: w, baseline: h, scale: min(1, max(0.62, (h - 240) / 200)))

                var rain = Path()
                for i in 0..<16 {
                    let rx = w * (0.30 + CGFloat(i) * 0.045)
                    let ry = CGFloat((i * 37) % 170) + 48
                    let len = CGFloat(18 + (i % 4) * 8)
                    rain.move(to: CGPoint(x: rx, y: ry))
                    rain.addLine(to: CGPoint(x: rx - len * 0.28, y: ry + len))
                }
                context.stroke(
                    rain,
                    with: .color((dark ? Color(hex: 0x9FB2CC) : Color(hex: 0x3D495C)).opacity(dark ? 0.10 : 0.12)),
                    style: StrokeStyle(lineWidth: 0.65, lineCap: .round)
                )

                if dark {
                    let spot = CGPoint(x: w * 0.70, y: max(titlebarHeight + 60, h * 0.27))
                    let source = skyline.searchlight
                    let dx = spot.x - source.x, dy = spot.y - source.y
                    let len = max(1, hypot(dx, dy))
                    let px = -dy / len, py = dx / len
                    var beam = Path()
                    beam.move(to: CGPoint(x: source.x - px * 3, y: source.y - py * 3))
                    beam.addLine(to: CGPoint(x: spot.x - px * 50, y: spot.y - py * 50))
                    beam.addLine(to: CGPoint(x: spot.x + px * 50, y: spot.y + py * 50))
                    beam.addLine(to: CGPoint(x: source.x + px * 3, y: source.y + py * 3))
                    beam.closeSubpath()
                    context.fill(beam, with: .linearGradient(
                        Gradient(colors: [Color(hex: 0xFFF0A6).opacity(0.20), gold.opacity(0.07), gold.opacity(0.03)]),
                        startPoint: source, endPoint: spot
                    ))

                    let disc = CGRect(x: spot.x - 68, y: spot.y - 46, width: 136, height: 92)
                    context.fill(Path(ellipseIn: disc), with: .radialGradient(
                        Gradient(colors: [Color(hex: 0xFFF0A6).opacity(0.24), gold.opacity(0.12), gold.opacity(0)]),
                        center: spot, startRadius: 4, endRadius: 68
                    ))
                    context.stroke(Path(ellipseIn: CGRect(x: spot.x - 46, y: spot.y - 29, width: 92, height: 58)),
                                   with: .color(gold.opacity(0.24)), lineWidth: 1.0)
                    let bat = BatmanGlyph.batPath(in: CGRect(x: spot.x - 40, y: spot.y - 23, width: 80, height: 46))
                    context.fill(bat, with: .color(Color(hex: 0x05070A).opacity(0.58)))
                    context.stroke(bat, with: .color(Color(hex: 0xFFF2B8).opacity(0.18)), lineWidth: 0.6)
                } else {
                    for (x, y, width) in [(w * 0.60, h * 0.17, CGFloat(24)), (w * 0.74, h * 0.12, CGFloat(16)), (w * 0.82, h * 0.21, CGFloat(12))] {
                        context.fill(BatmanGlyph.batPath(in: CGRect(x: x, y: y, width: width, height: width * 0.56)),
                                     with: .color(Color(hex: 0x1A202C).opacity(0.34)))
                    }
                    let fogTop = skyline.top - 30
                    context.fill(Path(CGRect(x: 0, y: fogTop, width: w, height: h - fogTop)), with: .linearGradient(
                        Gradient(colors: [Color.white.opacity(0), Color.white.opacity(0.4), Color.white.opacity(0)]),
                        startPoint: CGPoint(x: 0, y: fogTop), endPoint: CGPoint(x: 0, y: skyline.top + 40)
                    ))
                }

                context.fill(skyline.far, with: .color((dark ? Color(hex: 0x1A2130) : Color(hex: 0x8C97A8)).opacity(dark ? 0.7 : 0.2)))
                context.fill(skyline.near, with: .color((dark ? Color(hex: 0x05070A) : Color(hex: 0x2E3748)).opacity(dark ? 0.86 : 0.42)))
                if dark {
                    for window in skyline.windows {
                        context.fill(Path(window), with: .color(gold.opacity(0.5)))
                    }
                }
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: dark
                            ? [steel.opacity(0.42), gold.opacity(0.32), steel.opacity(0.36)]
                            : [Color(hex: 0x1E2534).opacity(0.28), gold.opacity(0.45), steel.opacity(0.30)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
                .padding(0.5)
        }
    }
}

/// Gothic Gotham rooftops along the bottom of the page: spires, stepped crowns and a searchlight
/// roof. The tallest tops reach just above the link field so the writing area stays open.
struct GothamSkyline {
    var near = Path()
    var far = Path()
    var windows: [CGRect] = []
    var searchlight = CGPoint.zero
    var top: CGFloat = .infinity

    /// `scale` shortens the towers in short windows so the rooftops stay near the link field.
    init(width w: CGFloat, baseline: CGFloat, scale: CGFloat = 1) {
        let ground = baseline
        let widths: [CGFloat] = [24, 15, 32, 18, 27, 13, 36, 21, 16, 30, 19, 25]
        let heights: [CGFloat] = [86, 108, 94, 128, 100, 90, 118, 104, 136, 98, 112, 92]
        var x: CGFloat = -4
        var index = 0
        while x < w + 4 {
            let bw = widths[index % widths.count]
            let bh = heights[index % heights.count] * scale
            let roof = ground - bh
            near.addRect(CGRect(x: x, y: roof, width: bw, height: bh))
            switch index % 4 {
            case 0:
                near.addLines([CGPoint(x: x + 2, y: roof), CGPoint(x: x + bw / 2, y: roof - 22), CGPoint(x: x + bw - 2, y: roof)])
                near.closeSubpath()
            case 1:
                near.addRect(CGRect(x: x + bw * 0.45, y: roof - 12, width: 1.4, height: 12))
            case 2:
                near.addRect(CGRect(x: x + 4, y: roof - 6, width: bw - 8, height: 6))
                near.addRect(CGRect(x: x + 8, y: roof - 11, width: bw - 16, height: 5))
            default:
                for spire in [x + 3, x + bw - 7] {
                    near.addLines([CGPoint(x: spire, y: roof), CGPoint(x: spire + 2, y: roof - 12), CGPoint(x: spire + 4, y: roof)])
                    near.closeSubpath()
                }
            }
            if index == 6 {
                searchlight = CGPoint(x: x + bw * 0.5, y: roof - 12)
                near.addRect(CGRect(x: x + bw * 0.5 - 3, y: roof - 12, width: 6, height: 12))
            }
            top = min(top, roof)
            var wy = roof + 8
            var row = 0
            while wy < ground - 60 {
                for col in 0..<max(1, Int(bw / 7)) where Sketch.noise(index * 97 + row, col) > 0.35 {
                    windows.append(CGRect(x: x + 3 + CGFloat(col) * 7, y: wy, width: 2.2, height: 3))
                }
                wy += 9
                row += 1
            }
            far.addRect(CGRect(x: x + bw * 0.4, y: roof - 22 - CGFloat(index % 3) * 6, width: bw * 0.9, height: bh + 22))
            x += bw + (index % 3 == 0 ? 3 : 1)
            index += 1
        }
        if searchlight == .zero { searchlight = CGPoint(x: w * 0.3, y: top) }
    }
}
/// Brushed titanium HUD nameplate for Iron Man (`MARK 85`).
struct IronManTitleEmblem: View {
    let dark: Bool

    var body: some View {
        let shape = StarkArmorShape(chamfer: 5)
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 0.5)
                .fill(dark ? HeroSkin.ironMan.display : Color(hex: 0xB81D24))
                .frame(width: 7, height: 1.6)
            Text("MARK 85")
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .tracking(1.1)
                .foregroundStyle(dark ? HeroSkin.ironMan.display : Color(hex: 0x1A5E7A))
            RoundedRectangle(cornerRadius: 0.5)
                .fill(HeroSkin.ironMan.foil)
                .frame(width: 7, height: 1.6)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background {
            shape.fill(
                LinearGradient(
                    colors: dark
                        ? [Color(hex: 0x1D2C42), Color(hex: 0x111A29)]
                        : [Color(hex: 0xFFFFFF), Color(hex: 0xDCE5F0)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
        .overlay(
            shape.strokeBorder(
                LinearGradient(
                    colors: dark
                        ? [HeroSkin.ironMan.display.opacity(0.65), HeroSkin.ironMan.foil.opacity(0.45)]
                        : [Color(hex: 0xB81D24).opacity(0.32), HeroSkin.ironMan.foil.opacity(0.75)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 0.9
            )
        )
        .overlay(
            shape.inset(by: 1.3)
                .strokeBorder(Color.white.opacity(dark ? 0.12 : 0.72), lineWidth: 0.5)
        )
        .allowsHitTesting(false)
    }
}

/// Classical gilded Xuan-silk plaque nameplate with miniature cloud-ears for Sun Wukong (`齊天大聖`).
struct WukongTitleEmblem: View {
    let dark: Bool

    var body: some View {
        let gold = HeroSkin.wukong.foil
        let cinnabar = Color(hex: 0xA6231B)
        let shape = WukongPlaqueShape(notch: 3.5)
        HStack(spacing: 4) {
            Circle()
                .fill(dark ? gold : cinnabar)
                .frame(width: 3.2, height: 3.2)
            Text("齊天大聖")
                .font(.system(size: 11.5, weight: .semibold, design: .serif))
                .tracking(2)
                .foregroundStyle(dark ? Color(hex: 0xFFD978) : cinnabar)
            Circle()
                .fill(dark ? gold : cinnabar)
                .frame(width: 3.2, height: 3.2)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 3)
        .background {
            shape.fill(
                LinearGradient(
                    colors: dark
                        ? [Color(hex: 0x2D2218), Color(hex: 0x1C150F)]
                        : [Color(hex: 0xFFFDF5), Color(hex: 0xF5E3BA)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
        .overlay(shape.strokeBorder(gold.opacity(dark ? 0.58 : 0.78), lineWidth: 0.9))
        .overlay(shape.inset(by: 1.8).strokeBorder(gold.opacity(dark ? 0.28 : 0.42), lineWidth: 0.55))
        .allowsHitTesting(false)
    }
}

/// Tactical Wayne-Tech matte-carbon nameplate with miniature Bat-Emblem (`BATMAN`).
struct BatmanTitleEmblem: View {
    let dark: Bool

    var body: some View {
        let gold = HeroSkin.batman.foil
        let shape = BatmanWingShape(bevel: 5.5)
        HStack(spacing: 5) {
            BatmanGlyph(width: 13, color: dark ? gold : Color(hex: 0x1A202C))
            Text("BATMAN")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .tracking(1.4)
                .foregroundStyle(dark ? gold : Color(hex: 0x1A202C))
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 3.5)
        .background {
            shape.fill(
                LinearGradient(
                    colors: dark
                        ? [Color(hex: 0x1E2430), Color(hex: 0x10131A)]
                        : [Color(hex: 0xFFFFFF), Color(hex: 0xDDE2EB)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
        .overlay(
            shape.strokeBorder(
                LinearGradient(
                    colors: dark
                        ? [gold.opacity(0.68), Color(hex: 0x6A7A92).opacity(0.50)]
                        : [Color(hex: 0x1E2534).opacity(0.42), gold.opacity(0.85)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 0.95
            )
        )
        .allowsHitTesting(false)
    }
}

/// Tactile titlebar control surface for Iron Man, Sun Wukong, and Batman.
struct HeroControlSurface: View {
    let skin: HeroSkin
    let palette: ThemePalette
    var radius: CGFloat = 13

    var body: some View {
        switch skin {
        case .ironMan:
            let shape = StarkArmorShape(chamfer: min(6, radius * 0.48))
            ZStack {
                shape
                    .fill(Color.black.opacity(palette.isDark ? 0.52 : 0.14))
                    .offset(y: 1.2)
                shape
                    .fill(
                        LinearGradient(
                            colors: palette.isDark
                                ? [Color(hex: 0x22334C), Color(hex: 0x131D2D), Color(hex: 0x0E1622)]
                                : [Color(hex: 0xFFFFFF), Color(hex: 0xE6EDF5), Color(hex: 0xCFD9E6)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        shape.strokeBorder(
                            LinearGradient(
                                colors: palette.isDark
                                    ? [skin.display.opacity(0.60), skin.foil.opacity(0.45)]
                                    : [Color(hex: 0xAF1B22).opacity(0.32), skin.foil.opacity(0.78)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.05
                        )
                    )
                    .overlay(
                        shape.inset(by: 1.4)
                            .strokeBorder(Color.white.opacity(palette.isDark ? 0.14 : 0.82), lineWidth: 0.6)
                    )
            }
            .allowsHitTesting(false)
        case .wukong:
            let shape = WukongPlaqueShape(notch: min(4, radius * 0.34))
            ZStack {
                shape
                    .fill(Color.black.opacity(palette.isDark ? 0.45 : 0.10))
                    .offset(y: 1.1)
                shape
                    .fill(
                        LinearGradient(
                            colors: palette.isDark
                                ? [Color(hex: 0x2D2218), Color(hex: 0x1D1610)]
                                : [Color(hex: 0xFFFDF5), Color(hex: 0xF5E5BF)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        shape.strokeBorder(skin.foil.opacity(palette.isDark ? 0.54 : 0.78), lineWidth: 1.0)
                    )
                    .overlay(
                        shape.inset(by: 2.0)
                            .strokeBorder(skin.foil.opacity(palette.isDark ? 0.28 : 0.42), lineWidth: 0.6)
                    )
            }
            .allowsHitTesting(false)
        case .batman:
            let shape = BatmanWingShape(bevel: min(7, radius * 0.55))
            ZStack {
                shape
                    .fill(Color.black.opacity(palette.isDark ? 0.58 : 0.16))
                    .offset(y: 1.2)
                shape
                    .fill(
                        LinearGradient(
                            colors: palette.isDark
                                ? [Color(hex: 0x202633), Color(hex: 0x141821), Color(hex: 0x0E1117)]
                                : [Color(hex: 0xFFFFFF), Color(hex: 0xE5E9F0), Color(hex: 0xD2D8E3)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        shape.strokeBorder(
                            LinearGradient(
                                colors: palette.isDark
                                    ? [skin.foil.opacity(0.62), Color(hex: 0x6A7A92).opacity(0.45)]
                                    : [Color(hex: 0x1E2534).opacity(0.40), skin.foil.opacity(0.82)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.05
                        )
                    )
                    .overlay(
                        shape.inset(by: 1.4)
                            .strokeBorder(Color.white.opacity(palette.isDark ? 0.12 : 0.78), lineWidth: 0.55)
                    )
            }
            .allowsHitTesting(false)
        }
    }
}

/// Custom save button surface for Iron Man, Sun Wukong, and Batman.
struct HeroSaveSurface: View {
    let skin: HeroSkin
    let palette: ThemePalette
    let pressed: Bool

    var body: some View {
        switch skin {
        case .ironMan:
            let shape = StarkArmorShape(chamfer: 6)
            ZStack {
                shape
                    .fill(palette.isDark ? Color(hex: 0x0A587D) : Color(hex: 0x5E0D12))
                    .offset(y: pressed ? 0.5 : 2.2)

                shape
                    .fill(
                        LinearGradient(
                            colors: palette.isDark
                                ? [Color(hex: 0x80EEFF), palette.accent, Color(hex: 0x1798CC)]
                                : [Color(hex: 0xD62932), palette.accent, Color(hex: 0x7A1117)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .opacity(pressed ? 0.88 : 1)
                    .overlay(
                        shape.fill(
                            LinearGradient(
                                colors: [Color.white.opacity(pressed ? 0.04 : 0.24), .clear, Color.black.opacity(0.12)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    )
                    .overlay(
                        shape.strokeBorder(
                            LinearGradient(
                                colors: palette.isDark
                                    ? [Color.white.opacity(0.84), skin.display, skin.foil.opacity(0.65)]
                                    : [Color(hex: 0xFFF0AE), skin.foil, Color(hex: 0xA86E14)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.3
                        )
                    )
                    .overlay(
                        shape.inset(by: 2.2)
                            .strokeBorder(Color.white.opacity(pressed ? 0.12 : 0.30), lineWidth: 0.65)
                    )
            }
            .shadow(
                color: (palette.isDark ? skin.display : palette.accent).opacity(pressed ? 0.12 : 0.34),
                radius: pressed ? 1.5 : 4.5, y: pressed ? 0 : 1.5
            )
            .allowsHitTesting(false)
        case .wukong:
            let shape = WukongPlaqueShape(notch: 4)
            ZStack {
                shape
                    .fill(palette.isDark ? Color(hex: 0x7E520A) : Color(hex: 0x5C110C))
                    .offset(y: pressed ? 0.5 : 2.2)

                shape
                    .fill(
                        LinearGradient(
                            colors: palette.isDark
                                ? [Color(hex: 0xFFE285), palette.accent, Color(hex: 0xB87E18)]
                                : [Color(hex: 0xC62F24), palette.accent, Color(hex: 0x7D1812)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .opacity(pressed ? 0.88 : 1)
                    .overlay(
                        shape.fill(
                            LinearGradient(
                                colors: [Color.white.opacity(pressed ? 0.04 : 0.20), .clear, Color.black.opacity(0.10)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    )
                    .overlay(
                        shape.strokeBorder(
                            palette.isDark ? Color(hex: 0xFFF4C2).opacity(0.82) : Color(hex: 0xFFE08C),
                            lineWidth: 1.2
                        )
                    )
                    .overlay(
                        shape.inset(by: 2.6)
                            .strokeBorder(palette.onAccent.opacity(0.62), lineWidth: 0.75)
                    )
            }
            .shadow(
                color: (palette.isDark ? skin.foil : palette.accent).opacity(pressed ? 0.10 : 0.28),
                radius: pressed ? 1 : 3.5, y: pressed ? 0 : 1.2
            )
            .allowsHitTesting(false)
        case .batman:
            let shape = BatmanWingShape(bevel: 6.5)
            ZStack {
                shape
                    .fill(palette.isDark ? Color(hex: 0x8F6B10) : Color(hex: 0x0A0D12))
                    .offset(y: pressed ? 0.5 : 2.2)

                shape
                    .fill(
                        LinearGradient(
                            colors: palette.isDark
                                ? [Color(hex: 0xFFE484), palette.accent, Color(hex: 0xC49622)]
                                : [Color(hex: 0x303A4E), palette.accent, Color(hex: 0x11151E)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .opacity(pressed ? 0.88 : 1)
                    .overlay(
                        shape.fill(
                            LinearGradient(
                                colors: [Color.white.opacity(pressed ? 0.04 : 0.22), .clear, Color.black.opacity(0.14)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    )
                    .overlay(
                        shape.strokeBorder(
                            LinearGradient(
                                colors: palette.isDark
                                    ? [Color(hex: 0xFFF7C8), skin.foil]
                                    : [Color(hex: 0xFFE388), skin.foil, Color(hex: 0x9C7516)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.25
                        )
                    )
                    .overlay(
                        shape.inset(by: 2.2)
                            .strokeBorder(Color.white.opacity(pressed ? 0.08 : 0.22), lineWidth: 0.6)
                    )
            }
            .shadow(
                color: (palette.isDark ? skin.foil : Color.black).opacity(pressed ? 0.12 : 0.32),
                radius: pressed ? 1.5 : 4.5, y: pressed ? 0 : 1.5
            )
            .allowsHitTesting(false)
        }
    }
}

/// Compact Arc Reactor glyph kept solely for the Iron Man collaboration cover card.
struct ArcReactorGauge: View {
    let count: Int
    let ink: Color

    var body: some View {
        Canvas { context, size in
            let radius = min(size.width, size.height) / 2
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let filled = min(16, max(1, (count + 62) * 16 / 1_000))
            context.fill(
                Path(ellipseIn: CGRect(x: center.x - radius * 0.72, y: center.y - radius * 0.72, width: radius * 1.44, height: radius * 1.44)),
                with: .radialGradient(
                    Gradient(colors: [ink.opacity(0.32), .clear]),
                    center: center, startRadius: 0, endRadius: radius * 0.72
                )
            )
            for index in 0..<16 {
                let angle = Double(index) * 22.5 - 90
                var segment = Path()
                segment.addArc(center: center, radius: radius - 1.5, startAngle: .degrees(angle + 3),
                               endAngle: .degrees(angle + 19), clockwise: false)
                context.stroke(segment, with: .color(ink.opacity(index < filled ? 1 : 0.24)), lineWidth: 1.8)
            }
            let core = HeroPaths.polygon([(0, -0.48), (0.46, 0.30), (-0.46, 0.30)])
                .applying(CGAffineTransform(scaleX: radius, y: radius))
                .applying(CGAffineTransform(translationX: center.x, y: center.y))
            context.fill(core, with: .color(ink.opacity(0.22)))
            context.stroke(core, with: .color(ink), style: StrokeStyle(lineWidth: 1.4, lineJoin: .round))
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

private enum HeroPaths {
    static func polygon(_ points: [(CGFloat, CGFloat)], closed: Bool = true) -> Path {
        Path { path in
            path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
            if closed { path.closeSubpath() }
        }
    }

    static let auspiciousCloud = Path { path in
        path.move(to: CGPoint(x: 0, y: 4))
        path.addQuadCurve(to: CGPoint(x: 13, y: 2), control: CGPoint(x: 5, y: -1))
        path.addCurve(to: CGPoint(x: 31, y: 0), control1: CGPoint(x: 13, y: -10), control2: CGPoint(x: 29, y: -10))
        path.addQuadCurve(to: CGPoint(x: 44, y: 0), control: CGPoint(x: 38, y: -7))
        path.addQuadCurve(to: CGPoint(x: 55, y: 4), control: CGPoint(x: 50, y: 0))
        path.addLine(to: CGPoint(x: 21, y: 4))
        path.addQuadCurve(to: CGPoint(x: 16, y: 0.8), control: CGPoint(x: 14, y: 4.5))
    }
}
