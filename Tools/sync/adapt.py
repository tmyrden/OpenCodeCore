def adapt(path, data):
    """Only remove app presentation hooks, never the underlying wire operations."""
    text = data.decode()

    def replace(old, new=""):
        nonlocal text
        if text.count(old) != 1:
            raise ValueError(f"{path}: expected one {old!r}, found {text.count(old)}")
        text = text.replace(old, new)

    def omit(start, end=None):
        nonlocal text
        if text.count(start) != 1 or (end and text.count(end) != 1):
            raise ValueError(f"{path}: expected unique boundaries {start!r} ... {end!r}")
        left = text.index(start)
        right = text.index(end, left) if end else len(text)
        text = text[:left] + text[right:]

    def section(start, end):
        if text.count(start) != 1 or text.count(end) != 1:
            raise ValueError(f"{path}: expected unique boundaries {start!r} ... {end!r}")
        left = text.index(start)
        return text[left:text.index(end, left)]

    if path == "Core/DecodedImageCache.swift":
        text = section("nonisolated struct RecencyMap", "/// A hard retained-pixel bound")
    elif path == "Media/AgentFiles/AgentFileLoader.swift":
        text = ("nonisolated enum AgentFileLoader {\n" +
                section("  static let maxHighlightedBytes =", "  /// Text above this opens") + "}\n")
    elif path == "Server/OpenCodeClient+Connection.swift":
        replace("    AgentFileLoader.rememberDefaultDirectory(directory, for: server)\n")
    elif path == "Diagnostics/Diagnostics.swift":
        omit("nonisolated struct DiagnosticsEvent:")
    elif path == "Session/SessionView+Chrome.swift":
        text = 'import Foundation\n' + section("nonisolated enum ModelProviderGroup {", "/// A provider's logo")
    elif path == "Drawer/ServerFlow.swift":
        # RunError uses the detail filter, not the drawer's connection state or actions.
        text = ("import Foundation\nnonisolated enum ServerConnectionNotice {\n" +
                section("  static func sanitizedDetail(", "\n  var title: String {\n    switch kind {") + "}\n")
    elif path == "Drawer/ProjectIcon.swift":
        text = ("import Foundation\n" + section("nonisolated struct OpenCodeProjectIcon:", "  /// Project IDs for") +
                section("  static func repositorySlug(", "  /// Derives the single-letter") + "}\n")
        omit("  /// Matches the desktop client", "  var isEmpty:")
    elif path == "Transcript/SessionLinks.swift":
        text = "import Foundation\n" + section("nonisolated enum SessionLink {", "  /// The private link") + "}\n"
    elif path == "Transcript/TranscriptTimeStamps.swift":
        text = ("import Foundation\nnonisolated enum TranscriptTimeStamps {\n" +
                section("  private static let maximumSkew:", "  static func text(_ time:") + "}\n")
    elif path == "Voice/VoiceTranscript.swift":
        # Recognize existing transcript boundaries without importing voice services.
        text = ("import Foundation\nnonisolated enum VoiceHandoff {\n" +
                section("  struct Delegation:", "/// A record of one session's voice conversations"))
    elif path == "Composer/AgentPicker.swift":
        text = section("nonisolated extension OpenCodeAutocompleteAgent {", "  /// “build”") + "}\n"
    elif path == "Composer/ComposerFileAttachment.swift":
        # Keep file references, prompt metadata, transcript files and upload events only.
        omit("/// One composer file chip.")
    elif path == "Server/OpenCodeClient+Files.swift":
        omit("  // MARK: Markdown images", "  // MARK: File uploads")
    elif path == "Server/OpenCodeClient.swift":
        omit("  /// A previously decoded Markdown image", "  /// Long-lived SSE subscription")
        omit("    cachedMarkdownImage: {", "    events: subscribeEventsSharingWindows")
        replace("    let testImages = DecodedImageCache()\n")
        omit("    client.cachedMarkdownImage =", "    return client\n")
    elif path == "Server/OpenCodeClient+Events.swift":
        omit("#if DEBUG\n  private static let isLab =", "  private static var currentFlushSpacing:")
        omit("#if DEBUG\n    if isLab {", "    return flushSpacing\n")
        replace("    AgentActivityLedger.shared.record(event)\n")
        replace("  private let markdown: MarkdownStreamClient\n")
        replace("    markdown: MarkdownStreamClient,\n")
        replace("    self.markdown = markdown\n")
        replace("        if focused { markdown.prepare(id, OpenCodeMarkdownBlock.holdingPendingMarker(text), true) }\n")
        replace("        if focused { markdown.prepare(id, text, false) }\n")
        replace("      case let .textEnded(messageID, ordinal, text):\n        let id =",
                "      case let .textEnded(messageID, ordinal, _):\n        let id =")
        replace("        @Dependency(\\.markdownStream) var markdownStream\n")
        replace("markdown: markdownStream, ")
    elif path.startswith("Tests/"):
        replace("@testable import OpenCode\n", "@testable import OpenCodeCore\n")
        if path == "Tests/WireFixture.swift":
            # Standalone test process: refuse any request outside the registered fixtures.
            replace("    TestNetworkBlock.registerMockHost(fixture.host)\n")
            replace("    TestNetworkBlock.unregisterMockHost(host)\n")
            replace("-> Bool { fixture(for: request) != nil }",
                    '-> Bool { ["http", "https"].contains(request.url?.scheme ?? "") }')
            replace("Self.fixture(for: request)?.respond(to: request, via: self)",
                    """guard let fixture = Self.fixture(for: request) else {
      Issue.record("Unscripted network request")
      return fail(URLError(.notConnectedToInternet))
    }
    fixture.respond(to: request, via: self)
  """)
            replace("  private var captured:", """  private var stops = 0
  var stoppedRequests: Int { lock.withLock { stops } }
  fileprivate func stopped() { lock.withLock { stops += 1 } }
  private var captured:""")
            replace("override func stopLoading() { stateLock", """override func stopLoading() {
    Self.fixture(for: request)?.stopped()
    stateLock""")
        if path == "Tests/WireRequestTests.swift":
            # The other transport cases need the app's global URLProtocol installer.
            replace("import ComposableArchitecture\n")
            omit("  @Test func voicePromptsRequireBoth", "  @Test func serverEndpointReplaces")
            omit("  @Test func imageRequestReads")
            text += "}\n"
    return text.encode()
