import AppKit
extension AppleNotesClient {
    func richTextDestination(folderID: String?) async throws -> String? { let chooseFolder = Self.chooseRichTextFolder(folderID)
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
        if response == "different-account" { throw NoteError(message: L("请先在 Apple 备忘录的设置中把目标账户设为默认，再导入这篇笔记。")) }
        guard !response.isEmpty else { throw NoteError(message: L("未能确认 Apple 备忘录的目标文件夹。")) }
        return response }
    private static func chooseRichTextFolder(_ folderID: String?) -> String { folderID.map { "set destination to folder id \"\(escapeAppleScript($0))\"" } ?? "set destination to default folder of default account" }

    static func markdownDocument(title: String, body: String, link: String) -> (expectedTitle: String, data: Data) {
        let explicitTitle = title.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        let normalizedBody = NoteMarkup.normalizedLines(body)
        let firstText = normalizedBody.split(separator: "\n").lazy
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty && NoteMarkup.imagePath($0) == nil }
            .map { line -> String in
                var s = line
                while s.hasPrefix("#") || s.hasPrefix(">") || s.hasPrefix(" ") { s.removeFirst() }
                return s.trimmingCharacters(in: .whitespaces)
            }
        let titleLine = explicitTitle.isEmpty ? ((firstText?.isEmpty == false ? firstText! : L("无标题"))) : explicitTitle
        var sections: [String] = ["# \(titleLine)"]
        let trimmedLink = link.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedLink.isEmpty {
            sections.append("[\(trimmedLink)](\(trimmedLink))")
        }
        let formattedBody = normalizedBody.components(separatedBy: "\n").map { line -> String in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix(">") {
                let rest = trimmed.dropFirst()
                if rest.isEmpty { return ">" }
                return rest.hasPrefix(" ") ? ">\(rest)" : "> \(rest)"
            }
            return line
        }.joined(separator: "\n").trimmingCharacters(in: .newlines)
        if !formattedBody.isEmpty {
            sections.append(formattedBody)
        }
        let document = sections.joined(separator: "\n\n") + "\n"
        return (titleLine, Data(document.utf8))
    }

    @MainActor func importMarkdown(file: URL?, expectedTitle: String, since: Date, folderID: String?) async throws -> String {
        let chooseFolder = Self.chooseRichTextFolder(folderID)
        let snapshot = try await Self.runAppleScript("""
        tell application id "com.apple.Notes"
            \(chooseFolder)
            set AppleScript's text item delimiters to linefeed
            set fIDs to (id of every folder) as text
            set recentCutoff to (current date) - 120
            set nIDs to {}
            repeat with f in folders
                try
                    set cands to id of every note of f whose creation date > recentCutoff
                    repeat with cid in cands
                        set end of nIDs to (contents of cid)
                    end repeat
                end try
            end repeat
            return fIDs & linefeed & "---NOTES---" & linefeed & (nIDs as text)
        end tell
        """)
        let parts = snapshot.components(separatedBy: "---NOTES---")
        let previousFolders = (parts.first ?? "").split(whereSeparator: \.isNewline).map { "\"\(Self.escapeAppleScript(String($0)))\"" }.joined(separator: ", ")
        let previousNotes = (parts.count > 1 ? parts[1] : "").split(whereSeparator: \.isNewline).map { "\"\(Self.escapeAppleScript(String($0)))\"" }.joined(separator: ", ")
        if let file {
            guard let notes = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Notes") else {
                throw NoteError(message: L("找不到 Apple 备忘录。"))
            }
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            _ = try await NSWorkspace.shared.open([file], withApplicationAt: notes, configuration: configuration)
        }
        let seconds = max(15, Int(Date().timeIntervalSince(since)) + 15)
        let escapedTitle = Self.escapeAppleScript(expectedTitle)
        let result = try await Self.runAppleScript("""
        with timeout of 20 seconds
            tell application id "com.apple.Notes"
                \(chooseFolder)
                set destinationID to id of destination
                set previousIDs to {\(previousFolders)}
                set previousNoteIDs to {\(previousNotes)}
                set expectedName to "\(escapedTitle)"
                set cutoff to (current date) - \(seconds)
                repeat \(file == nil ? 1 : 34) times
                    set found to {}
                    repeat with f in folders
                        set fid to id of f
                        set isNewFolder to (fid is not in previousIDs)
                        if \(file == nil ? "true" : "isNewFolder or fid is destinationID or fid is (id of default folder of default account)") then
                            try
                                set candidates to id of every note of folder id fid whose creation date > cutoff
                                repeat with candidate in candidates
                                    set nid to (contents of candidate)
                                    if nid is not in previousNoteIDs then
                                        set n to note id nid
                                        set nName to ""
                                        try
                                            set nName to name of n
                                        end try
                                        if isNewFolder or nName is expectedName then
                                            set end of found to {nid, fid, nName}
                                        end if
                                    end if
                                end repeat
                            end try
                        end if
                    end repeat
                    if (count of found) > 1 then
                        set exact to {}
                        repeat with entry in found
                            if (item 3 of entry) is expectedName then set end of exact to entry
                        end repeat
                        if (count of exact) = 1 then set found to exact
                    end if
                    if (count of found) > 1 then error "\(Self.escapeAppleScript(L("找到多份导入结果，请手动核对。")))"
                    if (count of found) = 1 then
                        set {noteID, importFolderID, matchedName} to item 1 of found
                        if importFolderID is not destinationID then
                            move note id noteID to folder id destinationID
                            if importFolderID is not in previousIDs then
                                try
                                    if (count of notes of folder id importFolderID) = 0 then delete folder id importFolderID
                                end try
                            end if
                        end if
                        return noteID
                    end if
                    delay 0.6
                end repeat
                return ""
            end tell
        end timeout
        """, timeoutSeconds: file == nil ? 18 : 30).trimmingCharacters(in: .whitespacesAndNewlines)
        guard result.hasPrefix("x-coredata://") else {
            throw NoteError(message: L("尚未确认 Markdown 导入。如备忘录弹出确认框请点「导入」，再点「确认保存结果」，灯仔不会重复导入。"))
        }
        return result
    }
}
