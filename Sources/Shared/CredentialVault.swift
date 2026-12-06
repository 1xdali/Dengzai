import CryptoKit
import Darwin
import Foundation
import IOKit

protocol CredentialStoring: Sendable {
    func read(_ key: String) -> String
    func write(_ value: String, for key: String) throws
    func delete(_ key: String) throws
}

enum CredentialVaultError: LocalizedError {
    case writeFailed(Int32)

    var errorDescription: String? {
        switch self {
        case .writeFailed:
            return L("无法将密钥保存到本机加密存储。")
        }
    }
}

enum CredentialVault {
    static let shared: CredentialStoring = LocalCredentialVault(directory: DengzaiData.current.directory(.vault))

    enum Key {
        static let notion = "com.dali.learning-notes.notion"
        static let flomo = "com.dali.learning-notes.flomo"
    }
}

/// 本机加密凭证库：AES-256-GCM + HKDF-SHA256（绑定本机硬件 UUID），目录 0700 / 文件 0600 原子写入。
/// 不依赖 macOS 传统登录钥匙串，ad-hoc 签名与 Homebrew 升级零弹窗。
final class LocalCredentialVault: CredentialStoring, @unchecked Sendable {
    private struct Envelope: Codable {
        let version: Int
        let salt: Data
        let sealed: Data
    }

    private struct Payload: Codable {
        var entries: [String: String]
    }

    private static let formatVersion = 1
    private static let hkdfInfo = Data("com.dali.dengzai.credential-vault.v1".utf8)
    private static let cachedMachineID: String = resolvePlatformUUID()

    let directory: URL
    var fileURL: URL { directory.appendingPathComponent("credentials.vault") }

    private let machineIDProvider: () -> String
    private let lock = NSLock()
    private var loaded = false
    private var entries: [String: String] = [:]
    private var unreadableOnDisk = false

    init(directory: URL, machineIDProvider: @escaping () -> String = { LocalCredentialVault.cachedMachineID }) {
        self.directory = directory
        self.machineIDProvider = machineIDProvider
    }

    func read(_ key: String) -> String {
        lock.lock()
        defer { lock.unlock() }
        loadIfNeededLocked()
        return entries[key] ?? ""
    }

    func write(_ value: String, for key: String) throws {
        lock.lock()
        defer { lock.unlock() }
        loadIfNeededLocked()
        var next = entries
        if value.isEmpty {
            next.removeValue(forKey: key)
        } else {
            next[key] = value
        }
        try persistLocked(next)
        entries = next
        unreadableOnDisk = false
    }

    func delete(_ key: String) throws {
        try write("", for: key)
    }

    private func loadIfNeededLocked() {
        guard !loaded else { return }
        loaded = true
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            let raw = try Data(contentsOf: fileURL)
            let envelope = try JSONDecoder().decode(Envelope.self, from: raw)
            guard envelope.version == Self.formatVersion else {
                unreadableOnDisk = true
                return
            }
            let key = deriveKey(salt: envelope.salt)
            let box = try AES.GCM.SealedBox(combined: envelope.sealed)
            let plaintext = try AES.GCM.open(box, using: key)
            let payload = try JSONDecoder().decode(Payload.self, from: plaintext)
            entries = payload.entries
        } catch {
            entries = [:]
            unreadableOnDisk = true
        }
    }

    private func persistLocked(_ nextEntries: [String: String]) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)

        if unreadableOnDisk, fm.fileExists(atPath: fileURL.path) {
            let backup = directory.appendingPathComponent("credentials.vault.corrupted-\(Int(Date().timeIntervalSince1970))")
            try? fm.moveItem(at: fileURL, to: backup)
        }

        let salt = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
        let key = deriveKey(salt: salt)
        let plaintext = try JSONEncoder().encode(Payload(entries: nextEntries))
        let sealedBox = try AES.GCM.seal(plaintext, using: key)
        guard let combined = sealedBox.combined else {
            throw CredentialVaultError.writeFailed(EIO)
        }
        let encoded = try JSONEncoder().encode(Envelope(version: Self.formatVersion, salt: salt, sealed: combined))
        try Self.writeAtomicRestricted(encoded, to: fileURL, in: directory)
    }

    private func deriveKey(salt: Data) -> SymmetricKey {
        let ikm = SymmetricKey(data: Data(machineIDProvider().utf8))
        return HKDF<SHA256>.deriveKey(
            inputKeyMaterial: ikm,
            salt: salt,
            info: Self.hkdfInfo,
            outputByteCount: 32
        )
    }

    private static func writeAtomicRestricted(_ data: Data, to destination: URL, in directory: URL) throws {
        let tempURL = directory.appendingPathComponent(".credentials-\(UUID().uuidString).tmp")
        let fd = open(tempURL.path, O_WRONLY | O_CREAT | O_EXCL, S_IRUSR | S_IWUSR)
        guard fd >= 0 else { throw CredentialVaultError.writeFailed(errno) }
        var failed = false
        defer {
            close(fd)
            if failed { unlink(tempURL.path) }
        }
        let writeErr: Int32 = data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return 0 }
            var offset = 0
            while offset < raw.count {
                let written = Darwin.write(fd, base.advanced(by: offset), raw.count - offset)
                if written < 0 {
                    if errno == EINTR { continue }
                    return errno
                }
                offset += written
            }
            return 0
        }
        if writeErr != 0 {
            failed = true
            throw CredentialVaultError.writeFailed(writeErr)
        }
        _ = fsync(fd)
        guard rename(tempURL.path, destination.path) == 0 else {
            failed = true
            throw CredentialVaultError.writeFailed(errno)
        }
    }

    private static func resolvePlatformUUID() -> String {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        if service != 0 {
            defer { IOObjectRelease(service) }
            if let prop = IORegistryEntryCreateCFProperty(service, "IOPlatformUUID" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String,
               !prop.isEmpty {
                return prop
            }
        }
        return "\(NSUserName())@\(NSHomeDirectory())"
    }
}
