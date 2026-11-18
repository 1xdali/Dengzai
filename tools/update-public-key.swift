import CryptoKit
import Foundation

guard let line = readLine(), let seed = Data(base64Encoded: line), seed.count == 32,
      let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: seed) else {
    FileHandle.standardError.write(Data("Expected a Sparkle Ed25519 seed on standard input.\n".utf8))
    exit(2)
}
print(key.publicKey.rawRepresentation.base64EncodedString())
