import Foundation
import Testing
@testable import OpenCodeCore

struct ClientTests {
  @Test func connectionDetailFiltersSystemErrorsButKeepsServerMessages() {
    #expect(ServerConnectionNotice.sanitizedDetail("NSURLErrorDomain Error -1009") == nil)
    #expect(ServerConnectionNotice.sanitizedDetail("  Model unavailable\n") == "Model unavailable")
  }

  @Test func healthSendsBasicAuthAndCustomHeaders() async throws {
    let fixture = WireFixture { request in
      request.route == "GET /api/info"
        ? .json(status: 200, body: #"{"version":"2.0.0","pid":7,"urls":[],"paths":{"tmp":"/tmp"}}"#)
        : .status(404)
    }
    defer { fixture.close() }
    let client = makeClient(
      fixture,
      headers: [Client.Header(name: "X-Test", value: "fixture")]
    )

    try await client.health()

    let request = try #require(fixture.requests.first)
    #expect(fixture.requests.count == 1)
    #expect(request.route == "GET /api/info")
    #expect(
      request.headers["Authorization"]
        == "Basic " + Data("user:secret".utf8).base64EncodedString()
    )
    #expect(request.headers["X-Test"] == "fixture")
  }

  @Test func healthMapsRejectedCredentials() async throws {
    let fixture = WireFixture { _ in
      .json(status: 401, body: #"{"message":"Unauthorized"}"#)
    }
    defer { fixture.close() }
    let client = makeClient(fixture)

    let error = await #expect(throws: ClientError.self) {
      try await client.health()
    }

    #expect(error?.statusCode == 401)
    #expect(error?.message == "The server rejected these credentials.")
    #expect(error?.attempts == 1)
    #expect(fixture.requests.count == 1)
  }

  @Test func sessionsListsRootsWithoutArguments() async throws {
    let live = #"{"id":"ses_live","projectID":"p","title":"Live","location":{"directory":"/work/app"},"time":{"updated":1000},"agent":"build"}"#
    let archived = #"{"id":"ses_archived","projectID":"p","title":"Old","location":{"directory":"/work/app"},"time":{"updated":2000,"archived":1500}}"#
    let fixture = WireFixture { request in
      request.route == "GET /api/session"
        ? .json(status: 200, body: "{\"data\":[\(live),\(archived)]}")
        : .status(404)
    }
    defer { fixture.close() }
    let client = makeClient(fixture)

    let count = try await client.sessions().count
    #expect(count == 1)
    let sessions = try await client.sessions()

    #expect(sessions.map(\.id) == ["ses_live"])
    let session = try #require(sessions.first)
    #expect(session.title == "Live")
    #expect(session.projectID == "p")
    #expect(session.directory == "/work/app")
    #expect(session.agent == "build")
    #expect(session.updatedAt == Date(timeIntervalSince1970: 1))
    #expect(!session.isArchived)

    #expect(fixture.requests.count == 2)
    let request = try #require(fixture.requests.first)
    #expect(request.route == "GET /api/session")
    #expect(request.queryValue("parentID") == "null")
    #expect(request.queryValue("archived") == "false")
    #expect(request.queryValue("order") == "desc")
    #expect(request.queryValue("limit") == "50")
    #expect(request.queryValue("search") == "")
    #expect(request.queryValue("location[directory]") == nil)
  }

  @Test func createSessionMintsStableIDAndRetriesIdempotently() async throws {
    let attempts = Locked(0)
    let fixture = WireFixture { request in
      guard request.route == "POST /api/session" else { return .status(404) }
      let attempt = attempts.withValue { count -> Int in
        count += 1
        return count
      }
      guard attempt > 1 else { return .failure(.networkConnectionLost) }
      let id = (try? request.json())?["id"] as? String ?? ""
      return .json(
        status: 200,
        body: "{\"data\":{\"id\":\"\(id)\",\"projectID\":\"p\",\"title\":\"New\",\"location\":{\"directory\":\"/work/app\"},\"time\":{\"updated\":1000}}}"
      )
    }
    defer { fixture.close() }
    let client = makeClient(fixture)

    let session = try await withImmediateRetries {
      try await client.createSession(directory: "/work/app")
    }

    #expect(session.id.hasPrefix("ses_"))
    #expect(session.title == "New")
    #expect(session.directory == "/work/app")
    let requests = fixture.requests
    #expect(requests.map(\.route) == ["POST /api/session", "POST /api/session"])
    let bodies = try requests.map { try $0.json() }
    #expect(bodies.map { $0["id"] as? String } == [session.id, session.id])
    for body in bodies {
      let location = try #require(body["location"] as? NSDictionary)
      #expect(location["directory"] as? String == "/work/app")
    }
  }

