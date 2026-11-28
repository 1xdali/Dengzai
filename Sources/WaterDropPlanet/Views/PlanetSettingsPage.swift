import SwiftUI

/// 灯仔设置 → 水滴星球. Kept short: entry points, drinking, reminders, look & sound, sandbox.
/// Everything playable (records, collection, decorations) lives in the game window itself.
struct WaterDropPlanetHostSettingsView: View {
    let palette: ThemePalette
    var embedded: Bool = false
    @ObservedObject var store: PlanetStore = .shared
    @ObservedObject var preferences: WaterDropPlanetPreferences = .shared
    @ObservedObject private var languageStore = AppLanguageStore.shared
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
        let _ = languageStore.effective
        Group {
            if embedded {
                sections
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: SettingsMetrics.sectionGap) {
                        SettingsCard {
                            SettingsIdentityRow(title: L("水滴星球"), subtitle: L("喝水养鱼的像素水族馆"), subtitleColor: SettingsMetrics.muted) {
                                PluginArtwork(.waterDrop, size: 40)
                            } accessory: {
                                Button(L("打开")) { WaterDropPlanetWindow.shared.show(page: .world) }
                                    .buttonStyle(SettingsActionStyle(role: .prominent))
                            }
                        }
                        sections
                    }
                    .padding(.horizontal, SettingsMetrics.pageInset)
                    .padding(.top, 8)
                    .padding(.bottom, SettingsMetrics.pageInset)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .onAppear { store.prepare() }
        .alert(L("重置沙盒？"), isPresented: $confirmSandboxReset) {
            Button(L("取消"), role: .cancel) {}
            Button(L("从空白开始"), role: .destructive) { store.resetSandbox(copyNormalWorld: false) }
            Button(L("复制正常世界")) { store.resetSandbox(copyNormalWorld: true) }
        } message: {
            Text(L("只影响沙盒存档，正常世界保持原状。"))
        }
    }

