import Foundation

enum AntigravityAuthPhase: Equatable, Sendable {
    case idle
    case starting
    case waitingForCode(URL)
    case verifying
    case failed(String)
}

enum AntigravityAuthURLValidator {
    static let callbackPrefix = "https://antigravity.google/oauth-callback"
    private static let authPaths: Set<String> = ["/o/oauth2/auth", "/o/oauth2/v2/auth"]

    /// Validates Google's OAuth sign-in URL printed by `agy acp --login`.
    static func validLoginURL(from line: String) -> URL? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              trimmed.count <= 16_384,
              trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
              let components = URLComponents(string: trimmed),
              components.scheme == "https",
              components.host == "accounts.google.com",
              authPaths.contains(components.path),
              components.user == nil,
              components.password == nil,
              components.fragment == nil,
              let items = components.queryItems else {
            return nil
        }
        func singleParam(_ name: String) -> String? {
            let matches = items.filter { $0.name == name }
            return matches.count == 1 ? matches[0].value : nil
        }
        guard singleParam("response_type") == "code",
              singleParam("redirect_uri") == callbackPrefix,
              let state = singleParam("state"),
              !state.isEmpty, state.count <= 512,
              let url = components.url else {
            return nil
        }
        return url
    }

    /// Validates either a bare authorization code or the full callback URL pasted by the user.
    static func validAnswer(from pasted: String) -> String? {
        let trimmed = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 16_384 else { return nil }
        guard !trimmed.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7F }) else {
            return nil
        }
        if let components = URLComponents(string: trimmed), components.scheme != nil {
            let base = "\(components.scheme ?? "")://\(components.host ?? "")\(components.path)"
            let hasCode = components.queryItems?.contains(where: { $0.name == "code" && !($0.value ?? "").isEmpty }) == true
            return base == callbackPrefix && hasCode ? trimmed : nil
        }
        return trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) == nil ? trimmed : nil
    }
}
