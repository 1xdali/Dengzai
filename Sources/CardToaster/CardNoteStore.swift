import AppKit
import Darwin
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
    case emptyContent, tooManyImages, invalidImageData, unreadableAttachments, renderFailed, storeCorrupted, busy, exportFolderExists
    var errorDescription: String? {
        switch self {
        case .emptyContent: return L("请至少添加一张图片或写点文字")
        case .tooManyImages: return L("每张小卡最多支持 3 张图片")
        case .invalidImageData: return L("无法读取图片数据")
        case .unreadableAttachments: return L("有原附件无法读取，已保留原卡片。请恢复附件后重新打开编辑。")
        case .renderFailed: return L("生成手机卡片图片失败")
        case .busy: return L("卡片正在保存")
        case .storeCorrupted: return L("卡包索引损坏，已保留原文件，暂不覆盖")
        case .exportFolderExists: return L("所选位置已有同名导出文件夹。请选择其他位置，或重命名现有文件夹后再导出。")
        }
    }
}

@MainActor
final class CardNoteStore: ObservableObject {
    private static var _shared: CardNoteStore?
    static var isSharedInitialized: Bool { _shared != nil }
    static var shared: CardNoteStore {
        if let existing = _shared { return existing }
        let store = CardNoteStore(directory: DengzaiData.current.directory(.cardNotes))
        _shared = store
        return store
    }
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
    private var exportCache: [UUID: (key: String, urls: [URL])] = [:]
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

    private static func makeExportFilename(style: CardStyle, serialNumber: Int, id: UUID) -> String {
        String(format: "%@-%03d-%@.png", style.rawValue, serialNumber, String(id.uuidString.prefix(8)).lowercased())
    }

    private func removeExportFiles(for card: CardNoteRecord) {
        Self.removeExportFiles(in: exportsDirectory, exportFilename: card.exportFilename)
    }