    private var sections: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.sectionGap) {

                SettingsSection(title: L("入口"), palette: palette) {
                    SettingsToggleRow(title: L("展开陪伴栏时显示鱼缸"), detail: L("代替音乐等默认展开内容"), value: $preferences.enabled)
                }.toggleStyle(.switch)

                if let error = store.storageError {
                    Text(error).font(.callout).foregroundStyle(.secondary)
                }
                SettingsSection(title: L("饮水"), footer: LF("白水每 %d mL 得 1 XP，其他饮品按类别折算。每天最多 %d XP，不设目标也能获得成长奖励。", store.rules.millilitersPerXP, store.rules.dailyXPCap), palette: palette) {
                    SettingsRow(title: L("每日目标")) {
                        Picker(L("每日目标"), selection: Binding(get: { store.archive.profile.dailyGoalML }, set: { store.setGoal($0) })) {
                            Text(L("不设目标")).tag(Int?.none)
                            Divider()
                            ForEach(goalChoices, id: \.self) { Text("\($0) mL").tag(Optional($0)) }
                        }.labelsHidden().pickerStyle(.menu).fixedSize()
                    }
                    SettingsRow(title: L("水世界常用饮水"), detail: L("水世界左下角，最多 5 个")) {
                        Menu(quickSummary(for: .world)) {
                            PlanetFavoriteChoices(store: store, surface: .world)
                        }.menuStyle(.borderlessButton).fixedSize()
                    }
                    SettingsRow(title: L("鱼缸快捷按钮"), detail: L("陪伴鱼缸和悬浮窗下方，最多 3 个")) {
                        Menu(quickSummary(for: .compact)) {
                            PlanetFavoriteChoices(store: store, surface: .compact)
                            Divider()
                            Button(L("添加自定义饮品…")) { addingDrink = true }
                        }.menuStyle(.borderlessButton).fixedSize()
                            .popover(isPresented: $addingDrink, arrowEdge: .bottom) { addDrinkForm }
                    }
                    SettingsRow(title: L("默认饮品")) {
                        Picker(L("默认饮品"), selection: Binding(get: { store.archive.profile.defaultDrinkType }, set: { store.setDefaultDrink($0) })) {
                            ForEach(DrinkType.allCases) { Text($0.name).tag($0) }
                        }.labelsHidden().pickerStyle(.menu).fixedSize()
                    }
                }.disabled(!store.canEdit)

                SettingsSection(title: L("提醒"), footer: reminderMessage, palette: palette) {
                    SettingsToggleRow(title: L("喝水提醒"), detail: L("顶部掉落像素提示，点一下直接记录"), value: Binding(get: { preferences.reminderEnabled }, set: setReminder))
                    SettingsRow(title: L("预览提示")) {
                        Button(L("试看掉落提示")) {
                            HydrationReminderToastController.shared.show()
                        }
                        .controlSize(.small)
                    }
                    if preferences.reminderEnabled {
                        SettingsRow(title: L("间隔")) {
                            Picker(L("间隔"), selection: $preferences.reminderIntervalMinutes) {
                                ForEach(intervalChoices, id: \.self) { Text(LF("每 %d 分钟", $0)).tag($0) }
                            }.labelsHidden().pickerStyle(.menu).fixedSize()
                        }
                        SettingsRow(title: L("时段")) {
                            HStack(spacing: 6) {
                                minutePicker(L("开始"), value: $preferences.reminderStart)
                                Text("–").foregroundStyle(SettingsMetrics.muted)
                                minutePicker(L("结束"), value: $preferences.reminderEnd)
                            }
                        }
                        SettingsToggleRow(title: L("午休不提醒"), detail: "12:00–13:30", value: $preferences.skipLunch)
                    }
                }.toggleStyle(.switch)

                SettingsSection(title: L("画面与声音"), palette: palette) {
                    SettingsRow(title: L("动画")) {
                        Picker(L("动画"), selection: $preferences.animationQuality) {
                            ForEach(AquariumQuality.allCases) { Text($0.name).tag($0) }
                        }.labelsHidden().pickerStyle(.segmented).fixedSize()
                    }
                    SettingsRow(title: L("音效")) {
                        HStack(spacing: 10) {
                            Slider(value: $preferences.soundVolume, in: 0...1) { editing in
                                if !editing { PlanetAudio.shared.play(.drop) }
                            }.frame(width: 120).disabled(!preferences.soundEnabled)
                            Toggle(L("音效"), isOn: $preferences.soundEnabled).labelsHidden()
                        }
                    }
                }.toggleStyle(.switch)

                SettingsSection(title: L("无限沙盒"), footer: L("独立存档，可随意加水、加经验和抽鱼，用来预览全部内容；不影响正常进度。"), palette: palette) {
                    SettingsToggleRow(title: L("进入沙盒"), value: Binding(get: { store.sandboxActive }, set: { store.setSandboxActive($0) }))
                    if store.sandbox != nil {
                        SettingsRow(title: L("沙盒存档"), detail: L("恢复空白或重新复制正常世界")) {
                            Button(L("清空沙盒")) { confirmSandboxReset = true }.buttonStyle(SettingsActionStyle(role: .destructive))
                        }
                    }
                }.toggleStyle(.switch).disabled(!store.canEdit)

                SettingsSection(title: L("危险区域"), palette: palette) {
                    SettingsRow(title: L("重置水滴星球"), detail: L("清除饮水记录、养成进度和沙盒存档")) {
                        Button(store.resetting ? L("正在重置…") : L("重置数据")) { confirmDataReset = true }
                            .buttonStyle(SettingsActionStyle(role: .destructive))
                    }
                    .disabled(!store.canEdit)
                    .alert(L("重置水滴星球数据？"), isPresented: $confirmDataReset) {
                        Button(L("取消"), role: .cancel) {}
                        Button(L("重置数据"), role: .destructive) { store.resetData { resetError = $0 } }
                    } message: {
                        Text(L("将永久清除饮水记录、经验、鱼缸、鱼和鱼蛋、成就及沙盒存档。每日目标、快捷饮品和提醒设置会保留。"))
                    }
                }
                .alert(L("未能完成重置"), isPresented: Binding(get: { resetError != nil }, set: { if !$0 { resetError = nil } })) {
                    Button(L("好"), role: .cancel) {}
                } message: { Text(resetError ?? "") }
        }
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
        return LF("已选 %d/%d", count, surface.limit)
    }

    private var addDrinkForm: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("添加自定义饮品")).font(.system(size: 13, weight: .semibold))
            TextField(L("名称，如「保温杯」"), text: $newName).textFieldStyle(.roundedBorder)
            HStack {
                Stepper(value: $newVolume, in: 5...2_000, step: 5) { Text("\(newVolume) mL").monospacedDigit() }
                Spacer()
                Picker("", selection: $newType) { ForEach(DrinkType.allCases) { Text($0.name).tag($0) } }.labelsHidden().fixedSize()
            }
            HStack {
                Spacer()
                Button(L("取消")) { addingDrink = false }
                Button(L("添加")) { addCustom() }.keyboardShortcut(.defaultAction)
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
            reminderMessage = granted ? nil : (HydrationReminderScheduler.available ? L("系统未允许通知，可在「系统设置 → 通知」中开启灯仔。") : L("当前运行方式不支持系统通知。"))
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
            Toggle("\(amount.localizedName) · \(amount.volumeML) mL", isOn: Binding(
                get: { store.archive.profile.favorites(for: surface).contains { $0.id == amount.id } },
                set: { store.setFavorite(amount.id, selected: $0, for: surface) }
            ))
            .disabled(!selected.contains(amount.id) && selected.count >= surface.limit)
            .accessibilityIdentifier("planet-favorite-\(amount.id)")
        }
    }
}
