import Dependencies
import Foundation

/// A small public facade over the owned V2 server client.
///
/// The client is stateless with respect to session state. REST is authoritative:
/// read `sessions()`, `transcript(sessionID:limit:)`, `pendingRequests(...)` or
/// `session(id:)` to reconcile after events, reconnects or failed operations.
/// `events()` is a best-effort live notification stream that can disconnect; the
/// caller owns reconnecting and reconciling with REST. Agent switching is a
/// separate operation: call `switchAgent(sessionID:agent:)` before sending when
/// the two are not coupled through `sendPrompt(...agent:)`. A refused switch
/// throws and never posts a prompt.
public nonisolated struct Client: Sendable {
  /// A custom header sent with every request. Invalid header names or values are
  /// ignored by the underlying request authorization, matching the app client.
  public nonisolated struct Header: Equatable, Sendable {
    public var name: String
    public var value: String

    public init(name: String, value: String) {
      self.name = name
      self.value = value
    }
  }

  public nonisolated struct Session: Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var projectID: String
    public var directory: String
    public var updatedAt: Date
    public var idleMilliseconds: Int64?
    public var viewedMilliseconds: Int64?
    public var parentID: String?
    public var agent: String?
    public var isArchived: Bool

    init(_ session: OpenCodeSession) {
      id = session.id
      title = session.title
      projectID = session.projectID
      directory = session.directory
      updatedAt = session.updatedAt
      idleMilliseconds = session.idleMilliseconds
      viewedMilliseconds = session.viewedMilliseconds
      parentID = session.parentID
      agent = session.agent
      isArchived = session.isArchived
    }
  }

  public nonisolated struct Agent: Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var description: String?
    public var mode: String
    public var hidden: Bool

    init(_ agent: OpenCodeAutocompleteAgent) {
      id = agent.id
      name = agent.name
      description = agent.description
      mode = agent.mode
      hidden = agent.hidden
    }
  }

  /// Inbox delivery for a prompt sent while a session is working.
  public nonisolated enum Delivery: String, Equatable, Sendable {
    case steer
    case queue

    var internalValue: OpenCodeDelivery {
      switch self {
      case .steer: .steer
      case .queue: .queue
      }
    }
  }

  /// A package-owned projection of one decoded transcript row. `text` is the
  /// visible text or tool output, never raw inline media bytes.
  public nonisolated struct TranscriptItem: Identifiable, Equatable, Sendable {
    public nonisolated enum Kind: String, Equatable, Sendable {
      case user, assistant, tool, compaction, notice, modelSwitch, info, other
    }

    public var id: String
    public var kind: Kind
    public var text: String
    public var name: String?
    public var isInProgress: Bool
    public var isError: Bool

    init(
      id: String,
      kind: Kind,
      text: String,
      name: String? = nil,
      isInProgress: Bool = false,
      isError: Bool = false
    ) {
      self.id = id
      self.kind = kind
      self.text = text
      self.name = name
      self.isInProgress = isInProgress
      self.isError = isError
    }

    init(_ item: OpenCodeTranscriptItem) {
      switch item {
      case let .userText(id, text, _, _):
        self.init(id: id, kind: .user, text: text)
      case let .userImages(id, _):
        self.init(id: id, kind: .user, text: "")
      case let .userFiles(id, files):
        self.init(id: id, kind: .user, text: files.map(\.name).joined(separator: "\n"))
      case let .assistantMarkdown(id, blocks, inProgress):
        self.init(
          id: id,
          kind: .assistant,
          text: blocks.map(\.text).joined(separator: "\n\n"),
          isInProgress: inProgress ?? false
        )
      case let .tool(id, call):
        self.init(
          id: id,
          kind: .tool,
          text: call.output.joined(separator: "\n"),
          name: call.name,
          isInProgress: call.status == .streaming || call.status == .running,
          isError: call.status == .error
        )
      case let .compaction(id, info):
        self.init(
          id: id,
          kind: .compaction,
          text: info.map { $0.summary.map(\.text).joined(separator: "\n\n") } ?? "",
          isInProgress: info?.status == .running,
          isError: info?.status == .failed
        )
      case let .info(id, text):
        self.init(id: id, kind: .info, text: text)
      case let .modelSwitch(id, model, _, name):
        self.init(id: id, kind: .modelSwitch, text: name ?? model.id)
      case let .notice(id, text, isError, _):
        self.init(id: id, kind: .notice, text: text, isError: isError)
      case let .sendFailure(id, message):
        self.init(id: id, kind: .notice, text: message, isError: true)
      case let .runError(id, error):
        self.init(id: id, kind: .notice, text: error.line, isError: !error.isStop)
      case let .runRetry(id, retry):
        self.init(id: id, kind: .notice, text: retry.error.line)
      case let .undone(id, _):
        self.init(id: id, kind: .other, text: "")
      }
    }
  }

  public nonisolated struct PermissionRequest: Identifiable, Equatable, Sendable {
    public var id: String
    public var sessionID: String
    public var action: String
    public var resources: [String]
    public var save: [String]?

    init(_ request: OpenCodePermissionRequest) {
      id = request.id
      sessionID = request.sessionID
      action = request.action
      resources = request.resources
      save = request.save
    }
  }

  public nonisolated enum FormValue: Equatable, Sendable {
    case string(String)
    case number(Double)
    case boolean(Bool)
    case strings([String])

    init(_ value: OpenCodeFormValue) {
      switch value {
      case let .string(text): self = .string(text)
      case let .number(number): self = .number(number)
      case let .boolean(flag): self = .boolean(flag)
      case let .strings(values): self = .strings(values)
      }
    }

    var internalValue: OpenCodeFormValue {
      switch self {
      case let .string(text): .string(text)
      case let .number(number): .number(number)
      case let .boolean(flag): .boolean(flag)
      case let .strings(values): .strings(values)
      }
    }
  }

  public nonisolated struct FormOption: Identifiable, Equatable, Sendable {
    public var value: String
    public var label: String
    public var description: String?
    public var id: String { value }

    init(_ option: OpenCodeFormOption) {
      value = option.value
      label = option.label
      description = option.description
    }
  }

  public nonisolated struct FormField: Identifiable, Equatable, Sendable {
    public var key: String
    public var type: String
    public var title: String?
    public var description: String?
    public var isRequired: Bool
    public var options: [FormOption]?
    public var defaultValue: FormValue?
    public var id: String { key }

    init(_ field: OpenCodeFormField) {
      key = field.key
      type = field.type.rawValue
      title = field.title
      description = field.description
      isRequired = field.required == true
      options = field.options?.map { FormOption($0) }
      defaultValue = field.defaultValue.map { FormValue($0) }
    }
  }

  public nonisolated struct FormRequest: Identifiable, Equatable, Sendable {
    public var id: String
    public var sessionID: String
    public var title: String
    public var fields: [FormField]
    public var isQuestion: Bool
    public var isGlobal: Bool
    public var mcpServer: String?
    public var message: String?
    public var locationDirectory: String?

    init(_ form: OpenCodeFormRequest) {
      id = form.id
      sessionID = form.sessionID
      title = form.title
      fields = form.fields.map { FormField($0) }
      isQuestion = form.isQuestion
      isGlobal = form.isGlobal
      mcpServer = form.mcpServer
      message = form.message
      locationDirectory = form.locationDirectory
    }
  }

  public nonisolated struct PendingRequests: Equatable, Sendable {
    public var permissions: [PermissionRequest]
    public var forms: [FormRequest]

    init(_ pending: OpenCodePendingRequests) {
      permissions = pending.permissions.map { PermissionRequest($0) }
      forms = pending.forms.map { FormRequest($0) }
    }
  }

  public nonisolated enum PermissionReply: String, Equatable, Sendable {
    case once, always, reject

    var internalValue: OpenCodePermissionReply {
      switch self {
      case .once: .once
      case .always: .always
      case .reject: .reject
      }
    }
  }

  public nonisolated enum JSONValue: Equatable, Sendable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    init(_ value: OpenCodeJSONValue) {
      switch value {
      case .null: self = .null
      case let .bool(flag): self = .bool(flag)
      case let .number(number): self = .number(number)
      case let .string(text): self = .string(text)
      case let .array(values): self = .array(values.map { JSONValue($0) })
      case let .object(values): self = .object(values.mapValues { JSONValue($0) })
      }
    }
  }

  public nonisolated enum ContentEvent: Equatable, Sendable {
    case stepStarted(messageID: String)
    case stepStreamed(messageID: String)
    case stepEnded(messageID: String)
    case textStarted(messageID: String, ordinal: Int)
    case textDelta(messageID: String, ordinal: Int, delta: String, accumulatedText: String?)
    case textEnded(messageID: String, ordinal: Int, text: String)
    case reasoningStarted(messageID: String, ordinal: Int)
    case reasoningDelta(messageID: String, ordinal: Int)
    case reasoningEnded(messageID: String, ordinal: Int)
    case toolInputStarted(messageID: String, toolID: String, name: String)
    case toolInputDelta(messageID: String, toolID: String, delta: String)
    case toolInputEnded(messageID: String, toolID: String, text: String)
    case toolCalled(messageID: String, toolID: String, input: JSONValue)
    case toolProgress(messageID: String, toolID: String, metadata: [String: JSONValue])
    case toolSucceeded(
      messageID: String, toolID: String, output: [String], metadata: [String: JSONValue]
    )
    case toolFailed(
      messageID: String,
      toolID: String,
      error: String,
      errorType: String?,
      output: [String],
      metadata: [String: JSONValue]
    )

    init(_ event: OpenCodeLiveContentEvent) {
      switch event {
      case let .stepStarted(messageID):
        self = .stepStarted(messageID: messageID)
      case let .stepStreamed(messageID):
        self = .stepStreamed(messageID: messageID)
      case let .stepEnded(messageID):
        self = .stepEnded(messageID: messageID)
      case let .textStarted(messageID, ordinal):
        self = .textStarted(messageID: messageID, ordinal: ordinal)
      case let .textDelta(messageID, ordinal, delta, accumulatedText):
        self = .textDelta(
          messageID: messageID, ordinal: ordinal, delta: delta, accumulatedText: accumulatedText
        )
      case let .textEnded(messageID, ordinal, text):
        self = .textEnded(messageID: messageID, ordinal: ordinal, text: text)
      case let .reasoningStarted(messageID, ordinal):
        self = .reasoningStarted(messageID: messageID, ordinal: ordinal)
      case let .reasoningDelta(messageID, ordinal):
        self = .reasoningDelta(messageID: messageID, ordinal: ordinal)
      case let .reasoningEnded(messageID, ordinal):
        self = .reasoningEnded(messageID: messageID, ordinal: ordinal)
      case let .toolInputStarted(messageID, toolID, name):
        self = .toolInputStarted(messageID: messageID, toolID: toolID, name: name)
      case let .toolInputDelta(messageID, toolID, delta):
        self = .toolInputDelta(messageID: messageID, toolID: toolID, delta: delta)
      case let .toolInputEnded(messageID, toolID, text):
        self = .toolInputEnded(messageID: messageID, toolID: toolID, text: text)
      case let .toolCalled(messageID, toolID, input):
        self = .toolCalled(messageID: messageID, toolID: toolID, input: JSONValue(input))
      case let .toolProgress(messageID, toolID, metadata):
        self = .toolProgress(
          messageID: messageID,
          toolID: toolID,
          metadata: metadata.mapValues { JSONValue($0) }
        )
      case let .toolSucceeded(messageID, toolID, output, metadata):
        self = .toolSucceeded(
          messageID: messageID,
          toolID: toolID,
          output: output,
          metadata: metadata.mapValues { JSONValue($0) }
        )
      case let .toolFailed(messageID, toolID, error, errorType, output, metadata):
        self = .toolFailed(
          messageID: messageID,
          toolID: toolID,
          error: error,
          errorType: errorType,
          output: output,
          metadata: metadata.mapValues { JSONValue($0) }
        )
      }
    }
  }

  public nonisolated struct Shell: Identifiable, Equatable, Sendable {
    public var id: String
    public var command: String
    public var sessionID: String?
    public var isRunning: Bool

    init(_ shell: OpenCodeShell) {
      id = shell.id
      command = shell.command
      sessionID = shell.sessionID
      isRunning = shell.status == .running
    }
  }

  public nonisolated enum CatalogKind: Equatable, Sendable {
    case models, agents
  }

  public nonisolated enum Event: Equatable, Sendable {
    case connected
    case executionStarted(sessionID: String)
    case executionEnded(sessionID: String)
    case sessionCreated(sessionID: String, parentID: String?)
    case sessionRenamed(sessionID: String, title: String)
    case sessionMoved(sessionID: String, directory: String)
    case sessionViewChanged(sessionID: String, idleMilliseconds: Int64)
    case sessionDeleted(sessionID: String)
    case sessionArchiveChanged(sessionID: String, isArchived: Bool)
    case inputQueueChanged(sessionID: String, inputID: String?)
    case inputEnqueued(sessionID: String, inputID: String?)
    case inputCancelled(sessionID: String, inputID: String)
    case contentBatch(sessionID: String, events: [ContentEvent])
    case messageInvalidated(sessionID: String)
    case revertChanged(sessionID: String, messageID: String?, committed: Bool)
    case attentionChanged(askedSessionID: String?)
    case shellStarted(Shell)
    case shellEnded(shellID: String)
    case catalogChanged(CatalogKind, directory: String?)
    case other

    init(_ event: OpenCodeServerEvent) {
      switch event {
      case .connected:
        self = .connected
      case let .executionStarted(sessionID):
        self = .executionStarted(sessionID: sessionID)
      case let .executionEnded(sessionID):
        self = .executionEnded(sessionID: sessionID)
      case let .sessionCreated(sessionID, parentID):
        self = .sessionCreated(sessionID: sessionID, parentID: parentID)
      case let .sessionRenamed(sessionID, title):
        self = .sessionRenamed(sessionID: sessionID, title: title)
      case let .sessionMoved(sessionID, directory):
        self = .sessionMoved(sessionID: sessionID, directory: directory)
      case let .sessionViewChanged(sessionID, idle):
        self = .sessionViewChanged(sessionID: sessionID, idleMilliseconds: idle)
      case let .sessionDeleted(sessionID):
        self = .sessionDeleted(sessionID: sessionID)
      case let .sessionArchiveChanged(sessionID, isArchived):
        self = .sessionArchiveChanged(sessionID: sessionID, isArchived: isArchived)
      case let .inputQueueChanged(sessionID, inputID):
        self = .inputQueueChanged(sessionID: sessionID, inputID: inputID)
      case let .inputEnqueued(sessionID, input):
        self = .inputEnqueued(sessionID: sessionID, inputID: input?.id)
      case let .inputCancelled(sessionID, inputID):
        self = .inputCancelled(sessionID: sessionID, inputID: inputID)
      case let .contentBatch(sessionID, events):
        self = .contentBatch(
          sessionID: sessionID,
          events: events.map { ContentEvent($0) }
        )
      case let .messageInvalidated(sessionID):
        self = .messageInvalidated(sessionID: sessionID)
      case let .revertChanged(sessionID, messageID, committed):
        self = .revertChanged(sessionID: sessionID, messageID: messageID, committed: committed)
      case let .attentionChanged(askedSessionID):
        self = .attentionChanged(askedSessionID: askedSessionID)
      case let .shellStarted(shell):
        self = .shellStarted(Shell(shell))
      case let .shellEnded(shellID):
        self = .shellEnded(shellID: shellID)
      case let .catalogChanged(kind, directory):
        let scope: CatalogKind = switch kind {
        case .models: .models
        case .agents: .agents
        }
        self = .catalogChanged(scope, directory: directory)
      default:
        self = .other
      }
    }
  }

  private let server: OpenCodeServer

  /// Creates a client for one V2 server. Authorization follows the app: Basic
  /// authentication built from `username` and `password` (empty password sends
  /// no Authorization header), plus any custom headers.
  public init(
    url: URL,
    username: String = "opencode",
    password: String = "",
    headers: [Header] = []
  ) {
    server = OpenCodeServer(
      url: url.absoluteString,
      username: username,
      password: password,
      headers: headers.map { OpenCodeServer.Header(name: $0.name, value: $0.value) }
    )
  }

  /// Verifies the server answers as this V2 server with valid credentials.
  public func health() async throws(ClientError) {
    try ensureNotCancelled()
    do throws(OpenCodeClientError) {
      try await OpenCodeClient.requestHealth(server)
    } catch {
      throw ClientError(error)
    }
  }

  /// Lists unarchived root sessions, newest first. No arguments lists the first
  /// 50 sessions with an empty search.
  public func sessions(
    search: String = "",
    limit: Int = 50
  ) async throws(ClientError) -> [Session] {
    try ensureNotCancelled()
    do throws(OpenCodeClientError) {
      let sessions = try await OpenCodeClient.requestRootSessions(
        server,
        search: search,
        includeEmptySearch: true,
        limit: limit
      )
      return sessions.map { Session($0) }
    } catch {
      throw ClientError(error)
    }
  }

  /// Fetches one session by ID from REST.
  public func session(id: String) async throws(ClientError) -> Session {
    try ensureNotCancelled()
    do throws(OpenCodeClientError) {
      return Session(try await OpenCodeClient.requestGetSession(server, sessionID: id))
    } catch {
      throw ClientError(error)
    }
  }

  /// Creates a session in `directory`. A client-side ID is minted when `id` is
  /// nil and reused on retries, so a retry cannot create a second session.
  public func createSession(
    directory: String,
    id: String? = nil
  ) async throws(ClientError) -> Session {
    try ensureNotCancelled()
    @Dependency(\.serverID) var serverID
    let resolvedID = id ?? serverID.sessionID()
    do throws(OpenCodeClientError) {
      let session = try await OpenCodeClient.requestCreateSession(
        server,
        directory: directory,
        id: resolvedID
      )
      return Session(session)
    } catch {
      throw ClientError(error)
    }
  }

  /// Lists primary agents available in `directory` (or the server's default
  /// location when nil).
  public func agents(directory: String? = nil) async throws(ClientError) -> [Agent] {
    try ensureNotCancelled()
    do throws(OpenCodeClientError) {
      let agents = try await OpenCodeClient.requestPrimaryAgents(server, directory: directory)
      return agents.map { Agent($0) }
    } catch {
      throw ClientError(error)
    }
  }

  /// Switches the session's agent for its following turns. This is separate
  /// from prompting: if this fails or is refused, no prompt has been posted.
  public func switchAgent(sessionID: String, agent: String) async throws(ClientError) {
    try ensureNotCancelled()
    do throws(OpenCodeClientError) {
      try await OpenCodeClient.requestSwitchAgent(server, sessionID: sessionID, agent: agent)
    } catch {
      throw ClientError(error)
    }
  }

  /// Posts a text prompt and returns the stable message ID used on the wire.
  ///
  /// When `agent` is non-nil, the agent switch is posted first and awaited. A
  /// refused switch throws before any prompt request is made; cancellation
  /// between the two also prevents the prompt. Retries, including a supplied
  /// `messageID` or one minted here, reuse the same prompt ID. A response that
  /// may have been lost is read back before reporting an unconfirmed send.
  public func sendPrompt(
    sessionID: String,
    text: String,
    delivery: Delivery = .steer,
    agent: String? = nil,
    messageID: String? = nil
  ) async throws(ClientError) -> String {
    try ensureNotCancelled()
    if let agent {
      try await switchAgent(sessionID: sessionID, agent: agent)
    }
    try ensureNotCancelled()
    let result: Result<String, ClientError> = await NetworkRetry.$policy.withValue(
      NetworkRetry.currentPolicy(default: .send)
    ) {
      do throws(OpenCodeClientError) {
        return .success(try await OpenCodeClient.liveValue.sendPromptConfirming(
          server, sessionID, text, delivery.internalValue, messageID: messageID
        ))
      } catch {
        return .failure(ClientError(error))
      }
    }
    return try result.get()
  }

  /// Reads the session's authoritative transcript window from REST.
  public func transcript(
    sessionID: String,
    limit: Int = 40
  ) async throws(ClientError) -> [TranscriptItem] {
    try ensureNotCancelled()
    do throws(OpenCodeClientError) {
      let items = try await OpenCodeClient.requestTranscript(
        server,
        sessionID: sessionID,
        limit: limit
      )
      return items.map { TranscriptItem($0) }
    } catch {
      throw ClientError(error)
    }
  }

  /// Reads pending permission and form requests for the given sessions in one
  /// directory. This is location-scoped and boots that location's services on
  /// the server, so pass only the directory whose requests are needed.
  public func pendingRequests(
    sessionIDs: [String],
    directory: String
  ) async throws(ClientError) -> PendingRequests {
    try ensureNotCancelled()
    do throws(OpenCodeClientError) {
      let pending = try await OpenCodeClient.requestFamilyPendingRequests(
        server,
        sessionIDs: sessionIDs,
        directory: directory
      )
      return PendingRequests(pending)
    } catch {
      throw ClientError(error)
    }
  }

  public func pendingRequests(
    sessionID: String,
    directory: String
  ) async throws(ClientError) -> PendingRequests {
    try await pendingRequests(sessionIDs: [sessionID], directory: directory)
  }

  public func replyPermission(
    sessionID: String,
    requestID: String,
    reply: PermissionReply,
    message: String? = nil
  ) async throws(ClientError) {
    try ensureNotCancelled()
    do throws(OpenCodeClientError) {
      try await OpenCodeClient.requestReplyPermission(
        server,
        sessionID: sessionID,
        requestID: requestID,
        reply: reply.internalValue,
        message: message
      )
    } catch {
      throw ClientError(error)
    }
  }

  /// Replies to a permission form. For a global (`"global"`) form, `directory`
  /// supplies the `location[directory]` scope; it is ignored for session forms.
  public func replyForm(
    sessionID: String,
    formID: String,
    answer: [String: FormValue],
    directory: String? = nil
  ) async throws(ClientError) {
    try ensureNotCancelled()
    let mapped = answer.mapValues { $0.internalValue }
    do throws(OpenCodeClientError) {
      try await OpenCodeClient.liveValue.replyForm(
        server,
        sessionID,
        formID,
        mapped,
        directory: directory
      )
    } catch {
      throw ClientError(error)
    }
  }

  /// Dismisses a form. For a global form, pass its `directory`; a reason is
  /// sent as the `message` query parameter when non-nil.
  public func cancelForm(
    sessionID: String,
    formID: String,
    message: String? = nil,
    directory: String? = nil
  ) async throws(ClientError) {
    try ensureNotCancelled()
    do throws(OpenCodeClientError) {
      try await OpenCodeClient.liveValue.cancelForm(
        server,
        sessionID,
        formID,
        message,
        directory: directory
      )
    } catch {
      throw ClientError(error)
    }
  }

  /// Opens the server's V2 event stream. Events are notifications, not durable
  /// state: reconcile sessions, transcripts and pending requests through REST.
  /// The stream throws when the connection ends; callers own reconnect loops.
  /// Cancelling the consuming task or terminating the stream cancels the
  /// underlying connection.
  public func events() -> AsyncThrowingStream<Event, any Error> {
    let server = server
    return AsyncThrowingStream(bufferingPolicy: .bufferingNewest(EventBatcher.bufferCapacity)) { continuation in
      let upstream = OpenCodeClient.subscribeEvents(server)
      let task = Task {
        do {
          for try await event in upstream {
            continuation.yield(Event(event))
          }
          continuation.finish()
        } catch is CancellationError {
          continuation.finish()
        } catch let error as OpenCodeClientError {
          continuation.finish(throwing: ClientError(error))
        } catch {
          continuation.finish(throwing: ClientError(message: "The event stream ended."))
        }
      }
      continuation.onTermination = { _ in task.cancel() }
    }
  }

  private func ensureNotCancelled() throws(ClientError) {
    if Task.isCancelled { throw .cancelled }
  }
}

