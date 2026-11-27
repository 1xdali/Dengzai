import AppKit
import SwiftUI
import Security

enum Secret {
    private static var cached: String?
    static let service = "com.dali.learning-notes.notion"
    static func read() -> String {
        if let cached { return cached }
        let value = readCredential(service: service)
        if !value.isEmpty { cached = value }
        return value
    }
    static func readCredential(service: String) -> String {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "integration", kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }
    static func write(_ value: String) throws {
        try writeCredential(value, service: service)
        cached = value
        UserDefaults.standard.set(true, forKey: "NotionConfigured")
    }
    static func writeCredential(_ value: String, service: String) throws {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "integration"]
        let update = [kSecValueData as String: Data(value.utf8)]
        let status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        if status == errSecItemNotFound {
            var item = query
            item[kSecValueData as String] = Data(value.utf8)
            item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw NoteError(message: L("无法将密钥保存到 Mac 钥匙串。")) }
        } else if status != errSecSuccess { throw NoteError(message: L("无法更新 Mac 钥匙串中的密钥。")) }
    }
}

@MainActor final class NoteStore: ObservableObject {
    @Published var draft: Draft
    @Published var busy = false
    @Published var message = L("草稿留在这台 Mac，点击保存才写入目标服务")
    @Published var isError = false
    @Published var connected = false
    @Published private(set) var target: NotionTarget
    @Published var service: NoteService
    @Published var appleNotesTarget: AppleNotesTarget
    @Published private(set) var obsidianDirectory: URL?
    @Published private(set) var titleDateFormat = Draft.titleDateFormat
    private(set) var currentTitleDatePrefix: String = ""
    private let targetDefaults: UserDefaults
    var showsTitle: Bool { service != .flomo }
    var showsLink: Bool { service == .appleNotes || service == .obsidian || (service == .notion && target.linkProperty != nil) }
    var destinationName: String { L(service.displayName) }
    var acceptsLocalImages: Bool { service != .flomo }
    var canChangeTarget: Bool { !busy && !draft.awaitingConfirmation && draft.savedURL == nil }
    func setTarget(_ value: NotionTarget) throws {
        guard canChangeTarget else { throw NoteError(message: L("请先确认当前笔记的保存结果，再更换目标库。")) }
        target = value; value.persist(defaults: targetDefaults)
    }
    func setService(_ value: NoteService) throws {
        guard canChangeTarget else { throw NoteError(message: L("请先确认当前笔记的保存结果，再更换保存服务。")) }
        service = value
        value.persist(defaults: targetDefaults)
        switch value {
        case .notion: connected = !readToken().isEmpty
        case .appleNotes: connected = true
        case .flomo: connected = FlomoClient.endpoint(readFlomoURL()) != nil
        case .obsidian: connected = obsidianDirectory != nil
        }
        updateSaveStatusMessage()
    }
    func setObsidianDirectory(_ url: URL) throws {
        guard service == .obsidian, canChangeTarget else { throw NoteError(message: L("请先确认当前笔记的保存结果，再更换文件夹。")) }
        let directory = try ObsidianExport.directory(url, draftDirectory: disk.directory)
        targetDefaults.set(directory.path, forKey: ObsidianExport.preferenceKey)
        obsidianDirectory = directory
        connected = true
    }
    func setFlomoURL(_ input: String) throws {
        guard service == .flomo, canChangeTarget else { throw NoteError(message: L("请先确认当前笔记的保存结果，再更换地址。")) }
        guard let endpoint = FlomoClient.endpoint(input) else { throw NoteError(message: L("请粘贴 flomo 网页版提供的完整记录 API 地址。")) }
        try writeFlomoURL(endpoint.absoluteString)
        connected = true
    }
    func setAppleNotesTarget(_ value: AppleNotesTarget) throws {
        guard canChangeTarget else { throw NoteError(message: L("请先确认当前笔记的保存结果，再更换目标文件夹。")) }
        appleNotesTarget = value
        value.persist(defaults: targetDefaults)
    }
    func setTitleDateFormat(_ format: String) {
        guard !locked else { return }
        let pattern = format.isEmpty ? Draft.defaultDateFormat : format
        titleDateFormat = pattern
        UserDefaults.standard.set(pattern, forKey: Draft.titleDateFormatKey)
        if titleIncludesDate {
            let newPrefix = Draft.datePrefix(draft.created, pattern: pattern)
            let oldTitle = draft.title

            let suffix: String?
            if !currentTitleDatePrefix.isEmpty && oldTitle.hasPrefix(currentTitleDatePrefix) {
                let s = String(oldTitle.dropFirst(currentTitleDatePrefix.count))
                suffix = s
            } else if let s = Draft.extractTitleSuffix(from: oldTitle) {
                suffix = s
            } else if oldTitle.isEmpty {
                suffix = ""
            } else {
                suffix = nil // 用户手写的纯自定义无日期标题，保持不变
            }

            if let suffix {
                edit(\.title, newPrefix + suffix)
                currentTitleDatePrefix = newPrefix
            }
        }
    }
    private func updateSaveStatusMessage() {
        guard !locked else { return }
        setStatus(LF("草稿已留在这台 Mac · 尚未保存到 %@", destinationName), error: false)
    }
    /// Refresh cached capabilities on editor entry, without changing the selected destination.
    func refreshTargetCapabilities() async {
        guard service == .notion, canChangeTarget else { return }
        let original = target
        let token = readToken()
        guard !token.isEmpty else { return }
        do {
            let refreshed = try await makeClient(token).targeting(original).destination()
            try Task.checkCancellation()
            guard canChangeTarget, target == original, refreshed.dataSource == original.dataSource,
                  !refreshed.legacyMetadata, refreshed != target else { return }
            target = refreshed; refreshed.persist(defaults: targetDefaults)
        } catch { /* Keep the last verified schema when offline. */ }
    }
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
    var lastSavedURL: String?
    /// 正文落盘合并间隔；0 = 每次编辑同步写（测试用）。退出、关窗、保存前都会 flush。
    let saveDelay: TimeInterval
    private var pendingWrite: DispatchWorkItem?
    var locked: Bool { busy || draft.awaitingConfirmation || draft.savedURL != nil || loadFailed }

