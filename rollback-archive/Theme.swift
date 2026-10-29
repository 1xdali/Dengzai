import SwiftUI
import AppKit

struct ThemePoint: Codable, Identifiable {
    var id = UUID()
    var x: Double
    var y: Double
}

final class PaperTheme: ObservableObject {
    static let shared = PaperTheme()
    @Published var showing = false
    @Published var points: [ThemePoint] = [ThemePoint(x: 0.12, y: 0.25)]
    @Published var selected = 0
    func commitPoints() { if let data = try? JSONEncoder().encode(points) { UserDefaults.standard.set(data, forKey: "paper.points") } }
    func color(_ point: ThemePoint) -> Color { Color(hue: point.x, saturation: 0.025 + point.y * 0.26, brightness: 0.985) }
    func move(_ index: Int, _ location: CGPoint, _ size: CGSize) {
        guard points.indices.contains(index) else { return }
        selected = index
        points[index].x = min(1, max(0, location.x / size.width))
        points[index].y = min(1, max(0, location.y / size.height))
    }
    func addPoint() {
        guard points.count < 3 else { return }
        points.append(ThemePoint(x: (points.last!.x + 0.22).truncatingRemainder(dividingBy: 1), y: 0.45))
        selected = points.count - 1; commitPoints()
    }
    func removePoint() { guard points.count > 1 else { return }; points.remove(at: selected); selected = max(0, points.count - 1); commitPoints() }

    @Published var hue: Double { didSet { persist() } }
    @Published var strength: Double { didSet { persist() } }
    @Published var texture: String { didSet { persist() } }
    @Published var gradient: Bool { didSet { persist() } }
    init() {
        let d = UserDefaults.standard
        if let data = d.data(forKey: "paper.points"), let saved = try? JSONDecoder().decode([ThemePoint].self, from: data), !saved.isEmpty, saved.count <= 3 { points = saved }
        hue = d.object(forKey: "paper.hue") as? Double ?? 0.12
        strength = d.object(forKey: "paper.strength") as? Double ?? 0.65
        texture = d.string(forKey: "paper.texture") ?? "纤维纸"
        gradient = d.object(forKey: "paper.gradient") as? Bool ?? false
    }
    func persist() {
        let d = UserDefaults.standard
        d.set(hue, forKey: "paper.hue"); d.set(strength, forKey: "paper.strength")
        d.set(texture, forKey: "paper.texture"); d.set(gradient, forKey: "paper.gradient")
    }
    var tint: Color { color(points[0]) }
    var glow: Color { Color(hue: (hue + 0.12).truncatingRemainder(dividingBy: 1), saturation: 0.22, brightness: 0.98) }
    func reset() { points = [ThemePoint(x: 0.12, y: 0.25)]; selected = 0; commitPoints(); hue = 0.12; strength = 0.65; texture = "纤维纸"; gradient = false }
}