  @Test func agentsUsesDirectoryAndSwitchesAgent() async throws {
    let fixture = WireFixture { request in
      switch request.route {
      case "GET /api/agent":
        return .json(
          status: 200,
          body: #"{"data":[{"id":"build","name":"Build","mode":"primary"},{"id":"plan","name":"Plan","mode":"all"},{"id":"explore","name":"Explore","mode":"subagent"},{"id":"secret","name":"Secret","mode":"primary","hidden":true}]}"#
        )
      case "POST /api/session/ses_1/agent":
        return .status(204)
      default:
        return .status(404)
      }
    }
    defer { fixture.close() }
    let client = makeClient(fixture)

    let agents = try await client.agents(directory: "/work/app")
    #expect(agents.map(\.id) == ["build", "plan"])
    #expect(agents.map(\.name) == ["Build", "Plan"])
    #expect(agents.map(\.mode) == ["primary", "all"])

    try await client.switchAgent(sessionID: "ses_1", agent: "plan")

    #expect(fixture.requests.map(\.route) == [
      "GET /api/agent", "POST /api/session/ses_1/agent",
    ])
    let listing = try #require(fixture.requests.first)
    #expect(listing.queryValue("location[directory]") == "/work/app")
    let switchRequest = try #require(fixture.requests.last)
    let switchBody = try switchRequest.json()
    #expect(switchBody["agent"] as? String == "plan")
  }

  @Test func sendPromptSwitchesAgentBeforePostingPrompt() async throws {
    let fixture = WireFixture { request in
      switch request.route {
      case "POST /api/session/ses_1/agent":
        return .status(204)
      case "POST /api/session/ses_1/prompt":
        return .json(status: 200, body: "{}")
      default:
        return .status(404)
      }
    }
    defer { fixture.close() }
    let client = makeClient(fixture)

    let messageID = try await client.sendPrompt(
      sessionID: "ses_1",
      text: "Hello",
      delivery: .queue,
      agent: "plan",
      messageID: "msg_fixed"
    )

    #expect(messageID == "msg_fixed")
    #expect(fixture.requests.map(\.route) == [
      "POST /api/session/ses_1/agent", "POST /api/session/ses_1/prompt",
    ])
    let agentBody = try fixture.requests[0].json()
    #expect(agentBody["agent"] as? String == "plan")
    let promptBody = try fixture.requests[1].json()
    #expect(promptBody["id"] as? String == "msg_fixed")
    #expect(promptBody["text"] as? String == "Hello")
    #expect(promptBody["delivery"] as? String == "queue")
  }

  @Test func sendPromptNeverPostsAfterRefusedSwitch() async throws {
    let fixture = WireFixture { request in
      switch request.route {
      case "POST /api/session/ses_1/agent":
        return .json(status: 403, body: #"{"message":"Refused"}"#)
      case "POST /api/session/ses_1/prompt":
        return .status(200)
      default:
        return .status(404)
      }
    }
    defer { fixture.close() }
    let client = makeClient(fixture)

    let error = await #expect(throws: ClientError.self) {
      _ = try await client.sendPrompt(sessionID: "ses_1", text: "Hello", agent: "plan")
    }

    #expect(error?.statusCode == 403)
    #expect(fixture.requests.map(\.route) == ["POST /api/session/ses_1/agent"])
  }

  @Test func sendPromptReusesMintedMessageIDAcrossRetries() async throws {
    let attempts = Locked(0)
    let fixture = WireFixture { request in
      guard request.route == "POST /api/session/ses_1/prompt" else { return .status(404) }
      let attempt = attempts.withValue { count -> Int in
        count += 1
        return count
      }
      guard attempt > 1 else { return .failure(.networkConnectionLost) }
      return .json(status: 200, body: "{}")
    }
    defer { fixture.close() }
    let client = makeClient(fixture)

    let messageID = try await withImmediateRetries {
      try await client.sendPrompt(sessionID: "ses_1", text: "Hello")
    }

    #expect(messageID.hasPrefix("msg_"))
    let requests = fixture.requests
    #expect(requests.map(\.route) == [
      "POST /api/session/ses_1/prompt", "POST /api/session/ses_1/prompt",
    ])
    let ids = try requests.map { try #require($0.json()["id"] as? String) }
    #expect(ids == [messageID, messageID])
    let firstBody = try requests[0].json()
    #expect(firstBody["delivery"] as? String == "steer")
  }

  @Test func transcriptReadsAndDecodesMessages() async throws {
    let fixture = WireFixture { request in
      request.route == "GET /api/session/ses_1/message"
        ? .json(
          status: 200,
          body: #"{"data":[{"id":"msg_a1","type":"assistant","time":{"created":2},"content":[{"type":"text","text":"Hello from fixture"}]},{"id":"msg_2","type":"user","time":{"created":1},"text":"Hi"}]}"#
        )
        : .status(404)
    }
    defer { fixture.close() }
    let client = makeClient(fixture)

    let items = try await client.transcript(sessionID: "ses_1", limit: 3)

    #expect(items.map(\.id) == ["msg_2", "msg_a1-text-0"])
    #expect(items.map(\.kind) == [.user, .assistant])
    #expect(items.map(\.text) == ["Hi", "Hello from fixture"])
    let request = try #require(fixture.requests.first)
    #expect(fixture.requests.count == 1)
    #expect(request.route == "GET /api/session/ses_1/message")
    #expect(request.queryValue("order") == "desc")
    #expect(request.queryValue("limit") == "3")
  }

  @Test func pendingRequestsFilterAndScopeToDirectory() async throws {
    let fixture = WireFixture { request in
      switch request.route {
      case "GET /api/permission/request":
        return .json(
          status: 200,
          body: #"{"data":[{"id":"per_1","sessionID":"ses_1","action":"bash","resources":["ls"],"save":["bash"]},{"id":"per_2","sessionID":"ses_2","action":"edit","resources":["a.txt"]}]}"#
        )
      case "GET /api/form":
        return .json(
          status: 200,
          body: #"{"location":{"directory":"/work/app"},"data":[{"id":"frm_1","sessionID":"ses_1","title":"Choose","metadata":{"kind":"question"},"fields":[{"key":"db","type":"string","title":"Database","required":true,"options":[{"value":"pg","label":"Postgres"},{"value":"sqlite","label":"SQLite"}]}]},{"id":"frm_other","sessionID":"ses_2","title":"Other","fields":[]},{"id":"frm_global","sessionID":"global","title":"Access","metadata":{"server":"github"},"fields":[]}]}"#
        )
      default:
        return .status(404)
      }
    }
    defer { fixture.close() }
    let client = makeClient(fixture)

    let pending = try await client.pendingRequests(sessionIDs: ["ses_1"], directory: "/work/app")

    #expect(pending.permissions.map(\.id) == ["per_1"])
    let permission = try #require(pending.permissions.first)
    #expect(permission.sessionID == "ses_1")
    #expect(permission.action == "bash")
    #expect(permission.resources == ["ls"])
    #expect(permission.save == ["bash"])

    #expect(pending.forms.map(\.id) == ["frm_1", "frm_global"])
    let form = try #require(pending.forms.first)
    #expect(form.title == "Choose")
    #expect(form.isQuestion)
    let field = try #require(form.fields.first)
    #expect(field.key == "db")
    #expect(field.type == "string")
    #expect(field.title == "Database")
    #expect(field.isRequired)
    #expect(field.options?.map(\.value) == ["pg", "sqlite"])
    #expect(field.options?.map(\.label) == ["Postgres", "SQLite"])
    let global = try #require(pending.forms.last)
    #expect(global.isGlobal)
    #expect(global.mcpServer == "github")
    #expect(global.locationDirectory == "/work/app")

    let reads = fixture.requests.filter {
      $0.path == "/api/permission/request" || $0.path == "/api/form"
    }
    #expect(reads.count == 2)
    #expect(reads.allSatisfy { $0.queryValue("location[directory]") == "/work/app" })
  }

  @Test func permissionAndFormRepliesUseExpectedRoutesAndPayloads() async throws {
    let fixture = WireFixture { _ in .status(204) }
    defer { fixture.close() }
    let client = makeClient(fixture)

    try await client.replyPermission(
      sessionID: "ses_1",
      requestID: "per_1",
      reply: .reject,
      message: "Don’t run that"
    )
    try await client.replyForm(
      sessionID: "global",
      formID: "frm_global",
      answer: [
        "mode": .string("anon"),
        "count": .number(2),
        "ok": .boolean(true),
        "tags": .strings(["a", "b"]),
      ],
      directory: "/work/app"
    )
    try await client.cancelForm(
      sessionID: "global",
      formID: "frm_global",
      message: "Skip",
      directory: "/work/app"
    )
    try await client.replyForm(
      sessionID: "ses_1",
      formID: "frm_1",
      answer: ["q0": .string("Ship")]
    )

    let requests = fixture.requests
    #expect(requests.map(\.route) == [
      "POST /api/session/ses_1/permission/per_1/reply",
      "POST /api/session/global/form/frm_global/reply",
      "DELETE /api/session/global/form/frm_global",
      "POST /api/session/ses_1/form/frm_1/reply",
    ])

    let permissionBody = try requests[0].json()
    #expect(permissionBody["decision"] as? String == "reject")
    #expect(permissionBody["message"] as? String == "Don’t run that")

    #expect(requests[1].queryValue("location[directory]") == "/work/app")
    let formBody = try requests[1].json()
    let answer = try #require(formBody["answer"] as? NSDictionary)
    #expect(answer["mode"] as? String == "anon")
    #expect(answer["count"] as? Double == 2)
    #expect(answer["ok"] as? Bool == true)
    #expect(answer["tags"] as? [String] == ["a", "b"])

    #expect(requests[2].queryValue("location[directory]") == "/work/app")
    #expect(requests[2].queryValue("message") == "Skip")

    #expect(requests[3].queryValue("location[directory]") == nil)
    let sessionFormBody = try requests[3].json()
    let sessionAnswer = try #require(sessionFormBody["answer"] as? NSDictionary)
    #expect(sessionAnswer["q0"] as? String == "Ship")
  }

  @Test func eventStreamDecodesEventsAndCancellationEndsIt() async throws {
    let frames = [
      #"data: {"type":"server.connected","data":{}}"#,
      #"data: {"type":"permission.asked","data":{"sessionID":"ses_1","id":"per_1"}}"#,
      #"data: {"type":"session.text.ended","data":{"sessionID":"ses_1","assistantMessageID":"msg_1","ordinal":0,"text":"Hello"}}"#,
      #"data: {"type":"permission.replied","data":{"sessionID":"ses_1"}}"#,
    ]
    .map { $0 + "\n\n" }
    .joined()
    let fixture = WireFixture { request in
      request.route == "GET /api/event"
        ? .open(status: 200, body: frames)
        : .status(404)
    }
    defer { fixture.close() }
    let client = makeClient(fixture)
    let received = Locked<[Client.Event]>([])
    let finished = Locked(false)

    let consumer = Task {
      do {
        for try await event in client.events() {
          received.withValue { $0.append(event) }
        }
      } catch {
      }
      finished.withValue { $0 = true }
    }

    let arrived = await waitUntil { received.withValue { $0.count >= 4 } }
    #expect(arrived)
    let events = received.withValue { $0 }
    #expect(events == [
      .connected,
      .attentionChanged(askedSessionID: "ses_1"),
      .contentBatch(
        sessionID: "ses_1",
        events: [.textEnded(messageID: "msg_1", ordinal: 0, text: "Hello")]
      ),
      .attentionChanged(askedSessionID: nil),
    ])
    #expect(fixture.requests.map(\.route) == ["GET /api/event"])

    consumer.cancel()
    let stopped = await waitUntil { finished.withValue { $0 } }
    #expect(stopped)
    #expect(await waitUntil { fixture.stoppedRequests > 0 })
  }

  @Test func cancellingHealthRequestEndsWithCancellationError() async throws {
    let fixture = WireFixture { _ in .silent }
    defer { fixture.close() }
    let client = makeClient(fixture)

    let request = Task<Result<Void, ClientError>, Never> {
      do throws(ClientError) {
        try await client.health()
        return .success(())
      } catch {
        return .failure(error)
      }
    }
    let started = await waitUntil { !fixture.requests.isEmpty }
    #expect(started)

    request.cancel()
    let result = await request.value
    switch result {
    case .success:
      Issue.record("Cancelled health request unexpectedly succeeded")
    case let .failure(error):
      #expect(error.isCancelled)
      #expect(error.statusCode == nil)
    }
  }
}