/// The package-owned error surfaced by `Client`. It preserves the app client's
/// failure classification without exposing internal transport types.
public nonisolated struct ClientError: Error, Equatable, Sendable {
  public var message: String
  public var statusCode: Int?
  public var retryAfter: TimeInterval?
  public var isUnsupported: Bool
  public var attempts: Int
  public var requestSettled: Bool
  public var isLocationMissing: Bool
  public var unconfirmedPromptID: String?
  public var urlErrorCode: Int?

  /// True when the operation ended because its task was cancelled.
  public var isCancelled: Bool {
    urlErrorCode == URLError.cancelled.rawValue
  }

  init(_ error: OpenCodeClientError) {
    message = error.message
    statusCode = error.statusCode
    retryAfter = error.retryAfter
    isUnsupported = error.isUnsupported
    attempts = error.attempts
    requestSettled = error.requestSettled
    isLocationMissing = error.isLocationMissing
    unconfirmedPromptID = error.unconfirmedPromptID
    urlErrorCode = error.urlErrorCode
  }

  fileprivate init(message: String, urlErrorCode: Int? = nil) {
    self.message = message
    statusCode = nil
    retryAfter = nil
    isUnsupported = false
    attempts = 1
    requestSettled = false
    isLocationMissing = false
    unconfirmedPromptID = nil
    self.urlErrorCode = urlErrorCode
  }

  static let cancelled = Self(message: "Cancelled", urlErrorCode: URLError.cancelled.rawValue)
}
