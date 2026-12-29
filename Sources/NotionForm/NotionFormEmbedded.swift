import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum NotionFormSubPane: Equatable {
    case write, fields, tables, history
}

// MARK: - Unified Form Letterhead (Table Selector + Fields/History Inside Sheet)

struct NotionFormSheetHeader: View {
    @ObservedObject var store: NotionFormStore
    let palette: ThemePalette
    @Binding var pane: NotionFormSubPane

    @State private var hovered: String?

    private var p: TactileMonoPalette { TactileMonoPalette(theme: palette) }

    var body: some View {
        HStack(spacing: 6) {
            HStack(spacing: 5) {
                Button { togglePane(.tables) } label: {
                    HStack(spacing: 5.5) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                .fill(store.schema == nil ? p.surface : p.accent.opacity(p.dark ? 0.22 : 0.13))
                                .frame(width: 17, height: 17)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                        .stroke(store.schema == nil ? .clear : p.accent.opacity(0.24), lineWidth: 0.5)
                                )
                            Image(systemName: "tablecells.fill")
                                .symbolRenderingMode(.hierarchical)
                                .font(.system(size: 9, weight: .semibold))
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
                    .padding(.leading, 4)
                    .padding(.trailing, 7)
                    .frame(height: 24)
                    .background(
                        (pane == .tables || hovered == "table") ? p.surfaceHover : .clear,
                        in: RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(TactilePressStyle())
                .onHover { over in hovered = over ? "table" : (hovered == "table" ? nil : hovered) }
                .help(L("切换 Notion 表格"))

                if store.loadingSchema || store.loadingTargets {
                    ProgressView().controlSize(.mini).scaleEffect(0.6).frame(width: 16, height: 16)
                }
            }
            .layoutPriority(1)

            Spacer(minLength: 4)

            HStack(spacing: 2) {
                if store.schema != nil {
                    headerIcon("fields", symbol: "slider.horizontal.3", active: pane == .fields, dot: store.hiddenFieldCount > 0, help: L("字段顺序与显示")) {
                        togglePane(.fields)
                    }
                }
                headerIcon("history", symbol: "clock.arrow.circlepath", active: pane == .history, dot: false, help: L("最近写入记录")) {
                    togglePane(.history)
                }
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 6)
        .background(p.headerStripBg)
    }

    private func togglePane(_ target: NotionFormSubPane) {
        withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
            pane = (pane == target) ? .write : target
        }
        if pane == .tables && store.targets.isEmpty {
            Task { await store.refreshTargets() }
        }
    }

    private func headerIcon(_ id: String, symbol: String, active: Bool, dot: Bool, help: String, action: @escaping () -> Void) -> some View {
        let isHovered = hovered == id
        return Button(action: action) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: symbol)
                    .symbolRenderingMode(.hierarchical)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(active ? p.invertedFg : (isHovered ? p.accent : p.inkMuted))
                    .frame(width: 24, height: 24)
                    .background(
                        active ? p.invertedBg : (isHovered ? p.accent.opacity(p.dark ? 0.16 : 0.10) : .clear),
                        in: Circle()
                    )
                    .contentShape(Circle())
                if dot && !active {
                    Circle().fill(p.accent).frame(width: 4.5, height: 4.5).offset(x: -2.5, y: 2.5)
                }
            }
        }
        .buttonStyle(TactilePressStyle())
        .onHover { over in hovered = over ? id : (hovered == id ? nil : hovered) }
        .help(help)
    }
}

// MARK: - Complete Structured Form Sheet (Title as Primary Row + Grid Cells)

struct NotionFormSheet: View {
    @ObservedObject var store: NotionFormStore
    let palette: ThemePalette
    @Binding var pane: NotionFormSubPane
    var revealRows: Bool = true
    var onEdit: () -> Void = {}

    @State private var hoveredRow: String?
    @State private var activeField: String?
    @State private var openedPopoverField: String?
    @State private var keyMonitor: Any?
    @FocusState private var focusedField: String?

    private var p: TactileMonoPalette { TactileMonoPalette(theme: palette) }

    private var fields: [NotionFieldSchema] { store.formFields }

    private func isTextEditable(_ type: NotionFieldType) -> Bool {
        switch type {
        case .title, .richText, .number, .url, .email, .phoneNumber: return true
        default: return false
        }
    }

    private func activateField(_ name: String, openPopover: Bool) {
        guard let field = fields.first(where: { $0.name == name }) else { return }
        activeField = name
        if isTextEditable(field.type) {
            openedPopoverField = nil
            focusedField = name
        } else {
            focusedField = nil
            NSApp.keyWindow?.makeFirstResponder(nil)
            switch field.type {
            case .select, .status, .multiSelect, .date:
                openedPopoverField = openPopover ? name : nil
            default:
                openedPopoverField = nil
            }
        }
    }

