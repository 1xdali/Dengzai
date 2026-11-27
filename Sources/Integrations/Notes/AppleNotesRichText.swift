import AppKit
import CryptoKit

extension AppleNotesClient {
    /// The existing attachment API is enough if all local images are at the end.
    static func needsInlineImport(_ blocks: [NoteBlock]) -> Bool {
        var sawLocalImage = false
        for block in blocks {
            if case .image(let path) = block {
                sawLocalImage = sawLocalImage || NoteMarkup.isLocalImage(path)
            } else if sawLocalImage {
                return true
            }
        }
        return false
    }

    /// Notes imports `.enex` with native inline attachments, native title, and native
    /// checklists. Unlike RTFD, it bypasses AppKit's HTML-to-RTF font baking.
    static func enexArchive(title: String, body: String, link: String, marker: String,
                            directory: URL, now: Date = Date()) throws -> Data {
        let explicitTitle = title.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        let firstText = NoteMarkup.normalizedLines(body).split(separator: "\n").lazy
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty && NoteMarkup.imagePath($0) == nil }
        let titleLine = explicitTitle.isEmpty ? (firstText.map { String($0.prefix(60)) } ?? L("无标题")) : explicitTitle

        var resources: [(filename: String, mime: String, base64: String)] = []
        let enmlBody = try renderENMLBody(body: body, link: link) { path in
            let data = try MediaFiles.readImage(path, directory: directory)
            let ext = (path as NSString).pathExtension.lowercased()
            let mime = MediaFiles.mimeTypes[ext] ?? "image/png"
            let hash = Insecure.MD5.hash(data: data).map { String(format: "%02x", $0) }.joined()
            let filename = "\(marker)\(resources.count).\(ext.isEmpty ? "png" : ext)"
            resources.append((filename: filename, mime: mime, base64: data.base64EncodedString()))
            return "<div><en-media type=\"\(escapeHTML(mime))\" hash=\"\(hash)\"/></div>"
        }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        let timestamp = formatter.string(from: now)

        let enNote = """
        <?xml version="1.0" encoding="UTF-8" standalone="no"?>
        <!DOCTYPE en-note SYSTEM "http://xml.evernote.com/pub/enml2.dtd">
        <en-note>\(enmlBody)</en-note>
        """
        let safeCDATA = enNote.replacingOccurrences(of: "]]>", with: "]]]]><![CDATA[>")

