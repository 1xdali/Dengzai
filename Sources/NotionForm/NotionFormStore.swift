import AppKit
import Foundation
import SwiftUI
import UniformTypeIdentifiers

enum NotionFieldType: String, Codable, Equatable, Sendable {
    case title, richText = "rich_text", number, select, multiSelect = "multi_select", status, date, checkbox, url, email, phoneNumber = "phone_number", files

    var displayLabel: String {
        switch self {
        case .title: return L("标题")
        case .richText: return L("文本")
        case .number: return L("数字")
        case .select: return L("单选")
        case .multiSelect: return L("多选")
        case .status: return L("状态")
        case .date: return L("日期")
        case .checkbox: return L("复选框")
        case .url: return L("网址")
        case .email: return L("邮箱")
        case .phoneNumber: return L("电话")
        case .files: return L("文件/图片")
        }
    }

    var symbolName: String {
        switch self {
        case .title: return "pencil.line"
        case .richText: return "text.alignleft"
        case .number: return "number"
        case .select: return "chevron.down"
        case .multiSelect: return "tag"
        case .status: return "record.circle"
        case .date: return "calendar"
        case .checkbox: return "checkmark"
        case .url: return "link"
        case .email: return "envelope"
        case .phoneNumber: return "phone"
        case .files: return "photo"
        }
    }
}

struct NotionFieldOption: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let name: String
    let color: String
}

struct NotionFieldSchema: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let name: String
    let type: NotionFieldType
    var options: [NotionFieldOption] = []
}

struct NotionDatabaseSchema: Codable, Equatable, Sendable {
    let id: String
    let name: String
    let url: String?
    let fields: [NotionFieldSchema]
}

struct NotionFieldLayout: Codable, Equatable, Sendable {
    var order: [String] = []
    var hidden: Set<String> = []
}

struct NotionFileAttachment: Codable, Equatable, Identifiable, Sendable {
    enum Source: Codable, Equatable, Sendable {
        case localFile(path: String, mime: String)
        case externalURL(String)
    }

    let id: UUID
    let name: String
    let source: Source

    var isImage: Bool {
        switch source {
        case .localFile(let path, let mime):
            if mime.hasPrefix("image/") { return true }
            let ext = URL(fileURLWithPath: path).pathExtension.lowercased()
            return ["png", "jpg", "jpeg", "webp", "gif", "heic", "tiff"].contains(ext)
        case .externalURL(let raw):
            let lower = raw.lowercased()
            return [".png", ".jpg", ".jpeg", ".webp", ".gif"].contains { lower.contains($0) }
        }
    }
}

enum NotionFieldValue: Codable, Equatable, Sendable {
    case text(String)
    case number(String)
    case select(String?)
    case multiSelect([String])
    case date(Date?, includeTime: Bool)
    case checkbox(Bool)
    case files([NotionFileAttachment])

    var isEmpty: Bool {
        switch self {
        case .text(let s), .number(let s): return s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .select(let s): return s?.isEmpty ?? true
        case .multiSelect(let arr): return arr.isEmpty
        case .date(let d, _): return d == nil
        case .checkbox(let b): return !b
        case .files(let items): return items.isEmpty
        }
    }
}

struct NotionFormRecord: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    let databaseID: String
    let databaseName: String
    let title: String
    let summary: String
    let pageURL: String
    let createdAt: Date
    let values: [String: NotionFieldValue]
}

private struct NotionFormSubmission: Codable {
    let schema: NotionDatabaseSchema
    let values: [String: NotionFieldValue]
    var bodyMarkdown: String? = nil
}

private struct NotionFormArchive: Codable {
    var selectedDatabaseID: String?
    var cachedSchemas: [String: NotionDatabaseSchema] = [:]
    var fieldLayouts: [String: NotionFieldLayout] = [:]
    var records: [NotionFormRecord] = []
    var pendingSubmission: NotionFormSubmission?
}

