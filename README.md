# OpenCodeCore

An unofficial, standalone Swift 6 client for the OpenCode V2 server on iOS 26+.
The client and its offline tests are extracted from the upstream
[`anomalyco/opencode-mobile`](https://github.com/anomalyco/opencode-mobile)
repository, preserving the upstream MIT `LICENSE` in the generated package.
Repository owner: `tmyrden` (`https://github.com/tmyrden/OpenCodeCore.git`).

Core owns the existing client, public models, authentication, transport,
retries, wire decoding and extractor. The package is a regular Swift package
whose product and module are both `OpenCodeCore`.

## Use in an iOS project

In Xcode add the package directory as a local package and link `OpenCodeCore`.
With SwiftPM use:

```swift
.package(path: "../OpenCodeCore")
```

and the target dependency:

```swift
.product(name: "OpenCodeCore", package: "OpenCodeCore")
```

For URL-based SwiftPM consumption use
`https://github.com/tmyrden/OpenCodeCore.git` at a published version tag. See
`Tools/sync/consumer/` for a standalone consumer that keeps its own package
independent of the extractor.

```swift
import Foundation
import OpenCodeCore

func start(url: URL, password: String, directory: String) async throws {
    let client = Client(url: url, password: password)
    try await client.health()
    let agents = try await client.agents(directory: directory)
    let session = try await client.createSession(directory: directory)
    _ = try await client.sendPrompt(sessionID: session.id, text: "Describe this project",
                                    agent: agents.first?.id)
    // Admission isn't completion; refresh again as events arrive.
    _ = try await client.transcript(sessionID: session.id)
}
```

Use a trusted HTTPS origin. Basic auth defaults to user `opencode`; an empty
password omits Basic auth. `headers:` accepts custom `Client.Header` values.
`sessions()` lists roots; `session(id:)` reads one session. `switchAgent` is a
separate operation: `sendPrompt(agent:)` awaits it and won't post after refusal.
Serialize switches and sends per session. Client-generated IDs survive transport
retries. For manual retries reuse the same `id:` or `messageID:`; reconcile
`ClientError.unconfirmedPromptID` before resending.

Iterate `for try await event in client.events()` in a cancellable task.
Events are bounded hints and live projections. Reconnect after disconnect and
refresh from REST; don't append deltas twice or discard provisional rows just
because they're outside the fetched window. Keep the last pending snapshot on
read failure. Use `pendingRequests(sessionID:directory:)` only for active
locations: each directory can start services and MCP processes. Answer with
`replyPermission`, `replyForm` or `cancelForm`; pass `locationDirectory` for
global forms.

No UI, Markdown rendering (text stays raw), image cache, durable outbox,
queued agent scheduling, app diagnostics journal, browser, push, voice service,
device MCP, automatic reconnect or credential persistence.

## Extractor tools

`Tools/sync/` contains the generator, installer, verifier and disposable Git
fixture checks. They are not package dependencies. Requirements on macOS are
Xcode 27 with an iOS simulator runtime, Python 3.10+, Git and `xcodebuildmcp`
(tested with 2.7). SwiftPM needs access to GitHub or cached dependencies. The
tests use scripted HTTP responses, not an OpenCode server, account, signing team
or live agent. Generation and installation are plain Python and work without
macOS; only verification needs macOS.

### Generate a candidate

Require an explicit upstream mobile checkout path outside this repository, and
only committed inputs are read:

```sh
Tools/sync/sync --source /path/to/opencode-mobile --ref ios/v0.587.1 \
  --output /path/to/OpenCodeCore-candidate --generate-only
```

`--generate-only` creates a new output directory only (it refuses an existing
path), does not run a verifier and never reports a verified release. It works
on Linux with Python 3.12. Relative `--source` and `--output` paths resolve
against the caller's working directory.

`Tools/sync/manifest.json` adds support files to the recursive
`ios/OpenCode/Server/**/*.swift` mirror; `Tools/sync/adapt.py` extracts pure
declarations and removes app presentation hooks. Fix drift there or in
`Tools/sync/template/`, never in the generated tree. The generated
`.shadow-client.json` records top-level `tag`, peeled `commit`, upstream
`repository` (`https://github.com/anomalyco/opencode-mobile.git`), generator
input digests and output SHA-256 digests without private checkout paths.

The extractor directory is relocatable: copy it and run its `sync` with explicit
paths from any working directory, including paths containing spaces.

### Install into the repository

```sh
Tools/sync/install /path/to/OpenCodeCore-candidate /path/to/OpenCodeCore
```

Arguments are the generated candidate directory and a clean existing Git
repository root. Installation materializes only `Package.swift`,
`Sources/OpenCodeCore/`, `Tests/OpenCodeCoreTests/`, `LICENSE` and
`.shadow-client.json`, preserving `.git`, `Tools/`, docs and all other
human-owned files. It tracks the previous generated inventory from the
provenance file, removes obsolete owned files and prunes their empty
directories, and rejects collisions, path escapes, symlinks and modified
managed files. A failed check leaves the repository unchanged.

### Verify a disposable package on macOS

For the default team lease runner (`~/bin/mac-sim-lease --`):

```sh
Tools/sync/sync --source /path/to/opencode-mobile --ref ios/v0.587.1 \
  --output "$PWD/OpenCodeCore-package"
```

On a personal Mac without the lease service, select an **idle, shut-down**
simulator from `xcodebuildmcp simulator list` and pass
`--local-simulator "$SIM_UDID"`; or pass `--runner 'my-lease --'` for a custom
lease command prefix that exports `SIM_UDID` and owns cleanup. This mode uses
the existing owned-directory swap for disposable output trees only and never
swaps the repository root. After a successful sync it runs the package tests
and links a Release dynamic library in an isolated standalone consumer with
fresh DerivedData.

### Fixture checks

```sh
Tools/sync/check-fixtures --source /path/to/opencode-mobile --ref ios/v0.587.1
```

Fixture checks build disposable Git repositories from the supplied source path
and tag, then cover nested add/rename/delete, dirty input isolation,
deterministic reruns, stale adapters, symlink inputs, collisions, ownership and
install safety. Add `--local-simulator "$SIM_UDID"` (or
`--verified <verified-package>`) to compile an intentionally broken revision
and confirm that the previous package survives.

Keep Xcode workspace files, DerivedData and build products out of commits.
