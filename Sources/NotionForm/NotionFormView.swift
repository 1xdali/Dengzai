import AppKit
import SwiftUI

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
    @State private var showSubmissionResolution = false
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
            .disabled(!store.canEditForm && store.hasToken)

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
        .confirmationDialog(L("请先在 Notion 核对目标表格"), isPresented: $showSubmissionResolution) {
            Button(L("已写入，清空表单"), role: .destructive) { store.resolvePendingSubmission(keepDraft: false) }
            Button(L("确认未写入，保留表单")) { store.resolvePendingSubmission(keepDraft: true) }
            Button(L("取消"), role: .cancel) {}
        } message: {
            Text(L("如果已经找到对应页面，请勿再次提交。"))
        }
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
                    set: { store.setValue(.date($0.date, includeTime: $0.includeTime), for: field.name) }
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
        if store.awaitingSubmissionConfirmation && !store.submitting {
            VStack(alignment: .leading, spacing: 6) {
                Text(store.errorMessage ?? L("写入结果待确认。请先到 Notion 核对目标表格。"))
                    .font(.system(size: 12.5)).fixedSize(horizontal: false, vertical: true)
                HStack {
                    if store.canFinishConfirmedSubmission {
                        Button(L("重试本地收尾")) { store.retryLocalCompletion() }
                    } else {
                        if let raw = store.schema?.url, let url = URL(string: raw) {
                            Button(L("打开目标表格")) { NSWorkspace.shared.open(url) }
                        }
                        Button(L("处理待确认写入")) { showSubmissionResolution = true }
                    }
                }
            }
            .foregroundStyle(p.danger)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(p.danger.opacity(0.08), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .padding(.horizontal, 14).padding(.bottom, 4)
        } else if let error = store.errorMessage {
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
                .disabled(!hasAnyInput || !store.canEditForm)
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
            .disabled(!store.canSubmit)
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
