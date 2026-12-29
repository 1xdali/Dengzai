import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Tactile Segmented Date & Time Control (Floating Hover Pill + Micro-Tint)

struct TactileDateControl: View {
    @Binding var value: (date: Date?, includeTime: Bool)
    let palette: TactileMonoPalette
    @Binding var showingPopover: Bool
    var onInteract: () -> Void = {}
    @State private var hoveredSeg: Int?

    @ObservedObject private var languageStore = AppLanguageStore.shared

    private static let timeDisplay: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "HH:mm"; return f
    }()

    var body: some View {
        HStack(spacing: 5) {
            if let date = value.date {
                Button { showingPopover.toggle() } label: {
                    HStack(spacing: 4) {
                        Text(date.formatted(.dateTime.year().month(.abbreviated).day().locale(languageStore.locale)))
                            .font(.system(size: value.includeTime ? 11.5 : 12, weight: .semibold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(palette.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                        if !value.includeTime {
                            Text(date.formatted(.dateTime.weekday(.abbreviated).locale(languageStore.locale)))
                                .font(.system(size: 11))
                                .foregroundStyle(palette.inkMuted)
                                .lineLimit(1)
                        }
                        if value.includeTime {
                            Text(Self.timeDisplay.string(from: date))
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .monospacedDigit()
                                .foregroundStyle(palette.coral)
                                .lineLimit(1)
                                .padding(.horizontal, 5).padding(.vertical, 1.5)
                                .background(palette.coral.opacity(palette.dark ? 0.2 : 0.12), in: Capsule())
                        }
                    }
                    .padding(.horizontal, 7).padding(.vertical, 4)
                    .background(palette.surfaceElevated, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.border, lineWidth: 0.6))
                    .shadow(color: palette.pillShadow, radius: 2, y: 1)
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
                    trackPill(index: 0, title: L("今天")) { onInteract(); value = (Date(), false) }
                    trackPill(index: 1, title: L("此刻")) { onInteract(); value = (Date(), true) }
                    Button {
                        onInteract()
                        if value.date == nil { value = (Date(), false) }
                        showingPopover = true
                    } label: {
                        ViewThatFits(in: .horizontal) {
                            Label(L("日历"), systemImage: "calendar")
                                .font(.system(size: 12, weight: hoveredSeg == 2 ? .medium : .regular))
                                .fixedSize()
                            Image(systemName: "calendar")
                                .font(.system(size: 12))
                                .frame(minWidth: 16)
                        }
                        .foregroundStyle(hoveredSeg == 2 ? palette.ink : palette.inkSecondary)
                        .padding(.horizontal, 6.5).frame(height: 24)
                        .background(
                            hoveredSeg == 2 ? palette.surfaceElevated : .clear,
                            in: RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                        )
                        .shadow(color: hoveredSeg == 2 ? palette.pillShadow : .clear, radius: 2, y: 1)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("日历"))
                    .help(L("日历"))
                    .onHover { over in
                        withAnimation(.easeInOut(duration: 0.14)) {
                            hoveredSeg = over ? 2 : (hoveredSeg == 2 ? nil : hoveredSeg)
                        }
                    }
                    .popover(isPresented: $showingPopover, arrowEdge: .bottom) {
                        TactileCalendarPopover(value: $value, palette: palette, close: { showingPopover = false })
                    }
                }
                .padding(2)
                .background(palette.surface, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
        }
    }

    private func trackPill(index: Int, title: String, action: @escaping () -> Void) -> some View {
        let hovered = hoveredSeg == index
        return Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: hovered ? .medium : .regular))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .foregroundStyle(hovered ? palette.ink : palette.inkSecondary)
                .padding(.horizontal, 7).frame(height: 24)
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

    private static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian); c.firstWeekday = 2; return c
    }()
    @ObservedObject private var languageStore = AppLanguageStore.shared

    private var weekdays: [String] {
        var calendar = Self.calendar
        calendar.locale = languageStore.locale
        let symbols = calendar.shortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    init(value: Binding<(date: Date?, includeTime: Bool)>, palette: TactileMonoPalette, close: @escaping () -> Void) {
        self._value = value
        self.palette = palette
        self.close = close
        let base = value.wrappedValue.date ?? Date()
        self._displayMonth = State(initialValue: base)
    }

    private var selectedDate: Date { value.date ?? Date() }

    private var monthTitle: String {
        displayMonth.formatted(.dateTime.year().month(.wide).locale(languageStore.locale))
    }

    private var monthGrid: [Int?] {
        let cal = Self.calendar
        guard let start = cal.date(from: cal.dateComponents([.year, .month], from: displayMonth)),
              let range = cal.range(of: .day, in: .month, for: start) else { return [] }
        let weekday = cal.component(.weekday, from: start)
        let leading = (weekday + 5) % 7
        return Array(repeating: nil, count: leading) + range.map { Optional($0) }
    }

    var body: some View {
        let cal = Self.calendar
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 2) {
                presetBtn(0, L("今天")) { setDay(Date(), keepTime: value.includeTime) }
                presetBtn(1, L("昨天")) { setDay(cal.date(byAdding: .day, value: -1, to: Date()) ?? Date(), keepTime: value.includeTime) }
                presetBtn(2, L("此刻")) { value = (Date(), true); displayMonth = Date() }
                presetBtn(3, L("明天")) { setDay(cal.date(byAdding: .day, value: 1, to: Date()) ?? Date(), keepTime: value.includeTime) }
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
                ForEach(Array(weekdays.enumerated()), id: \.offset) { _, weekday in
                    Text(weekday).font(.system(size: 11, weight: .medium)).foregroundStyle(palette.inkMuted).frame(height: 18)
                }
                ForEach(Array(monthGrid.enumerated()), id: \.offset) { _, day in
                    if let day {
                        let date = dateFor(day: day)
                        let isSelected = cal.isDate(date, inSameDayAs: selectedDate)
                        let isToday = cal.isDateInToday(date)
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
                    let comps = cal.dateComponents([.hour, .minute], from: selectedDate)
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
        if let next = Self.calendar.date(byAdding: .month, value: offset, to: displayMonth) { displayMonth = next }
    }

    private func dateFor(day: Int) -> Date {
        let cal = Self.calendar
        var comps = cal.dateComponents([.year, .month], from: displayMonth)
        comps.day = day
        let time = cal.dateComponents([.hour, .minute], from: selectedDate)
        comps.hour = time.hour
        comps.minute = time.minute
        return cal.date(from: comps) ?? selectedDate
    }

    private func setDay(_ targetDay: Date, keepTime: Bool) {
        let cal = Self.calendar
        var comps = cal.dateComponents([.year, .month, .day], from: targetDay)
        let t = cal.dateComponents([.hour, .minute], from: selectedDate)
        comps.hour = t.hour
        comps.minute = t.minute
        let combined = cal.date(from: comps) ?? targetDay
        value = (combined, keepTime)
        displayMonth = combined
    }

    private func adjustMinutes(_ delta: Int) {
        if let next = Self.calendar.date(byAdding: .minute, value: delta, to: selectedDate) {
            value = (next, true)
            displayMonth = next
        }
    }
}

// MARK: - Tactile Single Select Popover

struct TactileSingleSelect: View {
    let field: NotionFieldSchema
    @Binding var selection: String?
    let palette: TactileMonoPalette
    @Binding var showingPopover: Bool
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
                    HStack(spacing: 5) {
                        Circle().fill(tone).frame(width: 6, height: 6)
                        Text(current).font(.system(size: 12.5, weight: .medium)).foregroundStyle(palette.ink).lineLimit(1).truncationMode(.tail)
                    }
                    .padding(.horizontal, 8.5).padding(.vertical, 3.5)
                    .background(tone.opacity(palette.dark ? 0.18 : 0.1), in: Capsule())
                    .overlay(Capsule().stroke(tone.opacity(0.28), lineWidth: 0.6))
                } else {
                    Text(L("选择…")).font(.system(size: 13)).foregroundStyle(palette.inkFaint)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 9.5)).foregroundStyle(palette.inkFaint)
            }
            .frame(maxWidth: .infinity, minHeight: 26, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .popover(isPresented: $showingPopover, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 0) {
                popoverSearchBar(placeholder: L("搜索选项…"), query: $query, palette: palette) {
                    if let first = filtered.first {
                        selection = first.name
                        showingPopover = false
                    }
                }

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

struct TactileMultiSelect: View {
    let field: NotionFieldSchema
    @Binding var selections: [String]
    let palette: TactileMonoPalette
    @Binding var showingPopover: Bool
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
                        Image(systemName: "plus").font(.system(size: 10, weight: .semibold))
                        Text(L("添加标签…")).font(.system(size: 13))
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(palette.inkFaint)
                    .frame(maxWidth: .infinity, minHeight: 26, alignment: .leading)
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
                popoverSearchBar(placeholder: L("搜索标签…"), query: $query, palette: palette)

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

private func popoverSearchBar(placeholder: String, query: Binding<String>, palette: TactileMonoPalette, onSubmit: @escaping () -> Void = {}) -> some View {
    HStack(spacing: 7) {
        Image(systemName: "magnifyingglass").font(.system(size: 11.5)).foregroundStyle(palette.inkMuted)
        TextField(placeholder, text: query)
            .textFieldStyle(.plain)
            .font(.system(size: 13.5))
            .onSubmit(onSubmit)
    }
    .padding(.horizontal, 10).padding(.vertical, 7.5)
    .background(palette.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    .padding(10)
}

// MARK: - Tactile Segmented Files & Media Control (1. 外链 · 2. 文件/图片 · 3. 粘贴)

struct TactileFilesControl: View {
    let field: NotionFieldSchema
    @ObservedObject var store: NotionFormStore
    let palette: TactileMonoPalette
    var onInteract: () -> Void = {}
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
            HStack(spacing: 1) {
                segmentPill(index: 0, symbol: "link", hierarchical: false, title: L("外链")) {
                    onInteract()
                    urlDraft = ""
                    showingURLPopover = true
                }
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

                segmentPill(index: 1, symbol: "photo.fill", hierarchical: true, title: L("文件")) {
                    onInteract()
                    pickLocalFiles()
                }

                segmentPill(index: 2, symbol: "doc.on.clipboard.fill", hierarchical: true, title: L("粘贴")) {
                    onInteract()
                    store.pasteAttachment(to: field.name)
                }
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

    private func segmentPill(index: Int, symbol: String, hierarchical: Bool, title: String, action: @escaping () -> Void) -> some View {
        let hovered = hoveredSeg == index
        return Button(action: action) {
            HStack(spacing: 2) {
                Image(systemName: symbol)
                    .symbolRenderingMode(hierarchical ? .hierarchical : .monochrome)
                    .font(.system(size: 9.5))
                    .foregroundStyle(hovered ? palette.sky : palette.inkMuted)
                Text(title)
                    .font(.system(size: 11.5, weight: hovered ? .medium : .regular))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(hovered ? palette.ink : palette.inkSecondary)
            .padding(.horizontal, 5).frame(height: 24)
            .background(hovered ? palette.surfaceElevated : .clear, in: RoundedRectangle(cornerRadius: 6.5, style: .continuous))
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

    @ViewBuilder
    private func attachmentCard(_ item: NotionFileAttachment) -> some View {
        HStack(spacing: 5) {
            switch item.source {
            case .localFile(let path, _):
                if item.isImage, let img = store.thumbnails.image(at: URL(fileURLWithPath: path), maxPixel: NotionFormStore.thumbnailPixels) {
                    Image(nsImage: img).resizable().scaledToFill()
                        .frame(width: 22, height: 22).clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                } else {
                    Image(systemName: "doc.fill")
                        .symbolRenderingMode(.hierarchical)
                        .font(.system(size: 11)).foregroundStyle(palette.sky)
                }
            case .externalURL:
                ZStack {
                    RoundedRectangle(cornerRadius: 5).fill(palette.sky.opacity(palette.dark ? 0.2 : 0.12)).frame(width: 20, height: 20)
                    Image(systemName: "link").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(palette.sky)
                }
            }
            Text(item.name).font(.system(size: 11.5, weight: .medium)).lineLimit(1).truncationMode(.middle).frame(maxWidth: 78, alignment: .leading)
            Button { store.removeAttachment(item.id, from: field.name) } label: {
                Image(systemName: "xmark").font(.system(size: 8.5, weight: .bold)).foregroundStyle(palette.inkMuted)
                    .frame(width: 17, height: 17).background(palette.surface, in: Circle())
            }.buttonStyle(.plain)
        }
        .padding(.horizontal, 5.5).padding(.vertical, 3.5)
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
