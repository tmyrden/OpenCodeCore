# OpenCodeCore

OpenCodeCore is an unofficial Swift client for OpenCode V2 servers. Use it
to build an iOS interface for browsing sessions, sending prompts, streaming
events, and answering permission requests.

Extracted from [`anomalyco/opencode-mobile`](https://github.com/anomalyco/opencode-mobile)
and distributed under the [MIT license](LICENSE).

## Requirements

- Swift 6.2 or later and an iOS 26 or newer SDK
- An app targeting iOS 26 or later
- An OpenCode V2 server

## Installation

Add the remote package at the desired release tag:

```swift
.package(url: "https://github.com/tmyrden/OpenCodeCore.git", exact: "0.587.1")
```

Link the product in your target:

```swift
.product(name: "OpenCodeCore", package: "OpenCodeCore")
```

## Read a session transcript

Pass the server’s base URL without `/api`. This example checks the connection
and counts the items returned for the first top-level session.

```swift
import Foundation
import OpenCodeCore

func inspectServer(url: URL, password: String) async throws {
    let client = Client(url: url, password: password)
    try await client.health()

    let sessions = try await client.sessions()
    guard let session = sessions.first else { return }
    let transcript = try await client.transcript(sessionID: session.id)

    print("Session:", session.id, "items:", transcript.count)
}
```

## Authentication

Basic authentication defaults to user `opencode`. An empty password disables
Basic authentication. Pass custom `Client.Header` values through `headers:`.
Use HTTPS to protect credentials in transit. The app manages credential storage.

## Sending prompts and retrying writes

`sendPrompt` returns a message ID, not the completed response. The client
reuses IDs across transport retries. For manual retries, reuse the original
`id:` for `createSession` or `messageID:` for `sendPrompt`. If the error
includes `ClientError.unconfirmedPromptID`, check the transcript for that ID
before resending.

`sendPrompt(agent:)` first awaits `switchAgent(sessionID:agent:)`. A refused or
failed switch throws and never posts the prompt. Serialize switches and sends
per session.

## Events and pending requests

`events()` is a best-effort `AsyncThrowingStream` of bounded live notifications,
not durable state. Iterate it in a cancellable task. Reconnect after the stream
ends and reconcile through REST; do not apply deltas twice or discard
provisional rows solely because they fall outside the fetched transcript
window. Keep the last pending snapshot when a refresh fails.

`pendingRequests(...)` is location-scoped and may start services and MCP
processes on the server, so pass only active directories. Answer requests with
`replyPermission`, `replyForm`, or `cancelForm`; for global forms pass
`directory:` to scope the reply.

## Maintainer documentation

Generator, installation, verification, and fixture instructions live in
[`Tools/sync/README.md`](Tools/sync/README.md).