enum NotionFormPayload {
    private static let dateOnlyFormatter: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = .autoupdatingCurrent; f.dateFormat = "yyyy-MM-dd"; return f
    }()
    private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withTimeZone]; return f
    }()

    static func parseSchema(from object: [String: Any], fallbackID: String = "", fallbackName: String = "") throws -> NotionDatabaseSchema {
        let rawID = (object["id"] as? String) ?? fallbackID
        let id = rawID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty else { throw NoteError(message: L("无法识别 Notion 数据源标识。")) }
        let titleRuns = object["title"] as? [[String: Any]] ?? []
        let parsedName = titleRuns.map { $0["plain_text"] as? String ?? (($0["text"] as? [String: Any])?["content"] as? String ?? "") }.joined()
        let name = parsedName.isEmpty ? (fallbackName.isEmpty ? L("未命名表格") : fallbackName) : parsedName
        let parentDB = (object["parent"] as? [String: Any])?["database_id"] as? String
        let url = object["url"] as? String ?? parentDB.map { "https://www.notion.so/" + $0.replacingOccurrences(of: "-", with: "") }
        guard let props = object["properties"] as? [String: [String: Any]] else {
            throw NoteError(message: L("无法读取该表格的字段定义。"))
        }
        var fields: [NotionFieldSchema] = []
        for (propName, prop) in props {
            guard !propName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            guard let rawType = prop["type"] as? String, let type = NotionFieldType(rawValue: rawType) else { continue }
            let propID = (prop["id"] as? String) ?? propName
            var options: [NotionFieldOption] = []
            if let container = prop[rawType] as? [String: Any], let rawOpts = container["options"] as? [[String: Any]] {
                options = rawOpts.compactMap { item in
                    guard let optName = item["name"] as? String, !optName.isEmpty else { return nil }
                    return NotionFieldOption(id: (item["id"] as? String) ?? optName, name: optName, color: (item["color"] as? String) ?? "default")
                }
            }
            fields.append(NotionFieldSchema(id: propID, name: propName, type: type, options: options))
        }
        fields.sort { a, b in
            if a.type == .title && b.type != .title { return true }
            if b.type == .title && a.type != .title { return false }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
        return NotionDatabaseSchema(id: id, name: name, url: url, fields: fields)
    }

    static func orderedFields(from fields: [NotionFieldSchema], layout: NotionFieldLayout?) -> [NotionFieldSchema] {
        guard let order = layout?.order, !order.isEmpty else { return fields }
        let indexMap = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: min)
        return fields.enumerated().sorted { lhs, rhs in
            let li = indexMap[lhs.element.name] ?? (order.count + lhs.offset)
            let ri = indexMap[rhs.element.name] ?? (order.count + rhs.offset)
            return li < ri
        }.map(\.element)
    }

    static func buildPageBody(
        schema: NotionDatabaseSchema,
        values: [String: NotionFieldValue],
        uploadedFileIDs: [UUID: String] = [:],
        children: [[String: Any]] = []
    ) throws -> Data {
        var properties: [String: Any] = [:]
        for field in schema.fields {
            guard let value = values[field.name] else { continue }
            let key = field.type.rawValue
            switch (field.type, value) {
            case (.title, .text(let text)), (.richText, .text(let text)):
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { properties[field.name] = [key: Payload.rich(trimmed)] }
            case (.url, .text(let text)), (.email, .text(let text)), (.phoneNumber, .text(let text)):
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { properties[field.name] = [key: trimmed] }
            case (.number, .number(let text)):
                let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: "")
                guard !cleaned.isEmpty else { continue }
                guard let number = Double(cleaned), number.isFinite else {
                    throw NoteError(message: LF("「%@」需要填写有效数字。", field.name))
                }
                properties[field.name] = [key: number]
            case (.select, .select(let choice)), (.status, .select(let choice)):
                if let choice, !choice.isEmpty { properties[field.name] = [key: ["name": choice]] }
            case (.multiSelect, .multiSelect(let list)):
                let valid = list.filter { !$0.isEmpty }
                if !valid.isEmpty { properties[field.name] = [key: valid.map { ["name": $0] }] }
            case (.date, .date(let date, let includeTime)):
                if let date {
                    let text = includeTime ? isoFormatter.string(from: date) : dateOnlyFormatter.string(from: date)
                    properties[field.name] = [key: ["start": text]]
                }
            case (.checkbox, .checkbox(let checked)):
                if checked { properties[field.name] = [key: true] }
            case (.files, .files(let attachments)):
                var fileEntries: [[String: Any]] = []
                for item in attachments {
                    let safeName = String(item.name.prefix(100))
                    switch item.source {
                    case .externalURL(let rawURL):
                        let trimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard let u = URL(string: trimmed), let scheme = u.scheme?.lowercased(), scheme == "http" || scheme == "https",
                              let host = u.host, !host.isEmpty else {
                            throw NoteError(message: LF("「%@」中的链接格式无效。", field.name))
                        }
                        fileEntries.append([
                            "type": "external",
                            "name": safeName.isEmpty ? trimmed : safeName,
                            "external": ["url": trimmed]
                        ])
                    case .localFile:
                        guard let uploadID = uploadedFileIDs[item.id] else {
                            throw NoteError(message: LF("「%@」中的文件尚未上传完成。", field.name))
                        }
                        fileEntries.append([
                            "type": "file_upload",
                            "name": safeName.isEmpty ? "attachment" : safeName,
                            "file_upload": ["id": uploadID]
                        ])
                    }
                }
                if !fileEntries.isEmpty {
                    properties[field.name] = ["files": fileEntries]
                }
            default:
                break
            }
        }
        guard !properties.isEmpty || !children.isEmpty else { throw NoteError(message: L("请至少填写一个字段再写入。")) }
        var payload: [String: Any] = [
            "parent": ["type": "data_source_id", "data_source_id": schema.id],
            "properties": properties
        ]
        if !children.isEmpty { payload["children"] = children }
        guard JSONSerialization.isValidJSONObject(payload) else {
            throw NoteError(message: L("无法序列化 Notion 写入内容。"))
        }
        return try JSONSerialization.data(withJSONObject: payload)
    }
}

