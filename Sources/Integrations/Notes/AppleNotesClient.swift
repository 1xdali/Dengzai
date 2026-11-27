import AppKit
import Foundation

protocol AppleNotesSaving {
    func availableFolders() async throws -> [AppleNotesFolder]
    func richTextDestination(folderID: String?) async throws -> String?
    @MainActor func importRichText(file: URL?, marker: String, imageCount: Int, since: Date, folderID: String?) async throws -> String
    func appendImage(noteID:String, url:URL) async throws
    func createNote(title: String, body: String, link: String, folderID: String?, imageURLs: [URL]) async throws -> String
}

extension AppleNotesSaving {
    func richTextDestination(folderID: String?) async throws -> String? { folderID }

    @MainActor func importRichText(file: URL?, marker: String, imageCount: Int, since: Date, folderID: String?) async throws -> String {
        throw NoteError(message: L("此备忘录客户端不支持富文本导入。"))
    }

    func appendImage(noteID:String,url:URL) async throws {
        throw NoteError(message: L("此备忘录客户端不支持附件追加。原图已保留。"))
    }
}

struct AppleNotesClient: AppleNotesSaving {
    func availableFolders() async throws -> [AppleNotesFolder] {
        let script = """
        with timeout of 10 seconds
            tell application id "com.apple.Notes"
                set folderLines to {}
                repeat with f in folders
                    set fId to ""
                    set fName to ""
                    set accName to ""
                    try
                        set fId to id of f
                    end try
                    try
                        set fName to name of f
                    end try
                    try
                        -- 子文件夹的 container 是上级文件夹，向上找到所属账户（iCloud / 我的 Mac 等）
                        set c to container of f
                        repeat 20 times
                            if class of c is account then exit repeat
                            set c to container of c
                        end repeat
                        set accName to name of c
                    end try
                    if fId is not "" and fName is not "" then
                        set end of folderLines to (fId & "\t" & fName & "\t" & accName)
                    end if
                end repeat
                set AppleScript's text item delimiters to linefeed
                return folderLines as text
            end tell
        end timeout
        """
        let output = try await Self.runAppleScript(script, timeoutSeconds: 12)
        var results: [AppleNotesFolder] = []
        for line in output.components(separatedBy: .newlines) {
            let parts = line.components(separatedBy: "\t")
            guard parts.count >= 2 else { continue }
            let id = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
            let name = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
            let account = parts.count > 2 ? parts[2].trimmingCharacters(in: .whitespacesAndNewlines) : ""
            if !id.isEmpty && !name.isEmpty {
                results.append(AppleNotesFolder(id: id, name: name, account: account))
            }
        }
        return results
    }

    /// Notes' AppleScript HTML importer defaults unstyled HTML to a smaller size
    /// (~13 pt) and bakes an explicit font-size override into each paragraph.
    /// Declaring 15 px with `-apple-system` matches macOS Notes' native Body size
    /// so Notes strips the override and keeps paragraphs in native Body style.
    static let bodyFontSizePx = 15

    static func wrapHTMLDocument(_ content: String) -> String {
        "<html><body style=\"font-family: -apple-system; font-size: \(bodyFontSizePx)px\">\(content)</body></html>"
    }

    func createNote(title: String, body: String, link: String, folderID: String?, imageURLs: [URL]) async throws -> String {
        guard imageURLs.isEmpty else { throw NoteError(message: L("图片必须在笔记创建检查点保存后逐张追加。")) }
        let html = Self.wrapHTMLDocument(Self.renderHTML(title: title, body: body, link: link))
        let escapedHTML = Self.escapeAppleScript(html)

        var folderPreparation = ""
        var creationSnippet = ""
        if let folderID = folderID, !folderID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let escapedFolderID = Self.escapeAppleScript(folderID)
            folderPreparation = """
            set targetFolder to missing value
            try
                set targetFolder to folder id "\(escapedFolderID)"
            end try
            """
            creationSnippet = """
            if targetFolder is not missing value then
                set newNote to make new note at targetFolder with properties {body: "\(escapedHTML)"}
            else
                error "目标文件夹已不存在，请重新选择文件夹。" number -1728
            end if
            """
        } else {
            creationSnippet = "set newNote to make new note with properties {body: \"\(escapedHTML)\"}"
        }

        let script = """
        with timeout of 15 seconds
            tell application id "com.apple.Notes"
                \(folderPreparation)
                \(creationSnippet)
                set noteId to id of newNote
                return noteId
            end tell
        end timeout
        """

