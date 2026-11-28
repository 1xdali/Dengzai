import SwiftUI

struct FitnessMineView: View {
    @ObservedObject var library: FitnessLibrary
    let open: (String) -> Void
    @State private var editing: FitnessVideo?
    @State private var removing: FitnessVideo?
    @State private var selectedDay: Date?

    private var calendar: Calendar { Calendar.current }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 34) {
                TimelineView(.everyMinute) { context in weekView(now: context.date) }
                collections
            }
            .padding(.horizontal, 22)
            .padding(.top, 10)
            .padding(.bottom, 28)
        }
        .sheet(item: $editing) { video in
            FitnessEditVideo(video: video) { title, areas in library.edit(video.id, title: title, areas: areas) }
        }
        .confirmationDialog(L("移除收藏？"), isPresented: Binding(
            get: { removing != nil },
            set: { if !$0 { removing = nil } }
        ), presenting: removing) { video in
            Button(L("移除"), role: .destructive) { library.remove(video.id) }
        } message: { video in
            Text(video.title)
        }
    }

    private func sectionHeader(_ title: String, trailing: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(L(title))
                .font(.system(size: 21, weight: .semibold))
                .tracking(-0.6)
                .foregroundStyle(FitnessColors.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            FitnessCaption(trailing)
        }
    }

    private var collections: some View {
        VStack(alignment: .leading, spacing: 24) {
            sectionHeader("收藏夹", trailing: LF("%lld 条收藏", Int64(library.videos.count)))
            if library.videos.isEmpty {
                HStack(spacing: 12) {
                    FitnessGlyph(kind: .grid, size: 16, lineWidth: 1.4)
                        .foregroundStyle(FitnessColors.inkTertiary)
                    Text(L("收藏的视频会按训练部位显示在这里。"))
                        .font(.system(size: 13))
                        .foregroundStyle(FitnessColors.inkSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(18)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(FitnessColors.surface))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(FitnessColors.hairline, lineWidth: 1))
            } else {
                let videos = library.videos
                let groups = FitnessBodyArea.allCases.compactMap { area -> (FitnessBodyArea, [FitnessVideo])? in
                    let matching = videos.filter { $0.areas.contains(area) }
                    return matching.isEmpty ? nil : (area, matching)
                }
                ForEach(Array(groups.enumerated()), id: \.element.0) { index, group in
                    collection(group.0, number: index + 1, videos: group.1)
                }
            }
        }
    }

    private func collection(_ group: FitnessBodyArea, number: Int, videos: [FitnessVideo]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                Text(number.formatted(.number.precision(.integerLength(2))))
                    .font(FitnessType.caption(10.5))
                    .foregroundStyle(FitnessColors.accent)
                    .accessibilityHidden(true)
                Text(L(group.rawValue))
                    .font(.system(size: 14, weight: .semibold))
                    .tracking(-0.2)
                    .foregroundStyle(FitnessColors.ink)
                    .accessibilityAddTraits(.isHeader)
                Rectangle()
                    .fill(FitnessColors.hairline)
                    .frame(height: 1)
                Text(LF("%lld 条视频", Int64(videos.count)))
                    .font(FitnessType.caption(10.5))
                    .foregroundStyle(FitnessColors.inkTertiary)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 10), count: 3), spacing: 10) {
                ForEach(videos) { video in
                    FitnessMediaCard(
                        video: video,
                        open: { open(video.id) },
                        edit: { editing = video },
                        undoDislike: { library.toggleReaction(.dislike, for: video.id) },
                        remove: { removing = video }
                    )
                }
            }
        }
    }

    private func weekView(now: Date) -> some View {
        let start = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? calendar.startOfDay(for: now)
        let days = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
        let trainedDays = days.map { !library.training(on: $0).isEmpty }
        let trained = trainedDays.count { $0 }
        let week = calendar.component(.weekOfYear, from: now)
        return VStack(alignment: .leading, spacing: 14) {
            sectionHeader("本周训练", trailing: now.formatted(.dateTime.year().month()))
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .bottom, spacing: 0) {
                    VStack(alignment: .leading, spacing: 4) {
                        FitnessCaption("Week \(week.formatted(.number.precision(.integerLength(2))))")
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("\(trained)")
                                .font(.system(size: 54, weight: .semibold).monospacedDigit())
                                .tracking(-2.5)
                                .foregroundStyle(trained > 0 ? FitnessColors.accent : FitnessColors.ink)
                            Text(L("/ 7 天"))
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(FitnessColors.inkSecondary)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(LF("已练 %lld / 7 天", Int64(trained)))
                    Spacer()
                    HStack(alignment: .bottom, spacing: 5) {
                        ForEach(Array(trainedDays.enumerated()), id: \.offset) { index, done in
                            let isToday = calendar.isDate(days[index], inSameDayAs: now)
                            Capsule()
                                .fill(done ? FitnessColors.accent : (isToday ? FitnessColors.hairlineStrong : FitnessColors.hairline))
                                .frame(width: 6, height: done ? 34 : 14)
                        }
                    }
                    .padding(.bottom, 12)
                    .accessibilityHidden(true)
                }
                HStack(spacing: 4) {
                    ForEach(days, id: \.self) { date in
                        FitnessCalendarCell(
                            date: date,
                            today: now,
                            recordsCount: library.training(on: date).count,
                            selected: selectedDay.map { calendar.isDate(date, inSameDayAs: $0) } ?? false
                        ) {
                            let isSame = selectedDay.map { calendar.isDate(date, inSameDayAs: $0) } ?? false
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                                selectedDay = isSame ? nil : date
                            }
                        }
                    }
                }
                if let selectedDay, days.contains(where: { calendar.isDate($0, inSameDayAs: selectedDay) }) {
                    let entries = library.training(on: selectedDay)
                    if !entries.isEmpty {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(entries) { entry in
                                let video = library.video(entry.id)
                                HStack(spacing: 10) {
                                    FitnessGlyph(kind: .check, size: 13, lineWidth: 1.8)
                                        .foregroundStyle(FitnessColors.accent)
                                    Text(video?.title ?? entry.title)
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(FitnessColors.ink)
                                        .lineLimit(1)
                                    Spacer(minLength: 8)
                                    if let video {
                                        Text(FitnessBodyArea.allCases.filter(video.areas.contains).map { L($0.rawValue) }.joined(separator: " · "))
                                            .font(.system(size: 11))
                                            .foregroundStyle(FitnessColors.inkTertiary)
                                            .lineLimit(1)
                                    }
                                }
                                .padding(.vertical, 10)
                                .overlay(alignment: .top) {
                                    Rectangle().fill(FitnessColors.hairline).frame(height: 1)
                                }
                            }
                        }
                        .transition(.opacity.combined(with: .offset(y: -4)))
                    }
                }
            }
            .padding(18)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(LinearGradient(colors: [FitnessColors.surfaceMuted, FitnessColors.surface], startPoint: .top, endPoint: .bottom))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(FitnessColors.hairline, lineWidth: 1)
                    .allowsHitTesting(false)
            )
        }
    }
}

