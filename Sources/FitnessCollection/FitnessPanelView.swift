import SwiftUI

struct FitnessPanelView: View {
    @ObservedObject var session: FitnessSession
    @ObservedObject var library: FitnessLibrary
    @ObservedObject var player: FitnessPlayer
    let collapse: () -> Void
    @Namespace private var tabIndicator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        VStack(spacing: 0) {
            if session.tab != .recommend || session.current == nil {
                header
                    .padding(.horizontal, 22)
                    .padding(.top, 18)
                    .padding(.bottom, 12)
            }
            if let error = library.error {
                HStack(spacing: 8) {
                    Circle()
                        .fill(FitnessColors.danger)
                        .frame(width: 6, height: 6)
                    Text(error)
                        .font(.system(size: 12.5))
                }
                .foregroundStyle(FitnessColors.danger)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(FitnessColors.dangerSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.horizontal, 22)
                .padding(.bottom, 8)
            }
            Group {
                switch session.tab {
                case .recommend: recommendations
                case .add: FitnessAddView(session: session)
                case .mine: FitnessMineView(library: library, open: session.open)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.opacity)
            navigation
        }
        .background(FitnessColors.canvas)
        .tint(FitnessColors.accent)
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            HStack(alignment: .center, spacing: 11) {
                PluginArtwork(.fitnessCollection, size: 30)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("健身收藏"))
                        .font(.system(size: 14.5, weight: .semibold))
                        .tracking(-0.3)
                        .foregroundStyle(FitnessColors.ink)
                    FitnessCaption("Training Library")
                }
            }
            .allowsHitTesting(false)
            Spacer()
            FitnessCollapseButton(onVideo: false, reduceTransparency: reduceTransparency, action: collapse)
        }
    }

    private var navigation: some View {
        HStack(spacing: 4) {
            ForEach(FitnessSession.Tab.allCases, id: \.self) { tab in
                FitnessTabButton(
                    tab: tab,
                    selected: session.tab == tab,
                    namespace: tabIndicator,
                    reduceMotion: reduceMotion
                ) {
                    withAnimation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.82)) {
                        session.select(tab)
                    }
                }
            }
        }
        .padding(4)
        .background(Capsule().fill(FitnessColors.surface))
        .overlay(Capsule().strokeBorder(FitnessColors.hairline, lineWidth: 1).allowsHitTesting(false))
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 14)
        .background(FitnessColors.canvas)
    }

    @ViewBuilder private var recommendations: some View {
        if let video = session.current {
            ZStack {
                FitnessColors.stageBackdrop
                FitnessPlayerSurface(player: player)
                videoScrim
                playbackFeedback
            }
            .overlay(alignment: .top) {
                HStack(alignment: .center) {
                    HStack(spacing: 8) {
                        FitnessEmblem(size: 15)
                        Text("\((session.index + 1).formatted(.number.precision(.integerLength(2)))) / \(session.queue.count.formatted(.number.precision(.integerLength(2))))")
                            .font(FitnessType.caption(10.5))
                            .tracking(1.2)
                            .foregroundStyle(.white.opacity(0.88))
                    }
                    .padding(.leading, 8)
                    .padding(.trailing, 11)
                    .frame(height: 30)
                    .background(onVideoCapsule)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
                    Spacer()
                    FitnessCollapseButton(onVideo: true, reduceTransparency: reduceTransparency, action: collapse)
                }
                .padding(.horizontal, 14)
                .padding(.top, 14)
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(video.title)
                        .font(.system(size: 21, weight: .semibold))
                        .tracking(-0.5)
                        .lineLimit(2)
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.5), radius: 8, y: 1)
                    let sortedAreas = FitnessBodyArea.allCases.filter(video.areas.contains)
                    HStack(spacing: 6) {
                        ForEach(sortedAreas) { area in
                            Text(L(area.rawValue))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.white.opacity(0.92))
                                .padding(.horizontal, 9)
                                .frame(height: 22)
                                .background(onVideoCapsule)
                        }
                    }
                }
                .padding(.leading, 18)
                .padding(.trailing, 76)
                .padding(.bottom, 66)
                .allowsHitTesting(false)
                .id(video.id)
                .transition(.opacity.combined(with: .offset(y: 8)))
            }
            .overlay(alignment: .bottomTrailing) {
                VStack(spacing: 14) {
                    workoutButton(video)
                    reactionButton(.like, video: video, label: "点赞", glyph: .upvote)
                    reactionButton(.dislike, video: video, label: "点踩", glyph: .downvote)
                }
                .padding(.trailing, 14)
                .padding(.bottom, 62)
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: video.id)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(FitnessColors.hairline, lineWidth: 1)
                    .allowsHitTesting(false)
            )
            .shadow(color: FitnessColors.cardShadow, radius: 18, y: 8)
            .padding(.horizontal, 10)
            .padding(.top, 10)
            .padding(.bottom, 4)
        } else if session.queue.isEmpty {
            FitnessEmpty(
                glyph: .play,
                caption: "Empty Feed",
                title: "还没有可推荐的视频",
                detail: "在「添加」中收藏第一条训练视频。"
            )
            .frame(maxHeight: .infinity)
        } else {
            VStack(spacing: 20) {
                FitnessEmpty(
                    glyph: .check,
                    caption: "Session Complete",
                    title: "已看完收藏",
                    detail: "向上翻可以回到上一条。"
                )
                Button(L("回到上一条")) { session.page(-1) }
                    .buttonStyle(FitnessActionStyle(emphasized: false))
            }
            .frame(maxHeight: .infinity)
        }
    }

    private var onVideoCapsule: some View {
        Capsule()
            .fill(Color.black.opacity(reduceTransparency ? 0.84 : 0.42))
            .overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 0.75))
    }

    private var videoScrim: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 90)
            Spacer(minLength: 0)
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .black.opacity(0.30), location: 0.45),
                    .init(color: .black.opacity(0.80), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 260)
            .padding(.bottom, 36)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var playbackFeedback: some View {
        if player.state == .loading {
            ProgressView()
                .controlSize(.small)
                .tint(FitnessColors.accent)
                .padding(13)
                .background(
                    Circle()
                        .fill(Color.black.opacity(reduceTransparency ? 0.88 : 0.6))
                        .overlay(Circle().strokeBorder(.white.opacity(0.14), lineWidth: 0.75))
                )
                .allowsHitTesting(false)
        } else if player.state == .unavailable {
            Button {
                player.show(session.current?.id, retry: true)
            } label: {
                Label(L("暂时无法播放，点按重试"), systemImage: "arrow.clockwise")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .frame(height: 36)
                    .background(
                        Capsule()
                            .fill(Color.black.opacity(reduceTransparency ? 0.90 : 0.72))
                            .overlay(Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 0.75))
                    )
            }
            .buttonStyle(FitnessPressStyle())
            .padding(12)
        }
    }

    private func workoutButton(_ video: FitnessVideo) -> some View {
        TimelineView(.everyMinute) { context in
            let trained = library.training(on: context.date).contains { $0.id == video.id }
            FitnessVideoRailButton(
                label: "练过",
                glyph: .check,
                count: library.trainingDayCount(for: video.id),
                active: trained,
                activeStyle: .accent,
                reduceTransparency: reduceTransparency
            ) {
                library.toggleTraining(video.id, on: .now)
            }
        }
    }

    private func reactionButton(_ reaction: FitnessReaction, video: FitnessVideo, label: String, glyph: FitnessGlyphKind) -> some View {
        let active = video.reaction == reaction
        return FitnessVideoRailButton(
            label: label,
            glyph: glyph,
            count: active ? 1 : 0,
            active: active,
            activeStyle: reaction == .like ? .light : .muted,
            reduceTransparency: reduceTransparency
        ) {
            session.react(reaction)
        }
    }
}

