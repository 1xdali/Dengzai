import AppKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum CardStyle: String, Codable, CaseIterable, Equatable, Identifiable {
    case specimen, receipt, telemetry, film, boardingPass
    var id: String { rawValue }

    var shortTitle: String {
        switch self {
        case .specimen: return L("标本")
        case .receipt: return L("小票")
        case .telemetry: return L("终端")
        case .film: return L("胶片")
        case .boardingPass: return L("票根")
        }
    }

    var badgePrefix: String {
        switch self {
        case .specimen: return "SPECIMEN"
        case .receipt: return "RECEIPT"
        case .telemetry: return "TELEMETRY"
        case .film: return "FRAME"
        case .boardingPass: return "PASS"
        }
    }

    static let lastSelectedKey = "Dengzai.CardToaster.LastCardStyle"
    static var lastSelected: CardStyle {
        get { UserDefaults.standard.string(forKey: lastSelectedKey).flatMap(CardStyle.init) ?? .specimen }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: lastSelectedKey) }
    }
}

struct CardNoteRecord: Identifiable, Codable, Equatable {
    let id: UUID
    let serialNumber: Int
    let createdAt: Date
    let text: String
    let imageFilenames: [String]
    let exportFilename: String
    let style: CardStyle

    init(id: UUID, serialNumber: Int, createdAt: Date, text: String, imageFilenames: [String], exportFilename: String, style: CardStyle = .specimen) {
        self.id = id; self.serialNumber = serialNumber; self.createdAt = createdAt
        self.text = text; self.imageFilenames = imageFilenames; self.exportFilename = exportFilename; self.style = style
    }

    private enum CodingKeys: String, CodingKey { case id, serialNumber, createdAt, text, imageFilenames, exportFilename, style }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        serialNumber = try c.decode(Int.self, forKey: .serialNumber)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        text = try c.decode(String.self, forKey: .text)
        imageFilenames = try c.decode([String].self, forKey: .imageFilenames)
        exportFilename = try c.decode(String.self, forKey: .exportFilename)
        style = try c.decodeIfPresent(CardStyle.self, forKey: .style) ?? .specimen
    }

    var formattedSerial: String { String(format: "NO.%03d", serialNumber) }
    var formattedDate: String { CardNoteFormatting.date.string(from: createdAt) }
    var formattedTime: String { CardNoteFormatting.time.string(from: createdAt) }
}

private enum CardNoteFormatting {
    static let date = make("yyyy.MM.dd")
    static let time = make("HH:mm")
    static let decoder: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }()
    static let encoder: JSONEncoder = { let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]; e.dateEncodingStrategy = .iso8601; return e }()
    private static func make(_ format: String) -> DateFormatter { let f = DateFormatter(); f.dateFormat = format; return f }
}

private struct CardNoteIndex: Codable { var version: Int = 1; var nextSerialNumber: Int; var cards: [CardNoteRecord] }

enum CardNoteError: LocalizedError {
    case emptyContent, tooManyImages, invalidImageData, renderFailed, storeCorrupted, busy
    var errorDescription: String? {
        switch self {
        case .emptyContent: return L("请至少添加一张图片或写点文字")
        case .tooManyImages: return L("每张小卡最多支持 3 张图片")
        case .invalidImageData: return L("无法读取图片数据")
        case .renderFailed: return L("生成手机卡片图片失败")
        case .busy: return L("卡片正在保存")
        case .storeCorrupted: return L("卡包索引损坏，已保留原文件，暂不覆盖")
        }
    }
}

@MainActor
final class CardNoteStore: ObservableObject {
    static let shared = CardNoteStore(directory: DengzaiData.current.directory(.cardNotes))
    static let maxImagesPerCard = 3

    @Published private(set) var cards: [CardNoteRecord] = []
    @Published private(set) var loadFailed = false
    @Published var statusMessage: String?

    let directory: URL
    var originalsDirectory: URL { directory.appendingPathComponent("originals", isDirectory: true) }
    var exportsDirectory: URL { directory.appendingPathComponent("exports", isDirectory: true) }
    private var indexURL: URL { directory.appendingPathComponent("index.json") }

    private(set) var nextSerialNumber = 1
    private var pendingSave: Task<Void, Error>?
    private var prefetchTask: Task<Void, Never>?
    private var exportRevisions: [UUID: Int] = [:]
    private let previews = NSCache<NSURL, CGImage>()
    private var unseenBag: [UUID] = []