private struct FitnessCalendarCell: View {
    let date: Date
    let today: Date
    let recordsCount: Int
    let selected: Bool
    let action: () -> Void
    @State private var hovered = false

    private var calendar: Calendar { Calendar.current }
    private var isToday: Bool { calendar.isDate(date, inSameDayAs: today) }
    private var hasRecords: Bool { recordsCount > 0 }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Text(date.formatted(.dateTime.weekday(.narrow)))
                    .font(FitnessType.caption(10))
                    .foregroundStyle(isToday ? FitnessColors.ink : FitnessColors.inkTertiary)
                Text("\(calendar.component(.day, from: date))")
                    .font(.system(size: 13.5, weight: (isToday || hasRecords) ? .semibold : .medium).monospacedDigit())
                    .foregroundStyle(dayColor)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(circleFill))
                    .overlay(Circle().strokeBorder(isToday && !hasRecords ? FitnessColors.hairlineStrong : .clear, lineWidth: 1))
                    .overlay(
                        Circle()
                            .strokeBorder(FitnessColors.ink, lineWidth: 1.5)
                            .padding(-4)
                            .opacity(selected ? 1 : 0)
                            .scaleEffect(selected ? 1 : 0.8)
                    )
                    .scaleEffect(hovered && hasRecords && !selected ? 1.06 : 1)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 66)
            .contentShape(Rectangle())
        }
        .buttonStyle(FitnessPressStyle(pressedScale: 0.9))
        .disabled(!hasRecords)
        .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
        .accessibilityValue(LF("%lld 条训练记录", Int64(recordsCount)))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .onHover { hovered = $0 }
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: hovered)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: selected)
    }

    private var dayColor: Color {
        if hasRecords { return FitnessColors.onAccent }
        if isToday { return FitnessColors.ink }
        return FitnessColors.inkSecondary
    }

    private var circleFill: Color {
        if hasRecords { return hovered ? FitnessColors.accent.opacity(0.88) : FitnessColors.accent }
        if isToday { return FitnessColors.surfaceHover }
        return .clear
    }
}

