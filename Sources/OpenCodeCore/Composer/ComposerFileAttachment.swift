import ComposableArchitecture
import Foundation
import UIKit

/// A file the model receives as a path on the server rather than inline
/// bytes. Same shape as desktop's `PromptAttachmentReference`, which travels
/// in a prompt's `metadata.attachments`.
nonisolated struct OpenCodeFileReference: Equatable, Hashable, Codable, Sendable {
  var name: String
  var mime: String
  var path: String
}

/// How desktop folds path attachments into a prompt
/// (packages/app/src/composer/request.ts, comment-note.ts): the model reads a
/// reference line per file, while clients render `displayText` and chips.
nonisolated enum OpenCodePromptPresentation {
  static func referenceLine(_ file: OpenCodeFileReference) -> String {
    "Attached file: `\(file.path)`"
  }

  /// The model-visible text: the typed text, then one reference line per file.
  static func modelText(_ text: String, files: [OpenCodeFileReference]) -> String {
    let typed = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? [] : [text]
    return (typed + files.map(referenceLine)).joined(separator: "\n")
  }

  /// Reads `metadata.attachments`, skipping malformed entries like desktop does.
  static func files(in metadata: [String: OpenCodeJSONValue]?) -> [OpenCodeFileReference] {
    guard case let .array(items)? = metadata?["attachments"] else { return [] }
    return items.compactMap { item in
      guard let object = item.object,
            let name = object["name"]?.string,
            let mime = object["mime"]?.string,
            let path = object["path"]?.string else { return nil }
      return OpenCodeFileReference(name: name, mime: mime, path: path)
    }
  }

  /// The text a client shows: the model text without its reference lines.
  /// Stripping the exact lines (rather than trusting `displayText`) keeps any
  /// other model-visible notes, such as desktop review comments, readable.
  static func displayText(_ text: String, files: [OpenCodeFileReference]) -> String {
    guard !files.isEmpty else { return text }
    let references = Set(files.map(referenceLine))
    return text.components(separatedBy: "\n")
      .filter { !references.contains($0) }
      .joined(separator: "\n")
      .trimmingCharacters(in: .whitespacesAndNewlines)
  }
}

/// A file shown on a sent user message: a path reference, or an inline
/// non-image file such as a PDF the model reads natively.
nonisolated struct OpenCodeTranscriptFile: Equatable, Codable, Identifiable, Sendable {
  var id: String
  var name: String
  var mime: String
  var path: String?
  /// An inline plain-text file's contents: a Pasted Text card (`PastedText`).
  var text: String? = nil
  /// The card's summary, computed once with `text`.
  var pasted: PastedTextSummary? = nil
  var mediaHash: String? = nil
  var byteCount: Int64? = nil
  var isUnavailable: Bool = false

  init(
    id: String,
    name: String,
    mime: String,
    path: String? = nil,
    text: String? = nil,
    pasted: PastedTextSummary? = nil,
    mediaHash: String? = nil,
    byteCount: Int64? = nil,
    isUnavailable: Bool = false
  ) {
    self.id = id
    self.name = name
    self.mime = mime
    self.path = path
    self.text = text
    self.pasted = pasted ?? text.map(PastedTextSummary.init)
    self.mediaHash = mediaHash
    self.byteCount = byteCount
    self.isUnavailable = isUnavailable
  }

  /// A transcript cached before summaries existed gets its summary as it loads.
  init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    self.init(
      id: try container.decode(String.self, forKey: .id),
      name: try container.decode(String.self, forKey: .name),
      mime: try container.decode(String.self, forKey: .mime),
      path: try container.decodeIfPresent(String.self, forKey: .path),
      text: try container.decodeIfPresent(String.self, forKey: .text),
      pasted: try container.decodeIfPresent(PastedTextSummary.self, forKey: .pasted),
      mediaHash: try container.decodeIfPresent(String.self, forKey: .mediaHash),
      byteCount: try container.decodeIfPresent(Int64.self, forKey: .byteCount),
      isUnavailable: try container.decodeIfPresent(Bool.self, forKey: .isUnavailable) ?? false
    )
  }

  var typeLabel: String {
    if isUnavailable { return "Media unavailable" }
    return AttachmentFileType.label(name: name, mime: mime)
  }
  var symbolName: String {
    if isUnavailable { return "exclamationmark.triangle" }
    return AttachmentFileType.symbolName(name: name, mime: mime)
  }
}

nonisolated enum OpenCodeUploadEvent: Equatable, Sendable {
  case progress(sent: Int64)
  /// The absolute path the server wrote.
  case finished(path: String)
}