    init(directory: URL) {
        self.directory = directory
        previews.totalCostLimit = 8 * 1024 * 1024
        previews.countLimit = 18
        load()
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: indexURL.path) else { cards = []; nextSerialNumber = 1; loadFailed = false; return }
        do {
            let index = try CardNoteFormatting.decoder.decode(CardNoteIndex.self, from: Data(contentsOf: indexURL))
            cards = index.cards.sorted { $0.createdAt > $1.createdAt }
            nextSerialNumber = max(index.nextSerialNumber, (cards.map(\.serialNumber).max() ?? 0) + 1)
            loadFailed = false
        } catch {
            loadFailed = true
            statusMessage = CardNoteError.storeCorrupted.localizedDescription
        }
    }

    func originalURL(for filename: String) -> URL { originalsDirectory.appendingPathComponent(filename) }
    func exportURL(for card: CardNoteRecord) -> URL { exportsDirectory.appendingPathComponent(card.exportFilename) }

    func previewImagesIfCached(for card: CardNoteRecord) -> [NSImage]? {
        if card.imageFilenames.isEmpty { return [] }
        var images: [NSImage] = []
        images.reserveCapacity(card.imageFilenames.count)
        for name in card.imageFilenames {
            guard let cg = previews.object(forKey: originalURL(for: name) as NSURL) else { return nil }
            images.append(NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height)))
        }
        return images
    }

    func previewImages(for card: CardNoteRecord) async -> [NSImage] {
        if let cached = previewImagesIfCached(for: card) { return cached }
        let urls = card.imageFilenames.map(originalURL)
        var bitmaps = Array<CGImage?>(repeating: nil, count: urls.count)
        var missing: [(Int, URL)] = []
        for (i, url) in urls.enumerated() {
            if let cg = previews.object(forKey: url as NSURL) { bitmaps[i] = cg } else { missing.append((i, url)) }
        }
        if !missing.isEmpty {
            let decoded = await Self.decodeBatch(missing, maxPixel: 660, priority: .userInitiated)
            guard !Task.isCancelled else { return [] }
            for (i, cg) in decoded {
                bitmaps[i] = cg
                previews.setObject(cg, forKey: urls[i] as NSURL, cost: cg.bytesPerRow * cg.height)
            }
        }
        return bitmaps.compactMap { $0.map { NSImage(cgImage: $0, size: NSSize(width: $0.width, height: $0.height)) } }
    }

    func prefetchNextCard(excluding currentID: UUID?) {
        prefetchTask?.cancel()
        guard let next = peekNextRandomCard(excluding: currentID), !next.imageFilenames.isEmpty,
              previewImagesIfCached(for: next) == nil else { prefetchTask = nil; return }
        let urls = next.imageFilenames.map(originalURL)
        let missing = urls.enumerated().compactMap { previews.object(forKey: $1 as NSURL) == nil ? ($0, $1) : nil }
        guard !missing.isEmpty else { return }
        prefetchTask = Task { @MainActor [weak self] in
            let decoded = await Self.decodeBatch(missing, maxPixel: 660, priority: .utility)
            guard !Task.isCancelled, let self else { return }
            for (i, cg) in decoded { self.previews.setObject(cg, forKey: urls[i] as NSURL, cost: cg.bytesPerRow * cg.height) }
        }
    }

    func releasePreviewCache() {
        prefetchTask?.cancel(); prefetchTask = nil
        previews.removeAllObjects()
    }

    private nonisolated static func decodeBatch(_ items: [(Int, URL)], maxPixel: Int, priority: TaskPriority) async -> [(Int, CGImage)] {
        await withTaskGroup(of: (Int, CGImage?).self, returning: [(Int, CGImage)].self) { group in
            for (index, url) in items {
                group.addTask(priority: priority) { Task.isCancelled ? (index, nil) : (index, ThumbnailCache.decode(url, maxPixel: maxPixel)) }
            }
            var out: [(Int, CGImage)] = []; out.reserveCapacity(items.count)
            for await (i, cg) in group { if let cg { out.append((i, cg)) } }
            return out
        }
    }

    @discardableResult
    func createCard(text: String, images: [NSImage], style: CardStyle = .specimen, createdAt: Date = Date()) async throws -> CardNoteRecord {
        guard !loadFailed else { throw CardNoteError.storeCorrupted }
        guard pendingSave == nil else { throw CardNoteError.busy }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || !images.isEmpty else { throw CardNoteError.emptyContent }
        guard images.count <= Self.maxImagesPerCard else { throw CardNoteError.tooManyImages }

        let id = UUID(), serial = nextSerialNumber
        let filenames = images.indices.map { "\(id.uuidString.lowercased())-\($0 + 1).jpg" }
        let record = CardNoteRecord(id: id, serialNumber: serial, createdAt: createdAt, text: trimmed, imageFilenames: filenames,
                                    exportFilename: String(format: "%@-%03d-%@.png", style.rawValue, serial, String(id.uuidString.prefix(8)).lowercased()),
                                    style: style)
        let urls = filenames.map(originalURL), records = [record] + cards
        let index = CardNoteIndex(nextSerialNumber: serial + 1, cards: records)
        let indexURL = self.indexURL, originals = originalsDirectory
        let write = Task.detached(priority: .userInitiated) {
            let fm = FileManager.default
            try fm.createDirectory(at: originals, withIntermediateDirectories: true)
            do {
                for (image, url) in zip(images, urls) {
                    guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
                          let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else {
                        throw CardNoteError.invalidImageData
                    }
                    CGImageDestinationAddImage(dest, cg, [kCGImageDestinationLossyCompressionQuality: 0.92] as CFDictionary)
                    guard CGImageDestinationFinalize(dest) else { throw CardNoteError.invalidImageData }
                }
                try Self.persist(index, to: indexURL)
            } catch {
                urls.forEach { try? fm.removeItem(at: $0) }
                throw error
            }
        }
        pendingSave = write
        defer { pendingSave = nil }
        try await write.value
        nextSerialNumber = serial + 1
        unseenBag.append(id)
        cards = records
        return record
    }

    @discardableResult
    func updateCard(id: UUID, text: String, images: [NSImage], style: CardStyle) async throws -> CardNoteRecord {
        guard !loadFailed else { throw CardNoteError.storeCorrupted }
        guard pendingSave == nil else { throw CardNoteError.busy }
        guard let index = cards.firstIndex(where: { $0.id == id }) else { throw CancellationError() }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || !images.isEmpty else { throw CardNoteError.emptyContent }
        guard images.count <= Self.maxImagesPerCard else { throw CardNoteError.tooManyImages }

        let existing = cards[index]
        let revTag = String(UUID().uuidString.prefix(6)).lowercased()
        let filenames = images.indices.map { "\(id.uuidString.lowercased())-\(revTag)-\($0 + 1).jpg" }
        let updated = CardNoteRecord(
            id: existing.id,
            serialNumber: existing.serialNumber,
            createdAt: existing.createdAt,
            text: trimmed,
            imageFilenames: filenames,
            exportFilename: String(format: "%@-%03d-%@.png", style.rawValue, existing.serialNumber, String(id.uuidString.prefix(8)).lowercased()),
            style: style
        )
        var nextCards = cards
        nextCards[index] = updated
        let urls = filenames.map(originalURL)
        let oldURLs = existing.imageFilenames.map(originalURL)
        let oldExport = exportURL(for: existing)
        let nextIndex = CardNoteIndex(nextSerialNumber: nextSerialNumber, cards: nextCards)
        let indexURL = self.indexURL, originals = originalsDirectory
        let write = Task.detached(priority: .userInitiated) {
            let fm = FileManager.default
            try fm.createDirectory(at: originals, withIntermediateDirectories: true)
            do {
                for (image, url) in zip(images, urls) {
                    guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
                          let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else {
                        throw CardNoteError.invalidImageData
                    }
                    CGImageDestinationAddImage(dest, cg, [kCGImageDestinationLossyCompressionQuality: 0.92] as CFDictionary)
                    guard CGImageDestinationFinalize(dest) else { throw CardNoteError.invalidImageData }
                }
                try Self.persist(nextIndex, to: indexURL)
            } catch {
                urls.forEach { try? fm.removeItem(at: $0) }
                throw error
            }
            oldURLs.forEach { try? fm.removeItem(at: $0) }
            try? fm.removeItem(at: oldExport)
        }
        pendingSave = write
        defer { pendingSave = nil }
        try await write.value
        oldURLs.forEach { previews.removeObject(forKey: $0 as NSURL) }
        exportRevisions.removeValue(forKey: id)
        cards = nextCards
        return updated
    }

    func draftPhotos(for card: CardNoteRecord) async -> [CardDraftPhoto] {
        let urls = card.imageFilenames.map(originalURL)
        return await Task.detached(priority: .userInitiated) {
            urls.compactMap { CardDraftPhoto.prepare(.file($0)) }
        }.value
    }

    func finishPendingSave() async { _ = await pendingSave?.result }

    private func refillUnseenBagIfNeeded(excluding currentID: UUID?) {
        let valid = Set(cards.map(\.id))
        unseenBag.removeAll { !valid.contains($0) }
        if unseenBag.isEmpty {
            unseenBag = cards.map(\.id).shuffled()
            if unseenBag.first == currentID, unseenBag.count > 1 { unseenBag.swapAt(0, unseenBag.count - 1) }
        }
    }

    func peekNextRandomCard(excluding currentID: UUID?) -> CardNoteRecord? {
        guard cards.count > 1 else { return cards.first }
        refillUnseenBagIfNeeded(excluding: currentID)
        if let id = unseenBag.first(where: { $0 != currentID }) { return cards.first { $0.id == id } }
        return cards.first { $0.id != currentID } ?? cards.first
    }

    func popRandomCard(excluding currentID: UUID?) -> CardNoteRecord? {
        guard cards.count > 1 else { return cards.first }
        refillUnseenBagIfNeeded(excluding: currentID)
        if let idx = unseenBag.firstIndex(where: { $0 != currentID }) {
            let picked = unseenBag.remove(at: idx)
            return cards.first { $0.id == picked }
        }
        return cards.filter { $0.id != currentID }.randomElement() ?? cards.first
    }

    @discardableResult
    func randomizeCardStyle(_ id: UUID) -> CardStyle? {
        guard !loadFailed, pendingSave == nil, let index = cards.firstIndex(where: { $0.id == id }) else { return nil }
        let cur = cards[index]
        let styles = CardStyle.allCases
        guard let styleIndex = styles.firstIndex(of: cur.style) else { return nil }
        let nextStyle = styles[(styleIndex + 1) % styles.count]
        var nextCards = cards
        nextCards[index] = CardNoteRecord(id: cur.id, serialNumber: cur.serialNumber, createdAt: cur.createdAt,
                                          text: cur.text, imageFilenames: cur.imageFilenames, exportFilename: cur.exportFilename, style: nextStyle)
        do { try Self.persist(CardNoteIndex(nextSerialNumber: nextSerialNumber, cards: nextCards), to: indexURL) }
        catch { statusMessage = error.localizedDescription; return nil }
        cards = nextCards
        exportRevisions.removeValue(forKey: id)
        try? FileManager.default.removeItem(at: exportURL(for: cur))
        return nextStyle
    }

    func deleteCard(_ id: UUID) {
        guard !loadFailed, pendingSave == nil, let index = cards.firstIndex(where: { $0.id == id }) else { return }
        var remaining = cards
        let removed = remaining.remove(at: index)
        do { try Self.persist(CardNoteIndex(nextSerialNumber: nextSerialNumber, cards: remaining), to: indexURL) }
        catch { statusMessage = error.localizedDescription; return }
        cards = remaining
        unseenBag.removeAll { $0 == id }
        exportRevisions.removeValue(forKey: id)
        for name in removed.imageFilenames {
            let url = originalURL(for: name)
            previews.removeObject(forKey: url as NSURL)
            try? FileManager.default.removeItem(at: url)
        }
        try? FileManager.default.removeItem(at: exportURL(for: removed))
    }

    @discardableResult
    func copyExportedImageToPasteboard(_ card: CardNoteRecord) async throws -> Bool {
        let url = try await ensureExportFile(for: card)
        let (data, tiff) = try await Task.detached(priority: .userInitiated) {
            let data = try Data(contentsOf: url)
            return (data, NSBitmapImageRep(data: data)?.representation(using: .tiff, properties: [:]))
        }.value
        try Task.checkCancellation()
        let pb = NSPasteboard.general
        pb.clearContents()
        let copied = pb.setData(data, forType: .png)
        if let tiff { pb.setData(tiff, forType: .tiff) }
        return copied
    }

    func saveExportWithPanel(from sourceURL: URL, for card: CardNoteRecord) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "Delight-\(card.formattedSerial)-\(card.formattedDate).png"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let dest = panel.url, sourceURL.standardizedFileURL != dest.standardizedFileURL else { return }
        do { try Data(contentsOf: sourceURL).write(to: dest, options: .atomic) }
        catch { statusMessage = error.localizedDescription }
    }

    func ensureExportFile(for card: CardNoteRecord) async throws -> URL {
        guard cards.contains(card) else { throw CancellationError() }
        let url = exportURL(for: card), rev = SpecimenLexiconStore.shared.revision
        if exportRevisions[card.id] == rev, FileManager.default.fileExists(atPath: url.path) { return url }
        let pairs = await Self.decodeBatch(Array(card.imageFilenames.map(originalURL).enumerated()), maxPixel: 1320, priority: .userInitiated)
        try Task.checkCancellation()
        let images = pairs.sorted { $0.0 < $1.0 }.map { NSImage(cgImage: $0.1, size: NSSize(width: $0.1.width, height: $0.1.height)) }
        guard let bitmap = SpecimenCardRenderer.render(card: card, images: images) else { throw CardNoteError.renderFailed }
        let data = try await Task.detached(priority: .userInitiated) { try SpecimenCardRenderer.encodePNG(bitmap) }.value
        try Task.checkCancellation()
        guard cards.contains(card) else { throw CancellationError() }
        if rev != SpecimenLexiconStore.shared.revision { return try await ensureExportFile(for: card) }
        try FileManager.default.createDirectory(at: exportsDirectory, withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
        exportRevisions[card.id] = rev
        return url
    }

    private nonisolated static func persist(_ index: CardNoteIndex, to url: URL) throws {
        try CardNoteFormatting.encoder.encode(index).write(to: url, options: .atomic)
    }
}
