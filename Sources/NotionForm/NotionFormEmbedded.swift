import AppKit
import SwiftUI

enum NotionFormSubPane: Equatable {
    case write, fields, tables, history
}

// MARK: - Embedded Secondary Table Navigation Bar (No Day/Night, No Close)

struct NotionFormSubBar: View {
    @ObservedObject var store: NotionFormStore
    let palette: ThemePalette
    @Binding var pane: NotionFormSubPane

    @State private var hovered: String?
    @State private var refreshSpin: Double = 0

    private var p: TactileMonoPalette { TactileMonoPalette(theme: palette) }

    var body: some View {
        HStack(spacing: 6) {
            HStack(spacing: 4) {
                Button { togglePane(.tables) } label: {
                    HStack(spacing: 6) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(store.schema == nil ? p.surface : p.accent.opacity(p.dark ? 0.22 : 0.13))
                                .frame(width: 18, height: 18)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .stroke(store.schema == nil ? .clear : p.accent.opacity(0.24), lineWidth: 0.5)
                                )
                            Image(systemName: "tablecells.fill")
                                .symbolRenderingMode(.hierarchical)
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(store.schema == nil ? p.inkMuted : p.accent)
                        }
                        Text(store.schema?.name ?? L("选择表格"))
                            .font(.system(size: 12.5, weight: .semibold))
                            .tracking(-0.1)
                            .foregroundStyle(p.ink)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Image(systemName: pane == .tables ? "chevron.up" : "chevron.down")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(p.inkMuted)
                    }
                    .padding(.leading, 4).padding(.trailing, 8).frame(height: 26)
                    .background(
                        (pane == .tables || hovered == "table") ? p.surfaceHover : p.surface,
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(TactilePressStyle())
                .onHover { over in hovered = over ? "table" : (hovered == "table" ? nil : hovered) }
                .help(L("切换 Notion 表格"))

                if store.loadingSchema || store.loadingTargets {
                    ProgressView().controlSize(.mini).scaleEffect(0.65).frame(width: 24, height: 24)
                } else if let schema = store.schema {
                    Button {
                        withAnimation(.spring(response: 0.45, dampingFraction: 0.72)) { refreshSpin += 360 }
                        Task { await store.loadSchema(id: schema.id, fallbackName: schema.name) }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .symbolRenderingMode(.hierarchical)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(hovered == "refresh" ? p.accent : p.inkMuted)
                            .rotationEffect(.degrees(refreshSpin))
                            .frame(width: 24, height: 24)
                            .background(hovered == "refresh" ? p.accent.opacity(p.dark ? 0.16 : 0.10) : .clear, in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(TactilePressStyle())
                    .onHover { over in hovered = over ? "refresh" : (hovered == "refresh" ? nil : hovered) }
                    .help(L("刷新字段"))
                }
            }
            .layoutPriority(1)

            Spacer(minLength: 4)

            HStack(spacing: 2) {
                if store.schema != nil {
                    subBarIcon("fields", symbol: "slider.horizontal.3", active: pane == .fields, dot: store.hiddenFieldCount > 0, help: L("字段顺序与显示")) {
                        togglePane(.fields)
                    }
                }
                subBarIcon("history", symbol: "clock.arrow.circlepath", active: pane == .history, dot: false, help: L("最近写入记录")) {
                    togglePane(.history)
                }
            }
        }
        .padding(.vertical, 5)
        .overlay(alignment: .bottom) {
            Rectangle().fill(p.hairline).frame(height: 0.5)
        }
    }

    private func togglePane(_ target: NotionFormSubPane) {
        withAnimation(.spring(response: 0.26, dampingFraction: 0.85)) {
            pane = (pane == target) ? .write : target
        }
        if pane == .tables && store.targets.isEmpty {
            Task { await store.refreshTargets() }
        }
    }

    private func subBarIcon(_ id: String, symbol: String, active: Bool, dot: Bool, help: String, action: @escaping () -> Void) -> some View {
        let isHovered = hovered == id
        return Button(action: action) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: symbol)
                    .symbolRenderingMode(.hierarchical)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(active ? p.invertedFg : (isHovered ? p.accent : p.inkMuted))
                    .frame(width: 24, height: 24)
                    .background(
                        active ? p.invertedBg : (isHovered ? p.accent.opacity(p.dark ? 0.16 : 0.10) : .clear),
                        in: Circle()
                    )
                    .contentShape(Circle())
                if dot && !active {
                    Circle().fill(p.accent).frame(width: 5, height: 5).offset(x: -2, y: 2)
                }
            }
        }
        .buttonStyle(TactilePressStyle())
        .onHover { over in hovered = over ? id : (hovered == id ? nil : hovered) }
        .help(help)
    }
}

