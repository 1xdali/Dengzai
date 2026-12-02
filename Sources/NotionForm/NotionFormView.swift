import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Tactile Monochrome + Jewel Micro-Accent Design System

private struct TactileMonoPalette {
    let dark: Bool
    var bgTop: Color { dark ? Color(hex: 0x111113) : Color(hex: 0xFFFFFF) }
    var bgBottom: Color { dark ? Color(hex: 0x0A0A0B) : Color(hex: 0xFBFBFA) }
    var surface: Color { dark ? Color(hex: 0x18181B) : Color(hex: 0xF4F4F3) }
    var surfaceElevated: Color { dark ? Color(hex: 0x242428) : Color(hex: 0xFFFFFF) }
    var surfaceHover: Color { dark ? Color(hex: 0x202024) : Color(hex: 0xEFEFED) }
    var ink: Color { dark ? Color(hex: 0xFAFAFA) : Color(hex: 0x111111) }
    var inkSecondary: Color { dark ? Color(hex: 0xA1A1AA) : Color(hex: 0x57575A) }
    var inkMuted: Color { dark ? Color(hex: 0x71717A) : Color(hex: 0x8A8A8E) }
    var inkFaint: Color { dark ? Color(hex: 0x45454B) : Color(hex: 0xC2C2C6) }
    var hairline: Color { dark ? Color.white.opacity(0.065) : Color.black.opacity(0.055) }
    var border: Color { dark ? Color.white.opacity(0.11) : Color.black.opacity(0.085) }
    var rim: Color { dark ? Color.white.opacity(0.12) : Color.white.opacity(0.95) }
    var primaryTop: Color { dark ? Color(hex: 0xFFFFFF) : Color(hex: 0x262628) }
    var primaryBottom: Color { dark ? Color(hex: 0xE8E8EC) : Color(hex: 0x0E0E10) }
    var primaryFg: Color { dark ? Color(hex: 0x09090B) : Color(hex: 0xFFFFFF) }
    var invertedBg: Color { dark ? Color(hex: 0xFAFAFA) : Color(hex: 0x141416) }
    var invertedFg: Color { dark ? Color(hex: 0x09090B) : Color(hex: 0xFFFFFF) }
    var pillShadow: Color { dark ? Color.black.opacity(0.42) : Color.black.opacity(0.075) }

    // Restrained Jewel Micro-Accents (1% Color Rule)
    var accent: Color { dark ? Color(hex: 0x60A5FA) : Color(hex: 0x2563EB) }
    var amber: Color { dark ? Color(hex: 0xFBBF24) : Color(hex: 0xD97706) }
    var indigo: Color { dark ? Color(hex: 0x818CF8) : Color(hex: 0x4F46E5) }
    var sky: Color { dark ? Color(hex: 0x38BDF8) : Color(hex: 0x0284C7) }
    var emerald: Color { dark ? Color(hex: 0x34D399) : Color(hex: 0x059669) }
    var rose: Color { dark ? Color(hex: 0xF472B6) : Color(hex: 0xDB2777) }
    var coral: Color { dark ? Color(hex: 0xFB923C) : Color(hex: 0xEA580C) }
    var success: Color { dark ? Color(hex: 0x4ADE80) : Color(hex: 0x15803D) }
    var danger: Color { dark ? Color(hex: 0xF87171) : Color(hex: 0xDC2626) }

    func fieldTint(_ type: NotionFieldType) -> Color {
        switch type {
        case .title: return accent
        case .richText: return accent
        case .number: return emerald
        case .select, .status: return indigo
        case .multiSelect: return rose
        case .date: return coral
        case .checkbox: return emerald
        case .files: return sky
        case .url, .email, .phoneNumber: return indigo
        }
    }

    func notionDot(_ name: String) -> Color {
        switch name {
        case "gray": return Color(hex: dark ? 0xA1A1AA : 0x71717A)
        case "brown": return Color(hex: dark ? 0xC49A78 : 0x8F5E3C)
        case "orange": return Color(hex: dark ? 0xFB923C : 0xEA580C)
        case "yellow": return Color(hex: dark ? 0xFACC15 : 0xCA8A04)
        case "green": return Color(hex: dark ? 0x4ADE80 : 0x16A34A)
        case "blue": return Color(hex: dark ? 0x60A5FA : 0x2563EB)
        case "purple": return Color(hex: dark ? 0xC084FC : 0x7C3AED)
        case "pink": return Color(hex: dark ? 0xF472B6 : 0xDB2777)
        case "red": return Color(hex: dark ? 0xF87171 : 0xDC2626)
        default: return inkMuted
        }
    }
}

private struct TactilePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.965 : 1)
            .brightness(configuration.isPressed ? -0.03 : 0)
            .animation(.spring(response: 0.22, dampingFraction: 0.76), value: configuration.isPressed)
    }
}

private enum NotionFormPane { case write, fields, tables, history }

// MARK: - Main View

struct NotionFormView: View {
    @ObservedObject var store: NotionFormStore
    let openNotionSettings: () -> Void
    let close: () -> Void

    @AppStorage("notionFormPanel.night") private var night = false
    @State private var pane: NotionFormPane = .write
    @State private var tableSearch = ""
    @State private var manualURL = ""
    @State private var hoveredRow: String?
    @State private var hoveredHeader: String?
    @State private var refreshSpin: Double = 0
    @FocusState private var focusedField: String?

    private var p: TactileMonoPalette { TactileMonoPalette(dark: night) }