private struct FitnessMediaCard: View {
    let video: FitnessVideo
    let open: () -> Void
    let edit: () -> Void
    let undoDislike: () -> Void
    let remove: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: open) {
            GeometryReader { geometry in
                ZStack {
                    FitnessColors.stageBackdrop
                    if let poster = video.poster, FitnessLibrary.permitsPoster(poster) {
                        AsyncImage(url: poster) { phase in
                            if let image = phase.image {
                                image
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: geometry.size.width, height: geometry.size.height)
                                    .scaleEffect(hovered ? 1.05 : 1)
                                    .saturation(hovered ? 1 : 0.92)
                            } else {
                                coverPlaceholder
                            }
                        }
                    } else {
                        coverPlaceholder
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 0) {
                        Spacer(minLength: 0)
                        Text(video.title)
                            .font(.system(size: 11.5, weight: .semibold))
                            .tracking(-0.15)
                            .lineLimit(2)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 9)
                            .padding(.bottom, 9)
                            .padding(.top, 26)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                LinearGradient(colors: [.clear, .black.opacity(0.86)], startPoint: .top, endPoint: .bottom)
                            )
                    }
                }
                .overlay(alignment: .topLeading) {
                    if video.reaction == .like {
                        FitnessGlyph(kind: .upvote, size: 10, lineWidth: 1.2, filled: true)
                            .foregroundStyle(FitnessColors.onAccent)
                            .frame(width: 18, height: 18)
                            .background(Circle().fill(FitnessColors.accent))
                            .padding(7)
                            .accessibilityHidden(true)
                    }
                }
                .clipped()
            }
            .aspectRatio(0.75, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(hovered ? FitnessColors.hairlineStrong : FitnessColors.hairline, lineWidth: 1)
                    .allowsHitTesting(false)
            )
            .shadow(color: FitnessColors.cardShadow.opacity(hovered ? 1 : 0.5), radius: hovered ? 14 : 6, y: hovered ? 8 : 3)
            .offset(y: hovered ? -2 : 0)
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(FitnessPressStyle(pressedScale: 0.96))
        .accessibilityLabel(video.title)
        .overlay(alignment: .topTrailing) {
            Menu {
                Button(L("编辑"), action: edit)
                if video.reaction == .dislike {
                    Button(L("撤销点踩"), action: undoDislike)
                }
                Button(L("移除"), role: .destructive, action: remove)
            } label: {
                FitnessGlyph(kind: .more, size: 13)
                    .foregroundStyle(.white)
                    .frame(width: 24, height: 24)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .tint(.white)
            .fixedSize()
            .frame(width: 24, height: 24)
            .background(
                Circle()
                    .fill(Color.black.opacity(0.6))
                    .overlay(Circle().strokeBorder(.white.opacity(0.2), lineWidth: 0.75))
            )
            .opacity(hovered ? 1 : 0)
            .padding(6)
            .offset(y: hovered ? -2 : 0)
            .accessibilityLabel(LF("%@：收藏操作", video.title))
        }
        .onHover { hovered = $0 }
        .animation(.spring(response: 0.34, dampingFraction: 0.78), value: hovered)
    }

    private var coverPlaceholder: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: 0x1F201C), Color(hex: 0x0F100E)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            FitnessEmblem(size: 26, monochrome: .white.opacity(0.28))
        }
    }
}

private struct FitnessEditVideo: View {
    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var areas: Set<FitnessBodyArea>
    @State private var error = false
    let save: (String, Set<FitnessBodyArea>) -> Bool

    init(video: FitnessVideo, save: @escaping (String, Set<FitnessBodyArea>) -> Bool) {
        _title = State(initialValue: video.title)
        _areas = State(initialValue: video.areas)
        self.save = save
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 8) {
                FitnessCaption("Edit Entry", color: FitnessColors.accent)
                Text(L("编辑收藏"))
                    .font(.system(size: 22, weight: .semibold))
                    .tracking(-0.6)
                    .foregroundStyle(FitnessColors.ink)
            }
            FitnessVideoFields(title: $title, areas: $areas)
            if error {
                Text(L("无法保存修改，请稍后再试。"))
                    .font(.system(size: 12.5))
                    .foregroundStyle(FitnessColors.danger)
            }
            HStack(spacing: 10) {
                Spacer()
                Button(L("取消")) { dismiss() }
                    .buttonStyle(FitnessActionStyle(emphasized: false))
                    .keyboardShortcut(.cancelAction)
                Button(L("保存修改")) {
                    if save(title, areas) { dismiss() } else { error = true }
                }
                .buttonStyle(FitnessActionStyle())
                .keyboardShortcut(.defaultAction)
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || areas.isEmpty)
            }
        }
        .padding(24)
        .frame(width: 372)
        .background(FitnessColors.canvas)
        .preferredColorScheme(.dark)
    }
}
