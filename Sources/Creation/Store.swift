import AppKit
import SwiftUI
enum Secret {
    static let service = CredentialVault.Key.notion
    static func read() -> String { CredentialVault.shared.read(service) }
    static func readCredential(service: String) -> String { CredentialVault.shared.read(service) }
    static func write(_ value: String) throws {
        try writeCredential(value, service: service)
        UserDefaults.standard.set(!value.isEmpty, forKey: "NotionConfigured")
    }
    static func writeCredential(_ value: String, service: String) throws {
        do { try CredentialVault.shared.write(value, for: service) }
        catch { throw NoteError(message: L("无法将密钥保存到本机加密存储。")) }
    }
}
enum NoteCardPlainText {
    static func stripMarkdown(_ input: String) -> String {
        var text = input.replacingOccurrences(of: "\r\n", with: "\n")
        // Remove markdown image syntax ![alt](url)
        text = text.replacingOccurrences(of: #"!\[[^\]]*\]\([^)]+\)"#, with: "", options: .regularExpression)
        // Convert markdown links [label](url) -> label
        text = text.replacingOccurrences(of: #"\[([^\]]+)\]\([^)]+\)"#, with: "$1", options: .regularExpression)
        // Remove fenced code block markers (```lang)
        text = text.replacingOccurrences(of: #"(?m)^[ \t]*```[^\n]*\n?"#, with: "", options: .regularExpression)
        // Remove ATX headings (# ## ###)
        text = text.replacingOccurrences(of: #"(?m)^[ \t]*#{1,6}[ \t]+"#, with: "", options: .regularExpression)
        // Remove blockquote prefixes (> )
        text = text.replacingOccurrences(of: #"(?m)^[ \t]*>[ \t]?"#, with: "", options: .regularExpression)
        // Remove task checkboxes (- [ ] / - [x])
        text = text.replacingOccurrences(of: #"(?m)^[ \t]*[-*+][ \t]+\[[ xX]\][ \t]+"#, with: "", options: .regularExpression)
        // Remove unordered list markers (- / * / +)
        text = text.replacingOccurrences(of: #"(?m)^[ \t]*[-*+][ \t]+"#, with: "", options: .regularExpression)
        // Remove horizontal rules
        text = text.replacingOccurrences(of: #"(?m)^[ \t]*([-*_]){3,}[ \t]*$"#, with: "", options: .regularExpression)
        // Remove inline formatting markers (**bold**, __bold__, ~~strike~~, *italic*, `code`)
        text = text.replacingOccurrences(of: #"\*\*(.+?)\*\*"#, with: "$1", options: .regularExpression)
        text = text.replacingOccurrences(of: #"__(.+?)__"#, with: "$1", options: .regularExpression)
        text = text.replacingOccurrences(of: #"~~(.+?)~~"#, with: "$1", options: .regularExpression)
        text = text.replacingOccurrences(of: #"`([^`]+)`"#, with: "$1", options: .regularExpression)
        text = text.replacingOccurrences(of: #"(?<!\*)\*(?!\s)([^*\n]+?)(?<!\s)\*(?!\*)"#, with: "$1", options: .regularExpression)
        // Collapse 3+ consecutive newlines to 2 and trim
        text = text.replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

@MainActor final class NoteStore: ObservableObject {
    @Published var draft: Draft
    @Published var busy = false
    @Published var message = L("草稿留在这台 Mac，点击保存才写入目标服务")
    @Published var isError = false
    @Published private(set) var savedPulseCount = 0
    @Published var connected = false
    @Published private(set) var target: NotionTarget
    @Published var service: NoteService
    @Published var appleNotesTarget: AppleNotesTarget
    @Published private(set) var obsidianDirectory: URL?
    @Published private(set) var titleDateFormat = Draft.titleDateFormat
    private(set) var currentTitleDatePrefix: String = ""
    private let targetDefaults: UserDefaults
    var showsTitle: Bool { service != .flomo && service != .cardToaster }
    var showsLink: Bool { service == .appleNotes || service == .obsidian || (service == .notion && target.linkProperty != nil) }
    var destinationName: String { L(service.displayName) }
    var acceptsLocalImages: Bool { service == .notion || service == .obsidian || service == .cardToaster }
    var canChangeTarget: Bool { !busy && !draft.awaitingConfirmation && draft.savedURL == nil }
    func setTarget(_ value: NotionTarget) throws { guard canChangeTarget else { throw NoteError(message: L("请先确认当前笔记的保存结果，再更换目标库。")) }
        target = value; value.persist(defaults: targetDefaults) }
    func setService(_ value: NoteService) throws { guard canChangeTarget else { throw NoteError(message: L("请先确认当前笔记的保存结果，再更换保存服务。")) }
        service = value
        value.persist(defaults: targetDefaults)
        switch value {
        case .notion: connected = !readToken().isEmpty
        case .appleNotes: connected = true
        case .flomo: connected = FlomoClient.endpoint(readFlomoURL()) != nil
        case .obsidian: connected = obsidianDirectory != nil
        case .cardToaster: connected = true }
        updateSaveStatusMessage() }
    func setObsidianDirectory(_ url: URL) throws { guard service == .obsidian, canChangeTarget else { throw NoteError(message: L("请先确认当前笔记的保存结果，再更换文件夹。")) }
        let directory = try ObsidianExport.directory(url, draftDirectory: disk.directory)
        targetDefaults.set(directory.path, forKey: ObsidianExport.preferenceKey)
        obsidianDirectory = directory
        connected = true }
    func setFlomoURL(_ input: String) throws { guard service == .flomo, canChangeTarget else { throw NoteError(message: L("请先确认当前笔记的保存结果，再更换地址。")) }
        guard let endpoint = FlomoClient.endpoint(input) else { throw NoteError(message: L("请粘贴 flomo 网页版提供的完整记录 API 地址。")) }
        try writeFlomoURL(endpoint.absoluteString)
        connected = true }
    func setAppleNotesTarget(_ value: AppleNotesTarget) throws { guard canChangeTarget else { throw NoteError(message: L("请先确认当前笔记的保存结果，再更换目标文件夹。")) }
        appleNotesTarget = value
        value.persist(defaults: targetDefaults) }
    func setTitleDateFormat(_ format: String) { guard !locked else { return }
        let pattern = format.isEmpty ? Draft.defaultDateFormat : format
        titleDateFormat = pattern
        UserDefaults.standard.set(pattern, forKey: Draft.titleDateFormatKey)
        if titleIncludesDate { let newPrefix = Draft.datePrefix(draft.created, pattern: pattern)
            let oldTitle = draft.title
            let suffix: String?
            if !currentTitleDatePrefix.isEmpty && oldTitle.hasPrefix(currentTitleDatePrefix) { let s = String(oldTitle.dropFirst(currentTitleDatePrefix.count))
                suffix = s
            } else if let s = Draft.extractTitleSuffix(from: oldTitle) { suffix = s
            } else if oldTitle.isEmpty { suffix = ""
            } else { suffix = nil }
            if let suffix { edit(\.title, newPrefix + suffix)
                currentTitleDatePrefix = newPrefix } } }
    private func updateSaveStatusMessage() { guard !locked else { return }
        setStatus(LF("草稿已留在这台 Mac · 尚未保存到 %@", destinationName), error: false) }
    func refreshTargetCapabilities() async { guard service == .notion, canChangeTarget else { return }
        let original = target
        let token = readToken()
        guard !token.isEmpty else { return }
        do { let refreshed = try await makeClient(token).targeting(original).destination()
            try Task.checkCancellation()
            guard canChangeTarget, target == original, refreshed.dataSource == original.dataSource, !refreshed.legacyMetadata, refreshed != target else { return }
            target = refreshed; refreshed.persist(defaults: targetDefaults)
        } catch {   } }
    var onMissingCredentials: (() -> Void)?
    @Published var pinned = true
    @Published var loadFailed = false
    @Published private(set) var titleIncludesDate = Draft.titleIncludesDate
    let disk: DraftDisk
    let readToken: () -> String
    let makeClient: (String) -> any NotionSaving
    let makeAppleNotesClient: () -> any AppleNotesSaving
    private let readFlomoURL: () -> String
    private let writeFlomoURL: (String) throws -> Void
    private let flomoClient: FlomoClient
    private let saveCardToToaster: @MainActor (String, [NSImage], CardStyle) async throws -> Void
    var lastSavedURL: String?
    let saveDelay: TimeInterval
    private var pendingWrite: DispatchWorkItem?
    var locked: Bool { busy || draft.awaitingConfirmation || draft.savedURL != nil || loadFailed }
    init(directory: URL? = nil, targetDefaults: UserDefaults = .standard, saveDelay: TimeInterval = 0, readToken: @escaping () -> String = Secret.read, makeClient: @escaping (String) -> any NotionSaving = { NotionClient(token: $0) }, makeAppleNotesClient: @escaping () -> any AppleNotesSaving = { AppleNotesClient() },
         readFlomoURL: @escaping () -> String = { Secret.readCredential(service: CredentialVault.Key.flomo) },
         writeFlomoURL: @escaping (String) throws -> Void = { try Secret.writeCredential($0, service: CredentialVault.Key.flomo) }, flomoClient: FlomoClient = FlomoClient(),
         saveCardToToaster: @escaping @MainActor (String, [NSImage], CardStyle) async throws -> Void = { text, images, style in
             _ = try await CardNoteStore.shared.createCard(text: text, images: images, style: style)
         }) { self.targetDefaults = targetDefaults
        self.target = NotionTarget.load(defaults: targetDefaults)
        self.service = NoteService.load(defaults: targetDefaults)
        self.appleNotesTarget = AppleNotesTarget.load(defaults: targetDefaults)
        self.obsidianDirectory = targetDefaults.string(forKey: ObsidianExport.preferenceKey).map { URL(fileURLWithPath: $0, isDirectory: true) }
        self.readToken = readToken
        self.saveDelay = saveDelay
        self.makeClient = makeClient
        self.makeAppleNotesClient = makeAppleNotesClient
        self.readFlomoURL = readFlomoURL
        self.writeFlomoURL = writeFlomoURL
        self.flomoClient = flomoClient
        self.saveCardToToaster = saveCardToToaster
        disk = DraftDisk(directory: directory ?? DengzaiData.current.directory(.drafts))
        do { draft = try disk.load() } catch { draft = Draft(); loadFailed = true; message = L("无法读取本地草稿，为保护原文已暂停编辑。请打开草稿文件夹检查。"); isError = true }
        if let pending=draft.pendingService { service=pending }
        if draft.awaitingConfirmation { message = L("上次保存结果尚未确认，原文仍保留。请点击确认保存结果。") }
        let expectedPrefix = Draft.datePrefix(draft.created, pattern: titleDateFormat)
        currentTitleDatePrefix = Draft.extractTitlePrefix(from: draft.title, expected: expectedPrefix) ?? expectedPrefix
        switch service {
        case .notion: connected = UserDefaults.standard.bool(forKey: "NotionConfigured")
        case .appleNotes: connected = true
        case .flomo: connected = FlomoClient.endpoint(readFlomoURL()) != nil
        case .obsidian: connected = obsidianDirectory != nil
        case .cardToaster: connected = true }
        if draft.savedURL != nil {
            finishSavedDraft()
        } else {
            updateSaveStatusMessage()
        }
        refreshDefaultDate() }
    func refreshDefaultDate(now: Date = Date()) { guard !locked, titleIncludesDate, draft.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, draft.link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !Calendar.current.isDate(draft.created, inSameDayAs: now) else { return }
        let untouchedPrefix = draft.title == currentTitleDatePrefix || draft.title == Draft.datePrefix(draft.created, pattern: titleDateFormat)
        guard draft.title.isEmpty || untouchedPrefix || Draft.extractTitleSuffix(from: draft.title) == "" else { return }
        draft.created = now
        let newPrefix = Draft.datePrefix(now, pattern: titleDateFormat)
        draft.title = newPrefix
        currentTitleDatePrefix = newPrefix
        pendingWrite?.cancel()
        pendingWrite = nil
        writeDraft() }
    func edit(_ keyPath: WritableKeyPath<Draft, String>, _ value: String) { guard !locked, draft[keyPath: keyPath] != value else { return }
        draft[keyPath: keyPath] = value
        guard saveDelay > 0 else { writeDraft(); return }
        pendingWrite?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.flush() } }
        pendingWrite = work
        DispatchQueue.main.asyncAfter(deadline: .now() + saveDelay, execute: work) }
    func setTitleIncludesDate(_ on: Bool) { guard !locked else { return }
        titleIncludesDate = on
        UserDefaults.standard.set(on, forKey: Draft.titleDateKey)
        let prefix = Draft.datePrefix(draft.created, pattern: titleDateFormat)
        let oldTitle = draft.title
        if on { let suffix: String
            if !currentTitleDatePrefix.isEmpty && oldTitle.hasPrefix(currentTitleDatePrefix) { let s = String(oldTitle.dropFirst(currentTitleDatePrefix.count))
                suffix = s
            } else if let s = Draft.extractTitleSuffix(from: oldTitle) { suffix = s
            } else { suffix = oldTitle }
            edit(\.title, prefix + suffix)
            currentTitleDatePrefix = prefix
        } else { let suffix: String?
            if !currentTitleDatePrefix.isEmpty && oldTitle.hasPrefix(currentTitleDatePrefix) { let s = String(oldTitle.dropFirst(currentTitleDatePrefix.count))
                suffix = s
            } else if let s = Draft.extractTitleSuffix(from: oldTitle) { suffix = s
            } else { suffix = nil }
            if let suffix { edit(\.title, suffix) }
            currentTitleDatePrefix = "" } }
    func flush() { guard let work = pendingWrite else { return }
        work.cancel()
        pendingWrite = nil
        writeDraft() }
    private func writeDraft() { do { try disk.save(draft)
            setStatus(LF("草稿已留在这台 Mac · 尚未保存到 %@", destinationName), error: false)
        } catch { setStatus(LF("本地草稿保存失败，请先复制正文备份：%@", error.localizedDescription), error: true) } }
    private func setStatus(_ text: String, error: Bool) { if message != text { message = text }
        if isError != error { isError = error } }
    func fail(_ error: Error) { message = error.localizedDescription; isError = true }
    func finishSavedDraft(destinationName: String? = nil) { let dest = destinationName ?? self.destinationName
        do { let next = Draft(datedTitle: titleIncludesDate, dateFormat: titleDateFormat)
            try disk.save(next)
            lastSavedURL = draft.savedURL
            draft = next
            currentTitleDatePrefix = titleIncludesDate ? next.title : ""
            do { try disk.purgeLocalCopies()
                message = LF("已保存到 %@ · 本地记录已清空", dest)
                isError = false
                savedPulseCount &+= 1
            } catch { fail(NoteError(message: LF("已保存到 %@，但部分本地图片未能清除：%@", dest, error.localizedDescription))) }
        } catch { fail(NoteError(message: LF("%@ 已保存，但本地草稿未能清空。原文保留，请再次点击完成保存。", dest))) } }
    func save() async { guard !busy, !loadFailed else { return }
        flush()
        if draft.savedURL != nil { finishSavedDraft(); return }
        if service == .appleNotes { await saveToAppleNotes()
            return }
        if service == .flomo { await saveToFlomo()
            return }
        if service == .obsidian { await saveToObsidian()
            return }
        if service == .cardToaster { await saveToCardToaster()
            return }
        let token = readToken()
        guard !token.isEmpty else { onMissingCredentials?(); return }
        busy = true; isError = false
        defer { busy = false }
        let pendingTarget = draft.awaitingConfirmation ? (draft.notionTarget ?? .legacy) : target
        let initialClient = makeClient(token).targeting(pendingTarget)
        do { let destination = draft.awaitingConfirmation ? pendingTarget : try await initialClient.destination()
            let client = initialClient.targeting(destination)
            if !draft.awaitingConfirmation && !destination.legacyMetadata { target = destination; destination.persist(defaults: targetDefaults) }
            _ = try Payload.properties(draft, target: destination)
            let blocks = NoteMarkup.parse(draft.body)
            for path in NoteMarkup.localImagePaths(blocks) { _ = try MediaFiles.imageURL(path, directory: disk.directory) }
            var children = try NoteMarkup.children(blocks, deferLocalImages: true)
            message = L("正在核对 Notion…")
            var page: NotionPage?
            if let id = draft.remotePageID, let url = draft.remotePageURL { page = NotionPage(id: id, url: url) } else { page = try await client.find(draft.id) }
            var sent = 0
            if let existing = page { sent = try await client.childCount(existing.id)
                guard sent <= children.count else { throw NoteError(message: L("Notion 中的内容已发生变化，请先打开 Notion 核对。原文已保留，未追加或清空。")) }
            } else { if draft.awaitingConfirmation { message = L("无法自动确认这篇笔记。请先打开目标库核对；确定未保存后，在连接设置中解除等待，避免重复写入。")
                    isError = true
                    return }
                let first = Payload.nextBatch(children, from: 0)
                try await client.uploadImages(in: first, of: &children, directory: disk.directory) { message = L("正在上传图片…") }
                let payload = try Payload.page(draft, children: Array(children[first]), target: destination)
                try disk.save(draft)
                let previousTarget = draft.notionTarget
                let previousService = draft.pendingService
                draft.notionTarget = destination
                draft.pendingService = .notion
                draft.awaitingConfirmation = true
                do { try disk.save(draft) } catch {
                    draft.awaitingConfirmation = false
                    draft.notionTarget = previousTarget
                    draft.pendingService = previousService
                    throw error
                }
                do { message = LF("正在保存到「%@」…", destination.name)
                    page = try await client.create(payload)
                    draft.remotePageID = page?.id
                    draft.remotePageURL = page?.url
                    try disk.save(draft)
                } catch { if let api = error as? APIError, api.definitelyRejected {
                        var reverted = draft
                        reverted.awaitingConfirmation = false
                        reverted.pendingService = nil
                        try disk.save(reverted)
                        draft = reverted
                    }
                    throw error }
                sent = first.count }
            guard let page else { return }
            while sent < children.count { let batch = Payload.nextBatch(children, from: sent)
                message = LF("正在写入后续内容（%d/%d）…", sent, children.count)
                try await client.uploadImages(in: batch, of: &children, directory: disk.directory) { message = L("正在上传图片…") }
                try await client.append(page.id, children: Payload.append(Array(children[batch])))
                sent = batch.upperBound }
            var completed = draft
            completed.savedURL = page.url
            try disk.save(completed)
            draft = completed
            finishSavedDraft()
        } catch { if draft.awaitingConfirmation && draft.savedURL == nil { message = L("保存结果待确认，原文已保留。请点击「确认保存结果」，会从中断处继续，不会重复写入。") + "\n" + error.localizedDescription
                isError = true
            } else { fail(error) } } }
    private func saveToAppleNotes() async { busy=true;isError=false
        defer { busy=false }
        if draft.awaitingConfirmation && draft.appleNoteID == nil && draft.appleImport == nil { fail(NoteError(message:L("上次创建结果待确认，请先在 Apple 备忘录核对，未自动重建。")));return }
        do { let blocks = NoteMarkup.parse(draft.body)
            let paths = NoteMarkup.localImagePaths(blocks)
            let client = makeAppleNotesClient()
            if !paths.isEmpty && !draft.awaitingConfirmation {
                fail(NoteError(message: L("Apple 备忘录不支持图片，请删除图片或切换为 Notion / Obsidian 保存。")))
                return
            }
            if draft.appleImport?.isMarkdown == true || (!draft.awaitingConfirmation && paths.isEmpty && client.supportsMarkdownImport) {
                try await saveAppleNotesMarkdown(client: client)
                return
            }
            if draft.appleImport != nil {
                fail(NoteError(message: L("上次旧版导入结果待确认，请先在 Apple 备忘录核对后再确认或重置草稿。")))
                return
            }
            if draft.appleNoteID == nil { draft.pendingService = .appleNotes
                draft.awaitingConfirmation=true
                do { try disk.save(draft) } catch { draft.awaitingConfirmation=false;draft.pendingService=nil;throw error }
                message=L("正在创建 Apple 备忘录…")
                let id=try await client.createNote(title:draft.title,body:draft.body,link:draft.link, folderID:appleNotesTarget.folderID.isEmpty ? nil : appleNotesTarget.folderID)
                draft.appleNoteID=id
                try disk.save(draft) }
            guard let id=draft.appleNoteID else { return }
            draft.savedURL="notes://note/\(id)"
            try disk.save(draft)
            finishSavedDraft(destinationName:L("Apple 备忘录"))
        } catch { fail(NoteError(message:LF("Apple 备忘录保存未完成：%@。请核对保存结果，草稿已保留；不会自动重建。", error.localizedDescription))) } }
    private func saveAppleNotesMarkdown(client: any AppleNotesSaving) async throws {
        var file: URL?
        if draft.appleImport == nil {
            let folderID = try await client.richTextDestination(folderID: appleNotesTarget.folderID.isEmpty ? nil : appleNotesTarget.folderID)
            let doc = AppleNotesClient.markdownDocument(title: draft.title, body: draft.body, link: draft.link)
            let startedAt = Date()
            let previousNoteIDs = try await client.markdownImportBaseline(since: startedAt)
            let checkpoint = AppleNotesImportCheckpoint(id: UUID(), startedAt: startedAt, folderID: folderID,
                                                        isMarkdown: true, expectedTitle: doc.expectedTitle,
                                                        previousNoteIDs: previousNoteIDs)
            let url = disk.appleNotesMarkdownImport
            try doc.data.write(to: url, options: .atomic)
            do {
                var pending = draft
                pending.appleImport = checkpoint
                pending.pendingService = .appleNotes
                pending.awaitingConfirmation = true
                try disk.save(pending)
                draft = pending
                file = url
            } catch {
                try? FileManager.default.removeItem(at: url)
                throw error
            }
        }
        guard let pending = draft.appleImport else { return }
        message = file == nil ? L("正在核对备忘录…") : L("如备忘录提示，请点「导入」。")
        let id = try await client.importMarkdown(file: file, checkpoint: pending)
        var saved = draft
        saved.appleNoteID = id
        saved.savedURL = "notes://note/\(id)"
        try disk.save(saved)
        draft = saved
        finishSavedDraft(destinationName: L("Apple 备忘录"))
    }

    func confirmAppleNotesSaved() { guard !busy,service == .appleNotes,draft.awaitingConfirmation else { return }
        draft.savedURL=draft.appleNoteID.map { "notes://note/"+$0 } ?? "notes://"
        do { try disk.save(draft);finishSavedDraft(destinationName:L("Apple 备忘录")) } catch { fail(error) } }
    private func saveToObsidian() async { let recovering = draft.awaitingConfirmation
        guard let destination = recovering ? draft.obsidianPendingDirectory : obsidianDirectory else { onMissingCredentials?()
            return }
        busy = true; isError = false
        defer { busy = false }
        let directory = disk.directory
        let note: URL
        do { if !recovering { var pending = draft
                pending.awaitingConfirmation = true
                pending.pendingService = .obsidian
                pending.obsidianPendingDirectory = destination
                try disk.save(pending)
                draft = pending }
            let snapshot = draft
            message = L("正在保存到 Obsidian…")
            note = try await Task.detached(priority: .userInitiated) { try ObsidianExport.write(snapshot, to: destination, from: directory) }.value
        } catch { if !recovering && draft.awaitingConfirmation { resetPendingDraft() }
            fail(NoteError(message: LF("Obsidian 保存未完成：%@ 草稿和原图已保留。", error.localizedDescription)))
            return }
        draft.savedURL = note.absoluteString
        do { try disk.save(draft); finishSavedDraft() } catch { fail(NoteError(message: L("Obsidian 已保存，但本地草稿未能清空。请再次点击完成保存。"))) } }
    private func saveToFlomo() async { guard !draft.awaitingConfirmation else { fail(NoteError(message: L("请先在 flomo 核对，再到「设置 → 创作」确认已保存或解除等待。原稿仍在，未重发。")))
            onMissingCredentials?()
            return }
        guard let endpoint = FlomoClient.endpoint(readFlomoURL()) else { onMissingCredentials?(); return }
        busy = true; isError = false
        defer { busy = false }
        do { let content = try FlomoClient.content(for: draft)
            var pending = draft
            pending.pendingService = .flomo
            pending.awaitingConfirmation = true
            try disk.save(pending)
            draft = pending
            message = L("正在保存到 flomo…")
            do { try await flomoClient.create(endpoint: endpoint, content: content) } catch FlomoError.rejected { resetPendingDraft()
                if !draft.awaitingConfirmation { fail(FlomoError.rejected) }
                return }
            completeFlomoSave()
        } catch { fail(error) } }
    func confirmFlomoSaved() { guard !busy, service == .flomo, draft.awaitingConfirmation else { return }
        completeFlomoSave() }
    private func completeFlomoSave() { draft.savedURL = FlomoClient.home.absoluteString
        do { try disk.save(draft); finishSavedDraft() } catch { fail(NoteError(message: L("flomo 已保存，但本地草稿未能清空。请再次点击完成保存；不会重发。"))) } }
    private func saveToCardToaster() async {
        busy = true; isError = false
        defer { busy = false }
        do {
            let blocks = NoteMarkup.parse(draft.body)
            let imagePaths = NoteMarkup.localImagePaths(blocks)
            if imagePaths.count > CardNoteStore.maxImagesPerCard {
                throw NoteError(message: LF("吐卡机每张卡片最多支持 %d 张图片，原稿已保留。", CardNoteStore.maxImagesPerCard))
            }
            var images: [NSImage] = []
            images.reserveCapacity(imagePaths.count)
            for path in imagePaths {
                let url = try MediaFiles.imageURL(path, directory: disk.directory)
                guard let image = NSImage(contentsOf: url) else {
                    throw NoteError(message: L("无法读取本地图片，原稿已保留。"))
                }
                images.append(image)
            }
            let plainText = NoteCardPlainText.stripMarkdown(draft.body)
            guard !plainText.isEmpty || !images.isEmpty else {
                throw NoteError(message: L("请先写点内容或添加图片再收好。"))
            }
            message = L("正在保存到吐卡机…")
            try await saveCardToToaster(plainText, images, CardStyle.lastSelected)
            finishSavedDraft(destinationName: L("吐卡机"))
        } catch {
            fail(error)
        }
    }
    func clearPendingAfterVerification() { guard !busy else { return }
        resetPendingDraft() }
    private func resetPendingDraft() { var next = draft
        next.awaitingConfirmation = false
        next.pendingService=nil
        next.obsidianPendingDirectory=nil
        next.appleNoteID=nil
        next.appleImport=nil
        next.notionTarget = nil
        next.remotePageID = nil
        next.remotePageURL = nil
        do { if draft.appleImport != nil { for item in [disk.appleNotesMarkdownImport, disk.legacyAppleNotesEnexImport, disk.legacyAppleNotesImport] where FileManager.default.fileExists(atPath: item.path) { try FileManager.default.removeItem(at: item) } }
            try disk.save(next); draft = next; message = L("已恢复草稿，请确认后重新保存。"); isError = false
        } catch { fail(error) } } }
