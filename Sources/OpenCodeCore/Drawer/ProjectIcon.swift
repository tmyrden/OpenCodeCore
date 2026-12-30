import Foundation
nonisolated struct OpenCodeProjectIcon: Equatable, Codable, Sendable {
  var url: String? = nil
  var override: String? = nil
  var color: String? = nil

  init(
    url: String? = nil,
    override: String? = nil,
    color: String? = nil
  ) {
    self.url = Self.nonEmpty(url)
    self.override = Self.nonEmpty(override)
    self.color = Self.nonEmpty(color)
  }

  var isEmpty: Bool {
    url == nil && override == nil && color == nil
  }

  private enum CodingKeys: String, CodingKey {
    case url, override, color
  }

  init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let url = try? container.decodeIfPresent(String.self, forKey: .url)
    let override = try? container.decodeIfPresent(String.self, forKey: .override)
    let color = try? container.decodeIfPresent(String.self, forKey: .color)
    self.init(
      url: url,
      override: override,
      color: color
    )
  }

  func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encodeIfPresent(url, forKey: .url)
    try container.encodeIfPresent(override, forKey: .override)
    try container.encodeIfPresent(color, forKey: .color)
  }

  private static func nonEmpty(_ value: String?) -> String? {
    guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
      return nil
    }
    return trimmed
  }
}

/// Deterministic project name, initial, source precedence, and hash derivation
/// shared with the desktop specification (`@opencode/ui/project-avatar`).
nonisolated enum ProjectMark {
  static func repositorySlug(from raw: String?) -> String? {
    guard let value = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
      return nil
    }
    // Plain repository name from `/api/project` (`"team-board"`, `"hex"`).
    if !value.contains("/") && !value.contains(":") {
      return value
    }
    if value.lowercased().hasPrefix("file:") {
      return nil
    }
    if value.contains("://") {
      guard let url = URL(string: value),
            let host = url.host, !host.isEmpty
      else { return nil }
      return lastPathSegment(of: url.path)
    }
    // SCP syntax: `user@host:path`. `host:path` without `user@` is rejected by
    // the server's URL.parse check and falls back to the folder name.
    if let colon = value.firstIndex(of: ":") {
      let head = value[..<colon]
      let path = String(value[value.index(after: colon)...])
      guard let at = head.firstIndex(of: "@"),
            at > head.startIndex,
            head.index(after: at) < head.endIndex,
            !head.contains("/")
      else { return nil }
      return lastPathSegment(of: path)
    }
    return lastPathSegment(of: value)
  }

  private static func lastPathSegment(of rawPath: String) -> String? {
    var cleaned = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
    while cleaned.hasPrefix("/") { cleaned.removeFirst() }
    while cleaned.hasSuffix("/") { cleaned.removeLast() }
    if cleaned.lowercased().hasSuffix(".git") {
      cleaned.removeLast(4)
      while cleaned.hasSuffix("/") { cleaned.removeLast() }
    }
    guard !cleaned.isEmpty else { return nil }
    let tail = cleaned.split(separator: "/").last.map(String.init)?.trimmingCharacters(in: .whitespacesAndNewlines)
    return (tail?.isEmpty == false) ? tail : nil
  }

  /// Derives the folder basename from a path (`displayName` in `@opencode/ui/project-avatar`).
  static func folderName(fromPath path: String) -> String {
    var trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
    while trimmed.count > 1 && (trimmed.hasSuffix("/") || trimmed.hasSuffix("\\")) {
      trimmed.removeLast()
    }
    let parts = trimmed.split(whereSeparator: { $0 == "/" || $0 == "\\" })
    guard let last = parts.last, !last.isEmpty else { return path }
    return String(last)
  }

  /// Resolves a project's display name in priority order: explicit `name`,
  /// git `repository` name, `"Home"` for a user home folder, or the folder basename.
  static func displayName(name: String?, repository: String?, canonical: String) -> String {
    if let explicit = name?.trimmingCharacters(in: .whitespacesAndNewlines), !explicit.isEmpty {
      return explicit
    }
    if let repo = repositorySlug(from: repository) {
      return repo
    }
    if OpenCodeProject.isUserHomeFolder(canonical) {
      return "Home"
    }
    let folder = folderName(fromPath: canonical)
    return folder.isEmpty ? canonical : folder
  }

}
