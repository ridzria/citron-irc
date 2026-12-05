# Codex work plan — Citron

Prepared by Claude, 2 December 2026. Specs come from docs/PLAN.md and AGENTS.md. **The user verifies every batch in Xcode before the next one starts.**

## How Codex works on this project (paste once at the start of each Codex session)

> You are implementing pre-specified changes in the Citron project (native macOS IRC client, MIT). Follow AGENTS.md for ownership and code rules.
> 1. Do **one batch only**, the one I name. Stop when it's done.
> 2. The spec for the batch is in docs/CODEX-WORKPLAN.md and the doc it cites. Read docs/PLAN.md once per session for context. Read only the sections the batch cites and the files you edit. If the batch and PLAN.md disagree, stop and report it.
> 3. You own everything Xcode (project, build settings, signing config, schemes, CI) and git. **Do not change Swift logic in `Packages/` or app behaviour** unless the batch says so. If a Swift file fails to compile, report the full error instead of rewriting it, unless the fix is one obvious line (then say exactly what you changed).
> 4. **Do not run the app or the Simulator.** The user opens and tests in Xcode. Run `swift test` or `xcodebuild` only when the batch says to.
> 5. Smallest change that meets the spec. No refactors, no renames, no new dependencies. Keep existing code style.
> 6. Never commit `Config/Local.xcconfig`, certificates, tokens or `Citron.xcodeproj` user data (`xcuserdata/`). Never force-push to `main`.
> 7. **Commit and push only when the batch says so.** When finished, reply with a short handoff: files changed, what the user should open and check in Xcode, and anything you could not do. Nothing else.

## Batch order (highest priority first)

### Batch 1a — Xcode project the user can open and run
**Status:** Done 2026-12-02. Tests pass (22/22); project settings verified in the committed Xcode project by Batch 1c.

Spec: PLAN.md §3 (Tech stack). Files: `project.yml`, `Config/Base.xcconfig`, `.gitignore`, `README.md` (Building section), `AGENTS.md` (Layout / Build sections), `.github/workflows/ci.yml`.
- App sources: `App/Citron/` (`CitronApp.swift`, `ContentView.swift`). Linked to the local package `Packages/CitronKit`, product `IRCKit`.
- Choose one: keep XcodeGen (`project.yml`, generated `.xcodeproj` stays git-ignored), **or** switch to a committed `Citron.xcodeproj` (then delete `project.yml`, remove `*.xcodeproj` from `.gitignore`, drop the XcodeGen steps from README, AGENTS.md and CI). Say which you chose and why in the handoff.
- Settings: macOS deployment target **26.0**; Release builds Universal (arm64 + x86_64); bundle ID `io.github.ridzria.citron`; display name `Citron`; hardened runtime on; Swift 6 language mode with strict concurrency `complete`; `MARKETING_VERSION` 0.0.1, `CURRENT_PROJECT_VERSION` 1.
- Signing: automatic, with `DEVELOPMENT_TEAM` read from git-ignored `Config/Local.xcconfig` via `#include?` in `Config/Base.xcconfig`. Create `Config/Local.xcconfig` locally with the user's team ID if they give it to you; never commit it.
- Run `swift test --package-path Packages/CitronKit` once. If any test fails, **do not edit the test or the parser**: put the full failure output in the handoff.
- Do not init git or push (Batch 1b).
- User checks in Xcode: project opens, Run (My Mac) launches a window with a "Libera.Chat" sidebar section holding `#citron`, `#swift`, `#macdev`, and three sample messages from alice, bob and carol.

### Batch 1b — First push and green CI
**Status:** Push done (70a8cfa); final CI check and repo settings completed in Batch 1c.

Spec: PLAN.md §5 (Open source and repo setup). Files: git repo, `.github/workflows/ci.yml` (only if CI needs a setup fix), `docs/CODEX-WORKPLAN.md` (status line below).
- `git init -b main` in the project root if needed. Before committing, check `git status` shows none of: `Config/Local.xcconfig`, `.build/`, `xcuserdata/`, `.DS_Store`.
- One commit: `Initial scaffold: README, MIT license, IRCKit parser, Xcode project, CI`. Add remote `https://github.com/ridzria/citron-irc.git`; push `main`.
- Watch the Actions run on the `xcode-27` runner. Both jobs must pass: `IRCKit tests` and `Build Citron.app`.
- If CI fails for setup reasons only (runner label, xcodebuild flags, XcodeGen install), fix in a follow-up commit `Fix CI: <reason>`. If it fails because of Swift code, stop and report the log.
- Repo settings on GitHub: description "A native, open-source IRC client for macOS"; topics `irc`, `irc-client`, `macos`, `swift`, `swiftui`, `ircv3`; enable private vulnerability reporting (Security tab).
- Handoff includes the CI run link and the commit hash(es).