        let output = try await Self.runAppleScript(script, timeoutSeconds: 18)
        let noteID = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !noteID.isEmpty else {
            throw NoteError(message: L("未收到 Apple 备忘录的创建确认。"))
        }
        return noteID
    }

    func appendImage(noteID:String,url:URL) async throws {
        let script="""
        with timeout of 15 seconds
            tell application id "com.apple.Notes"
                set targetNote to note id "\(Self.escapeAppleScript(noteID))"
                tell targetNote to make new attachment with data (POSIX file "\(Self.escapeAppleScript(url.path))")
                return "attached"
            end tell
        end timeout
        """
        let result=try await Self.runAppleScript(script,timeoutSeconds:18)
        guard result.trimmingCharacters(in:.whitespacesAndNewlines)=="attached" else {
            throw NoteError(message: L("未收到图片追加确认，原图已保留。"))
        }
    }

    static func escapeAppleScript(_ string: String) -> String {
        string
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\r", with: "\\r")
            .replacingOccurrences(of: "\n", with: "\\n")
    }

    static func escapeHTML(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    static func formatInlineHTML(_ text: String) -> String {
        let tokens = NoteMarkup.inlineRich(text)
        var result = ""
        for token in tokens {
            guard let content = (token["text"] as? [String: Any])?["content"] as? String ?? token["plain_text"] as? String else { continue }
            var snippet = escapeHTML(content)
            if let annotations = token["annotations"] as? [String: Any] {
                if (annotations["code"] as? Bool) == true {
                    snippet = "<font face=\"Courier\"><tt>\(snippet)</tt></font>"
                }
                if (annotations["bold"] as? Bool) == true { snippet = "<b>\(snippet)</b>" }
                if (annotations["italic"] as? Bool) == true { snippet = "<i>\(snippet)</i>" }
                if (annotations["strikethrough"] as? Bool) == true { snippet = "<s>\(snippet)</s>" }
            }
            let href = ((token["text"] as? [String: Any])?["link"] as? [String: Any])?["url"] as? String ?? token["href"] as? String
            if let href, !href.isEmpty {
                snippet = "<a href=\"\(escapeHTML(href))\">\(snippet)</a>"
            }
            result += snippet
        }
        return result
    }

    static func renderHTML(title: String, body: String, link: String, localImage: (String) -> String = { _ in "" }) -> String {
        var html = ""
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedTitle.isEmpty {
            html += "<h1>\(escapeHTML(trimmedTitle))</h1><div><br></div>"
        }
        let trimmedLink = link.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedLink.isEmpty {
            html += "<div><a href=\"\(escapeHTML(trimmedLink))\">\(escapeHTML(trimmedLink))</a></div><div><br></div>"
        }

        let lines = NoteMarkup.normalizedLines(body).components(separatedBy: "\n")
        var index = 0
        var activeList: String? = nil // "ul" or "ol"

        func closeList() {
            if let tag = activeList {
                html += "</\(tag)><div><br></div>"
                activeList = nil
            }
        }

        while index < lines.count {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            // 空行：在 Apple 备忘录中需要显式占位行以保持段落间距
            if trimmed.isEmpty {
                closeList()
                html += "<div><br></div>"
                index += 1
                continue
            }

            // 代码块：```
            if trimmed.hasPrefix("```") {
                closeList()
                index += 1
                var codeLines: [String] = []
                while index < lines.count && !lines[index].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    codeLines.append(lines[index])
                    index += 1
                }
                if index < lines.count { index += 1 }

                html += "<div><br></div>"
                for codeLine in codeLines {
                    let escaped = escapeHTML(codeLine)
                        .replacingOccurrences(of: " ", with: "&nbsp;")
                        .replacingOccurrences(of: "\t", with: "&nbsp;&nbsp;&nbsp;&nbsp;")
                    html += "<div><font face=\"Courier\"><tt>\(escaped.isEmpty ? "<br>" : escaped)</tt></font></div>"
                }
                html += "<div><br></div>"
                continue
            }

            // 分割线：--- 或 *** 或 ___
            if NoteMarkup.isDividerMarker(trimmed) {
                closeList()
                html += "<hr><div><br></div>"
                index += 1
                continue
            }

            if let path = NoteMarkup.imagePath(trimmed) {
                closeList()
                if NoteMarkup.isLocalImage(path) { html += localImage(path) }
                index += 1
                continue
            }

            // 标题：#、##、###
            if trimmed.hasPrefix("# ") || trimmed.hasPrefix("## ") || trimmed.hasPrefix("### ") {
                closeList()
                let level: Int
                let headingText: String
                if trimmed.hasPrefix("### ") {
                    level = 3; headingText = String(trimmed.dropFirst(4))
                } else if trimmed.hasPrefix("## ") {
                    level = 2; headingText = String(trimmed.dropFirst(3))
                } else {
                    level = 1; headingText = String(trimmed.dropFirst(2))
                }
                html += "<h\(level)>\(formatInlineHTML(headingText))</h\(level)><div><br></div>"
                index += 1
                continue
            }

            // 引用块：> 文本
            if trimmed.hasPrefix("> ") || trimmed == ">" {
                closeList()
                let quoteText = trimmed.hasPrefix("> ") ? String(trimmed.dropFirst(2)) : ""
                html += "<div><i><font color=\"#666666\">&gt; \(formatInlineHTML(quoteText))</font></i></div>"
                index += 1
                continue
            }

            // 任务清单：- [ ] 或 - [x]
            if let todo = NoteMarkup.todoItem(trimmed) {
                if activeList != "ul" { closeList(); activeList = "ul"; html += "<ul>" }
                html += todo.checked ? "<li>☑ <s>\(formatInlineHTML(todo.text))</s></li>" : "<li>☐ \(formatInlineHTML(todo.text))</li>"
                index += 1
                continue
            }

            // 无序列表：- 或 *
            if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                if activeList != "ul" { closeList(); activeList = "ul"; html += "<ul>" }
                let itemText = String(trimmed.dropFirst(2))
                html += "<li>\(formatInlineHTML(itemText))</li>"
                index += 1
                continue
            }

            // 有序列表：1. 2. 3.
            if let dotIndex = trimmed.firstIndex(of: "."), dotIndex > trimmed.startIndex {
                let numPart = trimmed[trimmed.startIndex..<dotIndex]
                if numPart.allSatisfy(\.isNumber), trimmed[dotIndex...].hasPrefix(". ") {
                    if activeList != "ol" { closeList(); activeList = "ol"; html += "<ol>" }
                    let itemText = String(trimmed[trimmed.index(dotIndex, offsetBy: 2)...])
                    html += "<li>\(formatInlineHTML(itemText))</li>"
                    index += 1
                    continue
                }
            }

            // 普通段落
            closeList()
            html += "<div>\(formatInlineHTML(line))</div>"
            index += 1
        }

        closeList()
        return html.isEmpty ? "<div><br></div>" : html
    }

    static func runAppleScript(_ script: String, timeoutSeconds: Double = 15) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                let inputPipe = Pipe()
                let outputPipe = Pipe()
                let errorPipe = Pipe()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                process.standardInput = inputPipe
                process.standardOutput = outputPipe
                process.standardError = errorPipe

                do {
                    try process.run()
                    inputPipe.fileHandleForWriting.write(Data(script.utf8))
                    try? inputPipe.fileHandleForWriting.close()

                    let deadline = DispatchWorkItem {
                        if process.isRunning { process.terminate() }
                    }
                    DispatchQueue.global().asyncAfter(deadline: .now() + timeoutSeconds, execute: deadline)

                    let outputData = outputPipe.fileHandleForReading.readDataToEndOfFile()
                    let errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()
                    process.waitUntilExit()
                    deadline.cancel()

                    if process.terminationStatus == 0 {
                        let text = String(data: outputData, encoding: .utf8) ?? ""
                        continuation.resume(returning: text)
                    } else {
                        let errMessage = String(data: errorData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                        let failureMessage: String
                        if errMessage.contains("没有权限") || errMessage.contains("Not authorized") || errMessage.contains("-1743") {
                            failureMessage = L("未获得 Apple 备忘录控制权限。请在「系统设置 → 隐私与安全性 → 自动化」中允许灯仔控制备忘录。")
                        } else if errMessage.contains("目标文件夹已不存在") || errMessage.contains("-1728") || errMessage.contains("-1719") {
                            failureMessage = L("找不到所选的备忘录文件夹或账户（可能已删除、改名，或该账户已停用）。请在设置 → 创作中刷新并重新选择文件夹。草稿已保留。")
                        } else if errMessage.contains("-600") {
                            failureMessage = L("Apple 备忘录未运行或无响应，请先打开备忘录再试。")
                        } else if !errMessage.isEmpty {
                            failureMessage = LF("Apple 备忘录操作失败：%@", errMessage)
                        } else {
                            failureMessage = L("Apple 备忘录响应超时或失败。")
                        }
                        continuation.resume(throwing: NoteError(message: failureMessage))
                    }
                } catch {
                    continuation.resume(throwing: NoteError(message: LF("无法启动 AppleScript 执行器：%@", error.localizedDescription)))
                }
            }
        }
    }

    static func openNotesApp() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Notes") {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
        }
    }
}
