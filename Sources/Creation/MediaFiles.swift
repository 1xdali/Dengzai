import Foundation

/// Local Markdown may reference pasted images, never arbitrary files on the Mac.
enum MediaFiles {
    static let maximumBytes = 20 * 1024 * 1024
    static let mimeTypes = ["png": "image/png", "jpg": "image/jpeg", "jpeg": "image/jpeg",
                            "gif": "image/gif", "webp": "image/webp", "tif": "image/tiff",
                            "tiff": "image/tiff", "heic": "image/heic", "heif": "image/heif"]

    static func validateSize(_ size: Int) throws {
        guard size > 0, size <= maximumBytes else { throw NoteError(message: L("图片不能为空或超过 20MB，请压缩后再粘贴。")) }
    }

    static func imageURL(_ path: String, directory: URL, existing: Bool = true) throws -> URL {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[0] == "media", !parts[1].isEmpty,
              !path.contains("\\"), !path.contains(":"),
              !path.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }),
              mimeTypes[(String(parts[1]) as NSString).pathExtension.lowercased()] != nil else {
            throw NoteError(message: L("本地图片只能引用粘贴到草稿图片目录中的文件，请重新粘贴图片。"))
        }
        let root = directory.standardizedFileURL.resolvingSymlinksInPath()
        let allowed = root.appendingPathComponent("media", isDirectory: true)
        let url = root.appendingPathComponent(path).standardizedFileURL.resolvingSymlinksInPath()
        guard url.deletingLastPathComponent().path == allowed.path,
              mimeTypes[url.pathExtension.lowercased()] != nil else {
            throw NoteError(message: L("图片路径超出草稿图片目录，请重新粘贴图片。"))
        }
        if existing {
            let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            guard values.isRegularFile == true else { throw NoteError(message: L("找不到可用的本地图片，请重新粘贴。")) }
            try validateSize(values.fileSize ?? 0)
        }
        return url
    }

    /// Bound allocation even if a file grows between the metadata check and read.
    static func readImage(_ path: String, directory: URL) throws -> Data {
        let url = try imageURL(path, directory: directory)
        return try readBoundedFile(url)
    }

    /// Explicit Finder/clipboard import may start elsewhere; it is copied into media/.
    static func importImage(_ url: URL) throws -> Data {
        guard url.isFileURL, mimeTypes[url.pathExtension.lowercased()] != nil else {
            throw NoteError(message: L("暂不支持这种图片格式，请转换成 PNG、JPEG 或其他常见图片格式后粘贴。"))
        }
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values.isRegularFile == true else { throw NoteError(message: L("请选择一个图片文件。")) }
        try validateSize(values.fileSize ?? 0)
        return try readBoundedFile(url)
    }

    private static func readBoundedFile(_ url: URL) throws -> Data {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        let data = try file.read(upToCount: maximumBytes + 1) ?? Data()
        try validateSize(data.count)
        return data
    }
}
