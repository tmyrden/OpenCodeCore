import Foundation
nonisolated enum VoiceHandoff {
  struct Delegation: Equatable, Sendable {
    /// The user's own words.
    var instruction: String
    var transcriptDelta: [String]
    var context: String? = nil
    /// The voice agent's framing; prompts from before it was sent have none.
    var framing: String? = nil
    /// True when a snapshot of the voice call log was attached to this message.
    var callLogAttached = false

    /// What the session shows: the voice agent prompting on the user's behalf.
    var displayText: String { framing ?? instruction }
  }

  static func parse(_ text: String) -> Delegation? {
    // The header's wording may change; its opening and the body's shape won't.
    guard text.hasPrefix("Voice delegation.") || text.hasPrefix("Voice delegation (continued)."),
          let newline = text.firstIndex(of: "\n")
    else { return nil }
    struct Body: Decodable {
      var call_log_attached: Bool?
      var context: String?
      var instruction: String
      var transcript_delta: [String]?
      var voice: String?
    }
    var rawBody = Substring(text[text.index(after: newline)...])
    var hadAttachedCallLogLine = false
    while let lineBreak = rawBody.lastIndex(of: "\n") {
      let lastLine = rawBody[rawBody.index(after: lineBreak)...].trimmingCharacters(in: .whitespacesAndNewlines)
      if lastLine.isEmpty {
        rawBody = rawBody[..<lineBreak]
        continue
      }
      guard lastLine.hasPrefix("Attached file: `") && lastLine.hasSuffix("`") else { break }
      if lastLine.contains("voice-call-") { hadAttachedCallLogLine = true }
      rawBody = rawBody[..<lineBreak]
    }
    guard let body = try? JSONDecoder().decode(Body.self, from: Data(rawBody.utf8)) else { return nil }
    let instruction = body.instruction.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !instruction.isEmpty else { return nil }
    let framing = body.voice?.trimmingCharacters(in: .whitespacesAndNewlines)
    return Delegation(
      instruction: instruction,
      transcriptDelta: body.transcript_delta ?? [],
      context: body.context?.trimmingCharacters(in: .whitespacesAndNewlines),
      framing: framing?.isEmpty == false ? framing : nil,
      callLogAttached: body.call_log_attached == true || hadAttachedCallLogLine
    )
  }
}

