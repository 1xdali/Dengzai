import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct CardArchiveCardView: View {
    let cards: [CardNoteRecord]
    let cardWidth: CGFloat
    let maxViewportHeight: CGFloat
    let onClose: () -> Void
    let onPop: (CardNoteRecord) -> Void
    let onEdit: (CardNoteRecord) -> Void

    @State private var query = ""

    private var filtered: [CardNoteRecord] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return cards }
        return cards.filter { card in
            card.text.localizedCaseInsensitiveContains(q)
                || card.formattedSerial.localizedCaseInsensitiveContains(q)
                || card.formattedDate.localizedCaseInsensitiveContains(q)
                || card.style.shortTitle.localizedCaseInsensitiveContains(q)
                || (card.tweet?.authorName.localizedCaseInsensitiveContains(q) ?? false)
                || (card.tweet?.authorHandle.localizedCaseInsensitiveContains(q) ?? false)
        }
    }

    var body: some View {
        let items = filtered
        let maxListHeight = min(max(200, maxViewportHeight - 144), 348)
        let estimatedListHeight = min(CGFloat(items.count) * 68 + 8, maxListHeight)
        ZStack {
            SpecimenPalette.paper
            SpecimenPixelGridBackdrop(cell: 14).opacity(0.75).allowsHitTesting(false)
            SpecimenCornerMarks(inset: 8, size: 5.5).allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Circle().fill(SpecimenPalette.vermilion).frame(width: 5, height: 5)
                    Text("ARCHIVE").font(.system(size: 9.5, weight: .bold, design: .monospaced)).tracking(1.2).foregroundStyle(SpecimenPalette.ink)
                    Text("/").font(.system(size: 9.5, weight: .medium, design: .monospaced)).foregroundStyle(SpecimenPalette.ink.opacity(0.28))
                    if query.isEmpty {
                        Text(String(format: "%02d", cards.count)).font(.system(size: 9.5, weight: .semibold, design: .monospaced)).monospacedDigit().foregroundStyle(SpecimenPalette.muted)
                    } else {
                        Text(String(format: "%02d", items.count)).font(.system(size: 9.5, weight: .bold, design: .monospaced)).monospacedDigit().foregroundStyle(SpecimenPalette.vermilion)
                        Text(String(format: "OF %02d", cards.count)).font(.system(size: 8.5, weight: .medium, design: .monospaced)).monospacedDigit().foregroundStyle(SpecimenPalette.muted)
                    }
                    Spacer(minLength: 0)
                    Button(action: onClose) {
                        Image(systemName: "xmark").font(.system(size: 8.5, weight: .bold)).foregroundStyle(SpecimenPalette.ink.opacity(0.55))
                            .frame(width: 20, height: 20).background(SpecimenPalette.ink.opacity(0.055), in: Circle()).contentShape(Circle())
                    }.buttonStyle(.plain).accessibilityLabel(L("关闭总览"))
                }.padding(.bottom, 10)

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").font(.system(size: 10, weight: .medium)).foregroundStyle(SpecimenPalette.muted.opacity(0.85))
                    TextField(L("搜索卡包"), text: $query, prompt: Text(L("搜索正文、编号或日期…")).foregroundColor(SpecimenPalette.muted.opacity(0.72)))
                        .textFieldStyle(.plain).font(.system(size: 11.5)).foregroundStyle(SpecimenPalette.ink)
                    if !query.isEmpty {
                        Button { query = "" } label: {
                            Image(systemName: "xmark.circle.fill").font(.system(size: 11)).foregroundStyle(SpecimenPalette.muted.opacity(0.65))
                        }.buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 9).padding(.vertical, 6.5)
                .background(Color.white.opacity(0.86), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(SpecimenPalette.ink.opacity(0.10), lineWidth: 0.75))
                .padding(.bottom, 10)

                Rectangle().fill(SpecimenPalette.hairline).frame(height: 0.75)

                if items.isEmpty {
                    VStack(spacing: 7) {
                        Image(systemName: cards.isEmpty ? "tray" : "magnifyingglass").font(.system(size: 16, weight: .medium)).foregroundStyle(SpecimenPalette.muted.opacity(0.55))
                        Text(cards.isEmpty ? L("还没有小卡，点右下角 + 写一张吧") : L("没有找到匹配的小卡")).font(.system(size: 11)).foregroundStyle(SpecimenPalette.muted)
                    }.frame(maxWidth: .infinity).frame(height: 128)
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { index, card in
                                ArchiveCardRowView(card: card, showDivider: index < items.count - 1, onPop: { onPop(card) }, onEdit: { onEdit(card) })
                            }
                        }.padding(.vertical, 4)
                    }.frame(height: estimatedListHeight)
                }

                Rectangle().fill(SpecimenPalette.hairline).frame(height: 0.75).padding(.bottom, 8)
                HStack(alignment: .center) {
                    Text(L("点击弹出 · 悬停编辑")).font(.system(size: 8.5, weight: .medium)).foregroundStyle(SpecimenPalette.muted.opacity(0.85))
                    Spacer(minLength: 0)
                    HStack(spacing: 4) {
                        Circle().fill(SpecimenPalette.vermilion).frame(width: 4, height: 4)
                        Text("Delight").font(.system(size: 8.5, weight: .semibold, design: .monospaced)).tracking(0.8).foregroundStyle(SpecimenPalette.ink.opacity(0.68))
                    }
                }
            }
            .padding(.horizontal, 15).padding(.top, 14).padding(.bottom, 12)
        }
        .frame(width: cardWidth)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(SpecimenPalette.ink.opacity(0.11), lineWidth: 0.8))
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(SpecimenPalette.paper)
                .shadow(color: .black.opacity(0.10), radius: 12, y: 6)
        }
        .preferredColorScheme(.light)
    }
}