// MARK: - Embedded Properties Card (Sandwiched Between Title and Body)

struct NotionFormPropertiesCard: View {
    @ObservedObject var store: NotionFormStore
    let palette: ThemePalette
    @Binding var pane: NotionFormSubPane
    @Binding var collapsed: Bool
    var revealRows: Bool = true

    @State private var hoveredRow: String?
    @FocusState private var focusedField: String?

    private var p: TactileMonoPalette { TactileMonoPalette(theme: palette) }

    private var propertyFields: [NotionFieldSchema] {
        store.visibleFields.filter { $0.type != .title }
    }

    private var filledCount: Int {
        propertyFields.filter { !(store.values[$0.name]?.isEmpty ?? true) }.count
    }

    var body: some View {
        Group {
            if let schema = store.schema {
                if propertyFields.isEmpty {
                    if schema.fields.filter({ $0.type != .title }).isEmpty {
                        EmptyView()
                    } else {
                        HStack(spacing: 8) {
                            Image(systemName: "eye.slash")
                                .font(.system(size: 11))
                                .foregroundStyle(p.inkMuted)
                            Text(L("所有属性字段均已隐藏"))
                                .font(.system(size: 12))
                                .foregroundStyle(p.inkMuted)
                            Spacer()
                            Button(L("恢复显示")) { store.resetFieldLayout() }
                                .buttonStyle(.plain)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(p.accent)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(p.surfaceElevated.opacity(palette.isDark ? 0.72 : 0.78), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(p.border, lineWidth: 0.75))
                    }
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        cardHeader
                        if !collapsed {
                            Rectangle()
                                .fill(p.hairline)
                                .frame(height: 0.5)
                                .padding(.horizontal, 10)
                            let indexed = Array(propertyFields.enumerated())
                            let total = indexed.count
                            VStack(alignment: .leading, spacing: 1.5) {
                                ForEach(indexed, id: \.element.id) { idx, field in
                                    let delay = revealRows
                                        ? Double(idx) * 0.026
                                        : Double(max(0, total - 1 - idx)) * 0.018
                                    propertyRow(field)
                                        .compositingGroup()
                                        .opacity(revealRows ? 1 : 0)
                                        .offset(y: revealRows ? 0 : -6)
                                        .animation(.spring(response: 0.26, dampingFraction: 0.82).delay(delay), value: revealRows)
                                }
                            }
                            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 5)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(p.surfaceElevated.opacity(palette.isDark ? 0.68 : 0.76))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(p.border, lineWidth: 0.75)
                    )
                    .disabled(!store.canEditForm)
                }
            } else if store.loadingTargets || store.loadingSchema {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.mini).scaleEffect(0.75)
                    Text(L("正在读取 Notion 表格字段…"))
                        .font(.system(size: 12.5))
                        .foregroundStyle(p.inkMuted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(p.surfaceElevated.opacity(palette.isDark ? 0.65 : 0.74), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(p.border, lineWidth: 0.75))
            } else {
                HStack(spacing: 10) {
                    Image(systemName: "tablecells.fill")
                        .symbolRenderingMode(.hierarchical)
                        .font(.system(size: 13))
                        .foregroundStyle(p.accent)
                    Text(L("选一张 Notion 表格开始速记"))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(p.inkSecondary)
                    Spacer()
                    Button(L("选择表格")) {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) { pane = .tables }
                        if store.targets.isEmpty { Task { await store.refreshTargets() } }
                    }
                    .buttonStyle(TactilePressStyle())
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(p.invertedFg)
                    .padding(.horizontal, 10).padding(.vertical, 4.5)
                    .background(p.invertedBg, in: Capsule())
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(p.surfaceElevated.opacity(palette.isDark ? 0.68 : 0.76), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(p.border, lineWidth: 0.75))
            }
        }
    }

