# Contributing to SignaKit Flags — Swift SDK

## Requirements

- Xcode 15+ or Swift 5.9+
- macOS 13+

## Getting Started

```bash
git clone https://github.com/SignaKit/flags-swift.git
cd flags-swift
swift build
```

## Running Tests

```bash
swift test
```

Or open the package in Xcode (`open Package.swift`) and use `Cmd+U`.

## Project Structure

```
Sources/SignaKitFlags/
  SignaKitFlags.swift       # Public entry point / factory
  SignaKitClient.swift      # Main client — flag resolution public API
  Evaluator.swift           # Flag evaluation algorithm
  AudienceMatcher.swift     # Audience rule matching
  Hasher.swift              # MurmurHash3 for deterministic user bucketing
  BotDetection.swift        # Bot detection (100+ regex patterns)
  ConfigManager.swift       # Config fetching, ETag caching, polling
  Models.swift              # All data models and types
  Constants.swift           # SDK-wide constants

Tests/SignaKitFlagsTests/
  HasherTests.swift
  AudienceMatcherTests.swift
  EvaluatorTests.swift
  ConfigManagerTests.swift
  SignaKitClientTests.swift
  Fixtures/                 # Shared test config and flag fixtures
```

## Making Changes

1. Fork the repo and create a branch from `main`.
2. Make your changes. Add or update tests to cover them.
3. Run `swift test` — all tests must pass.
4. Open a pull request against `main`.

## Releasing

Releases are triggered automatically when the `VERSION` file is updated on `main`. To cut a release:

1. Update `VERSION` (e.g. `1.0.1`).
2. Open a PR with the version bump.
3. Merge — the publish workflow will create and push the `vX.Y.Z` git tag.

Swift Package Manager users resolve the package directly from the tag, so no registry publish is needed.

## Coding Conventions

- Follow Swift API Design Guidelines.
- Use `async`/`await` for all async operations — no completion handlers.
- Keep public API surface minimal; mark internals `internal` or `private`.
- No external dependencies — the package must remain dependency-free.

## Reporting Issues

Open an issue on GitHub with a description of the bug or feature request. For security vulnerabilities, email security@signakit.com instead of opening a public issue.