### Batch 1c — Committed Xcode project, green CI, repo settings
**Status:** Done 2026-12-05. Committed as `183b9e3`; CI run `47483991544` passed both jobs.
Spec: PLAN.md §3 and §5. Decision (by Claude, replaces the "choose one" in Batch 1a): **switch to a committed `Citron.xcodeproj`**, so the user can open it without installing any tool. Files: `Citron.xcodeproj` (new), `project.yml` (delete), `.gitignore`, `README.md`, `AGENTS.md`, `.github/workflows/ci.yml`, this file (status lines).
- Create `Citron.xcodeproj` in the repo root. Either `brew install xcodegen && xcodegen` once from the existing `project.yml` (fastest, settings already match Batch 1a), or create it in Xcode by hand with the same settings. Then delete `project.yml`.
- Check the project matches Batch 1a settings: macOS 26.0, Release Universal (arm64 + x86_64), bundle ID `io.github.ridzria.citron`, display name `Citron`, hardened runtime, Swift 6 + strict concurrency `complete`, `Config/Base.xcconfig` as the base configuration for Debug and Release, local package `Packages/CitronKit` with product `IRCKit` linked to the app, shared scheme `Citron` (so CI can see it: `Citron.xcodeproj/xcshareddata/xcschemes/Citron.xcscheme`).
- `.gitignore`: remove the `*.xcodeproj` line; keep `xcuserdata/`. Keep `*.xcworkspace` ignored except the project's own `Citron.xcodeproj/project.xcworkspace` (allow it, or just don't ignore it).
- README "Building from source": replace the XcodeGen steps with: clone, `open Citron.xcodeproj`, press Run. Keep the `swift test` line. AGENTS.md: drop `xcodegen` from Build and test and from Layout; Layout lists `Citron.xcodeproj` instead of `project.yml`.
- CI: remove the "Install XcodeGen" and "Generate project" steps; keep the unsigned Universal `xcodebuild` step.
- Run `xcodebuild -project Citron.xcodeproj -scheme Citron -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build` once. If it fails on Swift code, report the full error and don't rewrite the code.
- Commit `Switch to committed Xcode project` and push `main`. Confirm both CI jobs pass (report the run link). If CI fails for setup reasons only, fix in `Fix CI: <reason>`; if Swift code, stop and report.
- Repo settings on GitHub: description "A native, open-source IRC client for macOS"; topics `irc`, `irc-client`, `macos`, `swift`, `swiftui`, `ircv3`; enable private vulnerability reporting.
- Update the Status lines of 1a, 1b, 1c in this file in the same commit (or a follow-up).
- User checks in Xcode: double-click `Citron.xcodeproj`, choose My Mac, Run. A window shows a "Libera.Chat" sidebar section with `#citron`, `#swift`, `#macdev`, and three sample messages from alice, bob and carol.

### Batch 2 — SessionKit: connect to a real server (dev console)
**Status:** Done 2026-12-05. Commit `adbe577`; CI run `47491841963` passed both jobs.

Spec: PLAN.md §3 (SessionKit) and §4 v0.1. Claude has already written all Swift code for this batch; your job is wiring, tests, build and commit. Files: `Citron.xcodeproj`, `.github/workflows/ci.yml` (only if needed), this file (status line). Code (read, don't redesign): `Packages/CitronKit/Package.swift`, `Packages/CitronKit/Sources/SessionKit/*.swift` (7 files), `Packages/CitronKit/Tests/SessionKitTests/*.swift` (2 files), `App/Citron/ConnectionModel.swift` (new), `App/Citron/ContentView.swift` (rewritten).
- `Package.swift` now has a second library product `SessionKit` (depends on `IRCKit`, imports `Network`). Link product **`SessionKit`** to the `Citron` app target, next to `IRCKit`.
- Add `App/Citron/ConnectionModel.swift` to the `Citron` target (the project lists files explicitly).
- No entitlements change: the app is not sandboxed, so outgoing connections already work. Do **not** turn on App Sandbox.
- Run `swift test --package-path Packages/CitronKit`. Expect **52 tests** (22 IRCKit + 30 SessionKit). If any fail or don't compile, report the full output; fix only a one-line obvious compile error (say exactly what you changed). Swift 6 strict-concurrency errors in `IRCConnection.swift` or `IRCSession.swift`: report them in full, don't restructure.
- Build the app: `xcodebuild -project Citron.xcodeproj -scheme Citron -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build`. No new warnings.
- Commit `Add SessionKit: TLS connection, CAP/SASL registration, reconnect` and push `main`. Confirm CI passes both jobs (link in handoff).
- User checks in Xcode (⌘R):
  1. Sidebar shows "Libera.Chat → Server — Not connected". Click **Connect** (⚡ in the toolbar).
  2. Green lines: "Connecting to irc.libera.chat:6697 (TLS) as citronNNNN…", "Connected.", a line listing IRCv3 capabilities, then "Registered as citronNNNN." followed by the server welcome and MOTD text. Status reads "Online as citronNNNN".
  3. Type `/join #citron-test` and press Return: a blue "→ JOIN #citron-test" line, then the join, topic and names lines.
  4. Type `PRIVMSG #citron-test :hello from Citron` → the message appears (echo-message).
  5. Click **Disconnect** → "Disconnected." and the status returns to "Not connected".
  6. Optional: while connected, turn Wi-Fi off for ~10 s and back on → a red "Disconnected … Retrying in 2s" line, then it reconnects by itself.