struct ThemedPaper: View {
    @ObservedObject var theme = PaperTheme.shared
    @Environment(\.accessibilityReduceTransparency) var reduceTransparency
    var body: some View {
        ZStack {
            theme.tint
            if theme.points.count > 1 { LinearGradient(colors: theme.points.map { theme.color($0) }, startPoint: .topLeading, endPoint: .bottomTrailing) }
            if theme.texture == "磨砂" {
                if !reduceTransparency { Rectangle().fill(.regularMaterial).opacity(0.65) }
                PaperTexture().opacity(theme.strength * 0.45)
            } else if theme.texture == "纤维纸" { PaperTexture().opacity(theme.strength) }
            else {
                Canvas { context, size in
                    let step: CGFloat = theme.texture == "波点" ? 18 : 22
                    for x in stride(from: CGFloat(10), to: size.width, by: step) {
                        for y in stride(from: CGFloat(10), to: size.height, by: step) {
                            if theme.texture == "波点" {
                                context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.8, height: 1.8)), with: .color(.brown.opacity(0.25 * theme.strength)))
                            } else if theme.texture == "方格" {
                                context.stroke(Path(CGRect(x: x, y: y, width: step, height: step)), with: .color(.brown.opacity(0.12 * theme.strength)), lineWidth: 0.5)
                            }
                        }
                    }
                }
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct ThemePanel: View {
    @ObservedObject var theme = PaperTheme.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack { Text("纸与颜色").font(.headline); Spacer(); Button("完成") { theme.showing = false } }
            GeometryReader { geometry in
                ZStack {
                    Canvas { context, size in
                        for x in stride(from: CGFloat(0), to: size.width, by: 3) {
                            for y in stride(from: CGFloat(0), to: size.height, by: 3) {
                                let point = ThemePoint(x: x / size.width, y: y / size.height)
                                context.fill(Path(CGRect(x: x, y: y, width: 3, height: 3)), with: .color(theme.color(point)))
                            }
                        }
                    }
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onChanged { theme.move(theme.selected, $0.location, geometry.size) }.onEnded { _ in theme.commitPoints() })
                    ForEach(Array(theme.points.enumerated()), id: \.element.id) { index, point in
                        Circle().fill(theme.color(point)).frame(width: 23, height: 23)
                            .overlay(Circle().stroke(.white, lineWidth: 3))
                            .overlay(Circle().stroke(.black.opacity(index == theme.selected ? 0.4 : 0.15), lineWidth: 1).padding(-2))
                            .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
                            .position(x: point.x * geometry.size.width, y: point.y * geometry.size.height)
                            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("palette")).onChanged { theme.move(index, $0.location, geometry.size) }.onEnded { _ in theme.commitPoints() })
                            .accessibilityLabel("颜色点 \(index + 1)")
                            .accessibilityAdjustableAction { direction in
                                theme.selected = index
                                theme.points[index].x = min(1, max(0, point.x + (direction == .increment ? 0.025 : -0.025)))
                                theme.commitPoints()
                            }
                    }
                }.coordinateSpace(name: "palette")
            }.frame(height: 160).clipShape(RoundedRectangle(cornerRadius: 12))
            HStack {
                Text("拖动色点，让纸张换个心情").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button { theme.removePoint() } label: { Image(systemName: "minus") }.disabled(theme.points.count == 1).help("删除选中的颜色")
                Button { theme.addPoint() } label: { Image(systemName: "plus") }.disabled(theme.points.count == 3).help("添加渐变颜色")
            }
            HStack(spacing: 8) {
                ForEach(["纤维纸", "磨砂", "波点", "方格", "素纸"], id: \.self) { name in
                    Button { theme.texture = name } label: {
                        VStack(spacing: 5) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 7).fill(theme.tint)
                                if name == "纤维纸" { PaperTexture() }
                                else if name == "磨砂" { RoundedRectangle(cornerRadius: 7).fill(.regularMaterial) }
                                else { Image(systemName: name == "波点" ? "circle.dotted" : name == "方格" ? "grid" : "square").foregroundStyle(.brown.opacity(0.4)) }
                            }.frame(width: 46, height: 39).clipShape(RoundedRectangle(cornerRadius: 7))
                                .overlay(RoundedRectangle(cornerRadius: 7).stroke(theme.texture == name ? Color.brown : .clear, lineWidth: 2))
                            Text(name).font(.system(size: 10))
                        }
                    }.buttonStyle(.plain).accessibilityLabel(name)
                }
            }
            HStack { Text("肌理浓度"); Slider(value: $theme.strength, in: 0...1).accessibilityLabel("肌理浓度") }
            ThemedPaper().frame(height: 82).clipShape(RoundedRectangle(cornerRadius: 10)).overlay(Text("一个小念头，落在纸上。").foregroundStyle(.black.opacity(0.75)))
            Button("恢复奶油纸") { theme.reset() }
        }.padding(20).frame(width: 300).preferredColorScheme(.light)
    }
}
