---
name: opencode-core
description: Regenerate, install and verify the standalone OpenCodeCore iOS Swift package from explicit upstream mobile sources.
---

Read `README.md` (or `../../../README.md` from this skill).

- Require an explicit `--source <mobile-checkout>` outside this repository and
  an explicit `--ref <tag>`. Only committed inputs are read.
- Copy the extractor directory to relocate it; resolve relative paths from the
  caller's working directory.
- Generate a fresh candidate with
  `Tools/sync/sync --source <mobile-checkout> --ref <tag> --output <new-dir> --generate-only`.
  This creates a new directory only, needs no macOS verification and never
  reports a verified package.
- Materialize with `Tools/sync/install <candidate-dir> <clean-repo-root>`.
  It manages only `Package.swift`, `Sources/OpenCodeCore/`,
  `Tests/OpenCodeCoreTests/`, `LICENSE` and `.shadow-client.json`; never swap
  the repository root and preserve human-owned files.
- Verify on macOS with the default lease runner or `--local-simulator` on an
  authorized idle simulator. Repair extraction drift in `manifest.json`,
  `adapt.py` or `template/`, never in generated output.
- Run `Tools/sync/check-fixtures --source <mobile-checkout> --ref <tag>` for
  disposable fixture checks. Report provenance tag, commit, repository, nonzero
  passing tests and Release link evidence.
