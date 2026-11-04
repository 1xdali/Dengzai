import SwiftUI
import AppKit
import UserNotifications

@MainActor final class PostureNotifications: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = PostureNotifications()
    @Published var denied = false
    func prepare() async {
        do {
            let center = UNUserNotificationCenter.current()
            let settings = await center.notificationSettings()
            if settings.authorizationStatus == .notDetermined {
                denied = !(try await center.requestAuthorization(options: [.alert, .sound]))
            } else { denied = settings.authorizationStatus == .denied }
        } catch { denied = true }
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
    func remind(message: String, sound: Bool) {
        Task {
            let center = UNUserNotificationCenter.current()
            center.delegate = self
            let settings = await center.notificationSettings()
            guard [.authorized, .provisional].contains(settings.authorizationStatus) else { return }
            let content = UNMutableNotificationContent()
            content.title = "灯仔 · " + message
            content.body = "点击底栏图标，切换工作或活动状态。"
            content.sound = sound ? .default : nil
            try? await center.add(UNNotificationRequest(identifier: "dengzai.posture", content: content, trigger: nil))
        }
    }
}

struct PostureControl: View {
    @ObservedObject var model: ClockModel
    let settings: () -> Void
    var body: some View {
        Button {
            guard NSApp.currentEvent?.type != .rightMouseDown,
                  NSApp.currentEvent?.type != .rightMouseUp else { return }
            ClockClick.perform {
                settings()
            }
        } label: {
            HStack(spacing: 4) {
                ZStack(alignment: .topTrailing) {
                    if model.isStanding { MovingStandingFigure(moving: true, tint: nil) }
                    else { AnimatedHourglass(startedAt: model.sessionStart, size: 20).frame(width: 24, height: 24) }
                    if model.postureDue { Circle().fill(.foreground).frame(width: 4, height: 4) }
                }
                if model.showElapsed { Text(model.elapsedText).font(.system(size: 11, weight: .medium, design: .rounded)).monospacedDigit() }
            }.padding(.horizontal, 4).frame(minHeight: 28)
                .contentShape(RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(ClockToolButtonStyle())

        .accessibilityLabel("打开工作与活动面板")
        .accessibilityValue(model.postureTitle + " " + model.elapsedText)
    }
}

struct PosturePanel: View {
    @ObservedObject var model: ClockModel
    let close: () -> Void
    private var accent: Color { Color(hex: model.theme.glow) }
    private var elapsed: String {
        let seconds = Int(max(0, model.date.timeIntervalSince(model.sessionStart)))
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }
    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "flag.checkered").font(.system(size: 11)).foregroundStyle(accent)
                Text("活动回合").font(.system(size: 12, weight: .medium, design: .rounded))
                Spacer()
                Button(action: close) {
                    Image(systemName: "xmark").font(.system(size: 11)).frame(width: 18, height: 20)
                }.buttonStyle(.plain).foregroundStyle(.secondary).keyboardShortcut(.cancelAction)
                    .accessibilityLabel("关闭面板")
            }
            HStack(spacing: 10) {
                Group {
                    if model.isStanding { MovingStandingFigure(moving: true, tint: accent) }
                    else { AnimatedHourglass(startedAt: model.sessionStart, size: 22).foregroundStyle(accent) }
                }.frame(width: 30, height: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.isStanding ? "活动进行中" : "工作进行中")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                    Text(elapsed).font(.system(size: 23, weight: .medium, design: .rounded)).monospacedDigit().lineLimit(1)
                }
                Spacer(minLength: 0)
                VStack(spacing: 3) {
                    Image(systemName: "checkmark.seal.fill").font(.system(size: 20))
                        .foregroundStyle(model.completedBreaksToday > 0 ? accent : accent.opacity(0.2))
                    Text("\(model.completedBreaksToday) 回合").font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }.padding(.vertical, 3)
            HStack(alignment: .top, spacing: 6) {
                durationColumn("工作", icon: "hourglass", value: $model.workIntervalMinutes, range: 1...240, elapsed: model.cycleSittingElapsed)
                Image(systemName: "arrow.right").font(.system(size: 11)).foregroundStyle(.secondary).frame(height: 54)
                durationColumn("活动", icon: "figure.walk", value: $model.activityIntervalMinutes, range: 1...60, elapsed: model.cycleStandingElapsed)
            }
            Button {
                model.togglePosture(); close()
            } label: {
                HStack(spacing: 5) {
                    Text(model.isStanding ? "继续工作 · 结算这一轮" : "起来活动")
                    Image(systemName: "arrow.right").font(.system(size: 11))
                }.font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color(hex: model.theme.baseBottom))
                    .frame(maxWidth: .infinity).frame(height: 31)
                    .background(accent, in: RoundedRectangle(cornerRadius: 9))
            }.buttonStyle(.plain)
            HStack(spacing: 6) {
                inlineSwitch("起身提醒", icon: "bell", on: model.postureEnabled) { model.postureEnabled.toggle() }
                inlineSwitch("显示时长", icon: "clock", on: model.showElapsed) { model.showElapsed.toggle() }
            }
            Text("今日已完成 \(model.completedBreaksToday) 轮 · 活动 \(model.standingMinutesToday) 分钟")
                .font(.system(size: 11)).foregroundStyle(.secondary)
        }.padding(12).frame(width: 228)
            .foregroundStyle(.white.opacity(0.9))
            .background(LinearGradient(colors: [Color(hex: model.theme.baseTop), Color(hex: model.theme.baseBottom)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .preferredColorScheme(.dark)
    }
    private func durationColumn(_ title: String, icon: String, value: Binding<Int>, range: ClosedRange<Int>, elapsed: TimeInterval) -> some View {
        let goal = value.wrappedValue
        let complete = elapsed >= Double(goal * 60)
        return VStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Image(systemName: complete ? "checkmark.circle.fill" : icon)
                    Spacer(minLength: 0)
                    Text(complete ? "完成" : "\(min(Int(elapsed / 60), goal))/\(goal)").monospacedDigit()
                }.font(.system(size: 11))
                Text(title + " \(goal) 分").font(.system(size: 11, weight: .medium)).lineLimit(1)
            }.foregroundStyle(complete ? accent : .white.opacity(0.45))
                .padding(8).frame(maxWidth: .infinity, alignment: .leading).frame(height: 54)
                .background(complete ? accent.opacity(0.08) : .white.opacity(0.035), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(complete ? accent.opacity(0.35) : .clear, lineWidth: 0.6))
            MinuteEntry(title: title, value: value, range: range, accent: accent)
        }.frame(maxWidth: .infinity)
    }
    private func inlineSwitch(_ title: String, icon: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: on ? icon + ".fill" : icon)
                Text(title)
                Spacer(minLength: 0)
                Circle().fill(on ? accent : .white.opacity(0.2)).frame(width: 4, height: 4)
            }.font(.system(size: 11)).foregroundStyle(on ? accent : .white.opacity(0.4))
                .padding(.horizontal, 7).frame(height: 23)
                .background(.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 6))
        }.buttonStyle(.plain).accessibilityLabel(title).accessibilityValue(on ? "开启" : "关闭")
    }
}

struct MinuteEntry: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let accent: Color
    @State private var draft: String
    @State private var editing = false
    init(title: String, value: Binding<Int>, range: ClosedRange<Int>, accent: Color) {
        self.title = title; _value = value; self.range = range; self.accent = accent
        _draft = State(initialValue: String(value.wrappedValue))
    }
    private func commit() {
        if let minutes = Int(draft), range.contains(minutes) { value = minutes }
        draft = String(value)
    }
    var body: some View {
        HStack(spacing: 4) {
            TextField(title + "分钟数", text: $draft, onEditingChanged: { active in
                editing = active
                if !active { commit() }
            }, onCommit: commit)
                .textFieldStyle(.plain).multilineTextAlignment(.center)
                .font(.system(size: 12, weight: .medium)).monospacedDigit()
                .foregroundStyle(accent).frame(minWidth: 24, maxWidth: .infinity).frame(height: 26)
                .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(.white.opacity(editing ? 0.25 : 0.08), lineWidth: 0.6))
                .accessibilityLabel(title + "分钟数")

            Text("分钟").font(.system(size: 11)).foregroundStyle(.secondary)
        }
        .onChange(of: value) { updated in if !editing { draft = String(updated) } }
    }
}