        let resourceXML = resources.map { resource in
            """
                <resource>
                  <data encoding="base64">\(resource.base64)</data>
                  <mime>\(escapeHTML(resource.mime))</mime>
                  <resource-attributes>
                    <file-name>\(escapeHTML(resource.filename))</file-name>
                  </resource-attributes>
                </resource>
            """
        }.joined(separator: "\n")

        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE en-export SYSTEM "http://xml.evernote.com/pub/evernote-export3.dtd">
        <en-export export-date="\(timestamp)" application="Dengzai" version="1.0">
          <note>
            <title>\(escapeHTML(titleLine))</title>
            <content><![CDATA[\(safeCDATA)]]></content>
            <created>\(timestamp)</created>
            <updated>\(timestamp)</updated>
        \(resourceXML)
          </note>
        </en-export>
        """
        return Data(xml.utf8)
    }

    private static func renderENMLBody(body: String, link: String, localImage: (String) throws -> String) throws -> String {
        // Notes strips style attributes on `<en-note>`, so apply the native body
        // font style directly on block elements inside `<en-note>`.
        let bodyStyle = "font-family: -apple-system; font-size: \(bodyFontSizePx)px"
        var xml = ""
        let trimmedLink = link.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedLink.isEmpty {
            xml += "<div style=\"\(bodyStyle)\"><a href=\"\(escapeHTML(trimmedLink))\">\(escapeHTML(trimmedLink))</a></div><div><br/></div>"
        }

        let lines = NoteMarkup.normalizedLines(body).components(separatedBy: "\n")
        var index = 0
        var activeList: String? = nil

        func closeList() {
            if let tag = activeList {
                xml += "</\(tag)><div><br/></div>"
                activeList = nil
            }
        }

        while index < lines.count {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                closeList()
                xml += "<div><br/></div>"
                index += 1
                continue
            }

            if trimmed.hasPrefix("```") {
                closeList()
                index += 1
                var codeLines: [String] = []
                while index < lines.count && !lines[index].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    codeLines.append(lines[index])
                    index += 1
                }
                if index < lines.count { index += 1 }

                xml += "<div><br/></div>"
                for codeLine in codeLines {
                    let escaped = escapeHTML(codeLine)
                        .replacingOccurrences(of: " ", with: "&#160;")
                        .replacingOccurrences(of: "\t", with: "&#160;&#160;&#160;&#160;")
                    xml += "<div style=\"\(bodyStyle)\"><span style=\"font-family: Courier\"><tt>\(escaped.isEmpty ? "<br/>" : escaped)</tt></span></div>"
                }
                xml += "<div><br/></div>"
                continue
            }

            if NoteMarkup.isDividerMarker(trimmed) {
                closeList()
                xml += "<hr/><div><br/></div>"
                index += 1
                continue
            }

            if let path = NoteMarkup.imagePath(trimmed) {
                closeList()
                if NoteMarkup.isLocalImage(path) { xml += try localImage(path) }
                index += 1
                continue
            }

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
                xml += "<h\(level)>\(formatInlineHTML(headingText))</h\(level)><div><br/></div>"
                index += 1
                continue
            }

            if trimmed.hasPrefix("> ") || trimmed == ">" {
                closeList()
                let quoteText = trimmed.hasPrefix("> ") ? String(trimmed.dropFirst(2)) : ""
                xml += "<div style=\"\(bodyStyle)\"><i><span style=\"color: #666666\">&gt; \(formatInlineHTML(quoteText))</span></i></div>"
                index += 1
                continue
            }

            if let todo = NoteMarkup.todoItem(trimmed) {
                closeList()
                let checked = todo.checked ? "true" : "false"
                let text = formatInlineHTML(todo.text)
                xml += "<div style=\"\(bodyStyle)\"><en-todo checked=\"\(checked)\"/>\(text)</div>"
                index += 1
                continue
            }

            if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                if activeList != "ul" { closeList(); activeList = "ul"; xml += "<ul style=\"\(bodyStyle)\">" }
                xml += "<li style=\"\(bodyStyle)\">\(formatInlineHTML(String(trimmed.dropFirst(2))))</li>"
                index += 1
                continue
            }

            if let dotIndex = trimmed.firstIndex(of: "."), dotIndex > trimmed.startIndex {
                let numPart = trimmed[trimmed.startIndex..<dotIndex]
                if numPart.allSatisfy(\.isNumber), trimmed[dotIndex...].hasPrefix(". ") {
                    if activeList != "ol" { closeList(); activeList = "ol"; xml += "<ol style=\"\(bodyStyle)\">" }
                    let itemText = String(trimmed[trimmed.index(dotIndex, offsetBy: 2)...])
                    xml += "<li style=\"\(bodyStyle)\">\(formatInlineHTML(itemText))</li>"
                    index += 1
                    continue
                }
            }

            closeList()
            xml += "<div style=\"\(bodyStyle)\">\(formatInlineHTML(line))</div>"
            index += 1
        }

        closeList()
        return xml.isEmpty ? "<div><br/></div>" : xml
    }

    func richTextDestination(folderID: String?) async throws -> String? {
        let chooseFolder = Self.chooseRichTextFolder(folderID)
        let response = try await Self.runAppleScript("""
        tell application id "com.apple.Notes"
            \(chooseFolder)
            set destinationID to id of destination
            set owner to container of destination
            repeat 20 times
                if class of owner is account then exit repeat
                set owner to container of owner
            end repeat
            if (id of owner) is not (id of default account) then return "different-account"
            return destinationID
        end tell
        """).trimmingCharacters(in: .whitespacesAndNewlines)
        if response == "different-account" {
            throw NoteError(message: L("请先在 Apple 备忘录的设置中把目标账户设为默认，再保存这篇带图片的笔记。"))
        }
        guard !response.isEmpty else { throw NoteError(message: L("未能确认 Apple 备忘录的目标文件夹。")) }
        return response
    }

    private static func chooseRichTextFolder(_ folderID: String?) -> String {
        folderID.map { "set destination to folder id \"\(escapeAppleScript($0))\"" }
            ?? "set destination to default folder of default account"
    }

    @MainActor func importRichText(file: URL?, marker: String, imageCount: Int, since: Date, folderID: String?) async throws -> String {
        let chooseFolder = Self.chooseRichTextFolder(folderID)
        // Validate before asking Notes to open the package. Import creates a new
        // folder; snapshot its predecessors so cleanup never touches old folders.
        let previous = try await Self.runAppleScript("""
        tell application id "com.apple.Notes"
            \(chooseFolder)
            set destinationID to id of destination
            set AppleScript's text item delimiters to linefeed
            return (id of every folder) as text
        end tell
        """)
        let previousIDs = previous.split(whereSeparator: \.isNewline).map { "\"\(Self.escapeAppleScript(String($0)))\"" }.joined(separator: ", ")
        if let file {
            guard let notes = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Notes") else {
                throw NoteError(message: L("找不到 Apple 备忘录。"))
            }
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            _ = try await NSWorkspace.shared.open([file], withApplicationAt: notes, configuration: configuration)
        }
        let seconds = max(10, Int(Date().timeIntervalSince(since)) + 10)
        let result = try await Self.runAppleScript("""
        on matchingImages(n, marker)
            tell application id "com.apple.Notes"
                set hitCount to 0
                set filenames to name of every attachment of n
                repeat with filename in filenames
                    if filename starts with marker then set hitCount to hitCount + 1
                end repeat
                return hitCount
            end tell
        end matchingImages
        with timeout of 15 seconds
            tell application id "com.apple.Notes"
                \(chooseFolder)
                set destinationID to id of destination
                set previousIDs to {\(previousIDs)}
                set cutoff to (current date) - \(seconds)
                repeat \(file == nil ? 1 : 34) times
                    set found to {}
                    repeat with f in folders
                        set folderID to id of f
                        if \(file == nil ? "true" : "folderID is not in previousIDs") then
                            set candidates to id of every note of folder id folderID whose creation date > cutoff
                            repeat with candidate in candidates
                                set n to note id (contents of candidate)
                                try
                                    set hitCount to my matchingImages(n, "\(Self.escapeAppleScript(marker))")
                                    if hitCount > 0 then set end of found to {id of n, folderID, hitCount}
                                end try
                            end repeat
                        end if
                    end repeat
                    if (count of found) > 1 then error "\(Self.escapeAppleScript(L("找到多份导入结果，请手动核对。")))"
                    if (count of found) = 1 then
                        set {noteID, importFolderID, hitCount} to item 1 of found
                        if hitCount = \(imageCount) then
                            if importFolderID is not destinationID then
                                move note id noteID to folder id destinationID
                                set relocated to {}
                                set destinationCandidates to id of every note of folder id destinationID whose creation date > cutoff
                                repeat with candidate in destinationCandidates
                                    set n to note id (contents of candidate)
                                    if my matchingImages(n, "\(Self.escapeAppleScript(marker))") = \(imageCount) then set end of relocated to id of n
                                end repeat
                                if (count of relocated) is not 1 then error "\(Self.escapeAppleScript(L("已导入，无法确认笔记是否已移到目标文件夹。")))"
                                set noteID to item 1 of relocated
                                if importFolderID is not in previousIDs then
                                    try
                                        if (count of notes of folder id importFolderID) = 0 then delete folder id importFolderID
                                    end try
                                end if
                            end if
                            return noteID
                        end if
                    end if
                    delay 0.6
                end repeat
                return ""
            end tell
        end timeout
        """, timeoutSeconds: file == nil ? 18 : 30).trimmingCharacters(in: .whitespacesAndNewlines)
        guard result.hasPrefix("x-coredata://") else {
            throw NoteError(message: L("尚未确认富文本导入。请再点「确认结果」核对，灯仔不会重复导入。"))
        }
        return result
    }
}