    private var hasAnyInput: Bool {
        store.visibleFields.contains { !(store.values[$0.name]?.isEmpty ?? true) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            topBar
                .padding(.horizontal, 14)
                .padding(.top, 11)
                .padding(.bottom, 9)

            Group {
                if !store.hasToken {
                    unconnectedView
                } else {
                    switch pane {
                    case .write: writeSheet
                    case .fields: fieldLayoutView
                    case .tables: tablesView
                    case .history: historyView
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            statusBanner
                .animation(.easeOut(duration: 0.2), value: store.statusMessage)

            if pane == .write && store.hasToken && store.schema != nil {
                footerBar
                    .padding(.horizontal, 14)
                    .padding(.top, 8)
                    .padding(.bottom, 12)
            }
        }
        .frame(minWidth: 360, maxWidth: .infinity, minHeight: 420, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(p.ink)
        .background(
            LinearGradient(colors: [p.bgTop, p.bgBottom], startPoint: .top, endPoint: .bottom)
        )
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(EditorResizeEdges())
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [p.rim, p.rim.opacity(0.15)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.9
                )
                .padding(0.5)
                .allowsHitTesting(false)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(p.border, lineWidth: 0.75)
                .allowsHitTesting(false)
        )
        .preferredColorScheme(night ? .dark : .light)
        .onAppear {
            store.clearStatus()
            store.onAppear()
            focusTitleIfPossible()
        }
        .onChange(of: store.values) { _ in
            if store.statusMessage != nil && hasAnyInput { store.clearStatus() }
        }
        .onChange(of: store.schema?.id) { _ in focusTitleIfPossible() }
        .onExitCommand {
            if pane != .write { withAnimation(.spring(response: 0.26, dampingFraction: 0.85)) { pane = .write } } else { close() }
        }
    }

    private func togglePane(_ target: NotionFormPane) {
        withAnimation(.spring(response: 0.26, dampingFraction: 0.85)) {
            pane = (pane == target) ? .write : target
        }
        if pane == .tables && store.targets.isEmpty {
            Task { await store.refreshTargets() }
        }
    }

    // MARK: - Top Bar (Micro-Icon Badge Left · Layered Hierarchical Icons Right)

    private var topBar: some View {
        HStack(spacing: 6) {
            HStack(spacing: 4) {
                Button { togglePane(.tables) } label: {
                    HStack(spacing: 7) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                .fill(store.schema == nil ? p.surface : p.accent.opacity(night ? 0.2 : 0.12))
                                .frame(width: 20, height: 20)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                        .stroke(store.schema == nil ? .clear : p.accent.opacity(0.24), lineWidth: 0.5)
                                )
                            Image(systemName: "tablecells.fill")
                                .symbolRenderingMode(.hierarchical)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(store.schema == nil ? p.inkMuted : p.accent)
                        }
                        Text(store.schema?.name ?? L("选择表格"))
                            .font(.system(size: 13.5, weight: .semibold))
                            .tracking(-0.15)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Image(systemName: pane == .tables ? "chevron.up" : "chevron.down")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(p.inkMuted)
                    }
                    .padding(.leading, 4).padding(.trailing, 9).frame(height: 28)
                    .background(
                        (pane == .tables || hoveredHeader == "table") ? p.surface : p.surface.opacity(0.55),
                        in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(TactilePressStyle())
                .onHover { over in hoveredHeader = over ? "table" : (hoveredHeader == "table" ? nil : hoveredHeader) }
                .help(L("切换 Notion 表格"))

                if store.loadingSchema || store.loadingTargets {
                    ProgressView().controlSize(.mini).scaleEffect(0.68).frame(width: 26, height: 26)
                } else if let schema = store.schema {
                    Button {
                        withAnimation(.spring(response: 0.45, dampingFraction: 0.72)) { refreshSpin += 360 }
                        Task { await store.loadSchema(id: schema.id, fallbackName: schema.name) }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .symbolRenderingMode(.hierarchical)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(hoveredHeader == "refresh" ? p.accent : p.inkMuted)
                            .rotationEffect(.degrees(refreshSpin))
                            .frame(width: 26, height: 26)
                            .background(hoveredHeader == "refresh" ? p.accent.opacity(night ? 0.16 : 0.09) : .clear, in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(TactilePressStyle())
                    .onHover { over in hoveredHeader = over ? "refresh" : (hoveredHeader == "refresh" ? nil : hoveredHeader) }
                    .help(L("刷新字段"))
                }
            }
            .layoutPriority(1)

            Spacer(minLength: 4)

            HStack(spacing: 2) {
                if store.schema != nil {
                    headerIcon("fields", symbol: "slider.horizontal.3", active: pane == .fields, dot: store.hiddenFieldCount > 0, hoverTint: p.indigo, help: L("字段顺序与显示")) {
                        togglePane(.fields)
                    }
                }
                headerIcon("history", symbol: "clock.arrow.circlepath", active: pane == .history, dot: false, hoverTint: p.sky, help: L("最近写入记录")) {
                    togglePane(.history)
                }
                headerIcon("theme", symbol: night ? "sun.max.fill" : "moon.stars.fill", active: false, dot: false, hoverTint: night ? p.amber : p.indigo, help: L("切换纯白/纯黑")) {
                    withAnimation(.easeInOut(duration: 0.2)) { night.toggle() }
                }
                headerIcon("close", symbol: "xmark", active: false, dot: false, hoverTint: p.ink, help: L("收起"), action: close)
            }
        }
    }

    private func headerIcon(_ id: String, symbol: String, active: Bool, dot: Bool, hoverTint: Color, help: String, action: @escaping () -> Void) -> some View {
        let hovered = hoveredHeader == id
        return Button(action: action) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: symbol)
                    .symbolRenderingMode(.hierarchical)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(active ? p.invertedFg : (hovered ? hoverTint : p.inkMuted))
                    .frame(width: 26, height: 26)
                    .background(
                        active ? p.invertedBg : (hovered ? hoverTint.opacity(night ? 0.16 : 0.1) : .clear),
                        in: Circle()
                    )
                    .contentShape(Circle())
                if dot && !active {
                    Circle().fill(p.accent).frame(width: 5, height: 5).offset(x: -2.5, y: 2.5)
                }
            }
        }
        .buttonStyle(TactilePressStyle())
        .onHover { over in hoveredHeader = over ? id : (hoveredHeader == id ? nil : hoveredHeader) }
        .help(help)
    }

    // MARK: - Write Sheet

    private var writeSheet: some View {
        Group {
            if let schema = store.schema {
                let visible = store.visibleFields
                if visible.isEmpty {
                    VStack(spacing: 12) {
                        Text(schema.fields.isEmpty ? L("该表格没有可写入的字段") : L("当前所有字段都已隐藏"))
                            .font(.system(size: 14)).foregroundStyle(p.inkMuted)
                        Button(schema.fields.isEmpty ? L("切换其他表格") : L("恢复字段显示")) {
                            if schema.fields.isEmpty { pane = .tables } else { store.resetFieldLayout() }
                        }
                        .buttonStyle(.plain).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(p.accent)
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    let titleField = visible.first(where: { $0.type == .title })
                    let otherFields = visible.filter { $0.id != titleField?.id }
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 0) {
                            if let titleField {
                                heroTitleBlock(titleField, allVisible: visible)
                                    .padding(.horizontal, 14)
                                    .padding(.top, 6)
                                    .padding(.bottom, 10)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                ForEach(otherFields) { field in
                                    propertyRow(field)
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.bottom, 8)
                        }
                    }
                }
            } else if store.loadingTargets || store.loadingSchema {
                VStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text(L("正在读取 Notion 表格字段…")).font(.system(size: 13.5)).foregroundStyle(p.inkMuted)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 14) {
                    Image(systemName: "doc.text.fill")
                        .symbolRenderingMode(.hierarchical)
                        .font(.system(size: 28, weight: .light))
                        .foregroundStyle(p.accent)
                    Text(L("选一张 Notion 表格开始速记")).font(.system(size: 15, weight: .medium))
                    Button(L("选择表格")) { togglePane(.tables) }
                        .buttonStyle(TactilePressStyle())
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(p.invertedFg).padding(.horizontal, 16).padding(.vertical, 8)
                        .background(p.invertedBg, in: Capsule())
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func heroTitleBlock(_ field: NotionFieldSchema, allVisible: [NotionFieldSchema]) -> some View {
        let active = focusedField == field.name
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center) {
                HStack(spacing: 5) {
                    Image(systemName: "pencil.line")
                        .symbolRenderingMode(.hierarchical)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(active ? p.accent : p.inkMuted)
                    Text(field.name)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(active ? p.accent : p.inkMuted)
                }
                Spacer()
                HStack(spacing: 3.5) {
                    ForEach(allVisible.prefix(12)) { f in
                        let filled = !(store.values[f.name]?.isEmpty ?? true)
                        Capsule()
                            .fill(filled ? p.fieldTint(f.type) : p.inkFaint.opacity(0.45))
                            .frame(width: filled ? 10 : 4.5, height: 4.5)
                            .animation(.spring(response: 0.28, dampingFraction: 0.78), value: filled)
                    }
                }
            }
            TextField(L("写下标题…"), text: textBinding(field.name))
                .textFieldStyle(.plain)
                .font(.system(size: 20, weight: .semibold))
                .focused($focusedField, equals: field.name)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(active ? p.surfaceElevated : p.surface.opacity(0.62))
                .shadow(color: active ? p.accent.opacity(night ? 0.16 : 0.08) : .clear, radius: 8, y: 2)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(active ? p.accent.opacity(night ? 0.55 : 0.35) : .clear, lineWidth: 1)
        )
        .animation(.easeInOut(duration: 0.16), value: active)
    }

    private func propertyRow(_ field: NotionFieldSchema) -> some View {
        let topAligned = field.type == .multiSelect || field.type == .files
        let isHovered = hoveredRow == field.id
        let isFocused = focusedField == field.name
        let isFilled = !(store.values[field.name]?.isEmpty ?? true)
        let tint = p.fieldTint(field.type)
        return HStack(alignment: topAligned ? .top : .center, spacing: 10) {
            HStack(spacing: 7.5) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(tint.opacity(isFilled ? (night ? 0.22 : 0.14) : (isHovered ? (night ? 0.14 : 0.09) : (night ? 0.09 : 0.06))))
                        .frame(width: 22, height: 22)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(tint.opacity(isFilled ? 0.28 : 0.08), lineWidth: 0.5)
                        )
                    Image(systemName: field.type.symbolName)
                        .symbolRenderingMode(.hierarchical)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(tint.opacity(isFilled ? 1.0 : (isHovered ? 0.85 : 0.65)))
                }
                .scaleEffect(isFilled ? 1.03 : 1)
                .animation(.spring(response: 0.24, dampingFraction: 0.8), value: isFilled)

                Text(field.name)
                    .font(.system(size: 13.5, weight: isFilled ? .medium : .regular))
                    .foregroundStyle(isFilled ? p.ink : p.inkSecondary)
                    .lineLimit(1)
            }
            .frame(width: 88, alignment: .leading)
            .padding(.top, topAligned ? 3 : 0)

            fieldControl(field)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6.5)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isFocused ? p.surface.opacity(0.85) : (isHovered ? p.surface.opacity(0.55) : .clear))
        )
        .onHover { over in
            hoveredRow = over ? field.id : (hoveredRow == field.id ? nil : hoveredRow)
        }
    }

    @ViewBuilder
    private func fieldControl(_ field: NotionFieldSchema) -> some View {
        switch field.type {
        case .title:
            TextField(L("写下标题…"), text: textBinding(field.name))
                .textFieldStyle(.plain)
                .font(.system(size: 14.5, weight: .medium))
                .focused($focusedField, equals: field.name)
        case .richText:
            TextField(L("填写内容…"), text: textBinding(field.name))
                .textFieldStyle(.plain)
                .font(.system(size: 14))
                .focused($focusedField, equals: field.name)
        case .number:
            TextField("0", text: numberBinding(field.name))
                .textFieldStyle(.plain)
                .font(.system(size: 14.5, weight: .medium, design: .monospaced))
                .focused($focusedField, equals: field.name)
        case .url, .email, .phoneNumber:
            TextField(field.type == .url ? "https://" : L("填写…"), text: textBinding(field.name))
                .textFieldStyle(.plain)
                .font(.system(size: 13.5, design: .monospaced))
                .focused($focusedField, equals: field.name)
        case .checkbox:
            let binding = checkboxBinding(field.name)
            Button { withAnimation(.spring(response: 0.24, dampingFraction: 0.78)) { binding.wrappedValue.toggle() } } label: {
                HStack(spacing: 8) {
                    ZStack(alignment: binding.wrappedValue ? .trailing : .leading) {
                        Capsule()
                            .fill(binding.wrappedValue ? p.emerald : p.surface)
                            .frame(width: 32, height: 18)
                        Circle()
                            .fill(Color.white)
                            .frame(width: 14, height: 14)
                            .shadow(color: p.pillShadow, radius: 2, y: 1)
                            .padding(2)
                    }
                    Text(binding.wrappedValue ? L("已完成") : L("未勾选"))
                        .font(.system(size: 13.5))
                        .foregroundStyle(binding.wrappedValue ? p.ink : p.inkMuted)
                }
                .contentShape(Rectangle())
            }.buttonStyle(.plain)
        case .select, .status:
            TactileSingleSelect(field: field, selection: selectBinding(field.name), palette: p)
        case .multiSelect:
            TactileMultiSelect(field: field, selections: multiSelectBinding(field.name), palette: p)
        case .date:
            TactileDateControl(
                value: Binding(
                    get: { datePair(field.name) },
                    set: { store.values[field.name] = .date($0.date, includeTime: $0.includeTime) }
                ),
                palette: p
            )
        case .files:
            TactileFilesControl(field: field, store: store, palette: p)
        }
    }

    // MARK: - Field Layout Manager (Up/Down Arrows + Show/Hide)

    private var fieldLayoutView: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("字段顺序与显示")).font(.system(size: 14.5, weight: .semibold))
                    Text(L("调整录入顺序或隐藏不常用字段")).font(.system(size: 12)).foregroundStyle(p.inkMuted)
                }
                Spacer()
                Button(L("恢复默认")) { store.resetFieldLayout() }
                    .buttonStyle(TactilePressStyle())
                    .font(.system(size: 12.5)).foregroundStyle(p.inkSecondary)
                    .padding(.horizontal, 9).padding(.vertical, 4.5)
                    .background(p.surface, in: Capsule())
                Button(L("完成")) { withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) { pane = .write } }
                    .buttonStyle(TactilePressStyle())
                    .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(p.invertedFg)
                    .padding(.horizontal, 11).padding(.vertical, 4.5)
                    .background(p.invertedBg, in: Capsule())
            }
            .padding(.horizontal, 16).padding(.vertical, 8)

            let fields = store.orderedFields
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(fields.enumerated()), id: \.element.id) { idx, field in
                        let hidden = store.isFieldHidden(field.name)
                        let tint = p.fieldTint(field.type)
                        HStack(spacing: 9) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(tint.opacity(hidden ? 0.05 : (night ? 0.2 : 0.12)))
                                    .frame(width: 22, height: 22)
                                Image(systemName: field.type.symbolName)
                                    .symbolRenderingMode(.hierarchical)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(hidden ? p.inkFaint : tint)
                            }
                            Text(field.name)
                                .font(.system(size: 14, weight: hidden ? .regular : .medium))
                                .foregroundStyle(hidden ? p.inkFaint : p.ink)
                                .strikethrough(hidden, color: p.inkFaint)
                                .lineLimit(1)
                            Text(field.type.displayLabel)
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(p.inkMuted)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(p.surfaceElevated.opacity(hidden ? 0.4 : 1), in: Capsule())
                            Spacer()
                            HStack(spacing: 2) {
                                Button {
                                    withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) { store.moveField(field.name, direction: -1) }
                                } label: {
                                    Image(systemName: "chevron.up")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(idx == 0 ? p.inkFaint.opacity(0.4) : p.ink)
                                        .frame(width: 24, height: 24)
                                        .background(p.surfaceElevated, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                        .shadow(color: p.pillShadow.opacity(0.6), radius: 1.5, y: 0.5)
                                }.buttonStyle(TactilePressStyle()).disabled(idx == 0)

                                Button {
                                    withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) { store.moveField(field.name, direction: 1) }
                                } label: {
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(idx == fields.count - 1 ? p.inkFaint.opacity(0.4) : p.ink)
                                        .frame(width: 24, height: 24)
                                        .background(p.surfaceElevated, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                        .shadow(color: p.pillShadow.opacity(0.6), radius: 1.5, y: 0.5)
                                }.buttonStyle(TactilePressStyle()).disabled(idx == fields.count - 1)
                            }
                            .padding(2)
                            .background(p.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                            Button {
                                withAnimation(.spring(response: 0.22, dampingFraction: 0.8)) { store.toggleFieldVisibility(field.name) }
                            } label: {
                                Image(systemName: hidden ? "eye.slash" : "eye.fill")
                                    .symbolRenderingMode(.hierarchical)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(hidden ? p.inkFaint : p.accent)
                                    .frame(width: 28, height: 26)
                                    .background(hidden ? p.surface : p.accent.opacity(night ? 0.2 : 0.12), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                            }.buttonStyle(TactilePressStyle()).help(hidden ? L("显示字段") : L("隐藏字段"))
                        }
                        .padding(.horizontal, 10).padding(.vertical, 7)
                        .background(hidden ? .clear : p.surface.opacity(0.5), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 6)
            }
        }
    }

    // MARK: - Tables Picker

    private var tablesView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                TextField(L("粘贴 Notion 表格链接或 ID…"), text: $manualURL)
                    .textFieldStyle(.plain).font(.system(size: 13, design: .monospaced))
                    .padding(.horizontal, 11).padding(.vertical, 7.5)
                    .background(p.surface, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .onSubmit { connectManualURL() }
                Button(L("读取")) { connectManualURL() }
                    .buttonStyle(TactilePressStyle())
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(p.invertedFg).padding(.horizontal, 13).padding(.vertical, 7.5)
                    .background(p.invertedBg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .disabled(manualURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.loadingSchema)
            }
            .padding(.horizontal, 14)

            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").font(.system(size: 11.5)).foregroundStyle(p.inkMuted)
                TextField(L("筛选已授权表格…"), text: $tableSearch).textFieldStyle(.plain).font(.system(size: 13.5))
                Button(L("刷新")) { Task { await store.refreshTargets() } }
                    .buttonStyle(.plain).font(.system(size: 12.5, weight: .medium)).foregroundStyle(p.accent).disabled(store.loadingTargets)
            }
            .padding(.horizontal, 11).padding(.vertical, 6.5)
            .background(p.surface.opacity(0.65), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .padding(.horizontal, 14)

            let filtered = store.targets.filter { tableSearch.isEmpty || $0.name.localizedCaseInsensitiveContains(tableSearch) }
            if filtered.isEmpty {
                VStack(spacing: 8) {
                    Text(store.loadingTargets ? L("正在拉取表格列表…") : L("没有匹配的表格，请在 Notion 中为该表格添加你的集成连接。"))
                        .font(.system(size: 13.5)).foregroundStyle(p.inkMuted).multilineTextAlignment(.center).padding(20)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 3) {
                        ForEach(filtered) { item in
                            let current = store.schema?.id == item.id
                            Button {
                                Task { await store.selectDatabase(item); pane = .write }
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: current ? "checkmark.circle.fill" : "tablecells.fill")
                                        .symbolRenderingMode(.hierarchical)
                                        .font(.system(size: 13))
                                        .foregroundStyle(current ? p.accent : p.inkFaint)
                                    Text(item.name).font(.system(size: 14, weight: current ? .semibold : .regular)).lineLimit(1)
                                    Spacer()
                                    if current {
                                        Text(L("当前")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(p.accent)
                                            .padding(.horizontal, 8).padding(.vertical, 2.5)
                                            .background(p.accent.opacity(night ? 0.2 : 0.12), in: Capsule())
                                    }
                                }
                                .padding(.horizontal, 12).padding(.vertical, 9)
                                .background(current ? p.surface : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 4)
                }
            }
        }
        .padding(.top, 4)
    }

    private func connectManualURL() {
        let value = manualURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        Task { await store.connectByInput(value); if store.errorMessage == nil { manualURL = ""; pane = .write } }
    }

    // MARK: - History

    private var historyView: some View {
        Group {
            if store.records.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "tray.fill")
                        .symbolRenderingMode(.hierarchical)
                        .font(.system(size: 24, weight: .light))
                        .foregroundStyle(p.inkFaint)
                    Text(L("写入后的页面会留在这里，支持一键打开或套用")).font(.system(size: 13.5)).foregroundStyle(p.inkMuted)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(store.records) { rec in
                            VStack(alignment: .leading, spacing: 5) {
                                HStack(alignment: .firstTextBaseline, spacing: 6) {
                                    Text(rec.title).font(.system(size: 14.5, weight: .semibold)).lineLimit(1)
                                    Spacer()
                                    Text(rec.createdAt.formatted(date: .numeric, time: .shortened))
                                        .font(.system(size: 11, design: .monospaced)).foregroundStyle(p.inkMuted)
                                }
                                if !rec.summary.isEmpty {
                                    Text(rec.summary).font(.system(size: 12.5)).foregroundStyle(p.inkSecondary).lineLimit(2)
                                }
                                HStack(spacing: 10) {
                                    Text(rec.databaseName)
                                        .font(.system(size: 11)).foregroundStyle(p.inkMuted)
                                        .padding(.horizontal, 7).padding(.vertical, 2)
                                        .background(p.surfaceElevated, in: Capsule())
                                    Spacer()
                                    if store.schema?.id == rec.databaseID {
                                        Button(L("套用")) { store.applyRecordTemplate(rec); pane = .write }
                                            .buttonStyle(.plain).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(p.accent)
                                    }
                                    if let url = URL(string: rec.pageURL) {
                                        Button(L("打开")) { NSWorkspace.shared.open(url) }
                                            .buttonStyle(.plain).font(.system(size: 12.5)).foregroundStyle(p.inkMuted)
                                    }
                                }.padding(.top, 2)
                            }
                            .padding(.horizontal, 12).padding(.vertical, 10)
                            .background(p.surface.opacity(0.65), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 6)
                }
            }
        }
    }

    // MARK: - Unconnected, Status & Footer

    private var unconnectedView: some View {
        VStack(spacing: 14) {
            Image(systemName: "doc.plaintext.fill")
                .symbolRenderingMode(.hierarchical)
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(p.accent)
            Text(L("先连接你的 Notion 集成")).font(.system(size: 15, weight: .semibold))
            Text(L("表格速记直接复用「创作」里保存的 Notion 密钥，连接后即可读取任意表格字段并快速写入新页面。"))
                .font(.system(size: 13.5)).foregroundStyle(p.inkMuted).multilineTextAlignment(.center).frame(maxWidth: 260)
            Button(L("前往设置连接 Notion"), action: openNotionSettings)
                .buttonStyle(TactilePressStyle())
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(p.invertedFg).padding(.horizontal, 16).padding(.vertical, 8)
                .background(p.invertedBg, in: Capsule())
        }.frame(maxWidth: .infinity, maxHeight: .infinity).padding(20)
    }

    @ViewBuilder
    private var statusBanner: some View {
        if let error = store.errorMessage {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.circle.fill").font(.system(size: 12))
                Text(error).font(.system(size: 12.5)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Button { store.errorMessage = nil } label: { Image(systemName: "xmark").font(.system(size: 10)) }.buttonStyle(.plain)
            }
            .foregroundStyle(p.danger)
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(p.danger.opacity(0.08), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .padding(.horizontal, 14).padding(.bottom, 4)
        } else if let status = store.statusMessage {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 12))
                Text(status).font(.system(size: 12.5)).lineLimit(1)
                Spacer(minLength: 4)
                if let raw = store.lastCreatedURL, let url = URL(string: raw) {
                    Button(L("打开")) { NSWorkspace.shared.open(url); store.clearStatus() }
                        .buttonStyle(.plain).font(.system(size: 12.5, weight: .semibold)).underline()
                }
                Button { store.clearStatus() } label: { Image(systemName: "xmark").font(.system(size: 10)) }.buttonStyle(.plain)
            }
            .foregroundStyle(p.success)
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(p.success.opacity(0.08), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .padding(.horizontal, 14).padding(.bottom, 4)
            .transition(.opacity)
        }
    }

    private var footerBar: some View {
        HStack(spacing: 10) {
            Button(L("清空")) { store.clearForm() }
                .buttonStyle(TactilePressStyle())
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(hasAnyInput ? p.inkSecondary : p.inkFaint)
                .padding(.horizontal, 11).padding(.vertical, 6.5)
                .background(hasAnyInput ? p.surface : .clear, in: Capsule())
                .disabled(!hasAnyInput)
                .animation(.easeInOut(duration: 0.15), value: hasAnyInput)

            Spacer()

            Button { Task { await store.submit() } } label: {
                HStack(spacing: 8) {
                    if store.submitting {
                        ProgressView().controlSize(.mini).scaleEffect(0.68)
                    }
                    Text(store.submitting ? L("写入中…") : L("写入页面"))
                        .font(.system(size: 13.5, weight: .semibold))
                        .tracking(-0.1)
                    HStack(spacing: 2) {
                        keyCap("⌘")
                        keyCap("↵")
                    }
                }
                .foregroundStyle(p.primaryFg)
                .padding(.leading, 11).padding(.trailing, 8).frame(height: 34)
                .background(
                    ZStack {
                        Capsule().fill(
                            LinearGradient(colors: [p.primaryTop, p.primaryBottom], startPoint: .top, endPoint: .bottom)
                        )
                        Capsule()
                            .strokeBorder(
                                LinearGradient(
                                    colors: [p.primaryFg.opacity(night ? 0.3 : 0.22), p.primaryFg.opacity(0.03)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 0.75
                            )
                    }
                )
                .shadow(color: Color.black.opacity(night ? 0.55 : 0.16), radius: 8, y: 3)
                .shadow(color: Color.black.opacity(night ? 0.35 : 0.08), radius: 2, y: 1)
            }
            .buttonStyle(TactilePressStyle())
            .disabled(store.submitting)
            .keyboardShortcut(.return, modifiers: .command)
        }
    }

    private func keyCap(_ symbol: String) -> some View {
        Text(symbol)
            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
            .foregroundStyle(p.primaryFg.opacity(0.86))
            .frame(minWidth: 19, minHeight: 19)
            .background(p.primaryFg.opacity(night ? 0.1 : 0.14), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
    }

    // MARK: - Bindings

    private func focusTitleIfPossible() {
        guard let title = store.visibleFields.first(where: { $0.type == .title })?.name else { return }
        DispatchQueue.main.async { focusedField = title }
    }

    private func textBinding(_ name: String) -> Binding<String> {
        Binding(get: { if case .text(let s) = store.values[name] { return s }; return "" },
                set: { store.values[name] = .text($0) })
    }

    private func numberBinding(_ name: String) -> Binding<String> {
        Binding(get: { if case .number(let s) = store.values[name] { return s }; return "" },
                set: { store.values[name] = .number($0) })
    }

    private func selectBinding(_ name: String) -> Binding<String?> {
        Binding(get: { if case .select(let s) = store.values[name] { return s }; return nil },
                set: { store.values[name] = .select($0) })
    }

    private func multiSelectBinding(_ name: String) -> Binding<[String]> {
        Binding(get: { if case .multiSelect(let arr) = store.values[name] { return arr }; return [] },
                set: { store.values[name] = .multiSelect($0) })
    }

    private func checkboxBinding(_ name: String) -> Binding<Bool> {
        Binding(get: { if case .checkbox(let b) = store.values[name] { return b }; return false },
                set: { store.values[name] = .checkbox($0) })
    }

    private func datePair(_ name: String) -> (date: Date?, includeTime: Bool) {
        if case .date(let d, let includeTime) = store.values[name] { return (d, includeTime) }
        return (nil, false)
    }
}

// MARK: - Tactile Segmented Date & Time Control (Floating Hover Pill + Micro-Tint)

private struct TactileDateControl: View {
    @Binding var value: (date: Date?, includeTime: Bool)
    let palette: TactileMonoPalette
    @State private var showingPopover = false
    @State private var hoveredSeg: Int?

    private static let dateDisplay: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "zh_CN"); f.dateFormat = "yyyy.MM.dd"; return f
    }()
    private static let weekdayDisplay: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "zh_CN"); f.dateFormat = "EEE"; return f
    }()
    private static let timeDisplay: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "HH:mm"; return f
    }()

    var body: some View {
        HStack(spacing: 5) {
            if let date = value.date {
                Button { showingPopover.toggle() } label: {
                    HStack(spacing: 5) {
                        Text(Self.dateDisplay.string(from: date))
                            .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(palette.ink)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                        Text(Self.weekdayDisplay.string(from: date))
                            .font(.system(size: 11.5))
                            .foregroundStyle(palette.inkMuted)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                        if value.includeTime {
                            Text(Self.timeDisplay.string(from: date))
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .monospacedDigit()
                                .foregroundStyle(palette.coral)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 5.5).padding(.vertical, 1.5)
                                .background(palette.coral.opacity(palette.dark ? 0.2 : 0.12), in: Capsule())
                        }
                    }
                    .padding(.horizontal, 8).padding(.vertical, 4.5)
                    .background(palette.surfaceElevated, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.border, lineWidth: 0.6))
                    .shadow(color: palette.pillShadow, radius: 2.5, y: 1)
                }
                .buttonStyle(TactilePressStyle())
                .popover(isPresented: $showingPopover, arrowEdge: .bottom) {
                    TactileCalendarPopover(value: $value, palette: palette, close: { showingPopover = false })
                }

                Button { value = (nil, false) } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(palette.inkMuted)
                        .frame(width: 21, height: 21)
                        .background(palette.surface, in: Circle())
                }
                .buttonStyle(TactilePressStyle())
                .help(L("清空日期"))
            } else {
                HStack(spacing: 2) {
                    trackPill(index: 0, title: L("今天")) { value = (Date(), false) }
                    trackPill(index: 1, title: L("此刻")) { value = (Date(), true) }
                    Button {
                        if value.date == nil { value = (Date(), false) }
                        showingPopover = true
                    } label: {
                        HStack(spacing: 3.5) {
                            Image(systemName: "calendar")
                                .font(.system(size: 10.5))
                                .foregroundStyle(hoveredSeg == 2 ? palette.coral : palette.inkMuted)
                            Text(L("日历"))
                                .font(.system(size: 12.5, weight: hoveredSeg == 2 ? .medium : .regular))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .foregroundStyle(hoveredSeg == 2 ? palette.ink : palette.inkSecondary)
                        .padding(.horizontal, 8.5).frame(height: 24)
                        .background(
                            hoveredSeg == 2 ? palette.surfaceElevated : .clear,
                            in: RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                        )
                        .shadow(color: hoveredSeg == 2 ? palette.pillShadow : .clear, radius: 2, y: 1)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .onHover { over in
                        withAnimation(.easeInOut(duration: 0.14)) {
                            hoveredSeg = over ? 2 : (hoveredSeg == 2 ? nil : hoveredSeg)
                        }
                    }
                    .popover(isPresented: $showingPopover, arrowEdge: .bottom) {
                        TactileCalendarPopover(value: $value, palette: palette, close: { showingPopover = false })
                    }
                }
                .padding(2.5)
                .background(palette.surface, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
        }
    }

    private func trackPill(index: Int, title: String, action: @escaping () -> Void) -> some View {
        let hovered = hoveredSeg == index
        return Button(action: action) {
            Text(title)
                .font(.system(size: 12.5, weight: hovered ? .medium : .regular))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(hovered ? palette.ink : palette.inkSecondary)
                .padding(.horizontal, 9).frame(height: 24)
                .background(
                    hovered ? palette.surfaceElevated : .clear,
                    in: RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                )
                .shadow(color: hovered ? palette.pillShadow : .clear, radius: 2, y: 1)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { over in
            withAnimation(.easeInOut(duration: 0.14)) {
                hoveredSeg = over ? index : (hoveredSeg == index ? nil : hoveredSeg)
            }
        }
    }
}

private struct TactileCalendarPopover: View {
    @Binding var value: (date: Date?, includeTime: Bool)
    let palette: TactileMonoPalette
    let close: () -> Void

    @State private var displayMonth: Date
    @State private var hoveredDay: Int?
    @State private var hoveredPreset: Int?
    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian); c.firstWeekday = 2; return c
    }()
    private let weekdays = ["一", "二", "三", "四", "五", "六", "日"]

    init(value: Binding<(date: Date?, includeTime: Bool)>, palette: TactileMonoPalette, close: @escaping () -> Void) {
        self._value = value
        self.palette = palette
        self.close = close
        let base = value.wrappedValue.date ?? Date()
        self._displayMonth = State(initialValue: base)
    }

    private var selectedDate: Date { value.date ?? Date() }

    private var monthTitle: String {
        let f = DateFormatter(); f.locale = Locale(identifier: "zh_CN"); f.dateFormat = "yyyy年 M月"
        return f.string(from: displayMonth)
    }

    private var monthGrid: [Int?] {
        guard let start = calendar.date(from: calendar.dateComponents([.year, .month], from: displayMonth)),
              let range = calendar.range(of: .day, in: .month, for: start) else { return [] }
        let weekday = calendar.component(.weekday, from: start)
        let leading = (weekday + 5) % 7
        return Array(repeating: nil, count: leading) + range.map { Optional($0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 2) {
                presetBtn(0, L("今天")) { setDay(Date(), keepTime: value.includeTime) }
                presetBtn(1, L("昨天")) { setDay(calendar.date(byAdding: .day, value: -1, to: Date()) ?? Date(), keepTime: value.includeTime) }
                presetBtn(2, L("此刻")) { value = (Date(), true); displayMonth = Date() }
                presetBtn(3, L("明天")) { setDay(calendar.date(byAdding: .day, value: 1, to: Date()) ?? Date(), keepTime: value.includeTime) }
            }
            .padding(2.5)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: 9, style: .continuous))

            HStack {
                Text(monthTitle).font(.system(size: 14, weight: .semibold)).tracking(-0.2)
                Spacer()
                HStack(spacing: 4) {
                    Button { shiftMonth(-1) } label: {
                        Image(systemName: "chevron.left").font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(palette.inkSecondary).frame(width: 24, height: 24)
                            .background(palette.surface, in: Circle())
                    }.buttonStyle(TactilePressStyle())
                    Button { shiftMonth(1) } label: {
                        Image(systemName: "chevron.right").font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(palette.inkSecondary).frame(width: 24, height: 24)
                            .background(palette.surface, in: Circle())
                    }.buttonStyle(TactilePressStyle())
                }
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 4) {
                ForEach(weekdays, id: \.self) { w in
                    Text(w).font(.system(size: 11, weight: .medium)).foregroundStyle(palette.inkMuted).frame(height: 18)
                }
                ForEach(Array(monthGrid.enumerated()), id: \.offset) { _, day in
                    if let day {
                        let date = dateFor(day: day)
                        let isSelected = calendar.isDate(date, inSameDayAs: selectedDate)
                        let isToday = calendar.isDateInToday(date)
                        Button {
                            withAnimation(.spring(response: 0.2, dampingFraction: 0.8)) {
                                setDay(date, keepTime: value.includeTime)
                            }
                        } label: {
                            Text("\(day)")
                                .font(.system(size: 13, weight: isSelected || isToday ? .semibold : .regular, design: .monospaced))
                                .foregroundStyle(isSelected ? palette.invertedFg : (isToday ? palette.coral : palette.ink))
                                .frame(width: 30, height: 28)
                                .background(
                                    isSelected ? palette.invertedBg : (hoveredDay == day ? palette.surface : .clear),
                                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .stroke(isToday && !isSelected ? palette.coral.opacity(0.6) : .clear, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                        .onHover { over in hoveredDay = over ? day : (hoveredDay == day ? nil : hoveredDay) }
                    } else {
                        Color.clear.frame(height: 28)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    HStack(spacing: 6) {
                        Image(systemName: value.includeTime ? "clock.fill" : "clock")
                            .symbolRenderingMode(.hierarchical)
                            .font(.system(size: 12)).foregroundStyle(value.includeTime ? palette.coral : palette.inkMuted)
                        Text(L("精确到时间")).font(.system(size: 13, weight: .medium))
                    }
                    Spacer()
                    Toggle("", isOn: Binding(get: { value.includeTime }, set: { value = (selectedDate, $0) }))
                        .labelsHidden().toggleStyle(.switch).controlSize(.mini)
                }

                if value.includeTime {
                    let comps = calendar.dateComponents([.hour, .minute], from: selectedDate)
                    let hour = comps.hour ?? 0
                    let minute = comps.minute ?? 0
                    HStack(spacing: 6) {
                        timeStepper(label: String(format: "%02d", hour), minus: { adjustMinutes(-60) }, plus: { adjustMinutes(60) })
                        Text(":").font(.system(size: 14, weight: .bold, design: .monospaced)).foregroundStyle(palette.inkMuted)
                        timeStepper(label: String(format: "%02d", minute), minus: { adjustMinutes(-5) }, plus: { adjustMinutes(5) })
                        Spacer()
                        Button(L("现在")) { value = (Date(), true); displayMonth = Date() }
                            .buttonStyle(TactilePressStyle())
                            .font(.system(size: 12, weight: .medium)).foregroundStyle(palette.coral)
                            .padding(.horizontal, 9).padding(.vertical, 4.5)
                            .background(palette.surfaceElevated, in: Capsule())
                            .shadow(color: palette.pillShadow, radius: 2, y: 0.5)
                    }
                }
            }
            .padding(10)
            .background(palette.surface.opacity(0.65), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            HStack {
                Button(L("清空")) { value = (nil, false); close() }
                    .buttonStyle(.plain).font(.system(size: 12.5)).foregroundStyle(palette.inkMuted)
                Spacer()
                Button(L("确定")) { close() }
                    .buttonStyle(TactilePressStyle())
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.invertedFg)
                    .padding(.horizontal, 14).padding(.vertical, 5.5)
                    .background(palette.invertedBg, in: Capsule())
            }
        }
        .padding(14)
        .frame(width: 276)
        .background(palette.bgTop)
    }

    private func presetBtn(_ idx: Int, _ title: String, action: @escaping () -> Void) -> some View {
        let hovered = hoveredPreset == idx
        return Button(action: action) {
            Text(title).font(.system(size: 12, weight: hovered ? .semibold : .medium))
                .foregroundStyle(hovered ? palette.ink : palette.inkSecondary)
                .frame(maxWidth: .infinity).frame(height: 24)
                .background(hovered ? palette.surfaceElevated : .clear, in: RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                .shadow(color: hovered ? palette.pillShadow : .clear, radius: 1.5, y: 0.5)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { over in hoveredPreset = over ? idx : (hoveredPreset == idx ? nil : hoveredPreset) }
    }

    private func timeStepper(label: String, minus: @escaping () -> Void, plus: @escaping () -> Void) -> some View {
        HStack(spacing: 4) {
            Button(action: minus) {
                Image(systemName: "minus").font(.system(size: 9, weight: .bold)).foregroundStyle(palette.inkMuted)
                    .frame(width: 20, height: 24).contentShape(Rectangle())
            }.buttonStyle(.plain)
            Text(label).font(.system(size: 13.5, weight: .semibold, design: .monospaced)).frame(minWidth: 22)
            Button(action: plus) {
                Image(systemName: "plus").font(.system(size: 9, weight: .bold)).foregroundStyle(palette.inkMuted)
                    .frame(width: 20, height: 24).contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
        .padding(.horizontal, 4)
        .background(palette.surfaceElevated, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .shadow(color: palette.pillShadow, radius: 1.5, y: 0.5)
    }

    private func shiftMonth(_ offset: Int) {
        if let next = calendar.date(byAdding: .month, value: offset, to: displayMonth) { displayMonth = next }
    }

    private func dateFor(day: Int) -> Date {
        var comps = calendar.dateComponents([.year, .month], from: displayMonth)
        comps.day = day
        let time = calendar.dateComponents([.hour, .minute], from: selectedDate)
        comps.hour = time.hour
        comps.minute = time.minute
        return calendar.date(from: comps) ?? selectedDate
    }

    private func setDay(_ targetDay: Date, keepTime: Bool) {
        var comps = calendar.dateComponents([.year, .month, .day], from: targetDay)
        let t = calendar.dateComponents([.hour, .minute], from: selectedDate)
        comps.hour = t.hour
        comps.minute = t.minute
        let combined = calendar.date(from: comps) ?? targetDay
        value = (combined, keepTime)
        displayMonth = combined
    }

    private func adjustMinutes(_ delta: Int) {
        if let next = calendar.date(byAdding: .minute, value: delta, to: selectedDate) {
            value = (next, true)
            displayMonth = next
        }
    }
}

// MARK: - Tactile Single Select Popover

private struct TactileSingleSelect: View {
    let field: NotionFieldSchema
    @Binding var selection: String?
    let palette: TactileMonoPalette
    @State private var showingPopover = false
    @State private var query = ""
    @State private var hoveredID: String?

    private var filtered: [NotionFieldOption] {
        guard !query.isEmpty else { return field.options }
        return field.options.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        Button { query = ""; showingPopover.toggle() } label: {
            HStack(spacing: 6) {
                if let current = selection, let opt = field.options.first(where: { $0.name == current }) {
                    let tone = palette.notionDot(opt.color)
                    HStack(spacing: 6) {
                        Circle().fill(tone).frame(width: 6.5, height: 6.5)
                        Text(current).font(.system(size: 13.5, weight: .medium)).foregroundStyle(palette.ink).lineLimit(1)
                    }
                    .padding(.horizontal, 9.5).padding(.vertical, 4)
                    .background(tone.opacity(palette.dark ? 0.18 : 0.1), in: Capsule())
                    .overlay(Capsule().stroke(tone.opacity(0.28), lineWidth: 0.6))
                } else {
                    Text(L("选择…")).font(.system(size: 14)).foregroundStyle(palette.inkFaint)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 9.5)).foregroundStyle(palette.inkFaint)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .popover(isPresented: $showingPopover, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass").font(.system(size: 11.5)).foregroundStyle(palette.inkMuted)
                    TextField(L("搜索选项…"), text: $query).textFieldStyle(.plain).font(.system(size: 13.5))
                }
                .padding(.horizontal, 10).padding(.vertical, 7.5)
                .background(palette.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .padding(10)

                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(filtered) { opt in
                            let chosen = selection == opt.name
                            let tone = palette.notionDot(opt.color)
                            Button {
                                selection = chosen ? nil : opt.name
                                showingPopover = false
                            } label: {
                                HStack(spacing: 8) {
                                    Circle().fill(tone).frame(width: 7.5, height: 7.5)
                                    Text(opt.name).font(.system(size: 13.5, weight: chosen ? .semibold : .regular)).foregroundStyle(palette.ink)
                                    Spacer()
                                    if chosen {
                                        Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(tone)
                                    }
                                }
                                .padding(.horizontal, 10).padding(.vertical, 7)
                                .background(chosen ? tone.opacity(palette.dark ? 0.16 : 0.09) : (hoveredID == opt.id ? palette.surface.opacity(0.7) : .clear), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .onHover { over in hoveredID = over ? opt.id : (hoveredID == opt.id ? nil : hoveredID) }
                        }
                        if filtered.isEmpty {
                            Text(L("没有匹配的选项")).font(.system(size: 13)).foregroundStyle(palette.inkMuted).padding(10)
                        }
                    }.padding(.horizontal, 6).padding(.bottom, 6)
                }.frame(maxHeight: 220)

                HStack {
                    Text(LF("共 %d 项", field.options.count)).font(.system(size: 11, design: .monospaced)).foregroundStyle(palette.inkMuted)
                    Spacer()
                    if selection != nil {
                        Button(L("清空")) { selection = nil; showingPopover = false }
                            .buttonStyle(.plain).font(.system(size: 12.5, weight: .medium)).foregroundStyle(palette.accent)
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(palette.surface.opacity(0.45))
            }
            .frame(width: 244)
            .background(palette.bgTop)
        }
    }
}

// MARK: - Tactile Multi-Select Popover

private struct TactileMultiSelect: View {
    let field: NotionFieldSchema
    @Binding var selections: [String]
    let palette: TactileMonoPalette
    @State private var showingPopover = false
    @State private var query = ""
    @State private var hoveredID: String?

    private var filtered: [NotionFieldOption] {
        guard !query.isEmpty else { return field.options }
        return field.options.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            if selections.isEmpty {
                Button { query = ""; showingPopover = true } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus").font(.system(size: 10.5, weight: .semibold))
                        Text(L("添加标签…")).font(.system(size: 14))
                    }
                    .foregroundStyle(palette.inkFaint)
                    .padding(.vertical, 2)
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
            } else {
                PaperFlowLayout(spacing: 5) {
                    ForEach(selections, id: \.self) { name in
                        let colorName = field.options.first(where: { $0.name == name })?.color ?? "default"
                        let tone = palette.notionDot(colorName)
                        HStack(spacing: 5) {
                            Circle().fill(tone).frame(width: 6, height: 6)
                            Text(name).font(.system(size: 13, weight: .medium)).foregroundStyle(palette.ink)
                            Button { selections.removeAll { $0 == name } } label: {
                                Image(systemName: "xmark").font(.system(size: 8.5, weight: .bold)).foregroundStyle(palette.inkMuted)
                            }.buttonStyle(.plain)
                        }
                        .padding(.horizontal, 9).padding(.vertical, 3.5)
                        .background(tone.opacity(palette.dark ? 0.18 : 0.1), in: Capsule())
                        .overlay(Capsule().stroke(tone.opacity(0.26), lineWidth: 0.6))
                    }
                    Button { query = ""; showingPopover = true } label: {
                        Image(systemName: "plus").font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkSecondary)
                            .frame(width: 24, height: 24)
                            .background(palette.surface, in: Circle())
                    }.buttonStyle(TactilePressStyle()).help(L("增删选项"))
                }
            }
            Spacer(minLength: 0)
        }
        .popover(isPresented: $showingPopover, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass").font(.system(size: 11.5)).foregroundStyle(palette.inkMuted)
                    TextField(L("搜索标签…"), text: $query).textFieldStyle(.plain).font(.system(size: 13.5))
                }
                .padding(.horizontal, 10).padding(.vertical, 7.5)
                .background(palette.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .padding(10)

                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(filtered) { opt in
                            let chosen = selections.contains(opt.name)
                            let tone = palette.notionDot(opt.color)
                            Button {
                                if let idx = selections.firstIndex(of: opt.name) { selections.remove(at: idx) } else { selections.append(opt.name) }
                            } label: {
                                HStack(spacing: 8) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                            .fill(chosen ? tone : .clear)
                                            .frame(width: 16, height: 16)
                                            .overlay(RoundedRectangle(cornerRadius: 4.5, style: .continuous).stroke(chosen ? tone : palette.border, lineWidth: 0.85))
                                        if chosen {
                                            Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Color.white)
                                        }
                                    }
                                    Circle().fill(tone).frame(width: 7, height: 7)
                                    Text(opt.name).font(.system(size: 13.5, weight: chosen ? .semibold : .regular)).foregroundStyle(palette.ink)
                                    Spacer()
                                }
                                .padding(.horizontal, 10).padding(.vertical, 7)
                                .background(chosen ? tone.opacity(palette.dark ? 0.14 : 0.08) : (hoveredID == opt.id ? palette.surface.opacity(0.7) : .clear), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .onHover { over in hoveredID = over ? opt.id : (hoveredID == opt.id ? nil : hoveredID) }
                        }
                        if filtered.isEmpty {
                            Text(L("没有匹配的选项")).font(.system(size: 13)).foregroundStyle(palette.inkMuted).padding(10)
                        }
                    }.padding(.horizontal, 6).padding(.bottom, 6)
                }.frame(maxHeight: 225)

                HStack(spacing: 10) {
                    Text(LF("已选 %d 项", selections.count)).font(.system(size: 11, design: .monospaced)).foregroundStyle(palette.inkMuted)
                    Spacer()
                    if !selections.isEmpty {
                        Button(L("清空")) { selections.removeAll() }
                            .buttonStyle(.plain).font(.system(size: 12.5)).foregroundStyle(palette.inkMuted)
                    }
                    Button(L("完成")) { showingPopover = false }
                        .buttonStyle(TactilePressStyle())
                        .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(palette.invertedFg)
                        .padding(.horizontal, 11).padding(.vertical, 4.5)
                        .background(palette.invertedBg, in: Capsule())
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(palette.surface.opacity(0.45))
            }
            .frame(width: 252)
            .background(palette.bgTop)
        }
    }
}

// MARK: - Tactile Segmented Files & Media Control (1. 外链 · 2. 文件/图片 · 3. 粘贴)

private struct TactileFilesControl: View {
    let field: NotionFieldSchema
    @ObservedObject var store: NotionFormStore
    let palette: TactileMonoPalette
    @State private var showingURLPopover = false
    @State private var urlDraft = ""
    @State private var isDropTargeted = false
    @State private var hoveredSeg: Int?

    private var attachments: [NotionFileAttachment] {
        if case .files(let arr) = store.values[field.name] { return arr }
        return []
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if !attachments.isEmpty {
                PaperFlowLayout(spacing: 6) {
                    ForEach(attachments) { item in
                        attachmentCard(item)
                    }
                }
            }
            HStack(spacing: 2) {
                Button {
                    urlDraft = ""
                    showingURLPopover = true
                } label: {
                    HStack(spacing: 3.5) {
                        Image(systemName: "link")
                            .font(.system(size: 10.5))
                            .foregroundStyle(hoveredSeg == 0 ? palette.sky : palette.inkMuted)
                        Text(L("外链")).font(.system(size: 12.5, weight: hoveredSeg == 0 ? .medium : .regular))
                            .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                    }
                    .foregroundStyle(hoveredSeg == 0 ? palette.ink : palette.inkSecondary)
                    .padding(.horizontal, 8.5).frame(height: 24)
                    .background(hoveredSeg == 0 ? palette.surfaceElevated : .clear, in: RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                    .shadow(color: hoveredSeg == 0 ? palette.pillShadow : .clear, radius: 2, y: 1)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { over in withAnimation(.easeInOut(duration: 0.14)) { hoveredSeg = over ? 0 : (hoveredSeg == 0 ? nil : hoveredSeg) } }
                .popover(isPresented: $showingURLPopover, arrowEdge: .bottom) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(L("添加图片或文件链接")).font(.system(size: 13.5, weight: .semibold))
                        TextField("https://www.tradingview.com/x/...", text: $urlDraft)
                            .textFieldStyle(.plain).font(.system(size: 13, design: .monospaced))
                            .padding(.horizontal, 10).padding(.vertical, 7.5)
                            .background(palette.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .onSubmit { commitURL() }
                        HStack {
                            Spacer()
                            Button(L("添加")) { commitURL() }
                                .buttonStyle(TactilePressStyle())
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(palette.invertedFg)
                                .padding(.horizontal, 13).padding(.vertical, 5.5)
                                .background(palette.invertedBg, in: Capsule())
                        }
                    }
                    .padding(14).frame(width: 274).background(palette.bgTop)
                }

                Button { pickLocalFiles() } label: {
                    HStack(spacing: 3.5) {
                        Image(systemName: "photo.fill")
                            .symbolRenderingMode(.hierarchical)
                            .font(.system(size: 10.5))
                            .foregroundStyle(hoveredSeg == 1 ? palette.sky : palette.inkMuted)
                        Text(L("文件")).font(.system(size: 12.5, weight: hoveredSeg == 1 ? .medium : .regular))
                            .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                    }
                    .foregroundStyle(hoveredSeg == 1 ? palette.ink : palette.inkSecondary)
                    .padding(.horizontal, 8.5).frame(height: 24)
                    .background(hoveredSeg == 1 ? palette.surfaceElevated : .clear, in: RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                    .shadow(color: hoveredSeg == 1 ? palette.pillShadow : .clear, radius: 2, y: 1)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { over in withAnimation(.easeInOut(duration: 0.14)) { hoveredSeg = over ? 1 : (hoveredSeg == 1 ? nil : hoveredSeg) } }

                Button { store.pasteAttachment(to: field.name) } label: {
                    HStack(spacing: 3.5) {
                        Image(systemName: "doc.on.clipboard.fill")
                            .symbolRenderingMode(.hierarchical)
                            .font(.system(size: 10.5))
                            .foregroundStyle(hoveredSeg == 2 ? palette.sky : palette.inkMuted)
                        Text(L("粘贴")).font(.system(size: 12.5, weight: hoveredSeg == 2 ? .medium : .regular))
                            .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                    }
                    .foregroundStyle(hoveredSeg == 2 ? palette.ink : palette.inkSecondary)
                    .padding(.horizontal, 8.5).frame(height: 24)
                    .background(hoveredSeg == 2 ? palette.surfaceElevated : .clear, in: RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                    .shadow(color: hoveredSeg == 2 ? palette.pillShadow : .clear, radius: 2, y: 1)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { over in withAnimation(.easeInOut(duration: 0.14)) { hoveredSeg = over ? 2 : (hoveredSeg == 2 ? nil : hoveredSeg) } }
            }
            .padding(2.5)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .padding(isDropTargeted ? 6 : 0)
        .background(isDropTargeted ? palette.sky.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isDropTargeted ? palette.sky : .clear, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        )
        .onDrop(of: [.fileURL, .url], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers)
        }
    }

    @ViewBuilder
    private func attachmentCard(_ item: NotionFileAttachment) -> some View {
        HStack(spacing: 6) {
            switch item.source {
            case .localFile(let path, _):
                if item.isImage, let img = NSImage(contentsOfFile: path) {
                    Image(nsImage: img).resizable().scaledToFill()
                        .frame(width: 26, height: 26).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                } else {
                    Image(systemName: "doc.fill")
                        .symbolRenderingMode(.hierarchical)
                        .font(.system(size: 12)).foregroundStyle(palette.sky)
                }
            case .externalURL:
                ZStack {
                    RoundedRectangle(cornerRadius: 5).fill(palette.sky.opacity(palette.dark ? 0.2 : 0.12)).frame(width: 22, height: 22)
                    Image(systemName: "link").font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.sky)
                }
            }
            Text(item.name).font(.system(size: 12.5, weight: .medium)).lineLimit(1).frame(maxWidth: 112, alignment: .leading)
            Button { store.removeAttachment(item.id, from: field.name) } label: {
                Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(palette.inkMuted)
                    .frame(width: 18, height: 18).background(palette.surface, in: Circle())
            }.buttonStyle(.plain)
        }
        .padding(.horizontal, 6.5).padding(.vertical, 4)
        .background(palette.surfaceElevated, in: RoundedRectangle(cornerRadius: 8.5, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8.5, style: .continuous).stroke(palette.border, lineWidth: 0.6))
        .shadow(color: palette.pillShadow, radius: 2, y: 1)
    }

    private func commitURL() {
        let trimmed = urlDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        store.addExternalFileURL(trimmed, to: field.name)
        if store.errorMessage == nil { showingURLPopover = false }
    }

    private func pickLocalFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.image, .pdf, .data]
        if panel.runModal() == .OK {
            for url in panel.urls {
                store.addLocalFile(url: url, to: field.name)
            }
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        var handled = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                handled = true
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    let url: URL? = (item as? URL) ?? (item as? Data).flatMap { URL(dataRepresentation: $0, relativeTo: nil) }
                    if let url {
                        DispatchQueue.main.async { store.addLocalFile(url: url, to: field.name) }
                    }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                handled = true
                provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { item, _ in
                    let url: URL? = (item as? URL) ?? (item as? Data).flatMap { URL(dataRepresentation: $0, relativeTo: nil) }
                    if let url, let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" {
                        DispatchQueue.main.async { store.addExternalFileURL(url.absoluteString, to: field.name) }
                    }
                }
            }
        }
        return handled
    }
}

private struct PaperFlowLayout: Layout {
    var spacing: CGFloat = 6
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? 220
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0
        for view in subviews {
            let sz = view.sizeThatFits(.unspecified)
            if x > 0 && x + sz.width > maxW { x = 0; y += rowH + spacing; rowH = 0 }
            x += sz.width + spacing; rowH = max(rowH, sz.height)
        }
        return CGSize(width: maxW, height: y + rowH)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for view in subviews {
            let sz = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + sz.width > bounds.maxX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing; rowH = max(rowH, sz.height)
        }
    }
}
