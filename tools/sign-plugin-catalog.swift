import CryptoKit
import Foundation

// Keep the signing context distinct from Sparkle app updates even when using the same key.
let domain = Data("dengzai-plugin-catalog-v1\n".utf8)
struct Envelope: Codable { let payload: Data; let signature: Data }
struct UsageError: Error {}
let args = CommandLine.arguments
let limit = 512 * 1024
do {
    guard args.count == 4, let line = readLine(), let key = Data(base64Encoded: line), key.count == 32 else { throw UsageError() }
    let input = URL(fileURLWithPath: args[2]), output = URL(fileURLWithPath: args[3])
    guard (try input.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? Int.max) <= limit else { throw UsageError() }
    let data = try Data(contentsOf: input)
    if args[1] == "sign" {
        let privateKey = try Curve25519.Signing.PrivateKey(rawRepresentation: key)
        let signature = try privateKey.signature(for: domain + data)
        let encoded = try JSONEncoder().encode(Envelope(payload: data, signature: signature))
        guard encoded.count <= limit else { throw UsageError() }
        try encoded.write(to: output, options: .atomic)
    } else if args[1] == "verify" {
        let publicKey = try Curve25519.Signing.PublicKey(rawRepresentation: key)
        let envelope = try JSONDecoder().decode(Envelope.self, from: data)
        guard publicKey.isValidSignature(envelope.signature, for: domain + envelope.payload) else { throw UsageError() }
        try envelope.payload.write(to: output, options: .atomic)
    } else { throw UsageError() }
} catch {
    FileHandle.standardError.write(Data("Could not sign or verify the plugin catalog.\n".utf8))
    exit(1)
}