private struct FitnessCollapseButton: View {
    let onVideo: Bool
    let reduceTransparency: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            FitnessGlyph(kind: .collapse, size: 14, lineWidth: 1.6)
                .foregroundStyle(onVideo ? .white : FitnessColors.ink)
                .offset(y: hovered ? 1.5 : 0)
                .frame(width: 32, height: 32)
                .background(Circle().fill(backgroundColor))
                .overlay(Circle().strokeBorder(borderColor, lineWidth: 0.75))
                .contentShape(Circle())
        }
        .buttonStyle(FitnessPressStyle(pressedScale: 0.88))
        .accessibilityLabel(L("收起"))
        .help(L("收起"))
        .onHover { hovered = $0 }
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: hovered)
    }

    private var backgroundColor: Color {
        if onVideo {
            if reduceTransparency { return hovered ? Color(hex: 0x262721) : Color(hex: 0x161714) }
            return Color.black.opacity(hovered ? 0.62 : 0.42)
        }
        return hovered ? FitnessColors.surfaceHover : FitnessColors.surface
    }

    private var borderColor: Color {
        if onVideo { return .white.opacity(hovered ? 0.30 : 0.14) }
        return hovered ? FitnessColors.hairlineStrong : FitnessColors.hairline
    }
}

private struct FitnessTabButton: View {
    let tab: FitnessSession.Tab
    let selected: Bool
    let namespace: Namespace.ID
    let reduceMotion: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                FitnessGlyph(kind: tab.glyph, size: 14, lineWidth: 1.5, filled: selected)
                Text(L(tab.rawValue))
                    .font(.system(size: 12.5, weight: .semibold))
                    .tracking(-0.1)
            }
            .foregroundStyle(selected ? FitnessColors.onAccent : (hovered ? FitnessColors.ink : FitnessColors.inkSecondary))
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .background {
                if selected {
                    Capsule()
                        .fill(FitnessColors.accent)
                        .matchedGeometryEffect(id: "indicator", in: namespace)
                } else if hovered {
                    Capsule().fill(FitnessColors.surfaceHover.opacity(0.7))
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(FitnessPressStyle(pressedScale: 0.95))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .onHover { hovered = $0 }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: hovered)
    }
}