    private var cardHeader: some View {
        Button {
            withAnimation(.spring(response: 0.26, dampingFraction: 0.84)) { collapsed.toggle() }
        } label: {
            HStack(spacing: 7) {
                HStack(spacing: 3) {
                    ForEach(propertyFields.prefix(10)) { f in
                        let filled = !(store.values[f.name]?.isEmpty ?? true)
                        Capsule()
                            .fill(filled ? p.fieldTint(f.type) : p.inkFaint.opacity(0.45))
                            .frame(width: filled ? 9 : 4, height: 4)
                            .animation(.spring(response: 0.26, dampingFraction: 0.78), value: filled)
                    }
                }
                Text(filledCount > 0 ? LF("已填 %d/%d", filledCount, propertyFields.count) : LF("%d 个字段", propertyFields.count))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(filledCount > 0 ? p.accent : p.inkMuted)
                    .monospacedDigit()
                Spacer()
                Image(systemName: collapsed ? "chevron.down" : "chevron.up")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(p.inkMuted)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func propertyRow(_ field: NotionFieldSchema) -> some View {
        let topAligned = field.type == .multiSelect || field.type == .files
        let isHovered = hoveredRow == field.id
        let isFocused = focusedField == field.name
        let isFilled = !(store.values[field.name]?.isEmpty ?? true)
        let tint = p.fieldTint(field.type)
        return HStack(alignment: topAligned ? .top : .center, spacing: 7) {
            HStack(spacing: 5.5) {
                ZStack {
                    RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                        .fill(tint.opacity(isFilled ? (p.dark ? 0.22 : 0.14) : (isHovered ? (p.dark ? 0.13 : 0.08) : (p.dark ? 0.08 : 0.05))))
                        .frame(width: 20, height: 20)
                        .overlay(
                            RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                .stroke(tint.opacity(isFilled ? 0.28 : 0.08), lineWidth: 0.5)
                        )
                    Image(systemName: field.type.symbolName)
                        .symbolRenderingMode(.hierarchical)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(isFilled ? tint : (isHovered ? tint.opacity(0.85) : p.inkMuted))
                }
                .scaleEffect(isFilled ? 1.03 : 1)
                .animation(.spring(response: 0.24, dampingFraction: 0.8), value: isFilled)

                Text(field.name)
                    .font(.system(size: 12, weight: isFilled ? .medium : .regular))
                    .foregroundStyle(isFilled ? p.ink : p.inkSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .truncationMode(.tail)
            }
            .frame(width: 72, alignment: .leading)
            .padding(.top, topAligned ? 3 : 0)

            fieldControl(field)
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 26, alignment: topAligned ? .topLeading : .leading)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4.5)
        .background(
            RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                .fill(isFocused ? p.surfaceHover : (isHovered ? p.surface : .clear))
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
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(p.ink)
                .focused($focusedField, equals: field.name)
        case .richText:
            TextField(L("填写内容…"), text: textBinding(field.name))
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(p.ink)
                .focused($focusedField, equals: field.name)
        case .number:
            TextField("0", text: numberBinding(field.name))
                .textFieldStyle(.plain)
                .font(.system(size: 13.5, weight: .medium, design: .monospaced))
                .foregroundStyle(p.ink)
                .focused($focusedField, equals: field.name)
        case .url, .email, .phoneNumber:
            TextField(field.type == .url ? "https://" : L("填写…"), text: textBinding(field.name))
                .textFieldStyle(.plain)
                .font(.system(size: 12.5, design: .monospaced))
                .foregroundStyle(p.ink)
                .focused($focusedField, equals: field.name)
        case .checkbox:
            let binding = checkboxBinding(field.name)
            Button { withAnimation(.spring(response: 0.24, dampingFraction: 0.78)) { binding.wrappedValue.toggle() } } label: {
                HStack(spacing: 7) {
                    ZStack(alignment: binding.wrappedValue ? .trailing : .leading) {
                        Capsule()
                            .fill(binding.wrappedValue ? p.accent : p.surface)
                            .frame(width: 30, height: 17)
                        Circle()
                            .fill(Color.white)
                            .frame(width: 13, height: 13)
                            .shadow(color: p.pillShadow, radius: 1.5, y: 0.5)
                            .padding(2)
                    }
                    Text(binding.wrappedValue ? L("已完成") : L("未勾选"))
                        .font(.system(size: 12.5))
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
                    set: { store.setValue(.date($0.date, includeTime: $0.includeTime), for: field.name) }
                ),
                palette: p
            )
        case .files:
            TactileFilesControl(field: field, store: store, palette: p)
        }
    }

    private func textBinding(_ name: String) -> Binding<String> {
        Binding(get: { if case .text(let s) = store.values[name] { return s }; return "" },
                set: { store.setValue(.text($0), for: name) })
    }

    private func numberBinding(_ name: String) -> Binding<String> {
        Binding(get: { if case .number(let s) = store.values[name] { return s }; return "" },
                set: { store.setValue(.number($0), for: name) })
    }

    private func selectBinding(_ name: String) -> Binding<String?> {
        Binding(get: { if case .select(let s) = store.values[name] { return s }; return nil },
                set: { store.setValue(.select($0), for: name) })
    }

    private func multiSelectBinding(_ name: String) -> Binding<[String]> {
        Binding(get: { if case .multiSelect(let arr) = store.values[name] { return arr }; return [] },
                set: { store.setValue(.multiSelect($0), for: name) })
    }

    private func checkboxBinding(_ name: String) -> Binding<Bool> {
        Binding(get: { if case .checkbox(let b) = store.values[name] { return b }; return false },
                set: { store.setValue(.checkbox($0), for: name) })
    }

    private func datePair(_ name: String) -> (date: Date?, includeTime: Bool) {
        if case .date(let d, let includeTime) = store.values[name] { return (d, includeTime) }
        return (nil, false)
    }
}

// MARK: - Embedded Sub-Panes (Unconnected / Tables / Fields / History)

struct NotionFormSubPaneContent: View {
    @ObservedObject var store: NotionFormStore
    let palette: ThemePalette
    @Binding var pane: NotionFormSubPane
    let openNotionSettings: () -> Void
    let onApplyTemplateTitle: (String) -> Void

    @State private var tableSearch = ""
    @State private var manualURL = ""

    private var p: TactileMonoPalette { TactileMonoPalette(theme: palette) }

    var body: some View {
        Group {
            if !store.hasToken {
                unconnectedView
            } else {
                switch pane {
                case .write: EmptyView()
                case .fields: fieldLayoutView
                case .tables: tablesView
                case .history: historyView
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(p.ink)
        .disabled(!store.canEditForm && store.hasToken)
    }

    private var unconnectedView: some View {
        VStack(spacing: 14) {
            Image(systemName: "doc.plaintext.fill")
                .symbolRenderingMode(.hierarchical)
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(p.accent)
            Text(L("先连接你的 Notion 集成")).font(.system(size: 15, weight: .semibold))
            Text(L("表格速记直接复用「创作」里保存的 Notion 密钥，连接后即可读取任意表格字段并快速写入新页面。"))
                .font(.system(size: 13)).foregroundStyle(p.inkMuted).multilineTextAlignment(.center).frame(maxWidth: 260)
            Button(L("前往设置连接 Notion"), action: openNotionSettings)
                .buttonStyle(TactilePressStyle())
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(p.invertedFg).padding(.horizontal, 16).padding(.vertical, 8)
                .background(p.invertedBg, in: Capsule())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(20)
    }

    private var fieldLayoutView: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("字段顺序与显示")).font(.system(size: 14, weight: .semibold))
                    Text(L("调整录入顺序或隐藏不常用字段")).font(.system(size: 11.5)).foregroundStyle(p.inkMuted)
                }
                Spacer()
                Button(L("恢复默认")) { store.resetFieldLayout() }
                    .buttonStyle(TactilePressStyle())
                    .font(.system(size: 12)).foregroundStyle(p.inkSecondary)
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(p.surface, in: Capsule())
                Button(L("完成")) { withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) { pane = .write } }
                    .buttonStyle(TactilePressStyle())
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(p.invertedFg)
                    .padding(.horizontal, 11).padding(.vertical, 4)
                    .background(p.invertedBg, in: Capsule())
            }
            .padding(.horizontal, 4).padding(.vertical, 8)

            let fields = store.orderedFields
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(fields.enumerated()), id: \.element.id) { idx, field in
                        let hidden = store.isFieldHidden(field.name)
                        let tint = p.fieldTint(field.type)
                        HStack(spacing: 8) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                    .fill(tint.opacity(hidden ? 0.05 : (p.dark ? 0.2 : 0.12)))
                                    .frame(width: 20, height: 20)
                                Image(systemName: field.type.symbolName)
                                    .symbolRenderingMode(.hierarchical)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(hidden ? p.inkFaint : tint)
                            }
                            Text(field.name)
                                .font(.system(size: 13.5, weight: hidden ? .regular : .medium))
                                .foregroundStyle(hidden ? p.inkFaint : p.ink)
                                .strikethrough(hidden, color: p.inkFaint)
                                .lineLimit(1)
                            Spacer()
                            HStack(spacing: 2) {
                                Button {
                                    withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) { store.moveField(field.name, direction: -1) }
                                } label: {
                                    Image(systemName: "chevron.up")
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundStyle(idx == 0 ? p.inkFaint.opacity(0.4) : p.ink)
                                        .frame(width: 22, height: 22)
                                        .background(p.surfaceElevated, in: RoundedRectangle(cornerRadius: 5.5, style: .continuous))
                                }.buttonStyle(TactilePressStyle()).disabled(idx == 0)

                                Button {
                                    withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) { store.moveField(field.name, direction: 1) }
                                } label: {
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundStyle(idx == fields.count - 1 ? p.inkFaint.opacity(0.4) : p.ink)
                                        .frame(width: 22, height: 22)
                                        .background(p.surfaceElevated, in: RoundedRectangle(cornerRadius: 5.5, style: .continuous))
                                }.buttonStyle(TactilePressStyle()).disabled(idx == fields.count - 1)
                            }
                            .padding(2)
                            .background(p.surface, in: RoundedRectangle(cornerRadius: 7.5, style: .continuous))