@MainActor final class NotionFormStore: ObservableObject {
    static let shared = NotionFormStore()
    static let thumbnailPixels = 78

    @Published var hasToken = false
    @Published var targets: [NotionTargetChoice] = []
    @Published var schema: NotionDatabaseSchema?
    @Published private(set) var values: [String: NotionFieldValue] = [:]
    @Published private(set) var bodyMarkdown: String = ""
    @Published var records: [NotionFormRecord] = []
    @Published var fieldLayouts: [String: NotionFieldLayout] = [:]
    @Published var loadingTargets = false
    @Published var loadingSchema = false
    @Published var submitting = false
    @Published var statusMessage: String?
    @Published var errorMessage: String?
    @Published var lastCreatedURL: String?
    @Published private(set) var savedPulseCount = 0

    private let readToken: () -> String
    @Published private(set) var awaitingSubmissionConfirmation = false
    private var confirmedRecord: NotionFormRecord?
    private let makeClient: (String) -> NotionClient

    var canEditForm: Bool { !submitting && !awaitingSubmissionConfirmation && !archiveLoadFailed }
    var canSubmit: Bool { canEditForm && !loadingSchema }
    private var archiveLoadFailed = false
    private let archiveURL: URL
    let thumbnails = ThumbnailCache()
    private let stagingDirectory: URL
    let bodyDraftDirectory: URL
    var bodyMediaDirectory: URL { bodyDraftDirectory.appendingPathComponent("media", isDirectory: true) }
    private var archive = NotionFormArchive()
    private var statusDismissTask: Task<Void, Never>?

