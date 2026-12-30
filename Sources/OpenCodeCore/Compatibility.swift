import Foundation
import Synchronization

nonisolated enum AgentImagePlan {
    static func isInside(_ target: AgentFileReference.Target, directory: String?) -> Bool {
        if target.machine != nil { return true }
        guard let directory else { return false }
        return target.location == directory || target.location == AgentFileReference.normalized(directory)
    }
}

nonisolated enum SessionFeature {
    enum AuthoritativeRefresh {
        struct PageCursor: Equatable, Sendable {
            var next: String?
        }
    }
}

nonisolated enum MultipleWindows {
    static let isSupported = false
}

#if DEBUG
nonisolated enum NewMessagesMark {
    final class Tally: Sendable {
        private let value = Mutex(0)
        func add(_ rows: Int) { value.withLock { $0 += rows } }
    }
}
#endif

// The app's optional performance lab and on-disk diagnostics journal are not installed.
nonisolated enum LabMarks {
    static let needsNetworkMetrics = false
    static func mark(_ name: String, sessionID: String? = nil) {}
    static func networkTask(requestID: String, path: String, metrics: URLSessionTaskMetrics,
                            correlation: NetworkRetry.Correlation?) {}
}

nonisolated struct DiagnosticsRecorder: Sendable {
    static let shared = Self()
    static func processElapsedSeconds() -> TimeInterval { ProcessInfo.processInfo.systemUptime }
    static func redactedPath(_ url: URL) -> String { "[redacted]" }
    func recordLink(_ name: String, detail: String) {}
    func requestStarted(id: String, method: String, url: URL, reason: String?,
                        correlation: NetworkRetry.Correlation?, inFlightRequests: Int?,
                        recordsAttempt: Bool = true) {}
    func requestEnded(id: String, method: String, url: URL, statusCode: Int?,
                      errorCategory: DiagnosticsErrorCategory?, decodedBytes: Int64?,
                      contentEncoding: String?, correlation: NetworkRetry.Correlation?,
                      failurePhase: DiagnosticsFailurePhase?, recordsAttempt: Bool = true) {}
    func decoded(requestID: String, correlation: NetworkRetry.Correlation?, milliseconds: Double, failed: Bool) {}
    func stream(_ name: DiagnosticsStreamName, requestID: String, correlation: NetworkRetry.Correlation,
                statusCode: Int? = nil, errorCategory: DiagnosticsErrorCategory? = nil,
                failurePhase: DiagnosticsFailurePhase? = nil, progress: DiagnosticsStreamProgress) {}
}

// Preserve the complete Markdown source. Rendering and speculative layout belong to the app.
nonisolated struct OpenCodeMarkdownBlock: Equatable, Codable, Sendable {
    var text: String

    static func blocks(from text: String) -> [Self] {
        text.isEmpty ? [] : [Self(text: text)]
    }
}

// No app callback endpoint is registered by this package.
nonisolated enum PromptNotification {
    static let callbackURL: URL? = nil
}