private struct FitnessVideoRailButton: View {
    enum ActiveStyle { case accent, light, muted }

    let label: String
    let glyph: FitnessGlyphKind
    let count: Int
    let active: Bool
    let activeStyle: ActiveStyle
    let reduceTransparency: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                FitnessGlyph(kind: glyph, size: 18, lineWidth: 1.7, filled: active)
                    .foregroundStyle(iconColor)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(circleFill))
                    .overlay(Circle().strokeBorder(circleBorder, lineWidth: 0.75))
                    .shadow(color: active && activeStyle == .accent ? FitnessColors.accent.opacity(0.45) : .clear, radius: 12)
                    .scaleEffect(active ? 1.0 : (hovered ? 1.06 : 1))
                Text(count, format: .number)
                    .font(FitnessType.caption(10.5).weight(.semibold))
                    .foregroundStyle(active && activeStyle == .accent ? FitnessColors.onVideoAccent : .white.opacity(0.9))
                    .shadow(color: .black.opacity(0.75), radius: 2, y: 1)
            }
            .frame(width: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(FitnessPressStyle(pressedScale: 0.84))
        .accessibilityLabel(L(label))
        .accessibilityValue(Text(count, format: .number))
        .accessibilityAddTraits(active ? .isSelected : [])
        .onHover { hovered = $0 }
        .animation(.easeOut(duration: 0.14), value: hovered)
        .animation(.spring(response: 0.32, dampingFraction: 0.58), value: active)
        .animation(.easeOut(duration: 0.2), value: count)
    }

    private var circleFill: Color {
        if active {
            switch activeStyle {
            case .accent: return FitnessColors.onVideoAccent
            case .light: return FitnessColors.ink
            case .muted: return Color.white.opacity(reduceTransparency ? 0.30 : 0.22)
            }
        }
        if reduceTransparency {
            return hovered ? Color(hex: 0x262721) : Color(hex: 0x161714)
        }
        return Color.black.opacity(hovered ? 0.62 : 0.42)
    }

    private var circleBorder: Color {
        if active {
            switch activeStyle {
            case .accent, .light: return .clear
            case .muted: return .white.opacity(0.34)
            }
        }
        return .white.opacity(hovered ? 0.28 : 0.14)
    }

    private var iconColor: Color {
        if active && activeStyle != .muted { return FitnessColors.onAccent }
        return .white
    }
}

struct FitnessAddView: View {
    @ObservedObject var session: FitnessSession
    @FocusState private var shareFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                editorialHeader
                if session.pendingID != nil {
                    FitnessVideoFields(title: $session.title, areas: $session.areas)
                    HStack(spacing: 10) {
                        Button(L("更换链接"), action: session.changeLink)
                            .buttonStyle(FitnessActionStyle(emphasized: false))
                        Spacer()
                        Button(L("保存收藏"), action: session.save)
                            .buttonStyle(FitnessActionStyle())
                            .disabled(session.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || session.areas.isEmpty)
                    }
                    .padding(.top, 2)
                } else {
                    VStack(alignment: .leading, spacing: 14) {
                        TextField(L("分享文案或链接"), text: $session.share, axis: .vertical)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13.5))
                            .foregroundStyle(FitnessColors.ink)
                            .lineLimit(5...9)
                            .focused($shareFocused)
                            .padding(16)
                            .modifier(FitnessFieldChrome(focused: shareFocused, radius: 16))
                            .disabled(session.resolving)
                        HStack(spacing: 10) {
                            FitnessCaption("Douyin · HTTPS")
                            Spacer()
                            if session.resolving {
                                ProgressView().controlSize(.small).tint(FitnessColors.accent)
                            }
                            Button(L("解析链接"), action: session.resolve)
                                .buttonStyle(FitnessActionStyle())
                                .disabled(session.resolving || session.share.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                }
                if let feedback = session.feedback {
                    HStack(spacing: 10) {
                        if session.saved {
                            FitnessGlyph(kind: .check, size: 14, lineWidth: 1.8)
                                .foregroundStyle(FitnessColors.accent)
                        } else {
                            Circle()
                                .fill(FitnessColors.inkSecondary)
                                .frame(width: 5, height: 5)
                                .padding(.horizontal, 4.5)
                        }
                        Text(feedback)
                            .font(.system(size: 13))
                            .foregroundStyle(session.saved ? FitnessColors.ink : FitnessColors.inkSecondary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(session.saved ? FitnessColors.accentSoft : FitnessColors.surface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(session.saved ? FitnessColors.accent.opacity(0.28) : FitnessColors.hairline, lineWidth: 1)
                    )
                    .transition(.opacity.combined(with: .offset(y: 6)))
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 14)
            .padding(.bottom, 28)
            .animation(.easeOut(duration: 0.2), value: session.feedback)
            .animation(.easeOut(duration: 0.2), value: session.pendingID)
        }
    }

    private var editorialHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                FitnessCaption(session.pendingID == nil ? "Step 01 / 02" : "Step 02 / 02", color: FitnessColors.accent)
                HStack(spacing: 4) {
                    Capsule().fill(FitnessColors.accent).frame(width: 18, height: 2)
                    Capsule().fill(session.pendingID == nil ? FitnessColors.hairlineStrong : FitnessColors.accent).frame(width: 18, height: 2)
                }
                .accessibilityHidden(true)
            }
            Text(L("添加训练视频"))
                .font(.system(size: 28, weight: .semibold))
                .tracking(-0.8)
                .foregroundStyle(FitnessColors.ink)
            Text(L(session.pendingID == nil ? "粘贴抖音分享文案或作品链接。" : "用自己的标题和训练部位整理视频。"))
                .font(.system(size: 13))
                .foregroundStyle(FitnessColors.inkSecondary)
                .lineSpacing(2)
        }
    }
}