    private nonisolated static func removeExportFiles(in exportsDirectory: URL, exportFilename: String) {
        let fm = FileManager.default
        let baseURL = exportsDirectory.appendingPathComponent(exportFilename)
        try? fm.removeItem(at: baseURL)
        let stem = baseURL.deletingPathExtension().lastPathComponent
        let pagePrefix = "\(stem)-p"
        guard let names = try? fm.contentsOfDirectory(atPath: exportsDirectory.path) else { return }
        for name in names where name.hasPrefix(pagePrefix) && name.hasSuffix(".png") {
            try? fm.removeItem(at: exportsDirectory.appendingPathComponent(name))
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
                                    exportFilename: Self.makeExportFilename(style: style, serialNumber: serial, id: id),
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
            exportFilename: Self.makeExportFilename(style: style, serialNumber: existing.serialNumber, id: id),
            style: style
        )
        var nextCards = cards
        nextCards[index] = updated
        let urls = filenames.map(originalURL)
        let oldURLs = existing.imageFilenames.map(originalURL)
        let oldExportFilename = existing.exportFilename
        let exportsDir = exportsDirectory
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
            Self.removeExportFiles(in: exportsDir, exportFilename: oldExportFilename)
        }
        pendingSave = write
        defer { pendingSave = nil }
        try await write.value
        oldURLs.forEach { previews.removeObject(forKey: $0 as NSURL) }
        exportCache.removeValue(forKey: id)
        cards = nextCards
        return updated
    }

    func draftPhotos(for card: CardNoteRecord) async throws -> [CardDraftPhoto] {
        let urls = card.imageFilenames.map(originalURL)
        return try await Task.detached(priority: .userInitiated) {
            try urls.map { url in
                guard let photo = CardDraftPhoto.prepare(.file(url)) else { throw CardNoteError.unreadableAttachments }
                return photo
            }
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
        let nextExportFilename = Self.makeExportFilename(style: nextStyle, serialNumber: cur.serialNumber, id: cur.id)
        var nextCards = cards
        nextCards[index] = CardNoteRecord(id: cur.id, serialNumber: cur.serialNumber, createdAt: cur.createdAt,
                                          text: cur.text, imageFilenames: cur.imageFilenames, exportFilename: nextExportFilename, style: nextStyle)
        do { try Self.persist(CardNoteIndex(nextSerialNumber: nextSerialNumber, cards: nextCards), to: indexURL) }
        catch { statusMessage = error.localizedDescription; return nil }
        cards = nextCards
        exportCache.removeValue(forKey: id)
        removeExportFiles(for: cur)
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
        exportCache.removeValue(forKey: id)
        for name in removed.imageFilenames {
            let url = originalURL(for: name)
            previews.removeObject(forKey: url as NSURL)
            try? FileManager.default.removeItem(at: url)
        }
        removeExportFiles(for: removed)
    }

    @discardableResult
    func copyExportedImageToPasteboard(_ card: CardNoteRecord, options: CardExportOptions? = nil) async throws -> Bool {
        let urls = try await ensureExportFiles(for: card, options: options)
        guard let first = urls.first else { return false }
        let pb = NSPasteboard.general
        pb.clearContents()
        if urls.count == 1 {
            let (data, tiff) = try await Task.detached(priority: .userInitiated) {
                let data = try Data(contentsOf: first)
                return (data, NSBitmapImageRep(data: data)?.representation(using: .tiff, properties: [:]))
            }.value
            try Task.checkCancellation()
            let copied = pb.setData(data, forType: .png)
            if let tiff { pb.setData(tiff, forType: .tiff) }
            return copied
        }
        return pb.writeObjects(urls as [NSURL])
    }

    func saveExportWithPanel(from sourceURL: URL, for card: CardNoteRecord) {
        saveExportsWithPanel(from: [sourceURL], for: card)
    }

    func saveExportsWithPanel(from sourceURLs: [URL], for card: CardNoteRecord) {
        guard !sourceURLs.isEmpty else { return }
        if sourceURLs.count == 1, let sourceURL = sourceURLs.first {
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.png]
            panel.nameFieldStringValue = "Delight-\(card.formattedSerial)-\(card.formattedDate).png"
            panel.canCreateDirectories = true
            guard panel.runModal() == .OK, let dest = panel.url, sourceURL.standardizedFileURL != dest.standardizedFileURL else { return }
            do { try Data(contentsOf: sourceURL).write(to: dest, options: .atomic) }
            catch { statusMessage = error.localizedDescription }
            return
        }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = L("导出到此文件夹")
        panel.message = LF("将在新文件夹中导出 %d 张高清卡片 PNG", sourceURLs.count)
        guard panel.runModal() == .OK, let dir = panel.url else { return }
        do {
            try Self.writeExportBatch(from: sourceURLs, for: card, in: dir)
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    static func writeExportBatch(from sourceURLs: [URL], for card: CardNoteRecord, in directory: URL) throws {
        let files = FileManager.default
        let name = "Delight-\(card.formattedSerial)-\(card.formattedDate)"
        let destination = directory.appendingPathComponent(name, isDirectory: true)
        let staging = directory.appendingPathComponent(".dengzai-\(UUID())", isDirectory: true)
        try files.createDirectory(at: staging, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: staging) }
        for (index, source) in sourceURLs.enumerated() {
            let filename = "\(name)-\(index + 1)of\(sourceURLs.count).png"
            try files.copyItem(at: source, to: staging.appendingPathComponent(filename))
        }
        // Both folders are on the same volume. Publish the whole set in one non-replacing move.
        guard renamex_np(staging.path, destination.path, UInt32(RENAME_EXCL)) == 0 else {
            let code = errno
            if code == EEXIST { throw CardNoteError.exportFolderExists }
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(code))
        }
    }

    func ensureExportFile(for card: CardNoteRecord, options: CardExportOptions? = nil) async throws -> URL {
        let urls = try await ensureExportFiles(for: card, options: options)
        guard let first = urls.first else { throw CardNoteError.renderFailed }
        return first
    }

    func ensureExportFiles(for card: CardNoteRecord, options: CardExportOptions? = nil) async throws -> [URL] {
        guard cards.contains(card) else { throw CancellationError() }
        let resolvedOptions = options ?? CardExportPreferences.shared.currentOptions
        let lexRev = SpecimenLexiconStore.shared.revision
        let cacheKey = "\(card.style.rawValue)|\(card.exportFilename)|\(card.text)|\(card.imageFilenames.joined(separator: ","))|\(lexRev)|\(resolvedOptions.cacheSignature)"
        if let cached = exportCache[card.id], cached.key == cacheKey,
           !cached.urls.isEmpty, cached.urls.allSatisfy({ FileManager.default.fileExists(atPath: $0.path) }) {
            return cached.urls
        }
        let pairs = await Self.decodeBatch(Array(card.imageFilenames.map(originalURL).enumerated()), maxPixel: 1320, priority: .userInitiated)
        try Task.checkCancellation()
        let images = pairs.sorted { $0.0 < $1.0 }.map { NSImage(cgImage: $0.1, size: NSSize(width: $0.1.width, height: $0.1.height)) }
        let bitmaps = SpecimenCardRenderer.renderPages(card: card, images: images, options: resolvedOptions)
        guard !bitmaps.isEmpty else { throw CardNoteError.renderFailed }
        let encoded = try await Task.detached(priority: .userInitiated) {
            try bitmaps.map { try SpecimenCardRenderer.encodePNG($0) }
        }.value
        try Task.checkCancellation()
        guard cards.contains(card) else { throw CancellationError() }
        if lexRev != SpecimenLexiconStore.shared.revision {
            return try await ensureExportFiles(for: card, options: options)
        }
        try FileManager.default.createDirectory(at: exportsDirectory, withIntermediateDirectories: true)
        removeExportFiles(for: card)
        let baseURL = exportURL(for: card)
        let stem = baseURL.deletingPathExtension().lastPathComponent
        var written: [URL] = []
        if encoded.count == 1 {
            try encoded[0].write(to: baseURL, options: .atomic)
            written = [baseURL]
        } else {
            for (idx, data) in encoded.enumerated() {
                let pageURL = exportsDirectory.appendingPathComponent("\(stem)-p\(idx + 1).png")
                try data.write(to: pageURL, options: .atomic)
                written.append(pageURL)
            }
        }
        exportCache[card.id] = (cacheKey, written)
        return written
    }

    private nonisolated static func persist(_ index: CardNoteIndex, to url: URL) throws {
        try CardNoteFormatting.encoder.encode(index).write(to: url, options: .atomic)
    }
}
