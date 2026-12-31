# Extractor and sync tools

`Tools/sync/` contains the generator, installer, verifier, and fixture checks
used to produce `OpenCodeCore` from upstream `anomalyco/opencode-mobile`. These
tools are not package dependencies.

Generation and installation are plain Python 3.10+ and work without macOS.
Verification and fixture compile checks require macOS with Xcode 27, an iOS
simulator runtime, Python 3.10+, Git, `xcodebuildmcp` (tested with 2.7), and
SwiftPM access to GitHub or cached dependencies. Tests use scripted HTTP
responses; no OpenCode server, account, signing team, or live agent is needed.

## Generate a candidate

Pass an explicit upstream mobile checkout path outside this repository and a
tag; only committed inputs are read:

```sh
Tools/sync/sync --source /path/to/opencode-mobile --ref ios/v0.590.1 \
  --output /path/to/OpenCodeCore-candidate --generate-only
```

`--generate-only` creates a new output directory only (it refuses an existing
path), skips verification, and never reports a verified release. It has been
tested on Linux with Python 3.12. Relative `--source` and `--output` paths
resolve against the caller's working directory.

`Tools/sync/manifest.json` adds support files to the recursive
`ios/OpenCode/Server/**/*.swift` mirror. `Tools/sync/adapt.py` extracts pure
declarations and removes app presentation hooks. Fix drift in
`Tools/sync/adapt.py` or `Tools/sync/template/`, never in the generated tree.
The generated `.shadow-client.json` records top-level `tag`, peeled `commit`,
upstream `repository` (`https://github.com/anomalyco/opencode-mobile.git`),
generator input digests, and output SHA-256 digests without private checkout
paths.

The extractor directory is relocatable: copy it and run its `sync` with
explicit paths from any working directory, including paths containing spaces.

## Install into the repository

```sh
Tools/sync/install /path/to/OpenCodeCore-candidate /path/to/OpenCodeCore
```

Arguments are the generated candidate directory and a clean existing Git
repository root. Installation writes only `Package.swift`,
`Sources/OpenCodeCore/`, `Tests/OpenCodeCoreTests/`, `LICENSE`, and
`.shadow-client.json`, preserving `.git`, `Tools/`, docs, and all other
human-owned files. It tracks the previous generated inventory from the
provenance file, removes obsolete owned files and empty directories, and
rejects collisions, path escapes, symlinks, and modified managed files. A
failed check leaves the repository unchanged.

## Verify on macOS

Run a full sync without `--generate-only` to verify a disposable output tree:

```sh
Tools/sync/sync --source /path/to/opencode-mobile --ref ios/v0.590.1 \
  --output "$PWD/OpenCodeCore-package" --local-simulator "$SIM_UDID"
```

Select an **idle, shut-down** iOS 26+ simulator from
`xcodebuildmcp simulator list` and pass `--local-simulator "$SIM_UDID"`.
Alternatively, pass `--runner 'my-lease --'` for a custom command prefix that
exports `SIM_UDID` and owns simulator cleanup. Verification uses the
disposable output-tree swap only and never swaps the repository root. After a
successful sync, it runs the package tests and links a Release dynamic library
in an isolated standalone consumer with fresh DerivedData.

## Fixture checks

```sh
Tools/sync/check-fixtures --source /path/to/opencode-mobile --ref ios/v0.590.1
```

Fixture checks build disposable Git repositories from the supplied source path
and tag, then cover nested add/rename/delete, dirty input isolation,
deterministic reruns, stale adapters, symlink inputs, collisions, ownership,
and install safety. Add `--local-simulator "$SIM_UDID"` (or
`--verified <verified-package>`) to compile an intentionally broken revision
and confirm the previous package survives.

Keep Xcode workspace files, DerivedData, and build products out of commits.
