# AGENTS.md — guide for AI coding agents working on Citron

Citron is a native, open-source (MIT) IRC client for macOS. Read `docs/PLAN.md` for the roadmap and decisions.

## Who does what

Two agents work on this repo, with the maintainer (@ridzria) relaying between them:

| Who | Owns |
|---|---|
| **Claude** | Planning, architecture, Swift source code (IRCKit, SessionKit, app features) and their tests |
| **Codex** | Everything Xcode: project setup, build settings, signing, schemes, CI. Also git (commits, pushes, PRs) when a batch says so. Does not run the app |
| **Maintainer** | Opens the app in Xcode, tests it by hand, reports results to both agents |

### Workflow loop

1. Claude writes or changes Swift code and tests, then hands a summary to the maintainer.
2. Codex does the named batch in docs/CODEX-WORKPLAN.md and hands off a short summary.
3. The maintainer opens the app in Xcode and tests it.
4. Bugs and feedback go back to Claude (behaviour/code) or Codex (build/project).

Codex tasks come as numbered batches in `docs/CODEX-WORKPLAN.md` (see its "How Codex works" section). Do only the batch you're asked for. The user verifies every batch in Xcode before the next one starts.

Rules:
- **Don't rewrite another agent's in-progress work.** If something looks wrong, report it to the maintainer instead of changing it.
- **Never force-push to `main`** or rewrite published history.
- Keep `docs/PLAN.md` decisions as they are unless the maintainer changes them.
- When handing off, write a short summary for the maintainer: what changed, what was verified, what's left.

## Layout

```
App/Citron/                 SwiftUI app (macOS 26+)
Packages/CitronKit/         Swift package
  Sources/IRCKit/           IRC protocol: parsing, IRCv3 tags. NO UI imports.
  Tests/IRCKitTests/        Swift Testing tests
Config/Base.xcconfig        Shared settings; Config/Local.xcconfig (git-ignored) holds DEVELOPMENT_TEAM
Citron.xcodeproj            Xcode project
docs/PLAN.md                Roadmap and decisions
.github/workflows/ci.yml    CI on the `xcode-27` runner
```

## Build and test

```sh
swift test --package-path Packages/CitronKit     # protocol tests (fast, run these first)
xcodebuild -project Citron.xcodeproj -scheme Citron -destination 'generic/platform=macOS' CODE_SIGNING_ALLOWED=NO build
```

A change is done when both commands pass with no new warnings.

## Code rules

- Swift 6, strict concurrency. Types that cross threads are `Sendable`.
- `IRCKit` (and future `SessionKit`) import only Foundation/Network, never SwiftUI/AppKit.
- Every protocol change gets tests. Use Swift Testing (`import Testing`, `@Test`, `#expect`).
- Follow the IRCv3 specs (ircv3.net) and modern.ircdocs.horse. Link the spec in a doc comment when implementing a capability.
- No new third-party dependencies without the maintainer's approval (GRDB and Sparkle are already approved for later).
- No telemetry, no network calls except to IRC servers the user configured.

## Git conventions

- Branch from `main`: `feature/<short-name>`, `fix/<short-name>`.
- Commit messages: imperative summary ≤ 72 chars (`Add SASL PLAIN authentication`), blank line, details if needed.
- One logical change per commit; PRs should be small and pass CI before merge.
- Never commit: `Config/Local.xcconfig`, certificates, tokens, `.build/`.