struct ArchiveCardRowView: View {
    let card: CardNoteRecord
    let showDivider: Bool
    let onPop: () -> Void
    let onEdit: () -> Void

    @State private var hovering = false
    @State private var hoveringEdit = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                Button(action: onPop) {
                    HStack(alignment: .top, spacing: 8) {
                        RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                            .fill((card.isTweetCard ? Color(hex: 0x0F1419) : card.style.archiveSpineColor).opacity(hovering ? 0.95 : 0.72))
                            .frame(width: 2.5)
                            .padding(.vertical, 2)

                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 5) {
                                Text(card.formattedSerial)
                                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(SpecimenPalette.ink)
                                if let tweet = card.tweet {
                                    HStack(spacing: 3) {
                                        XBrandMark()
                                            .fill(SpecimenPalette.ink, style: FillStyle(eoFill: true))
                                            .frame(width: 7.5, height: 7.5)
                                        if !tweet.authorHandle.isEmpty {
                                            Text("@\(tweet.authorHandle)")
                                                .font(.system(size: 8.5, weight: .semibold))
                                                .lineLimit(1)
                                        }
                                    }
                                    .foregroundStyle(SpecimenPalette.ink)
                                    .padding(.horizontal, 4.5).padding(.vertical, 1)
                                    .background(SpecimenPalette.ink.opacity(0.08), in: RoundedRectangle(cornerRadius: 3, style: .continuous))
                                } else {
                                    Text(card.style.shortTitle)
                                        .font(.system(size: 8.5, weight: .semibold))
                                        .foregroundStyle(card.style.archiveTagTint)
                                        .padding(.horizontal, 4.5).padding(.vertical, 1)
                                        .background(card.style.archiveTagTint.opacity(0.10), in: RoundedRectangle(cornerRadius: 3, style: .continuous))
                                }
                                Spacer(minLength: 4)
                                if !card.imageFilenames.isEmpty {
                                    HStack(spacing: 2) {
                                        Image(systemName: "photo").font(.system(size: 7.5))
                                        Text("\(card.imageFilenames.count)").font(.system(size: 8.5, design: .monospaced))
                                    }
                                    .foregroundStyle(SpecimenPalette.muted.opacity(0.85))
                                }
                                Text(card.formattedDate)
                                    .font(.system(size: 8.5, design: .monospaced))
                                    .monospacedDigit()
                                    .foregroundStyle(SpecimenPalette.muted.opacity(0.85))
                            }

                            Text(card.text.isEmpty ? L("（纯图片小卡）") : card.text)
                                .font(.system(size: 11.5, weight: .regular))
                                .lineSpacing(2)
                                .foregroundStyle(SpecimenPalette.ink.opacity(card.text.isEmpty ? 0.50 : 0.86))
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if hovering && !card.isTweetCard {
                    Button(action: onEdit) {
                        Image(systemName: "pencil")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(hoveringEdit ? .white : SpecimenPalette.ink.opacity(0.72))
                            .frame(width: 24, height: 24)
                            .background(hoveringEdit ? SpecimenPalette.vermilion : SpecimenPalette.ink.opacity(0.07), in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .onHover { hoveringEdit = $0 }
                    .help(L("编辑这张小卡"))
                    .accessibilityLabel(L("编辑这张小卡"))
                    .transition(.opacity.combined(with: .scale(scale: 0.88)))
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(hovering ? Color.white.opacity(0.88) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(hovering ? SpecimenPalette.ink.opacity(0.09) : Color.clear, lineWidth: 0.65)
            )
            .onHover { h in
                withAnimation(.easeOut(duration: 0.14)) {
                    hovering = h
                    if !h { hoveringEdit = false }
                }
            }
            .contextMenu {
                Button(L("弹出这张小卡"), action: onPop)
                if !card.isTweetCard {
                    Button(L("编辑这张小卡"), action: onEdit)
                }
            }

            if showDivider {
                Rectangle()
                    .fill(SpecimenPalette.hairline)
                    .frame(height: 0.6)
                    .padding(.horizontal, 8)
                    .opacity(hovering ? 0 : 1)
            }
        }
    }
}