                            Button {
                                withAnimation(.spring(response: 0.22, dampingFraction: 0.8)) { store.toggleFieldVisibility(field.name) }
                            } label: {
                                Image(systemName: hidden ? "eye.slash" : "eye.fill")
                                    .symbolRenderingMode(.hierarchical)
                                    .font(.system(size: 11))
                                    .foregroundStyle(hidden ? p.inkFaint : p.accent)
                                    .frame(width: 26, height: 24)
                                    .background(hidden ? p.surface : p.accent.opacity(p.dark ? 0.2 : 0.12), in: RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                            }.buttonStyle(TactilePressStyle()).help(hidden ? L("显示字段") : L("隐藏字段"))
                        }
                        .padding(.horizontal, 8).padding(.vertical, 6)
                        .background(hidden ? .clear : p.surface.opacity(0.7), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    private var tablesView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                TextField(L("粘贴 Notion 表格链接或 ID…"), text: $manualURL)
                    .textFieldStyle(.plain).font(.system(size: 12.5, design: .monospaced))
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .background(p.surface, in: RoundedRectangle(cornerRadius: 8.5, style: .continuous))
                    .onSubmit { connectManualURL() }
                Button(L("读取")) { connectManualURL() }
                    .buttonStyle(TactilePressStyle())
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(p.invertedFg).padding(.horizontal, 12).padding(.vertical, 7)
                    .background(p.invertedBg, in: RoundedRectangle(cornerRadius: 8.5, style: .continuous))
                    .disabled(manualURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.loadingSchema)
            }

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 11)).foregroundStyle(p.inkMuted)
                TextField(L("筛选已授权表格…"), text: $tableSearch).textFieldStyle(.plain).font(.system(size: 13))
                Button(L("刷新")) { Task { await store.refreshTargets() } }
                    .buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(p.accent).disabled(store.loadingTargets)
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(p.surface, in: RoundedRectangle(cornerRadius: 8.5, style: .continuous))

            let filtered = store.targets.filter { tableSearch.isEmpty || $0.name.localizedCaseInsensitiveContains(tableSearch) }
            if filtered.isEmpty {
                VStack(spacing: 8) {
                    Text(store.loadingTargets ? L("正在拉取表格列表…") : L("没有匹配的表格，请在 Notion 中为该表格添加你的集成连接。"))
                        .font(.system(size: 13)).foregroundStyle(p.inkMuted).multilineTextAlignment(.center).padding(16)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 3) {
                        ForEach(filtered) { item in
                            let current = store.schema?.id == item.id
                            Button {
                                Task { await store.selectDatabase(item); pane = .write }
                            } label: {
                                HStack(spacing: 9) {
                                    Image(systemName: current ? "checkmark.circle.fill" : "tablecells.fill")
                                        .symbolRenderingMode(.hierarchical)
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(current ? p.accent : p.inkFaint)
                                    Text(item.name).font(.system(size: 13.5, weight: current ? .semibold : .regular)).lineLimit(1)
                                    Spacer()
                                    if current {
                                        Text(L("当前")).font(.system(size: 10, weight: .semibold)).foregroundStyle(p.accent)
                                            .padding(.horizontal, 7).padding(.vertical, 2)
                                            .background(p.accent.opacity(p.dark ? 0.2 : 0.12), in: Capsule())
                                    }
                                }
                                .padding(.horizontal, 10).padding(.vertical, 8)
                                .background(current ? p.surface : .clear, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                .contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .padding(.top, 8)
    }

    private func connectManualURL() {
        let value = manualURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        Task { await store.connectByInput(value); if store.errorMessage == nil { manualURL = ""; pane = .write } }
    }

    private var historyView: some View {
        Group {
            if store.records.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "tray.fill")
                        .symbolRenderingMode(.hierarchical)
                        .font(.system(size: 22, weight: .light))
                        .foregroundStyle(p.inkFaint)
                    Text(L("写入后的页面会留在这里，支持一键打开或套用")).font(.system(size: 13)).foregroundStyle(p.inkMuted)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(store.records) { rec in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(alignment: .firstTextBaseline, spacing: 6) {
                                    Text(rec.title).font(.system(size: 13.5, weight: .semibold)).lineLimit(1)
                                    Spacer()
                                    Text(rec.createdAt.formatted(date: .numeric, time: .shortened))
                                        .font(.system(size: 10.5, design: .monospaced)).foregroundStyle(p.inkMuted)
                                }
                                if !rec.summary.isEmpty {
                                    Text(rec.summary).font(.system(size: 12)).foregroundStyle(p.inkSecondary).lineLimit(2)
                                }
                                HStack(spacing: 10) {
                                    Text(rec.databaseName)
                                        .font(.system(size: 10.5)).foregroundStyle(p.inkMuted)
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(p.surfaceElevated, in: Capsule())
                                    Spacer()
                                    if store.schema?.id == rec.databaseID {
                                        Button(L("套用")) {
                                            store.applyRecordTemplate(rec)
                                            if let titleField = store.schema?.fields.first(where: { $0.type == .title }),
                                               case .text(let t) = store.values[titleField.name] {
                                                onApplyTemplateTitle(t)
                                            }
                                            pane = .write
                                        }
                                        .buttonStyle(.plain).font(.system(size: 12, weight: .semibold)).foregroundStyle(p.accent)
                                    }
                                    if let url = URL(string: rec.pageURL) {
                                        Button(L("打开")) { NSWorkspace.shared.open(url) }
                                            .buttonStyle(.plain).font(.system(size: 12)).foregroundStyle(p.inkMuted)
                                    }
                                }.padding(.top, 2)
                            }
                            .padding(.horizontal, 11).padding(.vertical, 9)
                            .background(p.surface.opacity(0.8), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
        }
    }
}

// MARK: - Embedded Status Banner

struct NotionFormStatusBanner: View {
    @ObservedObject var store: NotionFormStore
    let palette: ThemePalette
    @Binding var showResolution: Bool

    private var p: TactileMonoPalette { TactileMonoPalette(theme: palette) }

    var body: some View {
        Group {
            if store.awaitingSubmissionConfirmation && !store.submitting {
                VStack(alignment: .leading, spacing: 5) {
                    Text(store.errorMessage ?? L("写入结果待确认。请先到 Notion 核对目标表格。"))
                        .font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 10) {
                        if store.canFinishConfirmedSubmission {
                            Button(L("重试本地收尾")) { store.retryLocalCompletion() }
                        } else {
                            if let raw = store.schema?.url, let url = URL(string: raw) {
                                Button(L("打开目标表格")) { NSWorkspace.shared.open(url) }
                            }
                            Button(L("处理待确认写入")) { showResolution = true }
                        }
                    }
                    .font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(p.danger)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(p.danger.opacity(0.08), in: RoundedRectangle(cornerRadius: 8.5, style: .continuous))
            } else if let error = store.errorMessage {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.circle.fill").font(.system(size: 11.5))
                    Text(error).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Button { store.errorMessage = nil } label: { Image(systemName: "xmark").font(.system(size: 9.5)) }.buttonStyle(.plain)
                }
                .foregroundStyle(p.danger)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(p.danger.opacity(0.08), in: RoundedRectangle(cornerRadius: 8.5, style: .continuous))
            } else if let status = store.statusMessage {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 11.5))
                    Text(status).font(.system(size: 12)).lineLimit(1)
                    Spacer(minLength: 4)
                    if let raw = store.lastCreatedURL, let url = URL(string: raw) {
                        Button(L("打开")) { NSWorkspace.shared.open(url); store.clearStatus() }
                            .buttonStyle(.plain).font(.system(size: 12, weight: .semibold)).underline()
                    }
                    Button { store.clearStatus() } label: { Image(systemName: "xmark").font(.system(size: 9.5)) }.buttonStyle(.plain)
                }
                .foregroundStyle(p.success)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(p.success.opacity(0.08), in: RoundedRectangle(cornerRadius: 8.5, style: .continuous))
                .transition(.opacity)
            }
        }
    }
}
