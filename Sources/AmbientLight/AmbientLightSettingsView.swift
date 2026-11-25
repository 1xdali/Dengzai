import SwiftUI

struct AmbientLightSettingsView: View {
    let palette: ThemePalette
    @ObservedObject private var store = AmbientLightStore.shared
    @State private var confirmingReset = false

    var body: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.sectionGap) {
            // 1. 光体外观与交互
            SettingsSection(
                title: "光体外观",
                footer: "外围光晕始终点击穿透并轻柔避让光标；按住中心光核可随时来回拖拽安放。锁屏、息屏或隐藏时自动休眠停帧。",
                palette: palette
            ) {
                SettingsToggleRow(title: "在桌面显示微光", value: $store.enabled)

                SettingsRow(title: "尺寸与存在感", detail: "调节光核体积与明暗") {
                    HStack(spacing: 2) {
                        ForEach(AmbientLightPresence.allCases) { level in
                            Button { store.presence = level } label: {
                                Text(level.rawValue).padding(.horizontal, 12)
                            }
                            .buttonStyle(SettingsSegmentStyle(selected: store.presence == level))
                            .accessibilityAddTraits(store.presence == level ? .isSelected : [])
                        }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(3)
                    .background(Color.black.opacity(0.055), in: RoundedRectangle(cornerRadius: 8))
                }

                SettingsRow(title: "栖息位置", detail: "已自动记住上次拖拽停放的屏幕角落") {
                    Button("回到默认角落") { store.resetAnchor() }
                        .buttonStyle(SettingsActionStyle())
                }
            }

            // 2. 声音与乐器调频
            SettingsSection(
                title: "声音与乐器调频",
                footer: "三组乐器滑杆是你偏好的个人基准，5 种状态都会在你的基准上自动做独立调频适配；检测到系统正在播放音视频时自动静音并切换为声波柱状波动。",
                palette: palette
            ) {
                SettingsToggleRow(title: "开启声音", value: $store.soundEnabled)

                if store.soundEnabled {
                    SettingsRow(title: "主音量", detail: audioFrequencyHint) {
                        Slider(value: $store.soundVolume, in: 0.05...1.0)
                            .frame(width: 150)
                    }

                    instrumentRow(
                        title: "毛毡钢琴",
                        detail: pianoRateDetail,
                        enabled: $store.pianoEnabled,
                        sliderLabel: "音符频率",
                        sliderValue: $store.pianoRate
                    )

                    instrumentRow(
                        title: "管风琴铺底",
                        detail: organToneDetail,
                        enabled: $store.organEnabled,
                        sliderLabel: "泛音频率",
                        sliderValue: $store.organTone
                    )

                    instrumentRow(
                        title: "宇宙气流",
                        detail: airBrightnessDetail,
                        enabled: $store.airEnabled,
                        sliderLabel: "气流频段",
                        sliderValue: $store.airBrightness
                    )
                }
            }

            // 3. 作息与状态试看
            SettingsSection(
                title: "作息与状态试看",
                footer: store.previewOverride == nil
                    ? "当前正按你的真实切窗节律、连续专注时长与作息自然演化。"
                    : "正在试看「\(store.previewOverride!.rawValue)」：\(store.previewOverride!.summary)。",
                palette: palette
            ) {
                SettingsRow(title: "晚间助眠起点", detail: "从此时间起平滑过渡至「余烬」并下潜助眠") {
                    Picker("晚间助眠起点", selection: $store.bedtimeStartHour) {
                        ForEach([20, 21, 22, 23], id: \.self) { hour in
                            Text("\(hour):00").tag(hour)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }

                SettingsRow(title: "状态试看", detail: store.previewOverride == nil ? "当前：\(store.currentState.rawValue)" : "临时预览中") {
                    HStack(spacing: 2) {
                        previewButton(title: "真实", state: nil)
                        ForEach(AmbientLightState.allCases) { state in
                            previewButton(title: state.rawValue, state: state)
                        }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(3)
                    .background(Color.black.opacity(0.055), in: RoundedRectangle(cornerRadius: 8))
                }

                SettingsRow(
                    title: "DNA 生命幻化",
                    detail: store.activeCreature.map { "正在由光点汇聚为：\($0.rawValue)（共 \(AmbientLightCreature.allCases.count) 种地球生物）" }
                        ?? "平时每隔 10–25 分钟随机汇聚为 \(AmbientLightCreature.allCases.count) 种地球生物之一"
                ) {
                    Button("随机幻化一次") { store.triggerRandomCreatureMorph() }
                        .buttonStyle(SettingsActionStyle())
                        .disabled(store.externalMediaPlaying)
                }
            }

            // 4. 纯本机相处记忆
            SettingsSection(
                title: "本机记忆",
                footer: "仅在本机记录匿名节律摘要，同时微调光体的色温、呼吸与声音性格；不记录应用名、窗口内容或键盘输入，零联网。",
                palette: palette
            ) {
                SettingsRow(title: "相伴沉淀", detail: memoryDescription) {
                    Button("重置光体记忆") { confirmingReset = true }
                        .buttonStyle(SettingsActionStyle(role: .destructive))
                }
                SettingsRow(title: "已长出的气质", detail: store.profile.temperamentSummary) { EmptyView() }
                if let error = store.archiveError {
                    Text(error)
                        .font(SettingsMetrics.caption)
                        .foregroundStyle(.red)
                        .padding(.horizontal, SettingsMetrics.cardInset)
                }
            }
        }
        .onAppear { store.prepare() }
        .onDisappear { store.previewOverride = nil }
        .alert("重置生命微光的记忆？", isPresented: $confirmingReset) {
            Button("取消", role: .cancel) {}
            Button("重置", role: .destructive) { store.resetMemory() }
        } message: {
            Text("将清空已沉淀的色温、呼吸节律与熟稔度，重新从初见开始相伴。")
        }
    }

    private func instrumentRow(
        title: String,
        detail: String,
        enabled: Binding<Bool>,
        sliderLabel: String,
        sliderValue: Binding<Double>
    ) -> some View {
        SettingsRow(title: title, detail: detail) {
            HStack(spacing: 12) {
                if enabled.wrappedValue {
                    HStack(spacing: 6) {
                        Text(sliderLabel)
                            .font(SettingsMetrics.caption)
                            .foregroundStyle(SettingsMetrics.muted)
                        Slider(value: sliderValue, in: 0.0...1.0)
                            .frame(width: 108)
                    }
                }
                Toggle(title, isOn: enabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }
        }
    }

    private func previewButton(title: String, state: AmbientLightState?) -> some View {
        let selected = store.previewOverride == state
        return Button {
            store.previewOverride = state
            if !store.enabled { store.enabled = true }
        } label: {
            Text(title).padding(.horizontal, 9)
        }
        .buttonStyle(SettingsSegmentStyle(selected: selected))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var pianoRateDetail: String {
        guard store.pianoEnabled else { return "已静音" }
        let pct = Int(round(store.pianoRate * 100))
        if pct <= 25 { return "极稀疏沉静（\(pct)%）· 几乎不占注意力" }
        if pct <= 55 { return "舒缓沉浸（\(pct)%）· 轻柔琶音" }
        return "灵动流动（\(pct)%）· 接近原速琶音"
    }

    private var organToneDetail: String {
        guard store.organEnabled else { return "已静音" }
        let pct = Int(round(store.organTone * 100))
        if pct <= 30 { return "深沉低暖（\(pct)%）" }
        if pct <= 65 { return "温润空灵（\(pct)%）" }
        return "明亮通透（\(pct)%）"
    }

    private var airBrightnessDetail: String {
        guard store.airEnabled else { return "已静音" }
        let pct = Int(round(store.airBrightness * 100))
        if pct <= 30 { return "低沉夜雾（\(pct)%）" }
        if pct <= 65 { return "丝绒轻风（\(pct)%）" }
        return "高空微光（\(pct)%）"
    }

    private var audioFrequencyHint: String {
        if store.externalMediaPlaying {
            return "检测到系统正在播放音视频 · 已自动静音并切换为声波形态"
        }
        let pct = Int(round(store.soundVolume * 100))
        switch store.currentState {
        case .calm: return "\(pct)% · α 波 ~10 Hz 空灵沉浸"
        case .flow: return "\(pct)% · 高 α 波 ~11.2 Hz 清澈共振"
        case .restless: return "\(pct)% · 11.5→8 Hz 渐进降频 + 4-6 慢呼吸安抚"
        case .drowsy: return "\(pct)% · θ→δ 波（6→2.8 Hz）柔和助眠"
        case .idle: return "\(pct)% · ~7.6 Hz 极轻待机微息"
        }
    }

    private var memoryDescription: String {
        let minutes = Int(store.profile.totalActiveSeconds / 60)
        if minutes < 1 {
            return "刚刚相见，色温与呼吸节律会随日常相处慢慢沉淀。"
        }
        let hours = store.profile.totalActiveSeconds / 3600.0
        let durationText = hours >= 1 ? String(format: "%.1f 小时", hours) : "\(minutes) 分钟"
        return "已安静相伴 \(store.profile.companionDays) 天（累计 \(durationText)）。"
    }
}
