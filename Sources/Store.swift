import AppKit
import SwiftUI
import Security

enum Secret {
    private static var cached: String?
    static let service = "com.dali.learning-notes.notion"
    static func read() -> String {
        if let cached { return cached }
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "integration", kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return "" }
        let value = String(data: data, encoding: .utf8) ?? ""
        cached = value
        return value
    }
    static func write(_ value: String) throws {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "integration"]
        let update = [kSecValueData as String: Data(value.utf8)]
        let status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        if status == errSecItemNotFound {
            var item = query
            item[kSecValueData as String] = Data(value.utf8)
            item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw NoteError(message: "无法将密钥保存到 Mac 钥匙串。") }
        } else if status != errSecSuccess { throw NoteError(message: "无法更新 Mac 钥匙串中的密钥。") }
        cached = value
        UserDefaults.standard.set(true, forKey: "NotionConfigured")
    }
}

@MainActor final class NoteStore: ObservableObject {
    @Published var draft: Draft
    @Published var busy = false
    @Published var message = "草稿留在这台 Mac，点击保存才写入 Notion"
    @Published var isError = false
    @Published var connected = false
    @Published private(set) var target: NotionTarget
    private let targetDefaults: UserDefaults
    var showsLink: Bool { target.linkProperty != nil }
    var canChangeTarget: Bool { !busy && !draft.awaitingConfirmation && draft.savedURL == nil }
    func setTarget(_ value: NotionTarget) throws {
        guard canChangeTarget else { throw NoteError(message: "请先确认当前笔记的保存结果，再更换目标库。") }
        target = value; value.persist(defaults: targetDefaults)
    }
    /// Refresh cached capabilities on editor entry, without changing the selected destination.
    func refreshTargetCapabilities() async {
        guard canChangeTarget else { return }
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
    @Published var showSettings = false
    @Published var pinned = true
    @Published var loadFailed = false
    @Published private(set) var titleIncludesDate = Draft.titleIncludesDate
    let disk: DraftDisk
    let readToken: () -> String
    let makeClient: (String) -> any NotionSaving
    var lastSavedURL: String?
    /// 正文落盘合并间隔；0 = 每次编辑同步写（测试用）。退出、关窗、保存前都会 flush。
    let saveDelay: TimeInterval
    private var pendingWrite: DispatchWorkItem?
    var locked: Bool { busy || draft.awaitingConfirmation || draft.savedURL != nil || loadFailed }

    init(directory: URL? = nil, targetDefaults: UserDefaults = .standard, saveDelay: TimeInterval = 0, readToken: @escaping () -> String = Secret.read, makeClient: @escaping (String) -> any NotionSaving = { NotionClient(token: $0) }) {
        self.targetDefaults = targetDefaults
        self.target = NotionTarget.load(defaults: targetDefaults)
        self.readToken = readToken
        self.saveDelay = saveDelay
        self.makeClient = makeClient
        disk = DraftDisk(directory: directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("LearningNotes"))
        do { draft = try disk.load() }
        catch { draft = Draft(); loadFailed = true; message = "无法读取本地草稿，为保护原文已暂停编辑。请打开草稿文件夹检查。"; isError = true }
        if draft.awaitingConfirmation { message = "上次保存结果尚未确认，原文仍保留。请点击确认保存结果。" }
        connected = UserDefaults.standard.bool(forKey: "NotionConfigured")
        if draft.savedURL != nil { finishSavedDraft() }
        refreshDefaultDate()
    }
    /// 空白便签跨天后使用今天的日期；已有内容、自定义标题和待确认保存保持原样。
    func refreshDefaultDate(now: Date = Date()) {
        guard !locked, titleIncludesDate,
              draft.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              draft.link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              draft.title == Draft.datePrefix(draft.created),
              !Calendar.current.isDate(draft.created, inSameDayAs: now) else { return }
        draft.created = now
        draft.title = Draft.datePrefix(now)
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
        titleIncludesDate = on
        UserDefaults.standard.set(on, forKey: Draft.titleDateKey)
        let prefix = Draft.datePrefix(draft.created)
        if on, draft.title.isEmpty { edit(\.title, prefix) }
        if !on, draft.title == prefix { edit(\.title, "") }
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
            setStatus("草稿已留在这台 Mac · 尚未保存到 Notion", error: false)
        } catch {
            setStatus("本地草稿保存失败，请先复制正文备份：\(error.localizedDescription)", error: true)
        }
    }
    /// 状态没变就不发布，免得每次按键都让整个界面重算。
    private func setStatus(_ text: String, error: Bool) {
        if message != text { message = text }
        if isError != error { isError = error }
    }
    func fail(_ error: Error) { message = error.localizedDescription; isError = true }
    /// Notion 已确认收到：换新篇，并清掉本地草稿、历史与图片，本机不再留副本。
    func finishSavedDraft() {
        do {
            let next = Draft()
            try disk.save(next)
            lastSavedURL = draft.savedURL
            draft = next
            do {
                try disk.purgeLocalCopies()
                message = "已保存到 Notion · 本地记录已清空"
                isError = false
            } catch {
                fail(NoteError(message: "已保存到 Notion，但部分本地图片未能清除：\(error.localizedDescription)"))
            }
        } catch { fail(NoteError(message: "Notion 已保存，但本地草稿未能清空。原文保留，请再次点击完成保存。")) }
    }
    func save() async {
        guard !busy, !loadFailed else { return }
        flush()
        if draft.savedURL != nil { finishSavedDraft(); return }
        let token = readToken()
        guard !token.isEmpty else { showSettings = true; return }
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
            message = "正在核对 Notion…"
            var page: NotionPage?
            if let id = draft.remotePageID, let url = draft.remotePageURL { page = NotionPage(id: id, url: url) }
            else { page = try await client.find(draft.id) }
            var sent = 0
            if let existing = page {
                // 已建页：可能是上次中断，数一下已写入的块，从断点续写
                sent = try await client.childCount(existing.id)
                guard sent <= children.count else {
                    throw NoteError(message: "Notion 中的内容已发生变化，请先打开 Notion 核对。原文已保留，未追加或清空。")
                }
            } else {
                if draft.awaitingConfirmation {
                    message = "无法自动确认这篇笔记。请先打开目标库核对；确定未保存后，在连接设置中解除等待，避免重复写入。"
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
                    message = "正在保存到「\(destination.name)」…"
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
                message = "正在写入后续内容（\(sent)/\(children.count)）…"
                try await uploadImages(in: batch, of: &children, client: client)
                try await client.append(page.id, children: Payload.append(Array(children[batch])))
                sent = batch.upperBound
            }
            draft.savedURL = page.url
            try disk.save(draft)
            finishSavedDraft()
        } catch {
            if draft.awaitingConfirmation && draft.savedURL == nil {
                message = "保存结果待确认，原文已保留。请点击「确认保存结果」，会从中断处继续，不会重复写入。\n" + error.localizedDescription
                isError = true
            } else { fail(error) }
        }
    }
    /// 只上传即将发送那一批里的本地图片，续写时不重复上传已写入部分。
    private func uploadImages(in range: Range<Int>, of children: inout [[String: Any]], client: any NotionSaving) async throws {
        for index in range {
            guard let path = children[index][NoteMarkup.localImageKey] as? String else { continue }
            let url = try MediaFiles.imageURL(path, directory: disk.directory)
            message = "正在上传图片…"
            // File IO must not hold the main actor while the interface animates.
            let directory = disk.directory
            let data = try await Task.detached(priority: .userInitiated) {
                try MediaFiles.readImage(path, directory: directory)
            }.value
            guard let mime = MediaFiles.mimeTypes[url.pathExtension.lowercased()] else { throw NoteError(message: "不支持的图片格式，请重新粘贴图片。") }
            let id = try await client.uploadFile(name: url.lastPathComponent, mime: mime, data: data)
            children[index] = NoteMarkup.uploadedImage(id)
        }
    }
    func clearPendingAfterVerification() {
        guard !busy else { return }
        var next = draft
        next.awaitingConfirmation = false
        next.notionTarget = nil
        next.remotePageID = nil
        next.remotePageURL = nil
        do { try disk.save(next); draft = next; message = "已恢复草稿，请确认后重新保存。"; isError = false }
        catch { fail(error) }
    }
}
