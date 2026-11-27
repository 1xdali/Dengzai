import Darwin
import Foundation

enum ObsidianExport {
    static let preferenceKey = "Dengzai.ObsidianDirectory"

    static func directory(_ url: URL, draftDirectory: URL) throws -> URL {
        let target = url.standardizedFileURL.resolvingSymlinksInPath()
        let local = draftDirectory.standardizedFileURL.resolvingSymlinksInPath()
        guard target.isFileURL, target.path != local.path, !target.path.hasPrefix(local.path + "/"),
              (try? target.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true,
              FileManager.default.isWritableFile(atPath: target.path) else {
            throw NoteError(message: L("请选择 Obsidian 仓库内可写的文件夹，不要选择灯仔草稿目录。"))
        }
        return target
    }

    static func write(_ draft: Draft, to destination: URL, from draftDirectory: URL) throws -> URL {
        let directory = try directory(destination, draftDirectory: draftDirectory)
        guard draft.body.contains(where: { !$0.isWhitespace }) else { throw NoteError(message: L("先写下一点感想，再保存。")) }
        let source = draft.link.trimmingCharacters(in: .whitespacesAndNewlines)
        var markdown = draft.body
        if !source.isEmpty {
            guard let url = URL(string: source), ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
                  let host = url.host, !host.isEmpty else {
                throw NoteError(message: L("请填写完整的 http 或 https 链接，或将链接留空。"))
            }
            markdown += "\n\n" + LF("来源：<%@>", url.absoluteString) + "\n"
        }

        let paths = Set(NoteMarkup.localImagePaths(NoteMarkup.parse(draft.body)))
        let disallowed = CharacterSet.controlCharacters.union(CharacterSet(charactersIn: #"/\:*?"<>|#^[]"#))
        let title = String(String.UnicodeScalarView(Payload.resolvedTitle(draft).unicodeScalars.prefix(40)))
            .components(separatedBy: disallowed).joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        guard let identifier = UUID(uuidString: draft.id) else { throw NoteError(message: L("草稿编号无效，未写入 Obsidian。")) }
        let name = "\(title.isEmpty ? L("随手记") : title) · \(identifier.uuidString.prefix(8).lowercased())"
        let packaged = !paths.isEmpty
        let filename = name + ".md"
        let output = directory.appendingPathComponent(packaged ? name : filename, isDirectory: packaged)
        let note = packaged ? output.appendingPathComponent(filename) : output
        let bytes = Data(markdown.utf8)
        let files = FileManager.default
        if let attributes = try? files.attributesOfItem(atPath: output.path) {
            let expectedType: FileAttributeType = packaged ? .typeDirectory : .typeRegular
            guard attributes[.type] as? FileAttributeType == expectedType,
                  try matches(bytes, at: note) else { throw collision() }
            for path in paths {
                let image = try MediaFiles.readImage(path, directory: draftDirectory)
                let saved = try MediaFiles.imageURL(path, directory: output)
                guard try matches(image, at: saved) else { throw collision() }
            }
            return note
        }

        let staging = directory.appendingPathComponent(".dengzai-" + UUID().uuidString, isDirectory: true)
        try files.createDirectory(at: staging, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? files.removeItem(at: staging) }
        let stagedNote = staging.appendingPathComponent(filename)
        if packaged {
            try files.createDirectory(at: staging.appendingPathComponent("media"), withIntermediateDirectories: false)
            for path in paths {
                let image = try MediaFiles.readImage(path, directory: draftDirectory)
                try image.write(to: staging.appendingPathComponent(path))
            }
        }
        try bytes.write(to: stagedNote)
        let stagedOutput = packaged ? staging : stagedNote
        guard renamex_np(stagedOutput.path, output.path, UInt32(RENAME_EXCL)) == 0 else {
            let code = errno
            if code == EEXIST { throw collision() }
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(code))
        }
        return note
    }

    private static func matches(_ data: Data, at url: URL) throws -> Bool {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard attributes[.type] as? FileAttributeType == .typeRegular,
              (attributes[.size] as? NSNumber)?.intValue == data.count else { return false }
        return try Data(contentsOf: url) == data
    }

    private static func collision() -> NoteError {
        NoteError(message: L("Obsidian 目标中已有不同内容的同名文件，未覆盖。请核对文件后再试。"))
    }
}