    private func stepField(direction: Int) {
        let names = fields.map(\.name)
        guard !names.isEmpty else { return }
        let current = focusedField ?? activeField
        let nextIndex: Int
        if let current, let idx = names.firstIndex(of: current) {
            nextIndex = (idx + direction + names.count) % names.count
        } else {
            nextIndex = direction >= 0 ? 0 : names.count - 1
        }
        activateField(names[nextIndex], openPopover: true)
    }

    private func advanceFocus(from currentName: String) {
        activeField = currentName
        stepField(direction: 1)
    }

    private func popoverBinding(for name: String) -> Binding<Bool> {
        Binding(
            get: { openedPopoverField == name },
            set: { open in
                if open {
                    activeField = name
                    focusedField = nil
                    openedPopoverField = name
                } else if openedPopoverField == name {
                    openedPopoverField = nil
                }
            }
        )
    }

    private func triggerActiveNonTextAction() {
        guard let name = activeField, let field = fields.first(where: { $0.name == name }) else { return }
        switch field.type {
        case .checkbox:
            onEdit()
            let current: Bool = {
                if case .checkbox(let b) = store.values[name] { return b }
                return false
            }()
            withAnimation(.spring(response: 0.24, dampingFraction: 0.78)) {
                store.setValue(.checkbox(!current), for: name)
            }
        case .select, .status, .multiSelect, .date:
            openedPopoverField = (openedPopoverField == name) ? nil : name
        case .files:
            let panel = NSOpenPanel()
            panel.allowsMultipleSelection = true
            panel.canChooseFiles = true
            panel.canChooseDirectories = false
            panel.allowedContentTypes = [.image, .pdf, .data]
            if panel.runModal() == .OK {
                for url in panel.urls {
                    store.addLocalFile(url: url, to: name)
                }
            }
        default:
            break
        }
    }

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let handled = MainActor.assumeIsolated { () -> Bool in
                guard pane == .write, store.canEditForm, !fields.isEmpty else { return false }
                if let editor = event.window?.firstResponder as? NSTextView, editor.hasMarkedText() {
                    return false
                }
                let inFormTextField = focusedField != nil
                let hasOpenPopover = openedPopoverField != nil
                let isEditingExternalText = !inFormTextField && !hasOpenPopover && (event.window?.firstResponder is NSTextView)

                // Tab / Shift+Tab: step strictly through formFields in display order
                if event.keyCode == 48 && (mods.isEmpty || mods == .shift) {
                    guard !isEditingExternalText else { return false }
                    guard inFormTextField || hasOpenPopover || activeField != nil else { return false }
                    let direction = mods == .shift ? -1 : 1
                    stepField(direction: direction)
                    return true
                }

                // Escape closes open popover or clears non-text row selection
                if event.keyCode == 53 && mods.isEmpty {
                    if openedPopoverField != nil {
                        openedPopoverField = nil
                        return true
                    }
                    if !inFormTextField && activeField != nil {
                        activeField = nil
                        return true
                    }
                    return false
                }

                // Space / Return activates focused non-text row when no popover is open
                if !inFormTextField && !hasOpenPopover && !isEditingExternalText, activeField != nil {
                    if (event.keyCode == 49 || event.keyCode == 36) && mods.isEmpty {
                        triggerActiveNonTextAction()
                        return true
                    }
                    // Cmd+V pastes attachment when active row is a files field
                    if event.keyCode == 9 && mods == .command,
                       let name = activeField,
                       fields.first(where: { $0.name == name })?.type == .files {
                        onEdit()
                        store.pasteAttachment(to: name)
                        return true
                    }
                }
                return false
            }
            return handled ? nil : event
        }
    }

    private func removeKeyMonitor() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            NotionFormSheetHeader(store: store, palette: palette, pane: $pane)
            Rectangle()
                .fill(p.gridLine)
                .frame(height: 0.5)

            if let schema = store.schema {
                if fields.isEmpty {
                    if schema.fields.isEmpty {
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
                        .padding(.vertical, 10)
                    }
                } else {
                    let indexed = Array(fields.enumerated())
                    let total = indexed.count
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(indexed, id: \.element.id) { idx, field in
                            let delay = revealRows
                                ? Double(idx) * 0.024
                                : Double(max(0, total - 1 - idx)) * 0.016
                            formRow(field, isFirst: idx == 0, isLast: idx == total - 1)
                                .compositingGroup()
                                .opacity(revealRows ? 1 : 0)
                                .offset(y: revealRows ? 0 : -5)
                                .animation(.spring(response: 0.25, dampingFraction: 0.84).delay(delay), value: revealRows)
                            if idx < total - 1 {
                                Rectangle()
                                    .fill(p.gridLine)
                                    .frame(height: 0.5)
                            }
                        }
                    }
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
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
                .padding(.vertical, 14)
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
                .padding(.vertical, 12)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(p.surfaceElevated.opacity(palette.isDark ? 0.74 : 0.88))
                .shadow(color: p.pillShadow.opacity(0.65), radius: 4, y: 1.5)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(p.border, lineWidth: 0.85)
        )
        .disabled(!store.canEditForm)
        .onAppear { installKeyMonitor() }
        .onDisappear { removeKeyMonitor() }
        .onChange(of: focusedField) { next in
            if let next {
                activeField = next
                openedPopoverField = nil
            }
        }
        .onChange(of: pane) { next in
            if next != .write {
                openedPopoverField = nil
            }
        }
    }

    private func formRow(_ field: NotionFieldSchema, isFirst: Bool, isLast: Bool) -> some View {
        let isTitle = field.type == .title
        let isHovered = hoveredRow == field.id
        let isFocused = focusedField == field.name || activeField == field.name
        let isFilled = !(store.values[field.name]?.isEmpty ?? true)
        let topAligned = (field.type == .multiSelect || field.type == .files) && isFilled
        let tint = p.fieldTint(field.type)

        return HStack(alignment: topAligned ? .top : .center, spacing: 0) {
            // Left structured label column
            HStack(alignment: topAligned ? .top : .center, spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(tint.opacity(isFilled || isFocused ? (p.dark ? 0.18 : 0.11) : (p.dark ? 0.09 : 0.065)))
                        .frame(width: 19, height: 19)
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .stroke(tint.opacity(isFilled || isFocused ? 0.22 : 0.10), lineWidth: 0.5)
                        )
                    Image(systemName: field.type.symbolName)
                        .symbolRenderingMode(.monochrome)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(isFilled || isFocused ? tint : (isHovered ? p.inkSecondary : p.inkMuted))
                }
                .padding(.top, topAligned ? 2 : 0)

                Text(field.name)
                    .font(.system(size: 12, weight: isTitle || isFilled || isFocused ? .medium : .regular))
                    .foregroundStyle(isTitle || isFilled || isFocused ? p.ink : p.inkSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(field.name)
                    .padding(.top, topAligned ? 3 : 0)
            }
            .frame(width: 90, alignment: topAligned ? .topLeading : .leading)
            .padding(.horizontal, 9)
            .padding(.vertical, isTitle ? 9 : 7)
            .frame(maxHeight: .infinity, alignment: topAligned ? .topLeading : .leading)
            .background(isFocused ? p.accent.opacity(p.dark ? 0.08 : 0.05) : p.labelColumnBg)

            // Crisp continuous vertical column divider
            Rectangle()
                .fill(p.gridLine)
                .frame(width: 0.5)
                .frame(maxHeight: .infinity)

            // Right fillable value cell
            fieldControl(field)
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: isTitle ? 36 : 32, alignment: topAligned ? .topLeading : .leading)
                .padding(.horizontal, 10)
                .padding(.vertical, topAligned ? 6 : 4)
                .background(
                    isFocused
                        ? p.accent.opacity(p.dark ? 0.075 : 0.045)
                        : (isHovered ? p.surface.opacity(0.55) : .clear)
                )
                .contentShape(Rectangle())
                .onTapGesture {
                    activateField(field.name, openPopover: false)
                }
        }
        .fixedSize(horizontal: false, vertical: true)
        .onHover { over in
            hoveredRow = over ? field.id : (hoveredRow == field.id ? nil : hoveredRow)
        }
    }

    @ViewBuilder
    private func fieldControl(_ field: NotionFieldSchema) -> some View {
        switch field.type {
        case .title:
            TextField(field.name, text: textBinding(field.name), prompt: Text(L("填写标题…")))
                .textFieldStyle(.plain)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(p.ink)
                .focused($focusedField, equals: field.name)
                .onSubmit { advanceFocus(from: field.name) }
        case .richText:
            TextField(L("填写内容…"), text: textBinding(field.name))
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(p.ink)
                .focused($focusedField, equals: field.name)
                .onSubmit { advanceFocus(from: field.name) }
        case .number:
            TextField("0", text: numberBinding(field.name))
                .textFieldStyle(.plain)
                .font(.system(size: 13, weight: .medium, design: .monospaced))
                .foregroundStyle(p.ink)
                .focused($focusedField, equals: field.name)
                .onSubmit { advanceFocus(from: field.name) }
        case .url, .email, .phoneNumber:
            TextField(field.type == .url ? "https://" : L("填写…"), text: textBinding(field.name))
                .textFieldStyle(.plain)
                .font(.system(size: 12.5, design: .monospaced))
                .foregroundStyle(p.ink)
                .focused($focusedField, equals: field.name)
                .onSubmit { advanceFocus(from: field.name) }
        case .checkbox:
            let binding = checkboxBinding(field.name)
            Button {
                activeField = field.name
                focusedField = nil
                onEdit()
                withAnimation(.spring(response: 0.24, dampingFraction: 0.78)) { binding.wrappedValue.toggle() }
            } label: {
                HStack(spacing: 0) {
                    ZStack(alignment: binding.wrappedValue ? .trailing : .leading) {
                        Capsule()
                            .fill(binding.wrappedValue ? p.fieldTint(.checkbox) : p.surface)
                            .frame(width: 32, height: 18)
                        Circle()
                            .fill(Color.white)
                            .frame(width: 14, height: 14)
                            .shadow(color: p.pillShadow, radius: 1.5, y: 0.5)
                            .padding(2)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(field.name)
        case .select, .status:
            TactileSingleSelect(
                field: field,
                selection: selectBinding(field.name),
                palette: p,
                showingPopover: popoverBinding(for: field.name)
            )
        case .multiSelect:
            TactileMultiSelect(
                field: field,
                selections: multiSelectBinding(field.name),
                palette: p,
                showingPopover: popoverBinding(for: field.name)
            )
        case .date:
            TactileDateControl(
                value: Binding(
                    get: { datePair(field.name) },
                    set: { onEdit(); store.setValue(.date($0.date, includeTime: $0.includeTime), for: field.name) }
                ),
                palette: p,
                showingPopover: popoverBinding(for: field.name),
                onInteract: { activeField = field.name; focusedField = nil }
            )
        case .files:
            TactileFilesControl(
                field: field,
                store: store,
                palette: p,
                onInteract: { activeField = field.name; focusedField = nil }
            )
        }
    }

    private func textBinding(_ name: String) -> Binding<String> {
        Binding(get: { if case .text(let s) = store.values[name] { return s }; return "" },
                set: { onEdit(); store.setValue(.text($0), for: name) })
    }

    private func numberBinding(_ name: String) -> Binding<String> {
        Binding(get: { if case .number(let s) = store.values[name] { return s }; return "" },
                set: { onEdit(); store.setValue(.number($0), for: name) })
    }

    private func selectBinding(_ name: String) -> Binding<String?> {
        Binding(get: { if case .select(let s) = store.values[name] { return s }; return nil },
                set: { onEdit(); store.setValue(.select($0), for: name) })
    }

    private func multiSelectBinding(_ name: String) -> Binding<[String]> {
        Binding(get: { if case .multiSelect(let arr) = store.values[name] { return arr }; return [] },
                set: { onEdit(); store.setValue(.multiSelect($0), for: name) })
    }

    private func checkboxBinding(_ name: String) -> Binding<Bool> {
        Binding(get: { if case .checkbox(let b) = store.values[name] { return b }; return false },
                set: { onEdit(); store.setValue(.checkbox($0), for: name) })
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

    @State private var tableSearch = ""
    @State private var manualURL = ""

    private var p: TactileMonoPalette { TactileMonoPalette(theme: palette) }

    var body: some View {
        Group {
            if !store.hasToken {
                unconnectedView
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    NotionFormSheetHeader(store: store, palette: palette, pane: $pane)
                    Rectangle()
                        .fill(p.gridLine)
                        .frame(height: 0.5)
                    Group {
                        switch pane {
                        case .write: EmptyView()
                        case .fields: fieldLayoutView
                        case .tables: tablesView
                        case .history: historyView
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(p.surfaceElevated.opacity(palette.isDark ? 0.74 : 0.88))
                        .shadow(color: p.pillShadow.opacity(0.65), radius: 4, y: 1.5)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(p.border, lineWidth: 0.85)
                )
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
                if let schema = store.schema {
                    Button {
                        Task { await store.loadSchema(id: schema.id, fallbackName: schema.name) }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(p.inkSecondary)
                            .frame(width: 24, height: 22)
                            .background(p.surface, in: Capsule())
                    }
                    .buttonStyle(TactilePressStyle())
                    .disabled(store.loadingSchema)
                    .help(L("刷新字段"))
                }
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
                                    .symbolRenderingMode(.monochrome)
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