private nonisolated func makeClient(
  _ fixture: WireFixture,
  username: String = "user",
  password: String = "secret",
  headers: [Client.Header] = []
) -> Client {
  Client(
    url: URL(string: fixture.server.url)!,
    username: username,
    password: password,
    headers: headers
  )
}

private nonisolated func withImmediateRetries<T: Sendable>(
  _ operation: @Sendable () async throws -> T
) async throws -> T {
  let policy = RetryPolicy(
    maxAttempts: 2,
    baseDelay: .zero,
    maxDelay: .zero,
    retryWindow: .seconds(5),
    waitsForNetwork: false
  )
  return try await NetworkRetry.$policy.withValue(policy) {
    try await NetworkRetry.$environment.withValue(.online()) {
      try await operation()
    }
  }
}

private nonisolated func waitUntil(
  _ condition: @escaping @Sendable () -> Bool
) async -> Bool {
  for _ in 0..<200 {
    if condition() { return true }
    try? await Task.sleep(for: .milliseconds(10))
  }
  return condition()
}

private nonisolated final class Locked<Value>: @unchecked Sendable {
  private let lock = NSLock()
  private var storage: Value

  init(_ value: Value) {
    storage = value
  }

  func withValue<Result>(_ body: (inout Value) -> Result) -> Result {
    lock.lock()
    defer { lock.unlock() }
    return body(&storage)
  }
}