    func showStatus(_ text: String, url: String? = nil, autoDismissSeconds: Double = 3.5) {
        statusDismissTask?.cancel()
        lastCreatedURL = url
        statusMessage = text
        let nanos = UInt64(max(0.5, autoDismissSeconds) * 1_000_000_000)
        statusDismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: nanos)
            guard !Task.isCancelled else { return }
            self?.clearStatus()
        }
    }

    func clearStatus() {
        statusDismissTask?.cancel()
        statusDismissTask = nil
        statusMessage = nil
        lastCreatedURL = nil
    }

    init(directory: URL? = nil, readToken: @escaping () -> String = Secret.read,
         makeClient: @escaping (String) -> NotionClient = { NotionClient(token: $0) }) {
        self.readToken = readToken
        let base = directory ?? DengzaiData.current.root.appendingPathComponent("NotionForm", isDirectory: true)
        self.makeClient = makeClient
        self.archiveURL = base.appendingPathComponent("state.json")
        self.stagingDirectory = base.appendingPathComponent("Staging", isDirectory: true)
        self.bodyDraftDirectory = base.appendingPathComponent("BodyDraft", isDirectory: true)
        loadArchive()
        refreshTokenState()
    }

    var currentLayout: NotionFieldLayout {
        guard let id = schema?.id else { return NotionFieldLayout() }
        return fieldLayouts[id] ?? NotionFieldLayout()
    }

    var orderedFields: [NotionFieldSchema] {
        guard let schema else { return [] }
        return NotionFormPayload.orderedFields(from: schema.fields, layout: fieldLayouts[schema.id])
    }

    var visibleFields: [NotionFieldSchema] {
        let hidden = currentLayout.hidden
        return orderedFields.filter { !hidden.contains($0.name) }
    }

    var formFields: [NotionFieldSchema] {
        let visible = visibleFields
        let titleFields = visible.filter { $0.type == .title }
        let otherFields = visible.filter { $0.type != .title }
        return titleFields + otherFields
    }

    var explicitFilledFieldCount: Int {
        formFields.filter { !(values[$0.name]?.isEmpty ?? true) }.count
    }

    var filledFieldCount: Int {
        guard hasAnyInput else { return 0 }
        return formFields.filter { field in
            field.type == .checkbox || !(values[field.name]?.isEmpty ?? true)
        }.count
    }

    var hasAnyInput: Bool {
        explicitFilledFieldCount > 0 || bodyMarkdown.contains(where: { !$0.isWhitespace })
    }

    var hiddenFieldCount: Int {
        guard let schema else { return 0 }
        let names = Set(schema.fields.map(\.name))
        return currentLayout.hidden.intersection(names).count
    }

    func isFieldHidden(_ name: String) -> Bool {
        currentLayout.hidden.contains(name)
    }

    func toggleFieldVisibility(_ name: String) {
        guard canEditForm else { return }
        guard let schema, schema.fields.contains(where: { $0.name == name }) else { return }
        var layout = fieldLayouts[schema.id] ?? NotionFieldLayout(order: orderedFields.map(\.name), hidden: [])
        if layout.order.isEmpty { layout.order = orderedFields.map(\.name) }
        if layout.hidden.contains(name) {
            layout.hidden.remove(name)
        } else {
            layout.hidden.insert(name)
        }
        fieldLayouts[schema.id] = layout
        archive.fieldLayouts = fieldLayouts
        saveArchive()
    }

    func moveField(_ name: String, direction: Int) {
        guard canEditForm else { return }
        guard let schema else { return }
        var order = orderedFields.map(\.name)
        guard let index = order.firstIndex(of: name) else { return }
        let target = index + direction
        guard order.indices.contains(target) else { return }
        order.swapAt(index, target)
        var layout = fieldLayouts[schema.id] ?? NotionFieldLayout()
        layout.order = order
        fieldLayouts[schema.id] = layout
        archive.fieldLayouts = fieldLayouts
        saveArchive()
    }


    func resetFieldLayout() {
        guard canEditForm else { return }
        guard let schema else { return }
        fieldLayouts.removeValue(forKey: schema.id)
        archive.fieldLayouts = fieldLayouts
        saveArchive()
    }

    func refreshTokenState() {
        hasToken = !readToken().trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func client() throws -> NotionClient {
        let token = readToken().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else { throw NoteError(message: L("尚未连接 Notion，请先在「设置 → 创作」填写 Notion 密钥。")) }
        return makeClient(token)
    }

    func onAppear() {
        refreshTokenState()
        guard hasToken, canEditForm else { return }
        if targets.isEmpty {
            Task { await refreshTargets() }
        }
        if schema == nil, let savedID = archive.selectedDatabaseID {
            if let cached = archive.cachedSchemas[savedID] {
                applySchema(cached, preserveValues: true)
            }
            Task { await loadSchema(id: savedID) }
        }
    }

    func refreshTargets() async {
        refreshTokenState()
        guard hasToken, !loadingTargets, canEditForm else { return }
        loadingTargets = true
        errorMessage = nil
        defer { loadingTargets = false }
        do {
            let list = try await client().availableTargets()
            targets = list
            if schema == nil {
                if let saved = archive.selectedDatabaseID, list.contains(where: { $0.id == saved }) {
                    await loadSchema(id: saved)
                } else if let first = list.first {
                    await loadSchema(id: first.id, fallbackName: first.name)
                }
            }
        } catch {
            if canEditForm { errorMessage = error.localizedDescription }
        }
    }

    func selectDatabase(_ target: NotionTargetChoice) async {
        guard canEditForm, !loadingSchema else { return }
        if schema?.id != target.id, let cached = archive.cachedSchemas[target.id] {
            applySchema(cached, preserveValues: false)
            archive.selectedDatabaseID = target.id
            saveArchive()
        }
        await loadSchema(id: target.id, fallbackName: target.name)
    }

    func connectByInput(_ input: String) async {
        guard canEditForm, !loadingSchema else { return }
        errorMessage = nil
        clearStatus()
        loadingSchema = true
        defer { loadingSchema = false }
        do {
            let c = try client()
            let id = try NotionTarget.identifier(input)
            let dataSourceID: String
            do {
                let db = try await c.request("databases/" + id)
                if let sources = db["data_sources"] as? [[String: Any]], let first = sources.first?["id"] as? String {
                    dataSourceID = first
                } else {
                    dataSourceID = id
                }
            } catch let err as APIError where err.status == 404 {
                dataSourceID = id
            }
            let raw = try await c.request("data_sources/" + dataSourceID)
            let parsed = try NotionFormPayload.parseSchema(from: raw, fallbackID: dataSourceID)
            archive.selectedDatabaseID = parsed.id
            archive.cachedSchemas[parsed.id] = parsed
            if !targets.contains(where: { $0.id == parsed.id }) {
                targets.insert(NotionTargetChoice(id: parsed.id, name: parsed.name, url: parsed.url), at: 0)
            }
            applySchema(parsed, preserveValues: false)
            saveArchive()
            showStatus(LF("已切换至「%@」", parsed.name))
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func loadSchema(id: String, fallbackName: String = "") async {
        guard canEditForm, !loadingSchema else { return }
        loadingSchema = true
        errorMessage = nil
        defer { loadingSchema = false }
        do {
            let raw = try await client().request("data_sources/" + id)
            let parsed = try NotionFormPayload.parseSchema(from: raw, fallbackID: id, fallbackName: fallbackName)
            let sameDB = schema?.id == parsed.id
            archive.selectedDatabaseID = parsed.id
            archive.cachedSchemas[parsed.id] = parsed
            applySchema(parsed, preserveValues: sameDB)
            saveArchive()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func applySchema(_ newSchema: NotionDatabaseSchema, preserveValues: Bool) {
        if !preserveValues {
            cleanupStagedFiles()
            bodyMarkdown = ""
        }
        let old = preserveValues ? values : [:]
        schema = newSchema
        var next: [String: NotionFieldValue] = [:]
        for field in newSchema.fields {
            if let existing = old[field.name], Self.valueMatchesType(existing, type: field.type) {
                next[field.name] = existing
            } else {
                next[field.name] = defaultValue(for: field.type)
            }
        }
        values = next
    }

    private static func valueMatchesType(_ value: NotionFieldValue, type: NotionFieldType) -> Bool {
        switch (value, type) {
        case (.text, .title), (.text, .richText), (.text, .url), (.text, .email), (.text, .phoneNumber): return true
        case (.number, .number): return true
        case (.select, .select), (.select, .status): return true
        case (.multiSelect, .multiSelect): return true
        case (.date, .date): return true
        case (.checkbox, .checkbox): return true
        case (.files, .files): return true
        default: return false
        }
    }

    func defaultValue(for type: NotionFieldType) -> NotionFieldValue {
        switch type {
        case .title, .richText, .url, .email, .phoneNumber: return .text("")
        case .number: return .number("")
        case .select, .status: return .select(nil)
        case .multiSelect: return .multiSelect([])
        case .date: return .date(nil, includeTime: false)
        case .checkbox: return .checkbox(false)
        case .files: return .files([])
        }
    }

    func setValue(_ value: NotionFieldValue, for fieldName: String) {
        guard canEditForm, let field = schema?.fields.first(where: { $0.name == fieldName }),
              Self.valueMatchesType(value, type: field.type) else { return }
        values[fieldName] = value
    }

    func setBodyMarkdown(_ text: String) {
        guard canEditForm else { return }
        let constrained = ShortNotePolicy.constrain(text, current: bodyMarkdown, maximum: ShortNotePolicy.limit)
        guard constrained != bodyMarkdown else { return }
        bodyMarkdown = constrained
    }

    func clearForm() {
        guard canEditForm else { return }
        resetValues()
    }

    private func resetValues() {
        guard let schema else { return }
        cleanupStagedFiles()
        var next: [String: NotionFieldValue] = [:]
        for field in schema.fields { next[field.name] = defaultValue(for: field.type) }
        values = next
        bodyMarkdown = ""
        errorMessage = nil
        clearStatus()
    }

    func addLocalFile(url: URL, to fieldName: String) {
        guard canEditForm, schema?.fields.contains(where: { $0.name == fieldName && $0.type == .files }) == true else { return }
        errorMessage = nil
        do {
            let attrs = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            guard attrs.isRegularFile == true else {
                errorMessage = L("请选择有效的本地文件。")
                return
            }
            try MediaFiles.validateSize(attrs.fileSize ?? 0)
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        let mime = Self.mimeType(for: url)
        var list = currentFiles(for: fieldName)
        list.append(NotionFileAttachment(id: UUID(), name: url.lastPathComponent, source: .localFile(path: url.path, mime: mime)))
        values[fieldName] = .files(list)
    }

    func addExternalFileURL(_ raw: String, to fieldName: String) {
        guard canEditForm, schema?.fields.contains(where: { $0.name == fieldName && $0.type == .files }) == true else { return }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = url.host, !host.isEmpty else {
            errorMessage = L("请输入以 http:// 或 https:// 开头的有效图片或文件链接。")
            return
        }
        errorMessage = nil
        let label = url.lastPathComponent.isEmpty || url.lastPathComponent == "/" ? trimmed : url.lastPathComponent
        var list = currentFiles(for: fieldName)
        list.append(NotionFileAttachment(id: UUID(), name: label, source: .externalURL(trimmed)))
        values[fieldName] = .files(list)
    }

    func pasteAttachment(to fieldName: String) {
        guard canEditForm, schema?.fields.contains(where: { $0.name == fieldName && $0.type == .files }) == true else { return }
        let pb = NSPasteboard.general
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            for url in urls { addLocalFile(url: url, to: fieldName) }
            return
        }
        if let img = NSImage(pasteboard: pb),
           let tiff = img.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff),
           let png = rep.representation(using: .png, properties: [:]) {
            do {
                try FileManager.default.createDirectory(at: stagingDirectory, withIntermediateDirectories: true)
                let stamp = Int(Date().timeIntervalSince1970)
                let filename = "capture-\(stamp)-\(UUID().uuidString.prefix(4)).png"
                let dest = stagingDirectory.appendingPathComponent(filename)
                try png.write(to: dest, options: .atomic)
                addLocalFile(url: dest, to: fieldName)
                return
            } catch {
                errorMessage = error.localizedDescription
                return
            }
        }
        if let str = pb.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
           let u = URL(string: str), let scheme = u.scheme?.lowercased(), scheme == "http" || scheme == "https" {
            addExternalFileURL(str, to: fieldName)
            return
        }
        errorMessage = L("剪贴板里没有图片、文件或有效链接。")
    }

    func removeAttachment(_ id: UUID, from fieldName: String) {
        guard canEditForm, schema?.fields.contains(where: { $0.name == fieldName && $0.type == .files }) == true else { return }
        var list = currentFiles(for: fieldName)
        if let removed = list.first(where: { $0.id == id }),
           case .localFile(let path, _) = removed.source {
            thumbnails.remove(at: URL(fileURLWithPath: path), maxPixel: Self.thumbnailPixels)
            let stagingRoot = stagingDirectory.standardizedFileURL.path + "/"
            let fileURL = URL(fileURLWithPath: path).standardizedFileURL
            if fileURL.path.hasPrefix(stagingRoot) {
                try? FileManager.default.removeItem(at: fileURL)
            }
        }
        list.removeAll { $0.id == id }
        values[fieldName] = .files(list)
    }

    private func currentFiles(for fieldName: String) -> [NotionFileAttachment] {
        if case .files(let arr) = values[fieldName] { return arr }
        return []
    }

    private static func mimeType(for url: URL) -> String {
        if let type = UTType(filenameExtension: url.pathExtension), let mime = type.preferredMIMEType {
            return mime
        }
        return "application/octet-stream"
    }

    private func cleanupStagedFiles() {
        thumbnails.removeAll()
        try? FileManager.default.removeItem(at: stagingDirectory)
        try? FileManager.default.removeItem(at: bodyDraftDirectory)
    }

    func applyRecordTemplate(_ record: NotionFormRecord) {
        guard canEditForm else { return }
        guard let schema, schema.id == record.databaseID else { return }
        var next: [String: NotionFieldValue] = [:]
        for field in schema.fields {
            if let val = record.values[field.name], Self.valueMatchesType(val, type: field.type) {
                if case .files(let items) = val {
                    let externalOnly = items.filter { if case .externalURL = $0.source { return true }; return false }
                    next[field.name] = .files(externalOnly)
                } else {
                    next[field.name] = val
                }
            } else {
                next[field.name] = defaultValue(for: field.type)
            }
        }
        values = next
        showStatus(L("已套用该条记录，可直接修改后写入。"), autoDismissSeconds: 3.0)
        errorMessage = nil
    }

    @discardableResult
    func submit(bodyMarkdown explicitBody: String? = nil, draftDirectory explicitDirectory: URL? = nil) async -> Bool {
        guard let schema, canSubmit else { return false }
        let resolvedBody = explicitBody ?? bodyMarkdown
        let resolvedDirectory = explicitDirectory ?? bodyDraftDirectory
        let draft = NotionFormSubmission(schema: schema, values: values, bodyMarkdown: resolvedBody.isEmpty ? nil : resolvedBody)
        let submittedFields = orderedFields
        submitting = true
        errorMessage = nil
        clearStatus()
        defer { submitting = false }
        do {
            let c = try client()
            var uploadedIDs: [UUID: String] = [:]
            for field in schema.fields where field.type == .files {
                guard case .files(let items) = draft.values[field.name] else { continue }
                for item in items {
                    if case .localFile(let path, let mime) = item.source {
                        let fileURL = URL(fileURLWithPath: path)
                        let data = try await Task.detached(priority: .userInitiated) {
                            try MediaFiles.readBoundedFile(fileURL)
                        }.value
                        let uploadID = try await c.uploadFile(name: item.name, mime: mime, data: data)
                        uploadedIDs[item.id] = uploadID
                    }
                }
            }
            var children: [[String: Any]] = []
            let trimmedBody = resolvedBody.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedBody.isEmpty {
                let blocks = NoteMarkup.parse(resolvedBody)
                for path in NoteMarkup.localImagePaths(blocks) {
                    _ = try MediaFiles.imageURL(path, directory: resolvedDirectory)
                }
                children = try NoteMarkup.children(blocks, deferLocalImages: true)
            }
            let firstBatch = Payload.nextBatch(children, from: 0)
            if !children.isEmpty {
                try await c.uploadImages(in: firstBatch, of: &children, directory: resolvedDirectory)
            }
            let body = try NotionFormPayload.buildPageBody(
                schema: schema,
                values: draft.values,
                uploadedFileIDs: uploadedIDs,
                children: Array(children[firstBatch])
            )
            var pending = archive
            pending.pendingSubmission = draft
            try persistArchive(pending)
            archive = pending
            awaitingSubmissionConfirmation = true
            let page: NotionPage
            do {
                page = try await c.create(body)
            } catch let error as APIError where error.definitelyRejected {
                try resolveSubmission(keepDraft: true)
                throw error
            }
            var sent = firstBatch.count
            while sent < children.count {
                let batch = Payload.nextBatch(children, from: sent)
                try await c.uploadImages(in: batch, of: &children, directory: resolvedDirectory)
                try await c.append(page.id, children: Payload.append(Array(children[batch])))
                sent = batch.upperBound
            }
            let titleField = schema.fields.first(where: { $0.type == .title })
            let titleText: String = {
                if let name = titleField?.name, case .text(let s) = draft.values[name] {
                    let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !t.isEmpty { return t }
                }
                return L("无标题页面")
            }()
            let summaryParts: [String] = submittedFields.compactMap { field in
                guard field.type != .title, let val = draft.values[field.name], !val.isEmpty else { return nil }
                switch val {
                case .text(let s), .number(let s): return "\(field.name): \(s.trimmingCharacters(in: .whitespacesAndNewlines))"
                case .select(let s): return s.map { "\(field.name): \($0)" }
                case .multiSelect(let arr): return "\(field.name): \(arr.joined(separator: ", "))"
                case .date(let d, _): return d.map { "\(field.name): \($0.formatted(date: .numeric, time: .omitted))" }
                case .checkbox(let b): return b ? field.name : nil
                case .files(let arr): return LF("%@：附件 %d", field.name, arr.count)
                }
            }
            let storedValues = draft.values.mapValues { val -> NotionFieldValue in
                if case .files(let items) = val {
                    return .files(items.filter { if case .externalURL = $0.source { return true }; return false })
                }
                return val
            }
            let record = NotionFormRecord(
                id: UUID(),
                databaseID: schema.id,
                databaseName: schema.name,
                title: titleText,
                summary: summaryParts.prefix(4).joined(separator: " · "),
                pageURL: page.url,
                createdAt: Date(),
                values: storedValues
            )
            confirmedRecord = record
            try finishConfirmedSubmission()
            savedPulseCount &+= 1
            return true
        } catch {
            if awaitingSubmissionConfirmation {
                if confirmedRecord != nil {
                    errorMessage = L("Notion 已写入，本地记录未能保存。请重试本地收尾。")
                } else {
                    errorMessage = L("写入结果待确认。请先到 Notion 核对目标表格。")
                }
            } else {
                errorMessage = error.localizedDescription
            }
            return false
        }
    }

    var canFinishConfirmedSubmission: Bool { confirmedRecord != nil }

    func retryLocalCompletion() {
        guard !submitting else { return }
        do { try finishConfirmedSubmission() }
        catch { errorMessage = error.localizedDescription }
    }

    func resolvePendingSubmission(keepDraft: Bool) {
        guard !submitting, awaitingSubmissionConfirmation, confirmedRecord == nil else { return }
        do { try resolveSubmission(keepDraft: keepDraft) }
        catch { errorMessage = error.localizedDescription }
    }

    private func resolveSubmission(keepDraft: Bool) throws {
        var next = archive
        next.pendingSubmission = nil
        try persistArchive(next)
        archive = next
        awaitingSubmissionConfirmation = false
        errorMessage = nil
        if !keepDraft { resetValues() }
    }

    private func finishConfirmedSubmission() throws {
        guard let record = confirmedRecord else { return }
        var next = archive
        next.records = Array(([record] + records).prefix(80))
        next.pendingSubmission = nil
        try persistArchive(next)
        archive = next
        records = next.records
        confirmedRecord = nil
        awaitingSubmissionConfirmation = false
        resetValues()
        showStatus(LF("已写入「%@」", record.title), url: record.pageURL, autoDismissSeconds: 4.0)
    }

    private func loadArchive() {
        let decoded: NotionFormArchive
        do {
            let data = try Data(contentsOf: archiveURL)
            decoded = try JSONDecoder().decode(NotionFormArchive.self, from: data)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return
        } catch {
            archiveLoadFailed = true
            errorMessage = L("无法读取表格速记存档。请先恢复存档，再重新打开灯仔。")
            return
        }
        archive = decoded
        records = decoded.records
        fieldLayouts = decoded.fieldLayouts
        if let pending = decoded.pendingSubmission {
            schema = pending.schema
            values = pending.values
            bodyMarkdown = pending.bodyMarkdown ?? ""
            awaitingSubmissionConfirmation = true
        } else if let id = decoded.selectedDatabaseID, let cached = decoded.cachedSchemas[id] {
            applySchema(cached, preserveValues: false)
        }
    }

    private func saveArchive() {
        guard !archiveLoadFailed else { return }
        do { try persistArchive(archive) }
        catch { errorMessage = error.localizedDescription }
    }

    private func persistArchive(_ archive: NotionFormArchive) throws {
        try FileManager.default.createDirectory(at: archiveURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(archive).write(to: archiveURL, options: .atomic)
    }
}