struct FitnessVideoFields: View {
    @Binding var title: String
    @Binding var areas: Set<FitnessBodyArea>
    @FocusState private var titleFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 9) {
                Text(L("标题"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(FitnessColors.inkSecondary)
                TextField(L("输入你自己的标题"), text: $title)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .foregroundStyle(FitnessColors.ink)
                    .focused($titleFocused)
                    .padding(.horizontal, 15)
                    .frame(height: 44)
                    .modifier(FitnessFieldChrome(focused: titleFocused))
            }
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(L("训练部位（可多选）"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(FitnessColors.inkSecondary)
                    Spacer()
                    Text("\(areas.count.formatted(.number.precision(.integerLength(2)))) / \(FitnessBodyArea.allCases.count.formatted(.number.precision(.integerLength(2))))")
                        .font(FitnessType.caption())
                        .tracking(1)
                        .foregroundStyle(areas.isEmpty ? FitnessColors.inkTertiary : FitnessColors.accent)
                        .accessibilityHidden(true)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                    ForEach(FitnessBodyArea.allCases) { area in
                        FitnessAreaChip(
                            title: L(area.rawValue),
                            selected: areas.contains(area)
                        ) {
                            if areas.contains(area) { areas.remove(area) } else { areas.insert(area) }
                        }
                    }
                }
            }
        }
    }
}

private struct FitnessAreaChip: View {
    let title: String
    let selected: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12.5, weight: selected ? .semibold : .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .frame(height: 36)
                .foregroundStyle(selected ? FitnessColors.onAccent : (hovered ? FitnessColors.ink : FitnessColors.ink.opacity(0.86)))
                .background(
                    Capsule().fill(selected ? FitnessColors.accent : (hovered ? FitnessColors.surfaceHover : FitnessColors.surface))
                )
                .overlay(
                    Capsule().strokeBorder(selected ? Color.clear : (hovered ? FitnessColors.hairlineStrong : FitnessColors.hairline), lineWidth: 1)
                )
                .contentShape(Capsule())
        }
        .buttonStyle(FitnessPressStyle(pressedScale: 0.92))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .onHover { hovered = $0 }
        .animation(.easeOut(duration: 0.14), value: hovered)
        .animation(.spring(response: 0.28, dampingFraction: 0.7), value: selected)
    }
}

struct FitnessEmpty: View {
    let glyph: FitnessGlyphKind
    var caption: String? = nil
    let title: String
    let detail: String

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .strokeBorder(FitnessColors.hairlineStrong, lineWidth: 1)
                Circle()
                    .trim(from: 0, to: 0.25)
                    .stroke(FitnessColors.accent, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(0.75)
                FitnessGlyph(kind: glyph, size: 18, lineWidth: 1.5)
                    .foregroundStyle(FitnessColors.ink)
            }
            .frame(width: 56, height: 56)
            .padding(.bottom, 4)
            if let caption {
                FitnessCaption(caption)
            }
            Text(L(title))
                .font(.system(size: 18, weight: .semibold))
                .tracking(-0.4)
                .foregroundStyle(FitnessColors.ink)
            Text(L(detail))
                .font(.system(size: 13))
                .foregroundStyle(FitnessColors.inkSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(28)
        .frame(maxWidth: .infinity)
    }
}
