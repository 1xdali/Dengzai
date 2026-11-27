import AppKit
import SwiftUI

enum BookPalette {
    static let room = Color(red: 0.115, green: 0.084, blue: 0.068)
    static let gold = Color(red: 0.84, green: 0.69, blue: 0.43)
    static let cream = Color(red: 0.96, green: 0.89, blue: 0.76)
    static let ink = Color(red: 0.24, green: 0.15, blue: 0.09)
    static let muted = Color(red: 0.77, green: 0.69, blue: 0.59)
    static func serif(_ size: CGFloat, script: BookScript = .simplified) -> Font { .custom(script == .traditional ? "Songti TC" : "Songti SC", size: size, relativeTo: .body) }
}

struct BookGrain: View {
    let leather: Bool
    var body: some View {
        Canvas { context, size in
            var seed: UInt64 = 2719
            func next() -> CGFloat {
                seed = seed &* 2862933555777941757 &+ 3037000493
                return CGFloat((seed >> 40) & 65535) / 65535
            }
            var light = Path(), dark = Path()
            for index in 0..<(leather ? 5700 : 2500) {
                let x = next() * size.width, y = next() * size.height, length = next()
                let mark = CGRect(x: x, y: y, width: 0.35 + length * 1.45, height: 0.4 + length * 0.65)
                if index.isMultiple(of: 3) { light.addEllipse(in: mark) } else { dark.addEllipse(in: mark) }
            }
            context.fill(light, with: .color(.white.opacity(leather ? 0.11 : 0.10)))
            context.fill(dark, with: .color(.black.opacity(leather ? 0.22 : 0.045)))
        }
    }
}

private struct BookEngraving: View {
    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            for radius in [24.0, 31.0, 43.0] {
                context.stroke(Path(ellipseIn: .init(x: center.x-radius, y: center.y-radius, width: radius*2, height: radius*2)),
                               with: .color(BookPalette.gold.opacity(radius == 31 ? 0.8 : 0.43)), lineWidth: 0.65)
            }
            var rays = Path()
            for spoke in 0..<24 {
                let angle = Double(spoke) * .pi / 12
                let inner = spoke.isMultiple(of: 3) ? 34.0 : 38.0
                rays.move(to: CGPoint(x: center.x + cos(angle)*inner, y: center.y + sin(angle)*inner))
                rays.addLine(to: CGPoint(x: center.x + cos(angle)*41, y: center.y + sin(angle)*41))
            }
            var star = Path()
            for tip in 0..<16 {
                let radius: Double = tip.isMultiple(of: 2) ? (tip.isMultiple(of: 4) ? 20 : 13) : 4
                let angle = Double(tip) * .pi / 8
                let point = CGPoint(x: center.x + cos(angle)*radius, y: center.y + sin(angle)*radius)
                if tip == 0 { star.move(to: point) } else { star.addLine(to: point) }
            }
            star.closeSubpath()
            context.stroke(rays, with: .color(BookPalette.gold.opacity(0.62)), lineWidth: 0.6)
            context.fill(star, with: .color(BookPalette.gold))
        }.frame(width: 94, height: 94)
    }
}

struct BookCover: View {
    let script: BookScript
    var language: AppLanguage = AppLocalization.shared.current

    private func coverText(_ localized: String) -> String {
        language == .simplifiedChinese ? script.display(localized) : localized
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7).fill(LinearGradient(colors: [Color(red: 0.31, green: 0.12, blue: 0.095),
                    Color(red: 0.20, green: 0.072, blue: 0.06), Color(red: 0.11, green: 0.043, blue: 0.036)], startPoint: .topLeading, endPoint: .bottomTrailing))
            BookGrain(leather: true)
            HStack(spacing: 0) {
                LinearGradient(colors: [.black.opacity(0.52), .white.opacity(0.07), .black.opacity(0.23), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 17)
                Spacer()
            }
            RoundedRectangle(cornerRadius: 7).strokeBorder(BookPalette.gold.opacity(0.32), lineWidth: 1)
            RoundedRectangle(cornerRadius: 3).strokeBorder(BookPalette.gold.opacity(0.68), lineWidth: 0.8).padding(.init(top: 14, leading: 24, bottom: 14, trailing: 15))
            RoundedRectangle(cornerRadius: 2).strokeBorder(BookPalette.gold.opacity(0.27), lineWidth: 0.7).padding(.init(top: 18, leading: 28, bottom: 18, trailing: 19))
            VStack(spacing: 0) {
                Text(coverText(L("心  问"))).font(language == .english ? .custom("Baskerville", size: 11, relativeTo: .caption) : BookPalette.serif(12, script: script)).tracking(2).padding(.top, 25)
                Text(coverText(L("答案之书")))
                    .font(language == .english ? .custom("Baskerville", size: 22, relativeTo: .title) : BookPalette.serif(35, script: script))
                    .multilineTextAlignment(.center)
                    .tracking(language == .english ? 1 : 2).padding(.top, 13).padding(.horizontal, 20)
                    .shadow(color: .black.opacity(0.7), radius: 0, y: 1)
                BookEngraving().padding(.top, 11)
                Spacer(minLength: 0)
                Text(coverText(L("一念 · 一页"))).font(language == .english ? .custom("Baskerville-Italic", size: 10, relativeTo: .caption2) : BookPalette.serif(11, script: script)).tracking(language == .english ? 0.5 : 2).padding(.bottom, 24)
            }.foregroundStyle(BookPalette.gold).offset(x: 4)
        }.clipShape(RoundedRectangle(cornerRadius: 7))
    }
}
