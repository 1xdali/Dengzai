import SwiftUI

/// 灯仔设置 → 水滴星球. Kept short: entry points, drinking, reminders, look & sound, sandbox.
/// Everything playable (records, collection, decorations) lives in the game window itself.
struct WaterDropPlanetHostSettingsView: View {
    let palette: ThemePalette
    @ObservedObject var store: PlanetStore = .shared
    @ObservedObject var preferences: WaterDropPlanetPreferences = .shared
    @State private var reminderMessage: String?
    @State private var confirmSandboxReset = false
    @State private var confirmDataReset = false
    @State private var resetError: String?
    @State private var addingDrink = false
    @State private var newName = ""
    @State private var newVolume = 200
    @State private var newType = DrinkType.water

    private static let goalOptions = Array(stride(from: 1000, through: 3000, by: 250))
    private static let intervalOptions = [30, 45, 60, 90, 120]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SettingsMetrics.sectionGap) {
                SettingsCard {
                    SettingsIdentityRow(title: "水滴星球", subtitle: "喝水养鱼的像素水族馆", subtitleColor: SettingsMetrics.muted) {
                        PluginArtwork(id: "water-drop", size: 40)
                    } accessory: {
                        Button("打开") { WaterDropPlanetWindow.shared.show(page: .world) }
                            .buttonStyle(SettingsActionStyle(role: .prominent))
                    }
                }

                SettingsSection(title: "入口", palette: palette) {
                    SettingsToggleRow(title: "展开陪伴栏时显示鱼缸", detail: "代替音乐等默认展开内容", value: $preferences.enabled)
                }.toggleStyle(.switch)

                if let error = store.storageError {
                    Text(error).font(.callout).foregroundStyle(.secondary)
                }
                SettingsSection(title: "饮水", footer: "白水每 \(store.rules.millilitersPerXP) mL 得 1 XP，其他饮品按类别折算。每天最多 \(store.rules.dailyXPCap) XP，不设目标也能获得成长奖励。", palette: palette) {
                    SettingsRow(title: "每日目标") {
                        Picker("每日目标", selection: Binding(get: { store.archive.profile.dailyGoalML }, set: { store.setGoal($0) })) {
                            Text("不设目标").tag(Int?.none)
                            Divider()
                            ForEach(goalChoices, id: \.self) { Text("\($0) mL").tag(Optional($0)) }
                        }.labelsHidden().pickerStyle(.menu).fixedSize()
                    }
                    SettingsRow(title: "水世界常用饮水", detail: "水世界左下角，最多 5 个") {
                        Menu(quickSummary(for: .world)) {
                            PlanetFavoriteChoices(store: store, surface: .world)
                        }.menuStyle(.borderlessButton).fixedSize()
                    }
                    SettingsRow(title: "鱼缸快捷按钮", detail: "陪伴鱼缸和悬浮窗下方，最多 3 个") {
                        Menu(quickSummary(for: .compact)) {
                            PlanetFavoriteChoices(store: store, surface: .compact)
                            Divider()
                            Button("添加自定义饮品…") { addingDrink = true }
                        }.menuStyle(.borderlessButton).fixedSize()
                            .popover(isPresented: $addingDrink, arrowEdge: .bottom) { addDrinkForm }
                    }
                    SettingsRow(title: "默认饮品") {
                        Picker("默认饮品", selection: Binding(get: { store.archive.profile.defaultDrinkType }, set: { store.setDefaultDrink($0) })) {
                            ForEach(DrinkType.allCases) { Text($0.name).tag($0) }
                        }.labelsHidden().pickerStyle(.menu).fixedSize()
                    }
                }.disabled(!store.canEdit)

                SettingsSection(title: "提醒", footer: reminderMessage, palette: palette) {
                    SettingsToggleRow(title: "喝水提醒", detail: "顶部掉落像素提示，点一下直接记录", value: Binding(get: { preferences.reminderEnabled }, set: setReminder))
                    SettingsRow(title: "预览提示") {
                        Button("试看掉落提示") {
                            HydrationReminderToastController.shared.show()
                        }
                        .controlSize(.small)
                    }
                    if preferences.reminderEnabled {
                        SettingsRow(title: "间隔") {
                            Picker("间隔", selection: $preferences.reminderIntervalMinutes) {
                                ForEach(intervalChoices, id: \.self) { Text("每 \($0) 分钟").tag($0) }
                            }.labelsHidden().pickerStyle(.menu).fixedSize()
                        }
                        SettingsRow(title: "时段") {
                            HStack(spacing: 6) {
                                minutePicker("开始", value: $preferences.reminderStart)
                                Text("–").foregroundStyle(SettingsMetrics.muted)
                                minutePicker("结束", value: $preferences.reminderEnd)
                            }
                        }
                        SettingsToggleRow(title: "午休不提醒", detail: "12:00–13:30", value: $preferences.skipLunch)
                    }
                }.toggleStyle(.switch)

                SettingsSection(title: "画面与声音", palette: palette) {
                    SettingsRow(title: "动画") {
                        Picker("动画", selection: $preferences.animationQuality) {
                            ForEach(AquariumQuality.allCases) { Text($0.name).tag($0) }
                        }.labelsHidden().pickerStyle(.segmented).fixedSize()
                    }
                    SettingsRow(title: "音效") {
                        HStack(spacing: 10) {
                            Slider(value: $preferences.soundVolume, in: 0...1) { editing in
                                if !editing { PlanetAudio.shared.play(.drop) }
                            }.frame(width: 120).disabled(!preferences.soundEnabled)
                            Toggle("音效", isOn: $preferences.soundEnabled).labelsHidden()
                        }
                    }
                }.toggleStyle(.switch)

                SettingsSection(title: "无限沙盒", footer: "独立存档，可随意加水、加经验和抽鱼，用来预览全部内容；不影响正常进度。", palette: palette) {
                    SettingsToggleRow(title: "进入沙盒", value: Binding(get: { store.sandboxActive }, set: { store.setSandboxActive($0) }))
                    if store.sandbox != nil {
                        SettingsRow(title: "沙盒存档", detail: "恢复空白或重新复制正常世界") {
                            Button("清空沙盒") { confirmSandboxReset = true }.buttonStyle(SettingsActionStyle(role: .destructive))
                        }
                    }
                }.toggleStyle(.switch).disabled(!store.canEdit)

                SettingsSection(title: "危险区域", palette: palette) {
                    SettingsRow(title: "重置水滴星球", detail: "清除饮水记录、养成进度和沙盒存档") {
                        Button(store.resetting ? "正在重置…" : "重置数据") { confirmDataReset = true }
                            .buttonStyle(SettingsActionStyle(role: .destructive))
                    }
                    .disabled(!store.canEdit)
                    .alert("重置水滴星球数据？", isPresented: $confirmDataReset) {
                        Button("取消", role: .cancel) {}
                        Button("重置数据", role: .destructive) { store.resetData { resetError = $0 } }
                    } message: {
                        Text("将永久清除饮水记录、经验、鱼缸、鱼和鱼蛋、成就及沙盒存档。每日目标、快捷饮品和提醒设置会保留。")
                    }
                }
                .alert("未能完成重置", isPresented: Binding(get: { resetError != nil }, set: { if !$0 { resetError = nil } })) {
                    Button("好", role: .cancel) {}
                } message: { Text(resetError ?? "") }
            }
            .padding(.horizontal, SettingsMetrics.pageInset)
            .padding(.top, 8)
            .padding(.bottom, SettingsMetrics.pageInset)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onAppear { store.prepare() }
        .alert("重置沙盒？", isPresented: $confirmSandboxReset) {
            Button("取消", role: .cancel) {}
            Button("从空白开始", role: .destructive) { store.resetSandbox(copyNormalWorld: false) }
            Button("复制正常世界") { store.resetSandbox(copyNormalWorld: true) }
        } message: { Text("只影响沙盒存档，正常世界保持原状。") }
    }

    private var goalChoices: [Int] {
        var options = Self.goalOptions
        if let goal = store.archive.profile.dailyGoalML, !options.contains(goal) { options.append(goal); options.sort() }
        return options
    }

    private var intervalChoices: [Int] {
        var options = Self.intervalOptions
        if !options.contains(preferences.reminderIntervalMinutes) { options.append(preferences.reminderIntervalMinutes); options.sort() }
        return options
    }

    private func quickSummary(for surface: HydrationShortcutSurface) -> String {
        let count = store.archive.profile.favorites(for: surface).count
        return "已选 \(count)/\(surface.limit)"
    }

    private var addDrinkForm: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("添加自定义饮品").font(.system(size: 13, weight: .semibold))
            TextField("名称，如「保温杯」", text: $newName).textFieldStyle(.roundedBorder)
            HStack {
                Stepper(value: $newVolume, in: 5...2_000, step: 5) { Text("\(newVolume) mL").monospacedDigit() }
                Spacer()
                Picker("", selection: $newType) { ForEach(DrinkType.allCases) { Text($0.name).tag($0) } }.labelsHidden().fixedSize()
            }
            HStack {
                Spacer()
                Button("取消") { addingDrink = false }
                Button("添加") { addCustom() }.keyboardShortcut(.defaultAction)
                    .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }.padding(14).frame(width: 280)
    }

    private func addCustom() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        store.addQuickAmount(.init(id: "custom-" + UUID().uuidString.prefix(8).lowercased(), name: String(name.prefix(8)), volumeML: newVolume, drinkType: newType, custom: true))
        newName = ""
        addingDrink = false
    }

    private func setReminder(_ enable: Bool) {
        guard enable else { preferences.reminderEnabled = false; reminderMessage = nil; return }
        HydrationReminderScheduler.shared.requestPermissionAndEnable { granted in
            reminderMessage = granted ? nil : (HydrationReminderScheduler.available ? "系统未允许通知，可在「系统设置 → 通知」中开启灯仔。" : "当前运行方式不支持系统通知。")
        }
    }

    private func minutePicker(_ title: String, value: Binding<Int>) -> some View {
        Picker(title, selection: value) {
            ForEach(Array(stride(from: 5 * 60, through: 23 * 60 + 30, by: 30)), id: \.self) { m in
                Text(String(format: "%02d:%02d", m / 60, m % 60)).tag(m)
            }
        }.labelsHidden().pickerStyle(.menu).fixedSize()
    }
}

struct PlanetFavoriteChoices: View {
    @ObservedObject var store: PlanetStore
    let surface: HydrationShortcutSurface

    var body: some View {
        let selected = store.archive.profile.favorites(for: surface).map(\.id)
        ForEach(store.archive.profile.quickAmounts) { amount in
            Toggle("\(amount.name) · \(amount.volumeML) mL", isOn: Binding(
                get: { store.archive.profile.favorites(for: surface).contains { $0.id == amount.id } },
                set: { store.setFavorite(amount.id, selected: $0, for: surface) }
            ))
            .disabled(!selected.contains(amount.id) && selected.count >= surface.limit)
            .accessibilityIdentifier("planet-favorite-\(amount.id)")
        }
    }
}
