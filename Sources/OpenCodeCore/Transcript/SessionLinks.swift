import Foundation
nonisolated enum SessionLink {
  static let scheme = "opencode-session"

  // Lookbehind needs NSRegularExpression (Swift Regex has none). Matching is thread-safe.
  private nonisolated(unsafe) static let pattern = try! NSRegularExpression(
    pattern: #"(?<![\w/\\:@-])(?:@session:)?(ses_[A-Za-z0-9]{26})(?![\w/\\-])"#
  )

  struct Mention: Equatable {
    var id: String
    /// The whole mention, `@session:` included.
    var range: Range<String.Index>
  }

  static func mentions(in text: String) -> [Mention] {
    guard text.contains("ses_") else { return [] }
    let whole = NSRange(text.startIndex..., in: text)
    return pattern.matches(in: text, range: whole).compactMap { match in
      guard let range = Range(match.range, in: text), let id = Range(match.range(at: 1), in: text) else { return nil }
      return Mention(id: String(text[id]), range: range)
    }
  }

  /// The ID when `text` is exactly one mention (an inline code span).
  static func exactID(_ text: String) -> String? {
    guard let mention = mentions(in: text).first, mention.range == text.startIndex..<text.endIndex else { return nil }
    return mention.id
  }

}