    init(directory: URL? = nil, targetDefaults: UserDefaults = .standard, saveDelay: TimeInterval = 0, readToken: @escaping () -> String = Secret.read, makeClient: @escaping (String) -> any NotionSaving = { NotionClient(token: $0) }, makeAppleNotesClient: @escaping () -> any AppleNotesSaving = { AppleNotesClient() },
         readFlomoURL: @escaping () -> String = { Secret.readCredential(service: "com.dali.learning-notes.flomo") },
         writeFlomoURL: @escaping (String) throws -> Void = { try Secret.writeCredential($0, service: "com.dali.learning-notes.flomo") }, flomoClient: FlomoClient = FlomoClient()) {
        self.targetDefaults = targetDefaults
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
        disk = DraftDisk(directory: directory ?? DengzaiData.current.directory(.drafts))
        do { draft = try disk.load() }
        catch { draft = Draft(); loadFailed = true; message = L("无法读取本地草稿，为保护原文已暂停编辑。请打开草稿文件夹检查。"); isError = true }
        if let pending=draft.pendingService { service=pending }
        if draft.awaitingConfirmation { message = L("上次保存结果尚未确认，原文仍保留。请点击确认保存结果。") }
        let expectedPrefix = Draft.datePrefix(draft.created, pattern: titleDateFormat)
        currentTitleDatePrefix = Draft.extractTitlePrefix(from: draft.title, expected: expectedPrefix) ?? expectedPrefix
        switch service {
        case .notion: connected = UserDefaults.standard.bool(forKey: "NotionConfigured")
        case .appleNotes: connected = true
        case .flomo: connected = FlomoClient.endpoint(readFlomoURL()) != nil
        case .obsidian: connected = obsidianDirectory != nil
        }
        if draft.savedURL != nil { finishSavedDraft() }
        updateSaveStatusMessage()
        refreshDefaultDate()
    }
    /// 空白便签跨天后使用今天的日期；已有内容、自定义标题和待确认保存保持原样。
    func refreshDefaultDate(now: Date = Date()) {
        guard !locked, titleIncludesDate,
              draft.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              draft.link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !Calendar.current.isDate(draft.created, inSameDayAs: now) else { return }
        let untouchedPrefix = draft.title == currentTitleDatePrefix
            || draft.title == Draft.datePrefix(draft.created, pattern: titleDateFormat)
        guard draft.title.isEmpty || untouchedPrefix || Draft.extractTitleSuffix(from: draft.title) == "" else { return }
        draft.created = now
        let newPrefix = Draft.datePrefix(now, pattern: titleDateFormat)
        draft.title = newPrefix
        currentTitleDatePrefix = newPrefix
        pendingWrite?.cancel()
        pendingWrite = nil
        writeDraft()
    }
    func edit(_ keyPath: WritableKeyPath<Draft, String>, _ value: String) {
        guard !locked, draft[keyPath: keyPath] != value else { return }
        draft[keyPath: keyPath] = value
        guard saveDelay > 0 else { writeDraft(); return }
        pendingWrite?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.flush() }
        }
        pendingWrite = work
        DispatchQueue.main.asyncAfter(deadline: .now() + saveDelay, execute: work)
    }
    /// 设置：新篇标题是否带日期。当前这篇若还没改过标题，也立即跟着变。
    func setTitleIncludesDate(_ on: Bool) {
        guard !locked else { return }
        titleIncludesDate = on
        UserDefaults.standard.set(on, forKey: Draft.titleDateKey)
        let prefix = Draft.datePrefix(draft.created, pattern: titleDateFormat)
        let oldTitle = draft.title
        if on {
            let suffix: String
            if !currentTitleDatePrefix.isEmpty && oldTitle.hasPrefix(currentTitleDatePrefix) {
                let s = String(oldTitle.dropFirst(currentTitleDatePrefix.count))
                suffix = s
            } else if let s = Draft.extractTitleSuffix(from: oldTitle) {
                suffix = s
            } else {
                suffix = oldTitle
            }
            edit(\.title, prefix + suffix)
            currentTitleDatePrefix = prefix
        } else {
            let suffix: String?
            if !currentTitleDatePrefix.isEmpty && oldTitle.hasPrefix(currentTitleDatePrefix) {
                let s = String(oldTitle.dropFirst(currentTitleDatePrefix.count))
                suffix = s
            } else if let s = Draft.extractTitleSuffix(from: oldTitle) {
                suffix = s
            } else {
                suffix = nil
            }
            if let suffix {
                edit(\.title, suffix)
            }
            currentTitleDatePrefix = ""
        }
    }
    /// 立即写出尚未落盘的编辑。
    func flush() {
        guard let work = pendingWrite else { return }
        work.cancel()
        pendingWrite = nil
        writeDraft()
    }
    private func writeDraft() {
        do {
            try disk.save(draft)
            setStatus(LF("草稿已留在这台 Mac · 尚未保存到 %@", destinationName), error: false)
        } catch {
            setStatus(LF("本地草稿保存失败，请先复制正文备份：%@", error.localizedDescription), error: true)
        }
    }
    /// 状态没变就不发布，免得每次按键都让整个界面重算。
    private func setStatus(_ text: String, error: Bool) {
        if message != text { message = text }
        if isError != error { isError = error }
    }
    func fail(_ error: Error) { message = error.localizedDescription; isError = true }
    /// 已确认收到：换新篇，并清掉本地草稿、历史与图片，本机不再留副本。
    func finishSavedDraft(destinationName: String? = nil) {
        let dest = destinationName ?? self.destinationName
        do {
            let next = Draft(datedTitle: titleIncludesDate, dateFormat: titleDateFormat)
            try disk.save(next)
            lastSavedURL = draft.savedURL
            draft = next
            currentTitleDatePrefix = titleIncludesDate ? next.title : ""
            do {
                try disk.purgeLocalCopies()
                message = LF("已保存到 %@ · 本地记录已清空", dest)
                isError = false
            } catch {
                fail(NoteError(message: LF("已保存到 %@，但部分本地图片未能清除：%@", dest, error.localizedDescription)))
            }
        } catch { fail(NoteError(message: LF("%@ 已保存，但本地草稿未能清空。原文保留，请再次点击完成保存。", dest))) }
    }
    func save() async {
        guard !busy, !loadFailed else { return }
        flush()
        if draft.savedURL != nil { finishSavedDraft(); return }
        if service == .appleNotes {
            await saveToAppleNotes()
            return
        }
        if service == .flomo {
            await saveToFlomo()
            return
        }
        if service == .obsidian {
            await saveToObsidian()
            return
        }
        let token = readToken()
        guard !token.isEmpty else { onMissingCredentials?(); return }
        busy = true; isError = false
        defer { busy = false }
        let pendingTarget = draft.awaitingConfirmation ? (draft.notionTarget ?? .legacy) : target
        let initialClient = makeClient(token).targeting(pendingTarget)
        do {
            let destination = draft.awaitingConfirmation ? pendingTarget : try await initialClient.destination()
            let client = initialClient.targeting(destination)
            if !draft.awaitingConfirmation && !destination.legacyMetadata { target = destination; destination.persist(defaults: targetDefaults) }
            _ = try Payload.properties(draft, target: destination)
            // Validate every local reference before any remote write, including
            // references that would otherwise occur in a later batch.
            let blocks = NoteMarkup.parse(draft.body)
            for path in NoteMarkup.localImagePaths(blocks) {
                _ = try MediaFiles.imageURL(path, directory: disk.directory)
            }
            var children = try NoteMarkup.children(blocks, deferLocalImages: true)
            message = L("正在核对 Notion…")
            var page: NotionPage?
            if let id = draft.remotePageID, let url = draft.remotePageURL { page = NotionPage(id: id, url: url) }
            else { page = try await client.find(draft.id) }
            var sent = 0
            if let existing = page {
                // 已建页：可能是上次中断，数一下已写入的块，从断点续写
                sent = try await client.childCount(existing.id)
                guard sent <= children.count else {
                    throw NoteError(message: L("Notion 中的内容已发生变化，请先打开 Notion 核对。原文已保留，未追加或清空。"))
                }
            } else {
                if draft.awaitingConfirmation {
                    message = L("无法自动确认这篇笔记。请先打开目标库核对；确定未保存后，在连接设置中解除等待，避免重复写入。")
                    isError = true
                    return
                }
                let first = Payload.nextBatch(children, from: 0)
                try await uploadImages(in: first, of: &children, client: client)
                let payload = try Payload.page(draft, children: Array(children[first]), target: destination)
                try disk.save(draft)
                draft.notionTarget = destination
                draft.awaitingConfirmation = true
                do { try disk.save(draft) } catch { draft.awaitingConfirmation = false; throw error }
                do {
                    message = LF("正在保存到「%@」…", destination.name)
                    page = try await client.create(payload)
                    draft.remotePageID = page?.id
                    draft.remotePageURL = page?.url
                    try disk.save(draft)
                } catch {
                    if let api = error as? APIError, api.definitelyRejected {
                        draft.awaitingConfirmation = false
                        try disk.save(draft)
                    }
                    throw error
                }
                sent = first.count
            }
            guard let page else { return }
            while sent < children.count {
                let batch = Payload.nextBatch(children, from: sent)
                message = LF("正在写入后续内容（%d/%d）…", sent, children.count)
                try await uploadImages(in: batch, of: &children, client: client)
                try await client.append(page.id, children: Payload.append(Array(children[batch])))
                sent = batch.upperBound
            }
            draft.savedURL = page.url
            try disk.save(draft)
            finishSavedDraft()
        } catch {
            if draft.awaitingConfirmation && draft.savedURL == nil {
                message = L("保存结果待确认，原文已保留。请点击「确认保存结果」，会从中断处继续，不会重复写入。") + "\n" + error.localizedDescription
                isError = true
            } else { fail(error) }
        }
    }
    /// 只上传即将发送那一批里的本地图片，续写时不重复上传已写入部分。
    private func uploadImages(in range: Range<Int>, of children: inout [[String: Any]], client: any NotionSaving) async throws {
        for index in range {
            guard let path = children[index][NoteMarkup.localImageKey] as? String else { continue }
            let url = try MediaFiles.imageURL(path, directory: disk.directory)
            message = L("正在上传图片…")
            // File IO must not hold the main actor while the interface animates.
            let directory = disk.directory
            let data = try await Task.detached(priority: .userInitiated) {
                try MediaFiles.readImage(path, directory: directory)
            }.value
            guard let mime = MediaFiles.mimeTypes[url.pathExtension.lowercased()] else { throw NoteError(message: L("不支持的图片格式，请重新粘贴图片。")) }
            let id = try await client.uploadFile(name: url.lastPathComponent, mime: mime, data: data)
            children[index] = NoteMarkup.uploadedImage(id)
        }
    }
    private func saveToAppleNotes() async {
        busy=true;isError=false
        defer { busy=false }
        if draft.awaitingConfirmation && draft.appleNoteID == nil && draft.appleImport == nil {
            fail(NoteError(message:L("上次创建结果待确认，请先在 Apple 备忘录核对，未自动重建。")));return
        }
        if draft.appleAttachmentPending == true {
            fail(NoteError(message:L("图片追加结果待确认，请核对 Apple 备忘录；未重复追加，草稿和图片已保留。")));return
        }
        do {
            let blocks = NoteMarkup.parse(draft.body)
            let paths = NoteMarkup.localImagePaths(blocks)
            let client = makeAppleNotesClient()
            if draft.appleImport != nil || (!draft.awaitingConfirmation && AppleNotesClient.needsInlineImport(blocks)) {
                try await saveAppleNotesRichText(client: client, imageCount: paths.count)
                return
            }
            let urls=try paths.map { try MediaFiles.imageURL($0,directory:disk.directory) }
            if draft.appleNoteID == nil {
                draft.pendingService = .appleNotes
                draft.awaitingConfirmation=true
                do { try disk.save(draft) } catch { draft.awaitingConfirmation=false;draft.pendingService=nil;throw error }
                message=L("正在创建 Apple 备忘录…")
                let id=try await client.createNote(title:draft.title,body:draft.body,link:draft.link,
                    folderID:appleNotesTarget.folderID.isEmpty ? nil : appleNotesTarget.folderID,imageURLs:[])
                draft.appleNoteID=id
                try disk.save(draft)
            }
            guard let id=draft.appleNoteID else { return }
            let count=draft.appleImagesSaved ?? 0
            guard count <= urls.count else { throw NoteError(message:L("附件检查点与草稿不一致，请手动核对。")) }
            for index in count..<urls.count {
                draft.appleAttachmentPending=true
                try disk.save(draft)
                message=LF("正在追加图片（%d/%d）…", index + 1, urls.count)
                try await client.appendImage(noteID:id,url:urls[index])
                draft.appleImagesSaved=index+1
                draft.appleAttachmentPending=false
                try disk.save(draft)
            }
            draft.savedURL="notes://note/\(id)"
            try disk.save(draft)
            finishSavedDraft(destinationName:L("Apple 备忘录"))
        } catch {
            fail(NoteError(message:LF("Apple 备忘录保存未完成：%@。请核对保存结果，草稿和原图已保留；不会自动重建或重复追加。", error.localizedDescription)))
        }
    }
    private func saveAppleNotesRichText(client: any AppleNotesSaving, imageCount: Int) async throws {
        var file: URL?
        if draft.appleImport == nil {
            let folderID = try await client.richTextDestination(folderID: appleNotesTarget.folderID.isEmpty ? nil : appleNotesTarget.folderID)
            let checkpoint = AppleNotesImportCheckpoint(id: UUID(), startedAt: Date(), folderID: folderID)
            let archive = try AppleNotesClient.enexArchive(title: draft.title, body: draft.body, link: draft.link,
                                                           marker: "Dengzai-\(checkpoint.id.uuidString)-", directory: disk.directory)
            // The archive must remain available if the system import sheet is
            // confirmed after our wait, or if the user returns after a restart.
            let url = disk.appleNotesImport
            try archive.write(to: url, options: .atomic)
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
        let id = try await client.importRichText(file: file, marker: "Dengzai-\(pending.id.uuidString)-",
                                                  imageCount: imageCount, since: pending.startedAt, folderID: pending.folderID)
        var saved = draft
        saved.appleNoteID = id
        saved.savedURL = "notes://note/\(id)"
        try disk.save(saved)
        draft = saved
        finishSavedDraft(destinationName: L("Apple 备忘录"))
    }
    func confirmAppleNotesSaved() {
        guard !busy,service == .appleNotes,draft.awaitingConfirmation else { return }
        // Explicit user verification permits completing a previously ambiguous write.
        draft.savedURL=draft.appleNoteID.map { "notes://note/"+$0 } ?? "notes://"
        do { try disk.save(draft);finishSavedDraft(destinationName:L("Apple 备忘录")) } catch { fail(error) }
    }
    private func saveToObsidian() async {
        let recovering = draft.awaitingConfirmation
        guard let destination = recovering ? draft.obsidianPendingDirectory : obsidianDirectory else {
            onMissingCredentials?()
            return
        }
        busy = true; isError = false
        defer { busy = false }
        let directory = disk.directory
        let note: URL
        do {
            if !recovering {
                var pending = draft
                pending.awaitingConfirmation = true
                pending.pendingService = .obsidian
                pending.obsidianPendingDirectory = destination
                try disk.save(pending)
                draft = pending
            }
            let snapshot = draft
            message = L("正在保存到 Obsidian…")
            note = try await Task.detached(priority: .userInitiated) {
                try ObsidianExport.write(snapshot, to: destination, from: directory)
            }.value
        } catch {
            if !recovering && draft.awaitingConfirmation { resetPendingDraft() }
            fail(NoteError(message: LF("Obsidian 保存未完成：%@ 草稿和原图已保留。", error.localizedDescription)))
            return
        }
        draft.savedURL = note.absoluteString
        do { try disk.save(draft); finishSavedDraft() }
        catch { fail(NoteError(message: L("Obsidian 已保存，但本地草稿未能清空。请再次点击完成保存。"))) }
    }

    private func saveToFlomo() async {
        guard !draft.awaitingConfirmation else {
            fail(NoteError(message: L("请先在 flomo 核对，再到「设置 → 创作」确认已保存或解除等待。原稿仍在，未重发。")))
            onMissingCredentials?()
            return
        }
        guard let endpoint = FlomoClient.endpoint(readFlomoURL()) else { onMissingCredentials?(); return }
        busy = true; isError = false
        defer { busy = false }
        do {
            let content = try FlomoClient.content(for: draft)
            var pending = draft
            pending.pendingService = .flomo
            pending.awaitingConfirmation = true
            try disk.save(pending)
            draft = pending
            message = L("正在保存到 flomo…")
            do { try await flomoClient.create(endpoint: endpoint, content: content) }
            catch FlomoError.rejected {
                resetPendingDraft()
                if !draft.awaitingConfirmation { fail(FlomoError.rejected) }
                return
            }
            completeFlomoSave()
        } catch { fail(error) }
    }
    func confirmFlomoSaved() {
        guard !busy, service == .flomo, draft.awaitingConfirmation else { return }
        completeFlomoSave()
    }
    private func completeFlomoSave() {
        draft.savedURL = FlomoClient.home.absoluteString
        do { try disk.save(draft); finishSavedDraft() }
        catch { fail(NoteError(message: L("flomo 已保存，但本地草稿未能清空。请再次点击完成保存；不会重发。"))) }
    }
    func clearPendingAfterVerification() {
        guard !busy else { return }
        resetPendingDraft()
    }
    private func resetPendingDraft() {
        var next = draft
        next.awaitingConfirmation = false
        next.pendingService=nil
        next.obsidianPendingDirectory=nil
        next.appleNoteID=nil
        next.appleImagesSaved=nil
        next.appleAttachmentPending=nil
        next.appleImport=nil
        next.notionTarget = nil
        next.remotePageID = nil
        next.remotePageURL = nil
        do {
            if draft.appleImport != nil {
                for item in [disk.appleNotesImport, disk.legacyAppleNotesImport] where FileManager.default.fileExists(atPath: item.path) {
                    try FileManager.default.removeItem(at: item)
                }
            }
            try disk.save(next); draft = next; message = L("已恢复草稿，请确认后重新保存。"); isError = false
        }
        catch { fail(error) }
    }
}
