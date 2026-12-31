import Foundation
nonisolated enum ServerConnectionNotice {
  static func sanitizedDetail(_ errorMessage: String?) -> String? {
    guard let trimmed = errorMessage?.trimmingCharacters(in: .whitespacesAndNewlines),
          !trimmed.isEmpty,
          !trimmed.hasPrefix("Couldn’t"),
          !trimmed.hasPrefix("The server returned HTTP "),
          !trimmed.localizedCaseInsensitiveContains("the operation couldn"),
          !trimmed.contains("ErrorDomain"),
          !trimmed.contains("kCFErrorDomain"),
          !trimmed.contains("OpenCodeClientError"),
          !trimmed.contains("NSError")
    else {
      return nil
    }
    return trimmed
  }
}
