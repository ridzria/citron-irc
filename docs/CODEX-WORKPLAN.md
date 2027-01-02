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
> 8. **Changelog:** every batch that changes something users notice adds one line per change under `## [Unreleased]` in `CHANGELOG.md` (Added / Changed / Fixed), in the same commit. Since 0.1.0 these are **user-facing release notes**: plain words, no batch numbers, nothing about our build process or CI (those go in the commit message). They're shown in Sparkle's update window and on GitHub Releases. Claude rewrites the section into highlights before each release. (`docs/DEVELOPMENT-LOG.md` keeps the batch-by-batch list up to 0.1.0.)
> 9. **Claude's uncommitted Swift changes listed in the batch belong to that batch** — always commit them with it.
> 10. **Don't wait for GitHub's CI queue.** After your own `swift test` and Debug + Release builds pass, commit, push and hand off straight away with the CI run link marked "CI running". At the start of the **next** batch, first check that the previous run passed (`gh run list` / `gh run view`); if it **failed**, stop and report it before doing anything else. If it was only **cancelled or is still queued** (GitHub's Mac runners), don't wait: re-run it if needed, mention it in your handoff, and carry on — your own local tests and builds are the gate.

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

### Batch 3 — Real chat window, instant reconnect, friendly errors
**Status:** Done 2026-12-05. Commits `503549d` and `045d596`; CI run `47493562946` passed both jobs. One supplied-code warning remains about unhandled `.wifiAware(_)`.

Spec: PLAN.md §4 v0.1 (channels, nick list, notifications later, sleep/wake handling). Claude has written all Swift code; your job is project wiring, tests, build and commit. Code (read, don't redesign):
- Package (picked up by SwiftPM automatically, no project change): new `Sources/SessionKit/` files `ChatModels.swift`, `IRCCase.swift`, `InputParser.swift`, `NetworkPathWatcher.swift`, `NetworkState.swift`; changed `IRCConnection.swift`, `IRCSession.swift`. New tests `Tests/SessionKitTests/NetworkStateTests.swift`, `InputParserTests.swift`, `ConnectionHealthTests.swift`.
- App: `App/Citron/ConnectionModel.swift` was **renamed** to `ChatModel.swift` (new contents). New files `BufferView.swift`, `MemberListView.swift`, `ServerSettings.swift`, `ServerSettingsView.swift`. `ContentView.swift` rewritten.

Steps
- In `Citron.xcodeproj`: remove the stale `ConnectionModel.swift` reference; add `ChatModel.swift`, `BufferView.swift`, `MemberListView.swift`, `ServerSettings.swift`, `ServerSettingsView.swift` to the `Citron` target. The app already links `IRCKit` and `SessionKit`; `ChatModel.swift` also imports `AppKit` (system framework, no change needed).
- Run `swift test --package-path Packages/CitronKit`. Expect **89 tests** (22 IRCKit + 67 SessionKit). Report any failure in full; don't edit tests or logic. Fix only a one-line obvious compile error and say exactly what you changed. Strict-concurrency errors: report in full, don't restructure.
- Build Debug for My Mac (`CODE_SIGNING_ALLOWED=NO`). No new warnings.
- Commit `Add chat window: channels, queries, members, commands, instant reconnect` and push `main`. Confirm CI passes both jobs (link in handoff).
- User checks in Xcode (⌘R):
  1. First launch shows **Server Settings** (no nickname saved yet). Enter a nickname, keep `irc.libera.chat` / 6697 / TLS on, channels `#citron-test`, click **Save & Connect**.
  2. Sidebar: "Libera.Chat" section with the server window and `#citron-test`. Window subtitle shows "Online as <nick>". The server window lists connect/registration lines and the MOTD.
  3. `#citron-test` shows the topic bar, a **members** list on the right (you with `@`), and an input box "Message #citron-test". Type `hello` + Return → your line appears with your nick in the accent colour.
  4. Type `/join #citron-test2` → new channel appears in the sidebar and is selected. `/part` leaves it (name turns grey). `/me waves` shows an italic action line. `/msg NickServ help` opens a private conversation with NickServ, and its replies appear there.
  5. Unread: with another channel selected, messages arriving in `#citron-test` show a number badge in the sidebar (test with a second client, e.g. web.libera.chat).
  6. Turn Wi-Fi off ~10 s and back on: red "Disconnected: Connection lost (network unavailable). Reconnecting in 2s." line in the server window, then it reconnects **as soon as Wi-Fi returns** (no long wait) and rejoins `#citron-test` and `#citron-test2` if you were in it.
  7. Toolbar: **Disconnect** → "Not connected"; gear opens Server Settings; people icon hides/shows the member list. Quit and relaunch: settings are remembered.

### Batch 4 — mIRC commands, ↑/↓ history, Tab completion, LimeChat menus, autojoin fixes
**Status:** Done 2026-12-05. Commit `7072341`; CI run `47495438899` passed both jobs.

Spec: PLAN.md §4 v0.1; mIRC basic commands (https://www.mirc.com/help/html/basic_irc_commands.html); LimeChat Server/Channel menus. Claude has written all Swift code; your job is project wiring, tests, build and commit. Code (read, don't redesign):
- Package (no project change): new `Sources/SessionKit/InputHistory.swift`, `NickCompleter.swift`; changed `InputParser.swift`, `SessionCore.swift` (CTCP replies), `NetworkState.swift`, `IRCServerConfig.swift` (`clientVersion`), `IRCConnection.swift` (`default:` replaces `@unknown default:`, fixes the `.wifiAware` warning from Batch 3). New test file `Tests/SessionKitTests/MircCommandTests.swift`; `InputParserTests.swift` and `NetworkStateTests.swift` updated.
- App: new `App/Citron/ChatInputField.swift`, `CitronCommands.swift`; changed `CitronApp.swift` (now a single `Window` scene with `.commands`), `ChatModel.swift`, `ContentView.swift`, `BufferView.swift`, `ServerSettings.swift`.

Steps
- Add `ChatInputField.swift` and `CitronCommands.swift` to the `Citron` target.
- Run `swift test --package-path Packages/CitronKit`. Expect **108 tests** (22 IRCKit + 86 SessionKit). Report failures in full; don't edit tests or logic. One-line obvious compile fixes only, and say exactly what you changed.
- Build Debug for My Mac (`CODE_SIGNING_ALLOWED=NO`). No new warnings (report any from Claude's code with file:line).
- Commit `Add mIRC commands, input history, Tab completion and Server/Channel menus` and push `main`. Confirm CI passes (link in handoff).
- User checks in Xcode (⌘R):
  1. **Autojoin:** Server → Connect (or Save & Connect in Server Properties). After sign-in the window switches to `#citron-test` by itself.
  2. **Settings change while connected:** open Server Properties (⌘U), change the channel list to `#citron-test #citron-test2`, Save & Connect → Citron reconnects and joins both.
  3. **History:** type `hello`, `/me waves`, `test` (Return after each). Press ↑ three times → `test`, `/me waves`, `hello`; ↓ goes forward and finally back to what you had typed.
  4. **Tab:** in `#citron-test` type the first 3 letters of your nick and press Tab → `YourNick: `. Type `/join #citron-t` + Tab → completes a channel name.
  5. **mIRC commands** in `#citron-test` (you are `@` there): `/help` lists commands; `/topic Citron test` sets the topic; `/op YourNick` (server replies); `/kick nobody` → a red error line in the server window; `/msg NickServ help` → shows `→ *NickServ* help` in the current window without opening a new one; `/query NickServ` opens the conversation; from a second client (e.g. web.libera.chat) send `/ctcp YourNick version` → that client shows Citron's reply "Citron 0.0.1 (macOS)…" (Citron ignores CTCP from itself); `/clear` empties the window; `/close` on the NickServ window closes it.
  6. **Menus:** menu bar has **Server** (Connect, Disconnect, Cancel Reconnecting, Nickname… ⌘N, Channel List, Server Properties… ⌘U) and **Channel** (Join Channel… ⌘J, Leave Channel, Topic…, Clear Window ⇧⌘K, Close Window, Show/Hide Members ⌥⌘M). Try ⌘N → change nickname; ⌘J → join a channel.
  7. Right-click a channel or conversation in the sidebar → **Leave and Close** / **Close**.

### Batch 5 — Multiple servers (LimeChat server list), Keychain passwords, NickServ/SASL login
**Status:** Done 2026-12-05. Commit `a63ffb7`; CI run `47498594096` passed both jobs.

Spec: PLAN.md §4 v0.1/v0.2 (multi-network, SASL, Keychain); LimeChat Server menu (Add Server…, Copy Server, Delete Server…, Server Properties…). Claude has written all Swift code; your job is project wiring, version fix, tests, build and commit. Code (read, don't redesign):
- Package (no project change): `IRCServerConfig.swift` (`nickServPassword`), `SessionCore.swift` (IDENTIFY after 001 unless SASL succeeded). New test file `Tests/SessionKitTests/NickServIdentifyTests.swift`.
- App: `ChatModel.swift` was **renamed** to `AppModel.swift` (new contents). New files `ServerConnection.swift`, `Keychain.swift`. Rewritten `ServerSettings.swift` (now also holds `ServerStore`), `ServerSettingsView.swift`, `ContentView.swift`, `CitronCommands.swift`, `CitronApp.swift`; small change in `BufferView.swift`.

Steps
- In `Citron.xcodeproj`: remove the stale `ChatModel.swift` reference; add `AppModel.swift`, `ServerConnection.swift`, `Keychain.swift` to the `Citron` target. `Keychain.swift` imports `Security` (system framework, autolinked; no entitlement needed because the app is not sandboxed).
- **Version fix:** set `MARKETING_VERSION` to `0.0.1` for the Citron target (Debug and Release) and make sure `Info.plist` uses `$(MARKETING_VERSION)` for `CFBundleShortVersionString` (CTCP VERSION currently reports "1.0").
- Run `swift test --package-path Packages/CitronKit`. Expect **113 tests** (22 IRCKit + 91 SessionKit). Report failures in full; don't edit tests or logic. One-line obvious compile fixes only, and say exactly what you changed.
- Build Debug for My Mac (`CODE_SIGNING_ALLOWED=NO`). No new warnings (report any from Claude's code with file:line).
- Commit `Add multiple servers, Keychain passwords and NickServ/SASL login` and push `main`. Confirm CI passes (link in handoff).
- User checks in Xcode (⌘R):
  1. **Migration:** the sidebar shows a **Libera.Chat** section (grey dot) with a "Server" row — your existing settings carried over. Server → Connect (or right-click "Server" → Connect): dot turns orange, then green; `#citron-test` joins as before.
  2. **Add Rizon:** Server → Add Server… → Network: **Rizon** (fills irc.rizon.net, 6697, TLS on). Nickname is pre-filled from Libera; channels e.g. `#citron-test`. **Add & Connect** → a second **Rizon** section appears and connects while Libera stays connected.
  3. **Both at once:** chat in a Libera channel and a Rizon channel; unread badges count per channel in each section; the window subtitle shows "Rizon — Online as …" or "Libera.Chat — Online as …" for the selected server. Menus (Join ⌘J, Nickname ⌘N, Disconnect) act on the server you selected.
  4. **Nickname password (Rizon, if your nick is registered there):** Server Properties… (⌘U) on Rizon → Nickname password → **Save & Connect** → Citron reconnects; Rizon's NickServ replies "Password accepted" in the Rizon server window. Keychain Access shows an item labelled "Citron IRC".
  5. **SASL (Libera, if registered):** same on Libera with "Log in with SASL" on → server window shows "Logged in as …" before joining.
  6. **Auto-connect:** tick "Connect when Citron starts" for both, quit (⌘Q) and relaunch → both connect by themselves.
  7. **Copy / Delete:** Server → Copy Server → a "… copy" section appears with its properties open; Cancel, then Server → Delete Server… on the copy → confirmation → it disappears (and its Keychain items).

### Batch 5a — Fix: server windows can't be selected with two servers
**Status:** Done 2026-12-05. Commit `ceffd96`; CI run `47499648983` passed both jobs.

Bug (found in Batch 5 testing): with Libera.Chat and Rizon both in the sidebar, clicking a "Server" row does nothing. Cause: sidebar rows used the buffer ID as their identity, and every server has a `*` server window (and both had `#citron-test`), so the list had duplicate row IDs. Claude has fixed `App/Citron/ContentView.swift` (new private `SidebarItem` whose ID is server + buffer). No other files changed.
- Run `swift test --package-path Packages/CitronKit` (expect 113) and build Debug for My Mac. No new warnings.
- Commit `Fix sidebar selection with several servers` and push `main`. Confirm CI passes (link in handoff).
- User checks in Xcode (⌘R): with both servers connected, click Libera's **Server** row → Libera server messages; click Rizon's **Server** row → Rizon server messages; click `#citron-test` under each server → the right server's channel (window subtitle names the server).

### Batch 5b — Channel icon in the sidebar
**Status:** Done 2026-12-05. Commit `011a6f0`; CI run [47500150226](https://github.com/ridzria/citron-irc/actions/runs/47500150226) passed both jobs.

The sidebar showed `# #citron` (a `number` icon plus the channel name, which already starts with `#`). The user chose SF Symbol `dot.radiowaves.left.and.right` for channel rows. Claude changed one line in `App/Citron/ContentView.swift` (`BufferRow.icon`). Server rows keep `server.rack`, private conversations keep `person`.
- Build Debug for My Mac. No new warnings. (No test run needed; no package changes.)
- Commit `Fix status dot timing; radio-waves icon for channels` and push `main`. Confirm CI passes (link in handoff).
- User checks in Xcode (⌘R): Server → Connect → the dot is **orange** while connecting/signing in and turns **green** only when the subtitle says "Online as …". Channel rows show the radio-waves icon followed by `#channel`; no double `#`.

### Batch 5c — Status dot: orange until signed in
**Status:** Done 2026-12-05. Commit `c16b8b7`; CI run [47500363151](https://github.com/ridzria/citron-irc/actions/runs/47500363151) passed both jobs.

Bug (found in Batch 5 testing): the server's status dot went green the moment connecting started, so orange ("connecting") never showed. Claude has changed:
- `App/Citron/ServerConnection.swift`: new `isOnline` (true from the server's 001 welcome until disconnect); `isConnected` now means "signed in" (`isRunning && isOnline`), so typing before sign-in gets the "Not connected" note instead of being sent early.
- `App/Citron/CitronCommands.swift`: Server → Disconnect is also enabled while connecting/signing in.
Note: these two files were edited while Batch 5b was running. If Batch 5b's commit already included them, just say so and mark this batch done.
- Build Debug for My Mac. No new warnings.
- Commit `Show orange status dot until signed in` and push `main`. Confirm CI passes (link in handoff).
- User checks in Xcode (⌘R): Server → Connect → dot is **orange** while connecting/signing in, turns **green** when the subtitle says "Online as …". Server → Disconnect works while it is still orange.

### Batch 6 — Message area (select/copy/find/links/colours), notifications, Dock badge
**Status:** Done 2026-12-05. Commit `4eb24d3`; CI run [47501942692](https://github.com/ridzria/citron-irc/actions/runs/47501942692) passed both jobs.

Spec: PLAN.md §3 (AppKit message view for long scrollback) and §4 v0.1 (notifications, Dock badge). Claude has written all Swift code; your job is project wiring, tests, build and commit. Code (read, don't redesign):
- Package (no project change): new `Sources/IRCKit/IRCFormatting.swift` + `Tests/IRCKitTests/IRCFormattingTests.swift` (mIRC bold/italic/colour codes); `Sources/SessionKit/NetworkState.swift` (hides duplicate SASL numerics 900–908, `lastHighlight`, mention check ignores formatting codes); `Sources/SessionKit/ChatModels.swift` (`HighlightEvent`); new tests appended to `NetworkStateTests.swift`.
- App: new `App/Citron/MessageLogView.swift` (NSTextView log, `LineRenderer`, `MessageTextView`, `FindCommand`), new `App/Citron/Notifier.swift` (UserNotifications). Changed `BufferView.swift` (uses `MessageLogView`; old SwiftUI `LineView` removed), `ChatInputField.swift` (typing in the log goes to the input box), `ServerConnection.swift` (`onHighlight`), `AppModel.swift` (notifications, Dock badge, app active/inactive, `find(_:)`), `CitronCommands.swift` (Edit menu's text-editing group replaced by Find… ⌘F / Find Next ⌘G / Find Previous ⇧⌘G).

Steps
- Add `MessageLogView.swift` and `Notifier.swift` to the `Citron` target. `Notifier.swift` imports `UserNotifications` (system framework, autolinked; no entitlement needed — the app is not sandboxed).
- Run `swift test --package-path Packages/CitronKit`. Expect **124 tests** (30 IRCKit + 94 SessionKit). Report failures in full; don't edit tests or logic. One-line obvious compile fixes only, and say exactly what you changed.
- Build Debug for My Mac (`CODE_SIGNING_ALLOWED=NO`). No new warnings (report any from Claude's code with file:line).
- Commit `Add NSTextView message log, mIRC formatting, notifications and Dock badge` and push `main`. Confirm CI passes (link in handoff).
- User checks in Xcode (⌘R):
  1. On first launch macOS asks to allow notifications from Citron → Allow.
  2. **Select & copy:** drag across several lines in a channel → they highlight together; ⌘C, paste into TextEdit → the lines with times and nicks. Click in the log, ⌘A selects the whole log.
  3. **Typing after clicking the log:** click in the log, start typing → letters appear in the input box.
  4. **Find:** ⌘F opens a find bar above the log; type a word → matches highlight; ⌘G / ⇧⌘G jump between them; Esc closes it.
  5. **Links:** a message containing `https://libera.chat` is blue and underlined; clicking it opens the browser.
  6. **Colours:** from web.libera.chat send `^C4red ^C12,1blue on black ^Bbold^B` (mIRC colour codes; in that client use its colour/bold buttons or `/msg` with Ctrl+K / Ctrl+B) → coloured and bold text in Citron, no stray symbols.
  7. **Scrolling:** scroll up to read older lines while messages keep arriving → the view stays where you are; scroll back to the bottom → it follows new messages again.
  8. **Notifications:** switch to another app; from web.libera.chat mention your nick in a channel (or send a private message) → a macOS notification "nick in #channel (Libera.Chat)" and a red number on Citron's Dock icon. Click the notification → Citron comes forward on that conversation and the Dock number clears.
  9. **Rizon SASL lines:** reconnect Rizon with a (wrong) nickname password → only one red "SASL login failed" line, no duplicate grey ones.

### Batch 6a — CHANGELOG.md
**Status:** Done 2026-12-05. Commit `Add CHANGELOG.md` pushed to `main`.

The repo has no changelog. Create `CHANGELOG.md` in the repo root with exactly this content (Keep a Changelog format; versions follow SemVer, first release will be v0.1.0), and link it from `README.md` (one line under "Status": "See [CHANGELOG.md](CHANGELOG.md) for what's new."). From now on rule 8 in "How Codex works" applies to every batch.

```markdown
# Changelog

All notable changes to Citron are listed here.
The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and Citron follows [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added
- Message area built on NSTextView: select across lines, ⌘A / ⌘C, Find (⌘F, ⌘G, ⇧⌘G), clickable links, stays put while you read older lines (Batch 6)
- mIRC formatting: bold, italic, underline, strikethrough, colours (16 classic + hex) (Batch 6)
- Notifications for mentions and private messages, and an unread badge on the Dock icon (Batch 6)
- Multiple servers in the sidebar with a LimeChat-style Server menu: Add, Copy, Delete, Server Properties (Batch 5)
- Network presets for Libera.Chat, Rizon and OFTC (Batch 5)
- Passwords stored in the macOS Keychain; SASL login with NickServ IDENTIFY fallback (Batch 5)
- Connect automatically when Citron starts, per server (Batch 5)
- mIRC-style commands: /op, /deop, /voice, /devoice, /kick, /kickban, /ban, /unban, /invite, /mode, /cycle, /ns, /cs, /ctcp, /clear, /close, /help (Batch 4)
- Replies to CTCP VERSION, PING, TIME and CLIENTINFO, with flood protection (Batch 4)
- ↑ / ↓ input history and Tab completion of nicknames and channels (Batch 4)
- Server and Channel menus modelled on LimeChat (Batch 4)
- Chat window: channels, private conversations, topic bar, member list, unread badges, highlights (Batch 3)
- Commands: /join, /part, /msg, /query, /me, /notice, /nick, /topic, /whois, /away, /quit (Batch 3)
- Instant reconnect when Wi-Fi returns or the Mac wakes; detects dead connections (Batch 3)
- Server settings window, remembered between launches (Batch 3)
- TLS connection, IRCv3 capability negotiation (14 capabilities), automatic reconnect with backoff (Batch 2)
- IRC message parser with IRCv3 message tags and server-time (Batch 1)

### Changed
- Channels in the sidebar use a radio-waves icon instead of "#" (Batch 5b)
- Error messages are in plain English instead of network error codes (Batch 3)

### Fixed
- Duplicate SASL lines in the server window (Batch 6)
- Status dot stayed green while still connecting (Batch 5c)
- Sidebar rows couldn't be selected with two servers connected (Batch 5a)
- CTCP VERSION reported version 1.0 instead of 0.0.1 (Batch 5)
- Save & Connect didn't switch to the joined channel, and changed settings weren't applied while connected (Batch 4)
```

- No build or tests needed (docs only).
- Commit `Add CHANGELOG.md` and push `main`.

### Batch 6b — Dock badge fix, member list only in channels
**Status:** Done 2026-12-05. Commit `364a609`; CI run [47505449906](https://github.com/ridzria/citron-irc/actions/runs/47505449906) passed both jobs.

Two fixes from Batch 6 testing. Claude has changed:
1. **Dock badge didn't appear** (mentions were counted — the row turned bold — but no number on the Dock icon). `App/Citron/Notifier.swift`: new `setBadge(_:)` uses `UNUserNotificationCenter.setBadgeCount` plus `NSDockTile.badgeLabel`; `App/Citron/AppModel.swift` calls it.
2. **"No members" panel** showed for the server window and private conversations. `App/Citron/ContentView.swift`: the member inspector is shown only for channels and the toolbar Members button is disabled elsewhere; `App/Citron/CitronCommands.swift`: Show/Hide Members disabled outside channels.
- Build Debug for My Mac. No new warnings. No package changes (no test run needed).
- Add to `CHANGELOG.md` under Fixed: "Dock badge now shows unread mentions and private messages (Batch 6b)" and "Member list is hidden for the server window and private conversations (Batch 6b)".
- Commit `Fix Dock badge; show member list only in channels` and push `main`. Confirm CI passes (link in handoff).
- User checks in Xcode (⌘R): with Citron in the background, a mention or private message puts a red number on the Dock icon; opening that conversation clears it. Server window and private conversations show no member panel; channels still do.

### Batch 7 — "/" command helper, formatting keys, LimeChat right-click Server menu
**Status:** Done 2026-12-05. Commit `3a0d6ea`; CI run [47506482555](https://github.com/ridzria/citron-irc/actions/runs/47506482555) passed both jobs.

Claude has written all Swift code; your job is project wiring, tests, build, changelog and commit. Code (read, don't redesign):
- Package (no project change): new `Sources/SessionKit/CommandCatalog.swift` (every command with aliases, usage, summary); `InputParser.swift` (`helpLines` now built from the catalog, plus formatting-key help). New test file `Tests/SessionKitTests/CommandCatalogTests.swift`.
- App: `ChatInputField.swift` rewritten (special keys for the helper; Ctrl+B/K/U/I/R/O insert mIRC codes via a local key monitor removed in `dismantleNSView`); `BufferView.swift` (command helper popup + usage hint over the bottom of the log); `ContentView.swift` (LimeChat-style `ServerMenu` on right-click of a server row and of the server section header; member panel no longer remembers "hidden" when you visit the server window or a private chat). No new app files.

Steps
- Run `swift test --package-path Packages/CitronKit`. Expect **129 tests** (30 IRCKit + 99 SessionKit). Report failures in full; don't edit tests or logic. One-line obvious compile fixes only, and say exactly what you changed.
- Build Debug for My Mac (`CODE_SIGNING_ALLOWED=NO`). No new warnings (report any from Claude's code with file:line).
- `CHANGELOG.md` under [Unreleased]:
  - Added: "Command helper: typing / shows matching commands with descriptions; ↑↓ to choose, Tab or Return to pick; usage hint while typing a command (Batch 7)"
  - Added: "Formatting keys in the input box: Ctrl+B bold, Ctrl+K colour, Ctrl+U underline, Ctrl+I italic, Ctrl+R reverse, Ctrl+O plain (Batch 7)"
  - Added: "LimeChat-style right-click menu on servers, including Add Channel… (Batch 7)"
  - Fixed: "Member list stayed closed after visiting the server window (Batch 7)"
- Commit `Add command helper, formatting keys and server right-click menu` and push `main`. Confirm CI passes (link in handoff).
- User checks in Xcode (⌘R):
  1. **Helper:** in a channel type `/` → a popup over the bottom of the log lists commands with descriptions. Type `/jo` → only `/join`. ↑/↓ move the highlight; Tab (or Return) turns it into `/join ` and the popup becomes a one-line usage hint `/join #channel [key] — Join a channel`. Esc hides the popup. `/clear` + Return runs immediately (complete name).
  2. **History still works:** with no `/` typed, ↑/↓ browse earlier lines as before; Tab still completes nicknames.
  3. **Formatting:** in `#citron` type Ctrl+B `bold` Ctrl+B ` and ` Ctrl+K `4red` and send → Citron shows **bold** and red text (this is Batch 6's colour test). Ctrl+O resets.
  4. **Right-click a server** (its "Server" row or the server name heading): Connect, Disconnect, Cancel Reconnecting, Nickname…, Channel List…, Add Server…, Copy Server, Delete Server…, Add Channel…, Server Properties…. "Add Channel…" opens the Join prompt for that server.
  5. **Member list:** open it in a channel, click the server window, come back → it's still open.

### Batch 8 — Channel List window (mIRC style)
**Status:** Done 2026-12-05. Commit `cd71314`; CI run [47507726942](https://github.com/ridzria/citron-irc/actions/runs/47507726942) passed both jobs.

Spec: mIRC's Channels List (download, search, saved per server, right-click menu). Claude has written all Swift code; your job is project wiring, tests, build, changelog and commit. Code (read, don't redesign):
- Package (no project change): `Sources/SessionKit/ChatModels.swift` (`ChannelListing`, `ChannelListProgress`), `Sources/SessionKit/NetworkState.swift` (collects 321/322/323 without flooding the server window; one summary line at the end; abandons on disconnect). New tests appended to `Tests/SessionKitTests/NetworkStateTests.swift`.
- App: new `App/Citron/ChannelList.swift` (`ChannelListView` window, `ChannelListRow`, `ChannelListStore` saving to `~/Library/Application Support/Citron/ChannelLists/<server-id>.json`). Changed `ServerConnection.swift` (rows, date, `loadSavedChannelList()`, `requestChannelList()`, saves after each download), `AppModel.swift` (`channelListToOpen`; plain `/list` opens the window; deleting a server deletes its saved list), `ContentView.swift` (opens the window via `openWindow`), `CitronApp.swift` (new `WindowGroup("Channel List", id: "channel-list", for: UUID.self)`), `CitronCommands.swift` (Server → Channel List… ⌘L).

Steps
- Add `ChannelList.swift` to the `Citron` target.
- Run `swift test --package-path Packages/CitronKit`. Expect **132 tests** (30 IRCKit + 102 SessionKit). Report failures in full; don't edit tests or logic. One-line obvious compile fixes only, and say exactly what you changed.
- Build Debug for My Mac (`CODE_SIGNING_ALLOWED=NO`). No new warnings (report any from Claude's code with file:line).
- `CHANGELOG.md` under [Unreleased]:
  - Added: "Channel List window (⌘L or /list): download a server's channels, search names and topics, sort by users, filter by minimum users, double-click to join; the list is saved per server (Batch 8)"
  - Changed: "/list no longer floods the server window (Batch 8)"
- Commit `Add Channel List window` and push `main`. Confirm CI passes (link in handoff).
- User checks in Xcode (⌘R):
  1. Select Libera.Chat, press **⌘L** → a "Channel List — Libera.Chat" window opens and starts downloading ("Downloading… N channels"). The server window gets only one line at the end ("Channel list: N channels…").
  2. When done: sorted by Users (most first). Click column headers to sort by Channel / Users / Topic.
  3. Type `linux` in the search field → only matching channels and topics. Set Min users to `100` → fewer rows.
  4. Double-click a channel → it is joined in the main window (and selected there). Select two channels and click **Join** → both join.
  5. Right-click a row → Join, Copy Channel Name, Copy Topic.
  6. Close the window and press ⌘L again → the list shows instantly with "downloaded … ago"; **Refresh** downloads again.
  7. Typing `/list` in the input box also opens the window. Rizon (⌘L with Rizon selected) gets its own window and list.

### Batch 8a — Speed in busy channels, double-click to join
**Status:** Done 2026-12-05. Commit `Fix Release build: public ChannelListProgress init`; Release CI verification completed in Batch 8b.

Found in Batch 8 testing: after joining `#linux` (2,371 members, constant joins/quits) the app got slow, and double-clicking a row in the Channel List didn't join. Causes: the member list was re-sorted and redrawn on every message; the Channel List window observed the whole server state, so every chat line re-filtered and re-sorted 6,539 channels; the Table's `primaryAction` didn't fire. Claude has changed:
- `Packages/CitronKit/Sources/SessionKit/ChatModels.swift`: `ChatBuffer.membersVersion` (bumped whenever `members` changes). New test appended to `NetworkStateTests.swift`.
- `App/Citron/ServerConnection.swift`: `sortedMembers(in:)` cached per `membersVersion`; separate `channelListProgress` updated every 200 channels.
- `App/Citron/MemberListView.swift`: `Equatable` (redraws only when the members change); `App/Citron/ContentView.swift` uses it with `.equatable()`.
- `App/Citron/ChannelList.swift`: uses `server.channelListProgress`; each cell double-click joins (`doubleClickToJoin`).
Note: `Citron.xcodeproj/project.pbxproj` showed as modified before this batch (not by Claude — probably Xcode). Check the diff: commit it if it's harmless Xcode housekeeping, otherwise revert it, and say which in the handoff.
- Run `swift test --package-path Packages/CitronKit`. Expect **133 tests**. Build Debug for My Mac. No new warnings.
- `CHANGELOG.md` under [Unreleased] → Fixed: "Busy channels (thousands of members) no longer slow the app down (Batch 8a)" and "Double-click in the Channel List joins the channel (Batch 8a)".
- Commit `Speed up busy channels; fix double-click to join` and push `main`. Confirm CI passes (link in handoff).
- User checks in Xcode (⌘R): stay in `#linux` with the member list open → scrolling, typing and switching channels feel normal; with the Channel List window open at the same time the app stays responsive. Double-click a channel in the Channel List → joined and shown in the main window.

### Batch 8b — Fix Release build (CI)
**Status:** Done 2026-12-05. Commit `727d099`; CI run [47509200923](https://github.com/ridzria/citron-irc/actions/runs/47509200923) passed both jobs.

CI's Release/Universal build of Batch 8a failed: `ServerConnection.swift:25: 'ChannelListProgress' initializer is inaccessible due to 'internal' protection level` (the second error, ChannelList.swift:102, follows from it). Debug passed locally because Debug builds the package with testability on. Claude added `public init() {}` to `ChannelListProgress` in `Packages/CitronKit/Sources/SessionKit/ChatModels.swift`. No other changes.
- Run `swift test --package-path Packages/CitronKit` (expect **133**) and build **both** Debug and Release for My Mac: `xcodebuild -project Citron.xcodeproj -scheme Citron -configuration Release -destination 'generic/platform=macOS' CODE_SIGNING_ALLOWED=NO build`. From now on, run the Release build locally before pushing whenever a batch changes the package's public API.
- Commit `Fix Release build: public ChannelListProgress init` and push `main`. Confirm **both** CI jobs pass (link in handoff), then mark Batch 8a and 8b done.

### Batch 8c — Fast switching to busy channels
**Status:** Done 2026-12-05. Commit `439e1f5`; CI run [47509725300](https://github.com/ridzria/citron-irc/actions/runs/47509725300) passed both jobs.

Found in Batch 8a testing: switching to `#linux` freezes briefly every time. Cause: each switch rebuilt the message view and re-formatted up to 5,000 lines. Claude has changed (app only, no package changes):
- `App/Citron/MessageLogView.swift`: each buffer's formatted text is kept in a `MessageLog` (`MessageLogCache`, keyed by `BufferRef`) and re-attached on switch; the view now uses an explicit TextKit 1 stack with non-contiguous layout (only the visible part is laid out); `dismantleNSView` detaches the view from the cached text. Link detection runs only for message/notice/action/topic/info/error lines (join/quit hostmasks were becoming email links).
- `App/Citron/BufferView.swift` (`ref` parameter), `App/Citron/ContentView.swift` (passes it), `App/Citron/ServerConnection.swift` and `App/Citron/AppModel.swift` (drop cached logs when a buffer is closed, a server is deleted, or a server's state is reset).
- Build **Debug and Release** for My Mac (`CODE_SIGNING_ALLOWED=NO`). Run `swift test` (expect 133). No new warnings.
- `CHANGELOG.md` under [Unreleased] → Fixed: "Switching to busy channels is instant (formatted text is kept per channel) (Batch 8c)" and "Hostmasks in join/quit lines are no longer shown as email links (Batch 8c)".
- Commit `Keep formatted logs per channel for fast switching` and push `main`. Confirm CI passes (link in handoff).
- User checks in Xcode (⌘R): click back and forth between `#linux` and `#citron` several times → after the first visit, switching is immediate; new `#linux` lines that arrived while away are there; scroll, select, ⌘F still work; join lines show `user@host` as plain text.

### Batch 8d — Member list on NSTableView; no rebuild on channel switch
**Status:** Done 2026-12-05. Commit `a67d1ed`; CI run [47511346914](https://github.com/ridzria/citron-irc/actions/runs/47511346914) passed both jobs.

Found in Batch 8c testing (screen recording): switching to or from `#linux` (2,371 members) lags 1–2 s — the sidebar selection moves at once but the main area keeps showing the previous window. Cause: the member panel was inside the per-channel view (`.id(buffer)`), so every switch tore down and rebuilt a SwiftUI `List` of 2,371 rows. Claude has changed (app only):
- `App/Citron/MemberListView.swift`: rewritten on an `NSTableView` (`MemberTableView`, cell reuse; only visible rows are created; `reloadData` only when members or channel change).
- `App/Citron/ContentView.swift`: `.inspector` moved from `BufferView` to the detail column (outside `.id`), so switching channels swaps the names instead of rebuilding the panel; sidebar rows now get a small `SidebarItem` (name, kind, counts) instead of the whole `ChatBuffer`.
- Build **Debug and Release** for My Mac. Run `swift test` (expect 133). No new warnings.
- `CHANGELOG.md` under [Unreleased] → Fixed: "Switching to and from channels with thousands of members is instant (member list uses a native table) (Batch 8d)".
- Commit `Use NSTableView for members; keep member panel across channel switches` and push `main`. Confirm CI passes (link in handoff).
- User checks in Xcode (⌘R): click quickly between `#linux`, `#citron` and the Server rows — the main area changes at the same moment as the sidebar highlight. The member panel shows "2,371 members" for `#linux` and scrolls smoothly; operators (`@`) at the top. Show/Hide Members (⌥⌘M) still works and still stays open after visiting the server window.

### Batch 8e — Member list: double-click to chat, right-click menu
**Status:** Done 2026-12-05. Commit `c8ea47a`; CI run [47512313005](https://github.com/ridzria/citron-irc/actions/runs/47512313005) passed both jobs.

User request: open a private chat from the member list. Claude has changed (app only):
- `App/Citron/MemberListView.swift`: `MemberAction` enum; double-click a name → `.query`; right-click → menu with the nick as title, Open Conversation, Whois, Copy Nickname, Insert Name into Message, CTCP ▸ (Version, Ping, Time), Op, Deop, Voice, Devoice, Kick, Ban, Kick + Ban (moderation items greyed out unless we are `~ & @ %` in that channel).
- `App/Citron/ContentView.swift`: passes `canModerate` and `onAction` to `MemberListView`.
- `App/Citron/AppModel.swift`: `memberAction(_:nick:in:)` runs the matching `/command` in that channel (Insert posts `nick: ` to the input box).
- Build **Debug and Release** for My Mac. Run `swift test` (expect 133). No new warnings.
- `CHANGELOG.md` under [Unreleased] → Added: "Member list: double-click a name to open a private conversation; right-click for Whois, Copy, Insert, CTCP and Op/Voice/Kick/Ban (Batch 8e)".
- Commit `Member list: double-click to chat, right-click menu` and push `main`. Confirm CI passes (link in handoff).
- User checks in Xcode (⌘R): in `#citron`, double-click a name → a private conversation opens and is selected. Right-click a name → the menu above; "Insert Name into Message" puts `nick: ` in the input box; Whois shows the reply in the server window (or the open conversation). In `#linux` (not op) Op/Kick/Ban are greyed out; in your own channel (op) they work.

### Batch 9a — Themes and appearance (Settings ⌘,)
**Status:** Done 2026-12-05. Commit `79655dc`; CI run [47516616786](https://github.com/ridzria/citron-irc/actions/runs/47516616786) passed both jobs.

Spec: PLAN.md v1.0 "themes"; user request for mIRC-style customisation and pre-built themes (incl. Matrix). Claude has written all Swift code; your job is project wiring, tests, build, changelog and commit. Code (read, don't redesign):
- Package: `Sources/SessionKit/ChatModels.swift` — `ChatLine` gets a **public** init (used by the theme preview). Public API changed → build Release locally before pushing.
- App: new `App/Citron/Theme.swift` (`Theme` with 8 built-ins: Citron, Matrix, mIRC Classic, Lime Night, Solarized Light/Dark, Monokai, High Contrast; `AppearanceStore` saved in UserDefaults `appearance.v1`; `RenderStyle`; `NSColor(hex:)`), new `App/Citron/SettingsView.swift` (Appearance tab with live preview). Changed: `MessageLogView.swift` (`LineRenderer` and `MessageLog` take a `RenderStyle`; cached logs re-render when the style version changes; theme background and link colour applied to the view), `BufferView.swift` (passes the style; hides joins/parts/quits when turned off; `NickColor.index(for:count:)`), `CitronApp.swift` (`Settings { SettingsView() }` scene).
- Add `Theme.swift` and `SettingsView.swift` to the `Citron` target.
- Run `swift test --package-path Packages/CitronKit` (expect **133**). Build **Debug and Release** for My Mac. No new warnings (report any from Claude's code with file:line).
- `CHANGELOG.md` under [Unreleased] → Added: "Settings window (⌘,) with Appearance: 8 built-in themes (Citron, Matrix, mIRC Classic, Lime Night, Solarized Light/Dark, Monokai, High Contrast), font and size, line spacing, timestamp format, nickname style, nickname colours on/off, show/hide joins, parts and quits, with a live preview (Batch 9a)".
- Commit `Add themes and Appearance settings` and push `main`. Confirm CI passes (link in handoff).
- User checks in Xcode (⌘R):
  1. Citron → Settings… (⌘,) opens an Appearance tab with a preview at the top.
  2. Pick **Matrix** → preview and every open channel turn black with green monospaced text immediately. Try **mIRC Classic**, **Solarized Dark**, **High Contrast**; **Citron** goes back to the macOS look (follows Light/Dark).
  3. Font: pick **System Monospaced** → the Libera welcome text (Server window) lines up in columns. Size stepper changes text size everywhere; "Use Theme Font and Size" resets.
  4. Timestamps Off / 14:05 / 14:05:09; Nicknames `nick` / `<nick>` / `nick:`; Line spacing Compact/Normal/Relaxed — all visible in the preview and channels.
  5. Turn off "Show joins, parts and quits" → `#linux` shows only conversation; turn on → they come back.
  6. Quit and relaunch → the chosen theme and settings are kept.

### Batch 9b — Custom themes, whole-window theming, consistent nick colours
**Status:** Done 2026-12-05. Commit `c37d5e4`; CI run [47521486283](https://github.com/ridzria/citron-irc/actions/runs/47521486283) passed both jobs.

From Batch 9a testing: nickname colours in the member list didn't match the messages; topic bar and input box weren't themed. Plus custom themes (plan §9). Claude has changed (app only):
- `App/Citron/Theme.swift`: custom themes in `AppearanceStore` (`customThemes`, saved under UserDefaults `themes.custom.v1`; duplicate, save, delete, import/export `.citrontheme` JSON, `previewStyle(for:)`), `Theme.fileType`, `Color.hexString`. Imports `UniformTypeIdentifiers`.
- `App/Citron/SettingsView.swift`: theme buttons Duplicate / Edit… / Delete… / Import… / Export…; new `ThemeEditorView` (name, 9 colours with System reset, nickname colour list, font, size, live preview); `ThemePreview` takes a cache key.
- `App/Citron/MemberListView.swift`: nickname colours come from `RenderStyle.nickColor` (same as messages, own colour for yourself, follows "Colour nicknames"); theme background and colours.
- `App/Citron/BufferView.swift`, `App/Citron/ChatInputField.swift`: topic bar, input box (text colour, font, caret colour) and your nickname use the theme.
- `App/Citron/ContentView.swift`: passes `ownNickname` and `style` to the member list.
- **Compile fix (after first attempt):** `MemberTableView.Coordinator` in `MemberListView.swift` is now `@MainActor` (Claude). This fixes "main actor-isolated default value in a nonisolated context" at `private var style: RenderStyle = .placeholder` and the makeCell()/layout-anchor warnings.
- Run `swift test` (expect 133). Build **Debug and Release** for My Mac. No new warnings.
- `CHANGELOG.md` under [Unreleased]:
  - Added: "Custom themes: duplicate any theme, edit every colour and the nickname palette, choose its font; import and export .citrontheme files (Batch 9b)"
  - Changed: "Themes now cover the topic bar, input box and member list (Batch 9b)"
  - Fixed: "Member list nickname colours now match the messages (Batch 9b)"
- Commit `Custom themes and whole-window theming` and push `main`. Confirm CI passes (link in handoff).
- User checks in Xcode (⌘R):
  1. Settings → Theme **Matrix**: topic bar, messages, input box (green text, visible caret) and member list are all black/green; nicknames in the member list have the same colours as in the messages; your own nick matches.
  2. Turn off "Colour nicknames" → member list and messages both go plain.
  3. With Matrix selected click **Duplicate** → "Matrix copy" appears and the editor opens. Change Background and Text colours, add a nickname colour, rename it "My Theme", Save → the whole window uses it.
  4. **Export…** saves `My Theme.citrontheme`; **Delete…** removes it (confirmation); **Import…** that file → it's back and selected.
  5. Built-in themes show a note that they can't be edited; Edit… and Delete… are greyed out for them.

### Batch 9c — .citrontheme file type (Import greyed out)
**Status:** Done 2026-12-05. Commit `5c4ba69`; CI run [47523621225](https://github.com/ridzria/citron-irc/actions/runs/47523621225) passed both jobs.

Found in Batch 9b testing: an exported `.citrontheme` file is greyed out in Settings → Import…, because the type isn't declared, so macOS gives the file a dynamic type that doesn't match. Claude has changed:
- `App/Citron/Theme.swift`: `Theme.fileType = UTType(exportedAs: "io.github.ridzria.citron.theme", conformingTo: .json)`.
- `App/Citron/SettingsView.swift`: the Import panel allows any file; `importTheme` already rejects non-themes with a clear message.
Your part:
- **Info.plist** (`App/Citron/Info.plist`, and the target's Info settings if they are generated): add `UTExportedTypeDeclarations` with one entry — `UTTypeIdentifier` `io.github.ridzria.citron.theme`, `UTTypeDescription` `Citron Theme`, `UTTypeConformsTo` `[public.json]`, `UTTypeTagSpecification` → `public.filename-extension` `[citrontheme]`. Also add `CFBundleDocumentTypes` with one entry: `CFBundleTypeName` `Citron Theme`, `LSItemContentTypes` `[io.github.ridzria.citron.theme]`, `CFBundleTypeRole` `Viewer`, `LSHandlerRank` `Owner` (lets Finder show "Citron Theme"; opening by double-click comes later).
- Also commit the pending `docs/PLAN.md` changes (launch roadmap, settings export added to Batch 12) in this batch.
- Run `swift test` (expect 133). Build **Debug and Release**. No new warnings.
- `CHANGELOG.md` under [Unreleased] → Fixed: "Exported .citrontheme files can be imported again (the file type is now registered) (Batch 9c)".
- Commit `Register .citrontheme file type; commit launch roadmap` and push `main`. Confirm CI passes (link in handoff).
- User checks in Xcode (⌘R): Settings → Export… a custom theme to the Desktop; in Finder (Get Info) its Kind is "Citron Theme"; Delete… it; Import… → the file is selectable and the theme comes back. Picking some other file (e.g. a .txt) shows "That file isn't a Citron theme".

### Batch 10 — Saved logs, search, restore on launch, remembered channels
**Status:** Done 2026-12-05. Commit `36f9a4a`; CI run [47524793791](https://github.com/ridzria/citron-irc/actions/runs/47524793791) passed both jobs.

Spec: PLAN.md §9 Batch 10. Claude has written all Swift code; your job is project wiring, tests, build, changelog and commit. Code (read, don't redesign):
- Package: new library **`LogKit`** (`Sources/LogKit/LogStore.swift`: SQLite via the system `SQLite3` module, `linkerSettings: [.linkedLibrary("sqlite3")]`, FTS5 search with a LIKE fallback) and `Tests/LogKitTests/LogStoreTests.swift`. `SessionKit`: `ChatLine.Kind` now has `String` raw values (stored in logs), `AppendedLine`, `NetworkState.drainAppendedLines()` and `restoreHistory(bufferName:isChannel:lines:)`; tests appended to `NetworkStateTests.swift`. Public API changed → build Release locally before pushing.
- App: new `App/Citron/LogSearch.swift` (`LogSettings`, `AppLogStore.shared` — database at `~/Library/Application Support/Citron/Logs/citron-logs.sqlite`, `LogSearchView`). Changed `ServerConnection.swift` (saves new lines, restores history before the first connect, remembers open channels), `ServerSettings.swift` (`saveLogs`, `rememberedChannels`, `joinList`), `AppModel.swift` (`logStore`, `logSearchRequested`, keeps remembered channels when saving the editor), `ContentView.swift` (opens the search window), `CitronApp.swift` (`Window("Search All Logs", id: "log-search")`), `CitronCommands.swift` (Edit → Search All Logs… ⇧⌘F, Open Logs Folder), `SettingsView.swift` (Logs tab), `ServerSettingsView.swift` ("Save chat logs" toggle).

Steps
- Link the new package product **`LogKit`** to the `Citron` app target (next to IRCKit and SessionKit). Add `LogSearch.swift` to the target.
- Run `swift test --package-path Packages/CitronKit`. Expect **141 tests** (30 IRCKit + 106 SessionKit + 5 LogKit; report the exact number). Report failures in full; don't edit tests or logic.
- Build **Debug and Release** for My Mac (`CODE_SIGNING_ALLOWED=NO`). No new warnings (report any from Claude's code with file:line). CI's `swift test` job must also run LogKit tests.
- `CHANGELOG.md` under [Unreleased] → Added:
  - "Chat logs: every channel and private conversation is saved on this Mac (SQLite), with a per-server on/off switch (Batch 10)"
  - "Search All Logs (⇧⌘F): search every server and conversation, see the conversation around a result, double-click to open it (Batch 10)"
  - "Earlier messages are shown after a restart (Settings → Logs: none / 100 / 300 / 1000 lines) (Batch 10)"
  - "Citron remembers the channels you were in and rejoins them next time, like LimeChat (Batch 10)"
  - "Settings → Logs: Open Logs Folder, Delete All Logs (Batch 10)"
- Commit `Add chat logs, log search and restore on launch` and push `main`. Confirm CI passes (link in handoff).
- User checks in Xcode (⌘R):
  1. Chat a little in `#citron` (Libera) and Rizon `#citron`; `/join #citron-test3` by hand.
  2. Quit (⌘Q) and run again → each channel shows its last messages above a grey "— Earlier messages from your logs —" line, then the new join; `#citron-test3` is rejoined automatically.
  3. ⇧⌘F → Search All Logs. Search a word you typed → results with date, where (channel · server), who, message. Select one → the conversation around it below, the line highlighted. Double-click → the main window shows that channel. "All servers" / one server filter works.
  4. Settings → Logs: change "Show earlier messages" to None → after restart, no history. Open Logs Folder shows `citron-logs.sqlite`. Saved lines count is shown.
  5. Server Properties → untick "Save chat logs" for Rizon → new Rizon lines aren't found by search.
  6. Delete All Logs… (confirm) → search finds nothing; count 0.

### Batch 14a — Working app icon
**Status:** Done 2026-12-05. Commit `74f3f27`; CI run [47529050563](https://github.com/ridzria/citron-irc/actions/runs/47529050563) passed both jobs.

The user chose design **C2** (yellow "C" speech bubble with typing dots and a green leaf, on navy) as the working icon. The final icon is decided before v0.1 (Batch 14). Claude has added:
- `design/icon/citron-icon.svg`: the 1024 px master (source; keep it in git).
- `design/icon/make-icon.py`: the script that generated it.
- `design/icon/AppIcon.appiconset/`: `Contents.json` plus PNGs at 16, 32, 64, 128, 256, 512 and 1024 px (every macOS size at 1x and 2x).

Your part:
- The app target has no asset catalog yet. Create `App/Citron/Assets.xcassets` (with the standard root `Contents.json`), **copy** `design/icon/AppIcon.appiconset` into it (leave the `design/` copy in place), and add the catalog to the `Citron` target's resources.
- Set the target's build setting `ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon` (Debug and Release). Don't change any Swift code.
- Build **Debug and Release** for My Mac (`CODE_SIGNING_ALLOWED=NO`). No new warnings (an asset-catalog warning about missing or wrongly sized icons counts: report it). Run `swift test` (expect 141).
- `CHANGELOG.md` under [Unreleased] → Added: "App icon (working version; the final icon comes before v0.1) (Batch 14a)".
- Also commit the pending `docs/PLAN.md` changes in this batch.
- Commit `Add working app icon` and push `main`. Confirm CI passes (link in handoff).
- User checks in Xcode (⌘R): the Dock shows the new icon (if the old blank one stays, run `killall Dock`); Citron → About Citron shows it; System Settings → Appearance → Icon & widget style → Dark / Clear / Tinted: the icon follows each style.

### Batch 12a — Housekeeping: Release warnings, CI, test count
**Status:** Done 2026-12-07. Commit `a302c72`; CI run [47751974867](https://github.com/ridzria/citron-irc/actions/runs/47751974867) passed both jobs with no Node.js deprecation annotation.

Small clean-up from the Batch 14a report, before the bigger Batch 12 work. Claude has changed:
- `App/Citron/ChatInputField.swift`: the `Coordinator` is now `@MainActor` (same fix as the member list in 9b), which should remove the main-actor isolation warnings in Release builds.
Your part:
- **Test count:** run `swift test --package-path Packages/CitronKit` and report the exact total and per-target counts. Expect **141** (30 IRCKit + 106 SessionKit + 5 LogKit). Batch 14a reported 30: find out why (wrong command, filter, or tests not discovered) and report it. If tests are missing from the run, fix the package/test wiring only; don't edit tests or logic.
- **CI** (`.github/workflows/ci.yml`): rename the job `IRCKit tests` → `Package tests` (it runs all of CitronKit); update `actions/checkout@v4` → `actions/checkout@v5` in both jobs (removes the Node.js 20 deprecation notice).
- Build **Debug and Release** for My Mac (`CODE_SIGNING_ALLOWED=NO`). Report every remaining warning with file:line. The `ChatInputField.swift` warnings should be gone; if any remain, report them in full and don't fix Swift yourself (beyond a one-line compile fix).
- `CHANGELOG.md` under [Unreleased] → Fixed: "Removed Swift concurrency warnings in the message box (Batch 12a)".
- Commit `Fix input field isolation warnings; tidy CI` and push `main`. Confirm CI passes and has no Node.js deprecation annotation (link in handoff).
- User checks in Xcode (⌘R): typing, ↑/↓ history, Tab completion, Return to send, Ctrl+B/K formatting and the "/" command helper all still work.

### Batch 12b — Import servers from LimeChat
**Status:** Done 2026-12-07. Commit `523d4c6`; CI run [47756481442](https://github.com/ridzria/citron-irc/actions/runs/47756481442) passed both jobs.

Spec: PLAN.md §9 Batch 12 (LimeChat import part; settings export comes in 12c). Claude has written all Swift code; your job is project wiring, tests, build, changelog and commit. Code (read, don't redesign):
- Package `SessionKit`: new `Sources/SessionKit/LimeChatImport.swift` (`LimeChatServer`, `LimeChatImport.servers(fromPropertyList:)`, `preferenceFiles(home:)`), tests in new `Tests/SessionKitTests/LimeChatImportTests.swift` (6 tests).
- App: new `App/Citron/LimeChatImportView.swift` (the sheet). Changed `AppModel.swift` (`isShowingLimeChatImport`, `hasServer(host:nickname:)`, `importLimeChatServers(_:)`), `CitronCommands.swift` (Server → Import from LimeChat…), `ContentView.swift` (shows the sheet).

Steps
- Add `LimeChatImportView.swift` to the `Citron` target.
- Run `swift test --package-path Packages/CitronKit`. Expect **147 tests** (30 IRCKit + 112 SessionKit + 5 LogKit; report the exact numbers). Report failures in full; don't edit tests or logic.
- Build **Debug and Release** for My Mac (`CODE_SIGNING_ALLOWED=NO`). No new warnings (report any from Claude's code with file:line).
- `CHANGELOG.md` under [Unreleased] → Added: "Server → Import from LimeChat…: copies your LimeChat servers, nicknames and auto-join channels into Citron (Batch 12b)".
- Commit `Import servers from LimeChat` and push `main`. Confirm CI passes (link in handoff).
- User checks in Xcode (⌘R):
  1. Server → Import from LimeChat… → a sheet lists LimeChat's servers (Rizon, irc.libera.chat) with host:port, nickname, number of channels. Ones already in Citron say "already in Citron" and are unticked.
  2. Tick one (e.g. LimeChat's Rizon), Import → it appears in the sidebar (not connected). Server Properties (⌘U): host, port, TLS off, nickname and the auto-join channels match LimeChat.
  3. Connect → it joins those channels. (Quit LimeChat first if it's using the same nickname.)
  4. Cancel and Choose File… with a wrong file (any other .plist) → "That file isn't LimeChat's settings file."
  5. LimeChat still works and has all its servers.

### Batch 12b2 — LimeChat import keeps every channel
**Status:** Done 2026-12-07. Commit `cc05885`; CI run [47761903257](https://github.com/ridzria/citron-irc/actions/runs/47761903257) passed both jobs.

Found in Batch 12b testing: channels LimeChat lists but doesn't auto-join were left behind. Now they're imported as **saved channels**: shown in the sidebar (grey, not joined), joined from the right-click menu. Claude has changed (read, don't redesign):
- `SessionKit/NetworkState.swift`: `addChannel(_:)` (lists a channel without joining). Test `savedChannelsAreListedButNotJoined` in `NetworkStateTests.swift`.
- App: `ServerSettings.swift` (`savedChannels`, decoded with a default), `ServerConnection.swift` (lists saved channels at launch, restores their log history, forgets one when it's closed), `ContentView.swift` (sidebar right-click → **Join** on a channel you're not in; "Close" instead of "Leave and Close" for those), `AppModel.swift` (import fills `savedChannels`), `LimeChatImportView.swift` ("8 channels (6 join automatically)").
- `docs/PLAN.md`: quit confirmation added to Batch 13 — commit it in this batch.

Steps
- No new files. Run `swift test --package-path Packages/CitronKit`. Expect **148 tests** (30 IRCKit + 113 SessionKit + 5 LogKit; report exact numbers).
- Build **Debug and Release** (`CODE_SIGNING_ALLOWED=NO`). No new warnings.
- `CHANGELOG.md` under [Unreleased] → Added: "LimeChat import keeps every channel: ones LimeChat didn't join automatically stay in the sidebar; right-click → Join (Batch 12b2)".
- Commit `Keep non-auto-join channels from LimeChat` and push `main`. Confirm CI passes (link in handoff).
- User checks in Xcode (⌘R):
  1. Delete the imported Rizon (`yournick`). Server → Import from LimeChat… → Rizon shows "8 channels (6 join automatically)". Import.
  2. The sidebar shows all 8 under it; Connect → 6 join (the banned one says +b), #python and the other stay grey.
  3. Right-click #python → Join → it joins. Right-click a grey channel → Close → it's gone, and still gone after quitting and reopening Citron.
  4. Quit and reopen: the remaining grey channel is still listed.

### Batch 12b3 — LimeChat import assistant (servers, security, passwords, review)
**Status:** Done 2026-12-07. Commit `7df86e1`; CI run [47763121945](https://github.com/ridzria/citron-irc/actions/runs/47763121945) passed both jobs.

The one-page import sheet becomes a four-step assistant. Claude has changed (read, don't redesign):
- `SessionKit/LimeChatImport.swift`: `LimeChatServer.clientID`; `keychainServices`, `keychainAccounts(clientID:)` (LimeChat names its Keychain entries `<clientID>_nickservPassword`), `secureNetworks` and `secureUpgrade(host:useTLS:)` (port 6697 TLS for Libera, Rizon, OFTC, …). Tests: 2 new in `LimeChatImportTests.swift`, one updated.
- App: `LimeChatImportView.swift` rewritten (steps Servers → Security → Passwords → Review; "Read Passwords from LimeChat…" reads LimeChat's Keychain entries — macOS shows its own permission prompt; warns if LimeChat is running; Import / Import and Connect). `Keychain.swift`: `otherAppPassword(service:account:)`. `AppModel.swift`: `importLimeChatServers(_:connect:)`.

Steps
- No new files, no entitlement changes (the app isn't sandboxed; reading another app's Keychain entry goes through macOS's normal permission prompt). Run `swift test --package-path Packages/CitronKit`. Expect **150 tests** (30 IRCKit + 115 SessionKit + 5 LogKit; report exact numbers).
- Build **Debug and Release** (`CODE_SIGNING_ALLOWED=NO`). No new warnings (report any from Claude's code with file:line).
- `CHANGELOG.md` under [Unreleased] → Added: "LimeChat import is now a step-by-step assistant: choose servers, switch to secure connections (TLS) where the network supports it, copy passwords from LimeChat's Keychain with your permission, review and import (Batch 12b3)".
- Commit `LimeChat import assistant` and push `main`. Confirm CI passes (link in handoff).
- User checks in Xcode (⌘R) — delete the imported Rizon (`yournick`) first:
  1. Server → Import from LimeChat… → step 1 lists the servers; tick Rizon → Next.
  2. Security: warning that Rizon (port 6667) isn't encrypted, switch "Use secure connection (port 6697, TLS)" on → Next.
  3. Passwords: click "Read Passwords from LimeChat…" → macOS asks permission for LimeChat's Keychain entry → Allow → the Rizon field fills, "Copied from LimeChat's Keychain entry". (Try Deny once too: field stays empty, note says "1 not allowed".)
  4. Review: Rizon shows `irc.rizon.net:6697 — secure (TLS)`, "NickServ password set", 8 channels. With LimeChat open, an orange warning says to quit it first.
  5. Import and Connect (LimeChat quit) → connects over TLS, NickServ "Password accepted", channels join.

### Batch 12b4 — Saved channels survive connecting; edit them in Server Properties
**Status:** Done 2026-12-07. Commit `2bc4f99`; CI run [47763789773](https://github.com/ridzria/citron-irc/actions/runs/47763789773) passed both jobs.

Found in 12b2 testing: the grey saved channels vanished on the first connect (the channel list is reset when a server first connects), and Server Properties had no way to see or edit them. Claude has changed (read, don't redesign):
- `ServerConnection.swift`: re-lists saved channels after the reset in `connect()`; `update(_:connectNow:)` lists newly saved channels and removes ones taken off the list (if not joined).
- `ServerSettings.swift`: `parseChannels(_:)` (shared with `channelList`).
- `ServerSettingsView.swift`: "Other channels" field under "Join channels" (saved channels, space-separated).

Steps
- No new files. Run `swift test` (expect **150**). Build **Debug and Release**. No new warnings.
- `CHANGELOG.md` under [Unreleased] → Fixed: "Saved (not auto-joined) channels stay in the sidebar after connecting, and can be edited in Server Properties → Other channels (Batch 12b4)".
- Commit `Keep saved channels on connect; edit them in Server Properties` and push `main`. Confirm CI passes (link in handoff).
- User checks in Xcode (⌘R): delete the imported Rizon, import it again with the assistant (12b3 steps), Import and Connect → the 2 grey channels stay after connecting. ⌘U → "Other channels" shows them; add `#test-saved` and Save → it appears grey in the sidebar; remove it again and Save → it disappears. Quit and reopen → the list is the same.

### Batch 12d — Join channels after NickServ accepts the password
**Status:** Done 2026-12-07. Commit `c59a669`; CI run [47766966225](https://github.com/ridzria/citron-irc/actions/runs/47766966225) passed both jobs.

Found in testing on Rizon: LimeChat gets voiced (+v) by ChanServ on join, Citron doesn't — Citron joined at the same moment it sent IDENTIFY, so ChanServ saw an unidentified user. Now joins wait for NickServ (mode +r, a NickServ "accepted/identified" notice, numeric 900, or a wrong-password answer), at most 5 seconds. Claude has changed (read, don't redesign):
- `SessionKit`: `SessionEvent.readyToJoin`; `SessionCore` (`isWaitingForIdentify`, `identifyWait`, `checkIdentifyTimeout(now:)`, `isIdentifyAnswer`); `IRCSession` (timeout task); `NetworkState` (ignores the new event). Tests: `NickServIdentifyTests.swift` (1 changed, 3 new), `SessionCoreTests.swift` (2 expectations updated for the new event).
- App: `ServerConnection.swift` rejoins remembered channels on `.readyToJoin` instead of `.registered`.
- Also in this batch: `LimeChatImportView.swift` shows the port as "6667", not "6,667" (already changed, uncommitted), and `docs/PLAN.md` (Batch 13b: LimeChat menu and window parity).

Steps
- No new files. Run `swift test --package-path Packages/CitronKit`. Expect **153 tests** (30 IRCKit + 118 SessionKit + 5 LogKit; report exact numbers). Report failures in full; don't edit tests or logic.
- Build **Debug and Release** (`CODE_SIGNING_ALLOWED=NO`). No new warnings.
- `CHANGELOG.md` under [Unreleased] → Fixed: "Channels are joined after NickServ accepts your password (up to 5 s), so ChanServ auto-voice/op and identified-only channels work like in LimeChat (Batch 12d)"; "LimeChat import shows port numbers without a thousands separator (Batch 12d)".
- Commit `Join channels after NickServ identifies` and push `main`. Confirm CI passes (link in handoff).
- User checks in Xcode (⌘R) on the imported Rizon (`yournick`, NickServ password set, SASL off): Connect → server window shows IDENTIFY, then "Password accepted", then the channels join; in a channel where LimeChat got +v, Citron's member list now shows `+yournick`. A server without a NickServ password still joins immediately. Libera (SASL) is unchanged.

### Batch 12e — Server Properties with tabs (LimeChat parity) + import those settings
**Status:** Done 2026-12-07. Commit `1142b9b`; CI run [47769453151](https://github.com/ridzria/citron-irc/actions/runs/47769453151) passed both jobs.

From the user's LimeChat Server Properties screenshots. Claude has changed (read, don't redesign):
- `SessionKit`: `IRCServerConfig.autojoinKeys`; `SessionCore.joinMessage(_:keys:)` (channels with keys first); `LimeChatServer` + parser: `username`, `alternateNicknames`, `leavingComment`, `loginCommands`, `invisible`, `channelKeys`. Tests: `joinPutsKeyedChannelsFirst` (SessionCoreTests), `readsServerDetails` (LimeChatImportTests).
- App: `ServerSettings.swift` (`channelKeys`, `username`, `alternateNicknames`, `quitMessage`, `loginCommands`, `invisible`; all decoded with defaults), `ServerSettingsView.swift` rewritten with tabs **General / Details / On Login** (channel table: Channel, Password, Join; + / −; "Perform commands on login"; invisible), `ServerConnection.swift` (quit message, `join(channel:)` with key, MODE +i on register, login commands and keyed rejoin on `.readyToJoin`), `ContentView.swift` (sidebar Join uses the key; server header shows "Rizon (yournick)" when two servers share a name), `AppModel.swift` (import fills the new fields).
- Also commit `docs/PLAN.md` (Settings → Events and Advanced added to Batch 13b).

Steps
- No new files. Run `swift test --package-path Packages/CitronKit`. Expect **155 tests** (30 IRCKit + 120 SessionKit + 5 LogKit; report exact numbers).
- Build **Debug and Release** (`CODE_SIGNING_ALLOWED=NO`). No new warnings (report any from Claude's code with file:line). If SwiftUI's `Table` with bindings or the sheet's `TabView` fails to compile, report it in full — don't redesign.
- `CHANGELOG.md` under [Unreleased] → Added: "Server Properties has tabs like LimeChat: login name, alternative nicknames, leaving (quit) message, a channel table with passwords and a Join column, commands to run on login, invisible mode (Batch 12e)"; "LimeChat import brings these settings too (Batch 12e)"; "Servers with the same name show the nickname in the sidebar (Batch 12e)".
- Commit `Server Properties tabs and more LimeChat settings` and push `main`. Confirm CI passes (link in handoff).
- User checks in Xcode (⌘R):
  1. Sidebar: the two Rizon servers show as "Rizon (othernick)" and "Rizon (yournick)".
  2. ⌘U on Rizon (yournick): three tabs. **General**: alt. nicknames, login name. **Details**: leaving comment. **On Login**: the 8 channels in a table, 6 with Join ticked, 2 unticked; + adds a row, − removes the selected one.
  3. Untick Join on one channel and Save → it stays in the sidebar but isn't joined next connect.
  4. Details → Leaving comment "Bye from Citron", Save; Disconnect → others see that quit message (check from LimeChat or the other Rizon).
  5. On Login → commands `/msg NickServ INFO yournick`, Save & Connect → NickServ's INFO reply appears after joining.
  6. Delete the imported Rizon and import again: Details shows "Leaving..." from LimeChat.

### Batch 12f — Fixes from 12e testing: unticked channels, quit message, +/− buttons
**Status:** Done 2026-12-07. Commit `075fb1b`; CI run [47772231904](https://github.com/ridzria/citron-irc/actions/runs/47772231904) passed both jobs.

Found in Batch 12e testing. Claude has changed (read, don't redesign):
- **Unticked channel still joined after reconnect** (it was also in "channels open last time"): `AppModel.saveEditor` drops unticked channels from `rememberedChannels`; `ServerConnection.update` calls new `NetworkState.stopRejoining(_:)` for newly unticked channels. Test `stopRejoiningKeepsTheWindow` in `NetworkStateTests.swift`.
- **Quit message not shown** ("Remote host closed the connection"): QUIT was queued and the socket closed straight away. New `IRCConnection.sendFinal(_:)` waits until QUIT is handed to the network, then `IRCSession.stop` waits 0.3 s before closing.
- **+ and − buttons different sizes** in On Login: fixed-size icons (`ServerSettingsView.swift`).

Steps
- No new files. Run `swift test --package-path Packages/CitronKit`. Expect **156 tests** (30 IRCKit + 121 SessionKit + 5 LogKit; report exact numbers).
- Build **Debug and Release** (`CODE_SIGNING_ALLOWED=NO`). No new warnings.
- `CHANGELOG.md` under [Unreleased] → Fixed: "Unticking Join for a channel in Server Properties stops Citron rejoining it (Batch 12f)"; "Your quit message (Leaving comment) is sent reliably when disconnecting (Batch 12f)"; "Equal-size + / − buttons in Server Properties → On Login (Batch 12f)".
- Commit `Fix unticked channels rejoining and quit message` and push `main`. Confirm CI passes (link in handoff).
- User checks in Xcode (⌘R):
  1. ⌘U → On Login: untick Join on #citron, Save & Connect → after reconnecting #citron is grey, not joined. Tick it again, Save & Connect → joined.
  2. Details → Leaving comment "Bye from Citron", Save; Server → Disconnect → LimeChat (in the same channel) shows "yournick has quit (Quit: Bye from Citron)" or similar.
  3. + and − are the same size.

### Batch 12g — Settings export/import; ★ on your own nickname; topic bar; plain quit message
**Status:** Done 2026-12-07. Commit `b0d922c`; CI run [47775929804](https://github.com/ridzria/citron-irc/actions/runs/47775929804) passed both jobs.

Claude has changed (read, don't redesign):
- **Settings export/import**: new `App/Citron/SettingsBackup.swift` (`SettingsBackup` — `.citronsettings` JSON with servers, appearance, custom themes, log restore count; never passwords — and `SettingsBackupUI` panels/alerts: Add or Replace). `AppModel.swift`: `makeSettingsBackup()`, `applySettingsBackup(_:replace:)`. `Theme.swift`: `AppearanceStore.Saved` is now internal and tolerant of missing keys; `saved`, `apply(_:themes:replace:)`. `CitronCommands.swift`: File menu → Import from LimeChat…, Export Settings…, Import Settings….
- **★ after your own nickname** (like LimeChat; on by default): `AppearanceStore.markOwnNick`, `RenderStyle.markOwnNick`, `MessageLogView.swift`, Settings → Appearance → "Mark your own messages with ★".
- **Topic bar**: hover shows the whole topic; a chevron expands/collapses long topics; links are clickable (`BufferView.swift` `TopicBar`).
- **Default quit message** is plain text "Citron IRC for Mac" (networks drop quit messages with links) — `ServerConnection.defaultQuitMessage`.

Steps
- Add `SettingsBackup.swift` to the `Citron` target.
- **Info.plist**: add a second `UTExportedTypeDeclarations` entry — `UTTypeIdentifier` `io.github.ridzria.citron.settings`, `UTTypeDescription` `Citron Settings`, `UTTypeConformsTo` `[public.json]`, extension `citronsettings`; and a `CFBundleDocumentTypes` entry for it (`Citron Settings`, role `Viewer`, rank `Owner`), like the theme type in 9c.
- Run `swift test` (expect **156**, no package changes). Build **Debug and Release**. No new warnings (report any from Claude's code with file:line).
- `CHANGELOG.md` under [Unreleased] → Added: "File → Export Settings… / Import Settings… (.citronsettings: servers, appearance, custom themes; never passwords; add or replace) (Batch 12g)"; "Your own messages show ★ after your nickname, like LimeChat (Settings → Appearance) (Batch 12g)"; "Long topics: hover to read, click the arrow to expand; links in topics are clickable (Batch 12g)". → Changed: "The default quit message is plain text without a link (Batch 12g)".
- Commit `Settings export/import, own-nick star, topic bar` and push `main`. Confirm CI passes (link in handoff).
- User checks in Xcode (⌘R):
  1. Your messages show `yournick ★`; Settings → Appearance → untick "Mark your own messages with ★" → gone.
  2. #ubuntu (Libera): hover the topic → full text; click the arrow → whole topic; click a link → opens in the browser.
  3. File → Export Settings… → save to Desktop; Finder Get Info → Kind "Citron Settings"; open it in TextEdit → servers listed, **no passwords**.
  4. Change the theme; File → Import Settings… → that file → Add → "Imported 0 servers" (all already exist) and the theme is back.
  5. Disconnect a server with an empty Leaving comment (after 5+ min) → others see "Quit: Citron IRC for Mac".

### Batch 12h — Topic bar arrow and height; ★ inside the nickname style
**Status:** Done 2026-12-07. Commit `4ca8e07`; CI run [47778340038](https://github.com/ridzria/citron-irc/actions/runs/47778340038) passed both jobs.

Found in 12g testing: the topic's expand arrow didn't appear and the third line was cut in half (selectable text ignores `lineLimit` on macOS); with `<nick>` style the star showed as `<othernick> ★`. Claude has changed (read, don't redesign):
- `BufferView.swift` `TopicBar`: no `.textSelection` (right-click → Copy Topic instead), `fixedSize(vertical)`, `layoutPriority(1)`, arrow button `fixedSize()`; `import AppKit` for the pasteboard.
- `MessageLogView.swift`: star inside the nickname style → `<othernick ★>`, `othernick ★:`, `othernick ★`.

Steps
- No new files. Run `swift test` (expect **156**). Build **Debug and Release**. No new warnings.
- `CHANGELOG.md` under [Unreleased] → Fixed: "Topic bar: the expand arrow shows and long topics are no longer cut off; right-click → Copy Topic (Batch 12h)"; "The ★ sits inside the nickname brackets: <nick ★> (Batch 12h)".
- Commit `Fix topic bar and own-nick star placement` and push `main`. Confirm CI passes (link in handoff).
- User checks in Xcode (⌘R): #ubuntu shows exactly 2 topic lines with an arrow on the right; the arrow expands to the whole topic and back; links open; right-click → Copy Topic. Own messages show `<yournick ★>` with the `<nick>` style.

### Batch 12h2 — Topic arrow visible on light theme backgrounds
**Status:** Done 2026-12-07. Commit `a550f74`; CI run [47784676698](https://github.com/ridzria/citron-irc/actions/runs/47784676698) passed both jobs.

Found in 12h testing: the arrow was there but white on the white topic bar (macOS in Dark mode, theme with a light background). Claude has changed `BufferView.swift`: the arrow uses the theme's events colour. Also found: expanding a long topic made the whole window taller — the expanded topic now scrolls inside the bar (at most 120 pt high) and the `layoutPriority` is removed.

Steps
- Run `swift test` (expect **156**). Build **Debug and Release**. No new warnings.
- `CHANGELOG.md` under [Unreleased] → Fixed: "The topic's expand arrow is visible with every theme, and expanding a topic no longer makes the window taller (Batch 12h2)".
- Commit `Make topic arrow visible on light themes` and push `main`. Confirm CI passes (link in handoff).
- User checks in Xcode (⌘R): #ubuntu shows a green arrow at the right end of the topic; click → whole topic, and the **window doesn't change size** (a very long topic scrolls inside the bar); click → 2 lines.

### Batch 12h3 — Expanded topic fits its text
**Status:** Done 2026-12-07. Commit `1950222`; CI run [47785726263](https://github.com/ridzria/citron-irc/actions/runs/47785726263) passed both jobs.

Found in 12h2 testing: the expanded topic bar was always 120 pt tall, leaving a gap under short topics. Claude has changed `BufferView.swift` `TopicBar`: measures the full topic (`onGeometryChange`) and sizes the bar to it, at most 120 pt (then it scrolls).

Steps
- Run `swift test` (expect **156**). Build **Debug and Release**. No new warnings.
- `CHANGELOG.md`: no new line — extend the 12h2 line to "…no longer makes the window taller, and the expanded topic fits its text (Batch 12h2–12h3)".
- Commit `Size expanded topic to its text` and push `main`. Confirm CI passes (link in handoff).
- User checks in Xcode (⌘R): #ubuntu → expand → the bar is just tall enough for the topic (no empty space); a very long topic scrolls; the window still resizes freely.

### Batch 13a — Connection options, quit confirmation, text size, Mark All as Read
**Status:** Done 2026-12-07. Commit `3e9d0c9`; CI run [47788908503](https://github.com/ridzria/citron-irc/actions/runs/47788908503) passed both jobs.

Claude has written all Swift code (read, don't redesign):
- **SessionKit**: `IRCServerConfig.Proxy` (`system` / `none` / `socks5`), `allowInvalidCertificates`, `fallbackEncoding`; `IRCConnection.connect(…proxy:allowInvalidCertificates:fallbackEncoding:)` and `static func parameters(…)` (TLS verify block for self-signed certs; `preferNoProxies`; SOCKS 5 through `ProxyConfiguration` + `NWParameters.PrivacyContext`); `IRCLineBuffer(fallbackEncoding:)`; `IRCSession` passes them through; `NetworkState.markAllAsRead()`; `LimeChatServer.fallbackEncoding`. New test file `Tests/SessionKitTests/EncodingTests.swift` (3 tests); 1 new test in `NetworkStateTests.swift`; `LimeChatImportTests` updated.
- **App**: new `App/Citron/AppDelegate.swift` (`QuitSettings`, `AppDelegate.applicationShouldTerminate`: asks "Quit Citron?" while connected with "Don't ask again", then disconnects all servers and quits 1 s later so QUIT messages go out). `CitronApp.swift` (`@NSApplicationDelegateAdaptor`). `AppModel.swift` (`AppModel.current`, `disconnectAll()`, `markAllAsRead()`, import fills fallback encoding). `ServerConnection.swift` (`markAllAsRead()`, proxy password). `ServerSettings.swift` (proxy fields, `allowInvalidCertificates`, `fallbackEncoding`, `proxyPasswordKey`, `FallbackEncodings.choices`). `ServerSettingsView.swift` (Details tab: Encoding, Proxy, Security sections; proxy password saved to the Keychain). `Theme.swift` (`adjustFontSize(by:)`). `CitronCommands.swift` (View menu: Make Text Bigger ⌘+, Make Text Smaller ⌘−, Actual Size ⌘0, Mark All as Read ⇧⌘R). `SettingsView.swift` (new **General** tab: "Ask before quitting while connected"). `SettingsBackup.swift` ("No new servers" message).

Steps
- Add `AppDelegate.swift` to the `Citron` target. No entitlement changes (not sandboxed).
- Run `swift test --package-path Packages/CitronKit`. Expect **160 tests** (30 IRCKit + 125 SessionKit + 5 LogKit; report exact numbers).
- Build **Debug and Release** (`CODE_SIGNING_ALLOWED=NO`). No new warnings. The Network.framework proxy API (`ProxyConfiguration(socksv5Proxy:)`, `applyCredential(username:password:)`, `NWParameters.PrivacyContext`, `setPrivacyContext(_:)`) and `CFStringEncodings` case names (`.KOI8_R`, `.EUC_KR`, `.GB_18030_2000`, `.big5`) are written from memory: if a name differs, a one-line rename to the SDK's spelling is fine; anything bigger — report the exact error, don't redesign.
- `CHANGELOG.md` under [Unreleased] → Added: "Quitting asks first while you're connected (Settings → General), and disconnects every server so your leaving comment is sent (Batch 13a)"; "View → Make Text Bigger / Smaller / Actual Size (⌘+ / ⌘− / ⌘0) and Mark All as Read (⇧⌘R) (Batch 13a)"; "Server Properties → Details: fallback encoding for non-UTF-8 messages, proxy (macOS settings, none or SOCKS 5), accept invalid certificates for private servers (Batch 13a)". → Changed: "Settings import says \"No new servers\" when you already have them all (Batch 13a)".
- Commit `Connection options, quit confirmation, text size, mark all read` and push `main`. Confirm CI passes (link in handoff).
- User checks in Xcode (⌘R):
  1. ⌘Q while connected → "Quit Citron?" with "Don't ask again"; Cancel keeps Citron open; Quit closes it, and LimeChat shows your quit message (after 5+ min connected on Rizon).
  2. Settings → General → the "Ask before quitting" switch; untick → ⌘Q quits without asking.
  3. ⌘+ / ⌘− change the message text size; ⌘0 goes back. The size is remembered.
  4. ⇧⌘R clears every unread number and the Dock badge.
  5. ⌘U → Details: Encoding (Western ISO Latin-1), Proxy (Use macOS settings), Security switch. Choose SOCKS 5 → host, port, username, password fields appear. Leave it on "Use macOS settings" and Save & Connect → connects as before.

### Batch 13b — Mark Scrollback, channel modes (Mode… dialog), title bar, website
**Status:** Done 2026-12-07. Commit `3dc3b37`; [CI](https://github.com/ridzria/citron-irc/actions/runs/47793539399) and [Pages deploy](https://github.com/ridzria/citron-irc/actions/runs/47793539412) passed.

Claude has changed (read, don't redesign):
- **SessionKit**: `ChannelModes` (flags, key, limit, `summary`, `change(to:channel:)`) in `ChatModels.swift`; `ChatBuffer.modes`; `NetworkState` tracks 324 and MODE (flags, +k, +l) and resets on leave. New test file `Tests/SessionKitTests/ChannelModeTests.swift` (3 tests).
- **App**: new `App/Citron/ChannelModeView.swift` (Channel → Mode… ⌘O). `MessageLogView.swift` (mark line after a line ID, Go To Mark scrolls and flashes it). `BufferView.swift` passes the mark. `AppModel.swift` (`marks`, `markJumpID`, `markScrollback()`, `clearMark()`, `goToMark()`, `isShowingModeEditor`, `applyModes(_:)`). `ServerConnection.swift` (`sendRaw`, asks `MODE #channel` after joining). `ContentView.swift` (subtitle "Libera.Chat · @yournick · +nst · 42 members"; Mode… sheet). `CitronCommands.swift` (View: Mark Scrollback ⌘L, Clear Mark ⇧⌘L, Go To Mark ⌥⌘L; **Channel List moves to ⇧⌘J** (LimeChat uses ⌘L for Mark Scrollback); Channel: Mode… ⌘O).
- **Website**: new folder `site/` (home page + 15 help pages, `assets/style.css`, `assets/icon.svg`, `README-site.md`), already updated for 13a and 13b.

Steps
- Add `ChannelModeView.swift` to the `Citron` target.
- Run `swift test --package-path Packages/CitronKit`. Expect **163 tests** (30 IRCKit + 128 SessionKit + 5 LogKit; report exact numbers).
- Build **Debug and Release** (`CODE_SIGNING_ALLOWED=NO`). No new warnings.
- **GitHub Pages**: add `.github/workflows/pages.yml` that deploys the `site/` folder on pushes to `main` that touch `site/**` (and on `workflow_dispatch`), using `actions/configure-pages@v5`, `actions/upload-pages-artifact@v3` (path `site`) and `actions/deploy-pages@v4`, with `permissions: pages: write, id-token: write, contents: read` and a `github-pages` environment. Enable Pages with source "GitHub Actions" (`gh api -X POST repos/ridzria/citron-irc/pages -f build_type=workflow`, or `PUT` if it already exists). Report the live URL (expected https://ridzria.github.io/citron-irc/).
- `CHANGELOG.md` under [Unreleased] → Added: "View → Mark Scrollback (⌘L), Clear Mark (⇧⌘L), Go To Mark (⌥⌘L): a line showing where you stopped reading (Batch 13b)"; "Channel → Mode… (⌘O): channel modes as checkboxes, +k password and +l limit (Batch 13b)"; "The title bar shows your status, the channel modes and the member count, like LimeChat (Batch 13b)"; "Website and help pages in site/, published with GitHub Pages (Batch 13b)". → Changed: "Channel List… is now ⇧⌘J (⌘L is Mark Scrollback, as in LimeChat) (Batch 13b)". Also merge the two "### Fixed" headings under [Unreleased] into one, and change the Batch 12b4 line's "Server Properties → Other channels" to "Server Properties → On Login".
- Commit `Mark scrollback, channel modes, title bar, website` and push `main`. Confirm CI and the Pages deploy pass (links in handoff).
- User checks in Xcode (⌘R):
  1. In #citron: the title shows "Libera.Chat · @yournick · +nst · 1 member" (or similar).
  2. ⌘L → a "──── marked ────" line under the newest message; chat a bit; scroll up; ⌥⌘L → jumps to the mark and flashes it; ⇧⌘L → gone.
  3. ⌘O in a channel where you're @ → tick +m and +l 10 → OK → server window/channel shows "sets mode +ml 10"; title shows +lmnst; ⌘O again → untick both → OK → back.
  4. ⇧⌘J opens the Channel List.
  5. Open the website link from Codex's report in your browser.

### Batch 13c — Channel Properties, Add/Delete Channel, paste dialog
**Status:** Done 2026-12-07. Commit `7806467`; [CI](https://github.com/ridzria/citron-irc/actions/runs/47795468616) and [Pages deploy](https://github.com/ridzria/citron-irc/actions/runs/47795468665) passed.

Claude has changed (read, don't redesign):
- New `App/Citron/ChannelPropertiesView.swift` (`ChannelPropertiesView` — Add Channel… / Channel Properties… ⌘I: name, password, Join on connect, "When creating the channel" modes and topic; `PasteDialogView` — multi-line paste / Edit → Paste Dialog… ⇧⌘V, one line every 0.5 s).
- `ServerSettings.swift`: `channelSetup`, `ChannelSetup`, `setChannel(_:key:autoJoin:setup:)`, `removeChannel(_:)`.
- `AppModel.swift`: `ChannelEditor`, `channelEditor`, `addChannel()`, `editSelectedChannel()`, `saveChannel(_:)`, `deleteSelectedChannel()`, `pasteText`, `showPasteDialog()`, `sendPasted(_:)`, `pasteLines(_:)`.
- `ServerConnection.swift`: `listChannel(_:)`; on end of NAMES (366) applies the channel setup when you're the only member and @.
- `ChatInputField.swift`: ⌘V with several lines → `onMultilinePaste`. `BufferView.swift` wires it (not in the server window). `ContentView.swift`: the two sheets. `CitronCommands.swift`: Edit → Paste Dialog… ⇧⌘V; Channel → Add Channel…, Delete Channel, Channel Properties… ⌘I.
- `site/help/` (channels, shortcuts, coming-soon) updated.

Steps
- Add `ChannelPropertiesView.swift` to the `Citron` target.
- Run `swift test` (expect **163**, no package changes). Build **Debug and Release**. No new warnings.
- Optional tidy: if newer major versions of `actions/configure-pages`, `actions/upload-pages-artifact` or `actions/deploy-pages` exist that run on Node 24, update `.github/workflows/pages.yml`; otherwise leave it.
- `CHANGELOG.md` under [Unreleased] → Added: "Channel → Add Channel…, Delete Channel and Channel Properties… (⌘I): password, join on connect, and modes/topic set when you create a channel (Batch 13c)"; "Pasting several lines shows them first and sends one line every half second; Edit → Paste Dialog… (⇧⌘V) (Batch 13c)".
- Commit `Channel properties, add/delete channel, paste dialog` and push `main`. Confirm CI and Pages pass (links in handoff).
- User checks in Xcode (⌘R):
  1. Libera → Channel → Add Channel… → `#citron-test4`, Modes `+nt`, Initial topic `Testing Citron` → Add & Join → joins; the channel gets +nt and the topic (you're the first one in).
  2. ⌘I on it → untick Join on connect → Save; ⌘U → On Login shows it unticked.
  3. Channel → Delete Channel → it leaves and disappears; not in ⌘U → On Login.
  4. Copy three lines of text, click the message box in #citron, ⌘V → the paste dialog shows "3 lines" → Send → three messages, half a second apart.
  5. ⇧⌘V → dialog with the clipboard; Cancel.

### Batch 13d — Formatting made friendly: buttons, colour palette, live preview, coloured topics
**Status:** Done 2026-12-07. Commit `eef62f7`; [CI](https://github.com/ridzria/citron-irc/actions/runs/47797156561) and [Pages deploy](https://github.com/ridzria/citron-irc/actions/runs/47797156486) passed.

Claude has changed (read, don't redesign):
- **IRCKit**: `IRCFormatting.annotate(_:)` (`AnnotatedRun`: UTF-16 ranges of codes and styled text) and `colorNames`. New test file `Tests/IRCKitTests/IRCAnnotateTests.swift` (4 tests).
- **App**: new `App/Citron/FormattingControls.swift` (`FormattingButtons` B/I/U/colour, `ColorPalette` 16 swatches — click text colour, ⇧-click background, Plain, Close — and `FormattingInsert`). `MessageLogView.swift` (`LineRenderer.applyLiveFormatting`, `LineRenderer.color` now internal; notifications `.citronShowColorPalette`, `.citronInsertFormatting`). `ChatInputField.swift` (`allowsEditingTextAttributes`, restyles as you type (not during IME composition), inserts codes around the selection, Ctrl+K also shows the palette). `BufferView.swift` (palette overlay, buttons, Esc closes palette; `TopicBar.formatted` — topic in colour with clickable links). `SettingsView.swift` (Appearance → "Show formatting buttons").
- `site/help/` (formatting, themes, coming-soon) updated.

Steps
- Add `FormattingControls.swift` to the `Citron` target.
- Run `swift test --package-path Packages/CitronKit`. Expect **167 tests** (34 IRCKit + 128 SessionKit + 5 LogKit; report exact numbers).
- Build **Debug and Release** (`CODE_SIGNING_ALLOWED=NO`). No new warnings.
- `CHANGELOG.md` under [Unreleased] → Added: "Formatting buttons (B, I, U, colour) beside the message box; they format the selection or what you type next (Batch 13d)"; "Colour palette on Ctrl+K or the colour button: 16 colours with names, ⇧-click for background (Batch 13d)"; "The message box shows bold, italic, underline and colours as you type (Batch 13d)"; "Channel topics show their colours and formatting (Batch 13d)".
- Commit `Formatting buttons, colour palette, live formatting, coloured topics` and push `main`. Confirm CI and Pages pass (links in handoff).
- User checks in Xcode (⌘R):
  1. Buttons B I U and a palette icon sit right of the message box (not in the server window). Hover → "Bold (⌃B)" etc.
  2. Type `hello world`, select `world`, click **B** → `world` turns bold in the box; send → bold in the channel (LimeChat sees it bold too).
  3. Ctrl+K → palette appears above the box; click red → type `red text` → it's red in the box; send.
  4. Click the palette button, ⇧-click yellow, type → yellow background. **Plain** ends the colour. Esc closes the palette.
  5. Ctrl+K then type `4` → palette stays; type a letter → palette closes, text is red.
  6. A channel with a coloured topic (or set one: `/topic ` + Ctrl+K 4 + `red` ) → the topic bar shows the colour; links still open.
  7. Settings → Appearance → untick "Show formatting buttons" → they disappear.
  8. Japanese/Chinese input method (if you use one) still works in the message box.

### Batch 13e — Highlight words, ignore list, Delete Channel asks first, own CTCP display
**Status:** Done 2026-12-07. Commit `bbb036f`; [CI](https://github.com/ridzria/citron-irc/actions/runs/47800425561) and [Pages deploy](https://github.com/ridzria/citron-irc/actions/runs/47800425554) passed after rerun.

Also found in 13d testing and fixed here: **coloured topics didn't show their colours** — the topic text had one view-wide `foregroundStyle` that painted over the per-run colours. `BufferView.swift` `TopicBar` now gives every run its own colour (theme colour by default). Add to `CHANGELOG.md` → Fixed: "Topic colours now show in the topic bar (Batch 13e)". User check: set a topic with a red word → it's red in the topic bar.

Claude has changed (read, don't redesign):
- **SessionKit**: new `Sources/SessionKit/IgnoreMask.swift` (normalise + wildcard match); `NetworkState.highlightWords`, `ignoreMasks` (ignored PRIVMSG/NOTICE/CTCP dropped), `containsWord`; your own CTCP shows as "You sent CTCP VERSION to #c." (was shown as a request from yourself because of echo-message), own automatic replies hidden; `InputCommand.ignore` / `.unignore`, `/ignore` and `/unignore` in `InputParser` and `CommandCatalog`; `LimeChatServer.ignores`. New test file `Tests/SessionKitTests/IgnoreAndHighlightTests.swift` (6 tests); `LimeChatImportTests` updated.
- **App**: `ServerSettings.swift` (`ignores`, `HighlightSettings`, `.citronHighlightWordsChanged`), `ServerConnection.swift` (ignore list and highlight words into the state; `/ignore`, `/unignore` with notes), `AppModel.swift` (highlight-words observer, `channelPendingDeletion`, `confirmDeleteSelectedChannel()`, member action Ignore, import fills ignores), `ContentView.swift` (Delete Channel confirmation), `CitronCommands.swift` (Delete Channel…), `MemberListView.swift` (right-click → Ignore), `ServerSettingsView.swift` (**Ignores** tab), `SettingsView.swift` (**Notifications** tab: Highlight words).
- `site/help/` (commands, notifications, servers, channels, coming-soon) updated.

Steps
- No new app files. Run `swift test --package-path Packages/CitronKit`. Expect **173 tests** (34 IRCKit + 134 SessionKit + 5 LogKit; report exact numbers).
- Build **Debug and Release** (`CODE_SIGNING_ALLOWED=NO`). No new warnings.
- `CHANGELOG.md` under [Unreleased] → Added: "Highlight words (Settings → Notifications): highlighted and notified like your nickname (Batch 13e)"; "Ignore list: /ignore, /unignore, right-click → Ignore, Server Properties → Ignores; imported from LimeChat (Batch 13e)". → Changed: "Channel → Delete Channel… asks first (Batch 13e)". → Fixed: "Your own CTCP requests no longer show as requests from yourself (Batch 13e)".
- Commit `Highlight words, ignore list, delete confirmation` and push `main`. Confirm CI and Pages pass (links in handoff).
- User checks in Xcode (⌘R):
  1. Settings → Notifications → add `citron` → from LimeChat say "I like Citron" in #citron → highlighted + notification; "citronella" isn't.
  2. In Citron: `/ignore yournick` (the LimeChat nick) → note "Ignoring yournick!*@*"; LimeChat's messages in #citron and private messages no longer appear. `/ignore` lists it. ⌘U → Ignores shows it. `/unignore yournick` → messages appear again.
  3. Member list → right-click someone → Ignore → added (then remove it in ⌘U → Ignores).
  4. Channel → Delete Channel… → asks "Delete #…?" → Cancel keeps it; Delete removes it.
  5. `/ctcp #citron VERSION` → server window says "You sent CTCP VERSION to #citron." (once).

### Batch 13e2 — Fixes from 13e testing
**Status:** Done 2026-12-07. Commit `941c3e0`; [CI](https://github.com/ridzria/citron-irc/actions/runs/47803694341) and [Pages deploy](https://github.com/ridzria/citron-irc/actions/runs/47803694193) passed.

Claude has changed (read, don't redesign):
- `SettingsView.swift`: Notifications → Highlight words — the text box was invisible (only its label showed); now a visible rounded field "Type a word or phrase to add".
- `MemberListView.swift` (`MemberAction.unignore`, `isIgnored` passed to the menu), `ContentView.swift` (passes `server.isIgnored`), `ServerConnection.swift` (`isIgnored(_:)`), `AppModel.swift` (runs `/unignore`): the member right-click menu shows **Unignore** for someone already ignored.
- `site/help/troubleshooting.html`: "Colours don't show, but the colour numbers do" (some networks strip colours from topics).

Steps
- No new files. Run `swift test` (expect **173**). Build **Debug and Release**. No new warnings.
- `CHANGELOG.md` under [Unreleased] → Fixed: "Settings → Notifications: the highlight word box is visible (Batch 13e2)"; Added: "Member menu shows Unignore for ignored people (Batch 13e2)".
- Commit `Fix highlight word field; Unignore in member menu` and push `main`. Confirm CI and Pages pass.
- User checks in Xcode (⌘R): Settings → Notifications → type `citron` → Add → listed. Right-click an ignored member → "Unignore" → messages show again.

### Batch 13f — Events with notifications and sounds; Mentions window
**Status:** Done 2026-12-07. Commit `cf53b3e`; [CI](https://github.com/ridzria/citron-irc/actions/runs/47804880120) and [Pages deploy](https://github.com/ridzria/citron-irc/actions/runs/47804879966) passed.

Claude has written (read, don't redesign):
- **SessionKit**: `ChatEvent` (kinds: highlight, new private message, private message, private notice, channel message, channel notice, kicked, invited, logged in, disconnected) in `ChatModels.swift`; `NetworkState.drainEvents()` and events from messages, KICK (you) and INVITE. New test file `Tests/SessionKitTests/ChatEventTests.swift` (4 tests).
- **App**: new `App/Citron/Events.swift` (`EventSetting`, `EventSettings` — per-event notify + sound, defaults keep today's behaviour; Dock bounce, quiet while active, join when invited; `Mention`). New `App/Citron/MentionsView.swift` (View → Mentions ⇧⌘M: table, filter, double-click to go there, Clear). `Notifier.swift` (`post(…sound:)`: Default, a macOS sound via NSSound, or none). `ServerConnection.swift` (`onEvent`; logged in / disconnected events). `AppModel.swift` (`handle(_:serverID:)` replaces the notification code in `highlighted`, `mentions`, `mentionsRequested`, `showMention`, `clearMentions`). `CitronApp.swift` (`Window("Mentions")`). `ContentView.swift` (opens it). `CitronCommands.swift` (View → Mentions ⇧⌘M). `SettingsView.swift` (Notifications → **Events** table + 3 options).
- `site/help/` (notifications, shortcuts, coming-soon) updated.

Steps
- Add `Events.swift` and `MentionsView.swift` to the `Citron` target.
- Run `swift test --package-path Packages/CitronKit`. Expect **177 tests** (34 IRCKit + 138 SessionKit + 5 LogKit; report exact numbers).
- Build **Debug and Release** (`CODE_SIGNING_ALLOWED=NO`). No new warnings.
- `CHANGELOG.md` under [Unreleased] → Added: "Settings → Notifications → Events: notification and sound for each event (highlight, private messages, notices, channel messages, kicked, invited, logged in, disconnected), Dock bounce, quiet while in front, join when invited (Batch 13f)"; "View → Mentions (⇧⌘M): every mention and private message from all servers, with filter; double-click to go there (Batch 13f)".
- Commit `Events with sounds, Mentions window` and push `main`. Confirm CI and Pages pass (links in handoff).
- User checks in Xcode (⌘R):
  1. Settings → Notifications → Events: 10 rows with Notify and a sound menu; choosing a sound plays it.
  2. Set **Highlight** to sound "Submarine". From LimeChat, mention Citron's nick in a channel you're not looking at → notification + Submarine.
  3. Turn **Channel message** Notify on → any message in another channel notifies; turn it off again.
  4. From LimeChat, `/invite <citron nick> #citron-test5` → "… invited you to #citron-test5" notification. With "Join a channel automatically when invited" on → Citron joins.
  5. Put Citron in the background, send a private message from LimeChat → the Dock icon bounces once.
  6. ⇧⌘M → Mentions lists the mention and the private message; filter works; double-click → main window shows that conversation.

### Batch 13g — Clickable nicknames and #channels, away status, LimeChat sounds
**Status:** Done 2026-12-07. Commit `cdaea31`; [CI](https://github.com/ridzria/citron-irc/actions/runs/47807632822) and [Pages deploy](https://github.com/ridzria/citron-irc/actions/runs/47807632917) passed.

Also from 13f testing, fixed here (`AppModel.swift`, `SettingsView.swift`): **no notification while Citron was minimised** — "you're looking at it" now also needs the main window to be the key window, visible, not minimised and not covered (`isLookingAtMainWindow`); **invitations always notify** (like kicks); the **sound menus line up** on the right in Settings → Notifications. If `NSApp.keyWindow?.identifier` for the main window doesn't start with "main", report its actual value (don't redesign). Add to `CHANGELOG.md` → Fixed: "Notifications arrive while Citron's window is minimised or hidden (Batch 13g)"; Changed: "Invitations always notify (Batch 13g)". User check: minimise Citron, mention it from LimeChat → notification; invite it while looking at the server window → notification.

Claude has written (read, don't redesign):
- **SessionKit**: `ChatMember.isAway`; `NetworkState` handles `AWAY` (away-notify), WHO replies 352/315 (`expectSilentWho` — Citron's own WHO after joining doesn't fill the server window); `LimeChatEventSettings.read(fromPropertyList:)` (LimeChat `event<Name>Sound` / `event<Name>Growl`). New test file `Tests/SessionKitTests/AwayTests.swift` (2 tests); 1 new test in `LimeChatImportTests.swift`.
- **App**: `MessageLogView.swift` (nicknames carry `.citronNick`, #channels `.citronChannel` + underline; `MessageTextView` single-click → nickname menu / join channel; normal selection otherwise). `BufferView.swift` passes the handlers. `ServerConnection.swift` (`askWhoIsAway` after joining, ≤ 500 members; `joinAndShow(_:)`). `MemberListView.swift` (away members dimmed, tooltip). `Events.swift` ("Beep" sound, `EventSettings.apply(_:)`). `LimeChatImportView.swift` (Review step: "Also copy LimeChat's notification sounds").
- `site/help/` (channels, limechat, coming-soon) updated.

Steps
- No new app files. Run `swift test --package-path Packages/CitronKit`. Expect **180 tests** (34 IRCKit + 141 SessionKit + 5 LogKit; report exact numbers).
- Build **Debug and Release** (`CODE_SIGNING_ALLOWED=NO`). No new warnings.
- `CHANGELOG.md` under [Unreleased] → Added: "Click a nickname in the messages for its menu; click a #channel to join it (Batch 13g)"; "Away people are dimmed in the member list (away-notify and WHO) (Batch 13g)"; "LimeChat import can copy your notification sounds; \"Beep\" sound (Batch 13g)".
- Commit `Clickable nicknames and channels, away status, LimeChat sounds` and push `main`. Confirm CI and Pages pass (links in handoff).
- User checks in Xcode (⌘R):
  1. Click a nickname in a message → menu (Open Conversation, Whois, …, Ignore). Dragging across text still selects.
  2. Someone types `#citron-test6` → it's underlined; click → Citron joins it and shows it.
  3. Mark LimeChat `/away lunch` → its nick dims in Citron's member list (hover: "… is away"); `/away` → normal again. The server window doesn't fill with WHO lines when you join.
  4. Server → Import from LimeChat… → Review shows "Also copy LimeChat's notification sounds (4 events)"; Cancel or import a server you don't have — then Settings → Notifications → Events: Logged in = Beep, New private message = Blow, Private message = Bottle, Private notice = Frog.

### Batch 14 — First-run welcome, notifications-blocked bar, file type names
**Status:** In progress. (New rules 9 and 10 in "How Codex works" apply from this batch: hand off right after pushing; check the previous CI run first.)

The app icon stays as it is (the working C2 icon is final; macOS makes the Dark/Clear/Tinted versions). Claude has written (read, don't redesign):
- New `App/Citron/WelcomeView.swift`: `WelcomeView` (first launch with no servers: Import from LimeChat… if its settings exist, or Set Up a Network — network, nickname with validation, NickServ password, channels, theme — Connect; Skip for Now) and `NotificationsBlockedBar`.
- `AppModel.swift`: `isShowingWelcome` (replaces opening the Add Server sheet on first launch), `addConfiguredServer(_:nicknamePassword:)`, `showNotificationsBlockedBar` + `checkNotificationPermission()` (3 s after launch and whenever Citron becomes active), `openNotificationSettings()`, `dismissNotificationsBar()`. `Notifier.swift`: `checkBlocked(_:)`. `ContentView.swift`: welcome sheet; the bar above the messages.
- File type identifiers now match the bundle ID: `Theme.swift` → `com.ridzria.citron.theme`, `SettingsBackup.swift` → `com.ridzria.citron.settings`.
- `site/help/` (getting-started, troubleshooting: Focus and blocked notifications) updated.

Steps
- First: check the Batch 13g CI run passed (rule 10).
- Add `WelcomeView.swift` to the `Citron` target.
- **Info.plist**: change `io.github.ridzria.citron.theme` → `com.ridzria.citron.theme` and `io.github.ridzria.citron.settings` → `com.ridzria.citron.settings` in both `UTExportedTypeDeclarations` and `CFBundleDocumentTypes` (4 places). Don't touch the Keychain service string `io.github.ridzria.citron` in `Keychain.swift` (changing it would lose saved passwords).
- Run `swift test` (expect **180**, no package changes). Build **Debug and Release**. No new warnings.
- `CHANGELOG.md` under [Unreleased] → Added: "Welcome window on first launch: import from LimeChat or set up a network, nickname and theme in one step (Batch 14)"; "A bar tells you when macOS is blocking Citron's notifications, with a button to System Settings (Batch 14)". → Changed: "File types renamed to com.ridzria.citron.theme / .settings (Batch 14)".
- Commit `Welcome window, notifications-blocked bar, file type names`, push `main`, hand off with the CI link ("CI running").
- User checks in Xcode (⌘R):
  1. To see the welcome without losing your setup (passwords included): quit Citron, then in Terminal `defaults export com.ridzria.citron ~/Desktop/citron-backup.plist && defaults delete com.ridzria.citron servers.v1`, then ⌘R → **Welcome to Citron** with Import from LimeChat… / Set Up a Network / Skip. Try Set Up a Network → Libera.Chat, a test nickname, theme → Connect → connects. Then quit Citron and restore everything exactly: `defaults import com.ridzria.citron ~/Desktop/citron-backup.plist`, ⌘R.
  2. System Settings → Notifications → Citron → turn **Allow notifications** off → switch back to Citron → orange bar "macOS is blocking Citron's notifications…" → **Open Notification Settings** opens Citron's page; turn it back on → switch back → the bar is gone. ✕ hides it until next launch.
  3. Settings → Appearance → Export a theme → Finder Get Info → Kind "Citron Theme"; Import it back works.

### Batch 14b — Fixes from Batch 14 testing
**Status:** In progress.

Claude has changed (read, don't redesign):
- `BufferView.swift` / `ContentView.swift`: the notifications-blocked bar is now inside the conversation, above the topic bar — it overlapped the title under macOS 26's transparent toolbar.
- `ServerSettings.swift` (`ServerStore.load`): removes the old `serverSettings.v1` entry once `servers.v1` exists (it brought a server back when `servers.v1` was deleted).
- `SessionKit/NetworkState.swift`: `advice(forClosing:)` — after `ERROR` a plain-words explanation when a network requires SASL from your connection (e.g. Libera on a VPN) or has banned the connection. Test `explainsSASLRequiredDisconnects` in `NetworkStateTests.swift`.
- `.gitignore`: ignores the `Claude outputs/` scratch folder. `site/help/troubleshooting.html`: SASL-required entry.

Steps
- First: check the Batch 14 CI and Pages runs passed (rule 10).
- No new files. Run `swift test` (expect **181**: 30… report exact numbers). Build **Debug and Release**. No new warnings.
- `CHANGELOG.md` under [Unreleased] → Fixed: "The notifications-blocked bar no longer overlaps the window title (Batch 14b)"; Added: "When a network closes the connection because it needs SASL from your connection (e.g. on a VPN), Citron explains what to do (Batch 14b)".
- Commit `Fix blocked bar position; SASL-required advice; drop old settings key`, push `main`, hand off with the CI link ("CI running").
- User checks in Xcode (⌘R): turn Citron's notifications off in System Settings → the orange bar sits below the title, above the topic, with the button visible; turn them back on.

### Batch 15a — In-app Help and the Help menu
**Status:** In progress.

Claude has written (read, don't redesign):
- New `App/Citron/HelpView.swift`: `HelpView` (Help window: sidebar of the help pages with "Search Help" across all of them, page in a `WKWebView`, search text highlighted; help links stay in the window, other links open in the browser), `HelpLibrary` (loads `site/help/*.html` from the app bundle), `HelpWebView`.
- `AppModel.swift`: `helpPage`, `helpRequested`, `showHelp(_:)`, `showWhatsNew()`, `reportBug()` (GitHub issue with Citron and macOS versions only), `joinSupportChannel()`, `websiteURL`, `repositoryURL`. `CitronApp.swift`: `Window("Citron Help", id: "help")`. `ContentView.swift`: opens it. `CitronCommands.swift`: **Help menu** — Citron Help (⌘?), Keyboard Shortcuts, Coming from LimeChat, What's New, Report a Bug…, Citron Website, Join #citron on Libera.Chat.

Steps
- First: check the Batch 14b CI and Pages runs passed (rule 10).
- Add `HelpView.swift` to the `Citron` target. Link **WebKit.framework** if Xcode doesn't do it automatically.
- **Bundle the help:** add the repo's `site/` folder to the `Citron` target as a **folder reference** (blue folder, "Create folder references"), in Copy Bundle Resources, so the app contains `Contents/Resources/site/help/*.html` and `site/assets/`. Don't copy files; reference the existing folder. `README-site.md` inside it may be included or excluded (exclude if easy).
- Run `swift test` (expect **181**). Build **Debug and Release**. No new warnings. Check the built app contains `Citron.app/Contents/Resources/site/help/index.html` (report the path).
- `CHANGELOG.md` under [Unreleased] → Added: "Help menu: Citron Help (⌘?) with searchable help pages that work offline, Keyboard Shortcuts, Coming from LimeChat, What's New, Report a Bug…, Citron Website, Join #citron on Libera.Chat (Batch 15a)".
- Commit `In-app help and Help menu`, push `main`, hand off with the CI link ("CI running").
- User checks in Xcode (⌘R):
  1. Help → Citron Help (⌘?) → window with the page list on the left and Help Home on the right, in light or dark to match macOS.
  2. Type `ignore` in Search Help → only matching pages; open one → the word is highlighted.
  3. Click a link inside a help page → stays in the window, sidebar follows. Click a GitHub link → opens in the browser.
  4. Help → Keyboard Shortcuts → opens on that page. Help → Report a Bug… → GitHub "New issue" with Citron and macOS versions filled in (don't submit). Help → What's New → changelog. Help → Citron Website → the site.
  5. Help → Join #citron on Libera.Chat → selects Libera and joins #citron.

### Batch 15b — Demo mode, cleaner in-app Help, no personal nicknames in the repo
**Status:** Done.

Claude has written (read, don't redesign):
- New `App/Citron/DemoData.swift`: demo mode with the `-CitronDemo` launch argument — two made-up servers (Libera.Chat: #citron, #swift, #macos and a private chat; Rizon: #lounge) with members, ops/voice, away people, a coloured topic, a mention, an action and formatted text. Nothing connects, nothing is saved, no logs or Keychain.
- `AppModel.swift`: loads the demo instead of saved servers when active (opens on #citron, two demo mentions), never saves servers in demo. `ServerConnection.swift`: `loadDemo(_:)`; in demo it never connects, and what you type is shown as sent without leaving the Mac.
- `HelpView.swift`: inside the app, help pages hide the website's header, page list and footer (injected stylesheet) — the window already has its own page list.
- Personal IRC nicknames replaced with neutral examples in `LimeChatImportTests.swift`, `ContentView.swift` (comment), `docs/CODEX-WORKPLAN.md` and `docs/PLAN.md`.

Steps
- First: check the Batch 15a CI and Pages runs passed (rule 10).
- Add `DemoData.swift` to the `Citron` target.
- **Scheme**: duplicate the shared `Citron` scheme as **"Citron (Demo)"** (shared, committed) with the launch argument `-CitronDemo` checked in Run → Arguments. The normal `Citron` scheme stays unchanged.
- Run `swift test` (expect **181**). Build **Debug and Release**. No new warnings.
- `CHANGELOG.md` under [Unreleased] → Added: "Demo mode for screenshots (the \"Citron (Demo)\" scheme / -CitronDemo): made-up servers and conversations, nothing sent or saved (Batch 15b)". Changed: "Help pages inside Citron show just the page, without the website's navigation (Batch 15b)".
- Commit `Demo mode; cleaner in-app help; neutral example nicknames`, push `main`, hand off with the CI link ("CI running").
- User checks in Xcode: choose the **Citron (Demo)** scheme → ⌘R → Libera.Chat and Rizon with #citron open (topic, members, messages); nothing connects. Switch back to the **Citron** scheme → ⌘R → your real servers are untouched. Help → Citron Help → pages show without the website's top bar and page list.

### Batch 15b2 — Website screenshots; demo Mentions times match the chat
**Status:** Done.

Claude has written (read, don't redesign):
- New folder `site/assets/shots/`: 19 WebP screenshots (Light, plus a `-dark` twin for most) taken in demo mode, plus the Channel List.
- `site/index.html` and `site/help/*.html`: screenshot placeholders replaced with `<picture>` (Dark mode shows the `-dark` image). Placeholders we can't fill yet (Search All Logs, LimeChat import, member menu, notification banner) are removed for now. `site/assets/style.css`: rules for screenshots. `site/README-site.md`: how screenshots are made, and what's still to take.
- `App/Citron/DemoData.swift`: more #citron lines and colours in jonas's line (from 15b testing); `say` and `privateMessage` return the line's time; `DemoData.Server` carries the demo mentions. `AppModel.swift`: demo mentions come from DemoData with the same times as the chat lines (they were 25 and 10 minutes before "now", so they didn't match).
- The two shared schemes were re-saved by Xcode (formatting only; the Demo scheme still passes `-CitronDemo`). Commit them as they are.

Steps
- First: check the Batch 15b CI and Pages runs passed (rule 10).
- Run `swift test` (expect **181**). Build **Debug and Release**. No new warnings.
- Check the `site/` folder reference in the app still copies everything, including `assets/shots/` (it's a folder reference, so it should).
- `CHANGELOG.md` under [Unreleased] → Added: "Screenshots on the website and in Help (Batch 15b2)". Fixed: "Demo mode: the Mentions window shows the same times as the chat (Batch 15b2)".
- Commit `Website screenshots; demo mentions match chat times`, push `main`, hand off with the CI link ("CI running").
- User checks: website (after Pages deploys) shows the screenshots, and the Dark versions in Dark mode. In Xcode, **Citron (Demo)** → ⌘R → ⇧⌘M: nadia's and maria's mentions show the same times as their lines in the chat. Help → Citron Help → Themes and appearance shows the screenshots.

### Batch 15c — Mac polish: readable colours, accessibility, tidier tables
**Status:** Done.

Claude has written (read, don't redesign):
- `Theme.swift`: new `ReadableColor` — an mIRC colour with less than 3:1 contrast against the background is darkened (light background) or lightened (dark background) just enough. With the Citron theme (no theme background) it's a dynamic colour that follows Light/Dark. Colours that are already readable, or come with a background colour, are left as sent.
- `MessageLogView.swift`: `LineRenderer.readableForeground(_:on:)`, used for message text and the live formatting in the message box. `BufferView.swift`: the topic bar uses it too (new `background:` parameter on `TopicBar.formatted`, default nil).
- `BufferView.swift`: the command helper's hint line ("↑↓ choose · Tab or Return…") uses `.secondary` instead of `.tertiary` (it was hard to read in Dark mode).
- `ServerSettingsView.swift` (On Login channel table) and `MentionsView.swift`: `.alternatingRowBackgrounds(.disabled)` — the empty striped rows looked like grey placeholder bars.
- VoiceOver labels: + / − in On Login, the topic bar's expand arrow, B / I / U and the palette button, the notifications bar's close button, and each server header now reads "Libera.Chat, connected" (or connecting / not connected).
- `site/help/formatting.html`: a paragraph explaining the readable-colour adjustment.

Steps
- First: check the Batch 15b2 CI run passed. The 15b2 Pages deploy failed on GitHub's side and a re-run can't fix that (it adds a second "github-pages" artifact); the user started a fresh run with Run workflow and it passed. Note for the future: if Pages fails, start a new run with `gh workflow run pages.yml`, don't re-run the failed one.
- Run `swift test` (expect **181**). Build **Debug and Release**. Fix any Swift 6 concurrency warning from `ReadableColor` (the `NSColor(name:dynamicProvider:)` closure) without changing what it does — e.g. mark `ReadableColor` `nonisolated` if the target uses MainActor default isolation. No new warnings.
- `CHANGELOG.md` under [Unreleased] → Changed: "Colours that are hard to read on the background (yellow on white, navy on black) are adjusted to stay readable (Batch 15c)"; "Clearer command helper hint, no striped empty rows in the On Login table and Mentions, VoiceOver labels for icon buttons and server status (Batch 15c)".
- Commit `Mac polish: readable colours, accessibility, tidier tables`, push `main`, hand off with the CI link ("CI running").
- User checks: send `\x0308yellow\x03 and \x0302navy\x03` (⌃K → yellow, then navy) to yourself in Light and in Dark mode — both readable in both modes, other colours unchanged. Type `/k` in Dark — the hint line is readable. Server Properties → On Login and View → Mentions — no grey stripes. With VoiceOver (⌘F5) on the sidebar, a server header reads "Libera.Chat, connected".

### Batch 15d — Theme gallery on the website
**Status:** Done.

Claude has written (read, don't redesign) — website only, no Swift changes:
- `site/assets/shots/theme-*.webp`: one crop per built-in theme (chat area and member list, 1000 × 511), plus `theme-citron-dark.webp`. `theme-monokai.webp` is replaced by the cropped version.
- `site/help/themes.html`: a gallery of all eight themes under "Built-in themes" (replaces the single Monokai screenshot). `site/assets/style.css`: `.theme-gallery` (one column on phones, two from 700 px). `site/README-site.md`: one line on the gallery.

Steps
- First: check the Batch 15c CI run passed (rule 10).
- No build or tests needed (nothing outside `site/` and this file changed); check `git status` shows only these.
- `CHANGELOG.md` under [Unreleased] → Added: "Theme gallery in Help (Batch 15d)".
- Commit `Theme gallery on the website`, push `main`, hand off with the Pages run link. If the Pages deploy fails, start a new run (`gh workflow run pages.yml`), don't re-run the failed one.
- User checks: Help → Themes and appearance on the website (phone and Mac) shows eight theme previews; Citron's follows Light/Dark.

### Batch 16a — Support links (Ko-fi)
**Status:** Done.

Claude has written (read, don't redesign):
- `site/`: every footer's "Support Citron ♥" now links to https://ko-fi.com/ridzria (the `#support` placeholder and its TODO comment are gone). New "About Citron" section on `site/index.html` (after Questions): one developer, free forever, a Ko-fi button, other ways to help. `site/README-site.md` updated.
- `App/Citron/AppModel.swift`: `AppModel.supportURL`. `App/Citron/CitronCommands.swift`: **Help → Support Citron…** opens it (after "Join #citron on Libera.Chat").
- `.github/FUNDING.yml` (`ko_fi: ridzria`) — GitHub shows a "Sponsor" button on the repo.
- `README.md`: "Supporting Citron" section before License.

Steps
- First: check the Batch 15d Pages run passed (rule 10).
- Run `swift test` (expect **181**). Build **Debug and Release**. No new warnings.
- `CHANGELOG.md` under [Unreleased] → Added: "Help → Support Citron…, a Ko-fi link on the website and a Sponsor button on GitHub (Batch 16a)".
- Commit `Support links: Ko-fi`, push `main`, hand off with the CI and Pages links. If Pages fails, start a new run (`gh workflow run pages.yml`).
- User checks: website footer "Support Citron ♥" and the About section button open ko-fi.com/ridzria. The GitHub repo page shows a ♥ Sponsor button. In Xcode (⌘R), Help → Support Citron… opens the Ko-fi page.

### Batch 16b — Release pipeline: DMG build and test run
**Status:** Done (test DMG installed and opened with Open Anyway; Keychain asked once per password — expected with ad-hoc signing).

Decisions (with Riaz, 8 Dec): v0.1 is a **free beta, DMG only**, ad-hoc signed, with "Open Anyway" steps. **No Homebrew** until Citron is signed and notarised (official casks must pass Gatekeeper since Sept 2026; a third-party tap would add `brew trust` on top of Open Anyway). Apple Developer membership is bought before the wider public launch (Batch 17). Remaining v0.1 work: 16b (this), 16c Sparkle updates, 16d release day (website download, help, tag v0.1.0).

Claude has written (read, don't redesign):
- `scripts/make-dmg.sh` (executable): Universal Release build with `MARKETING_VERSION`/`CURRENT_PROJECT_VERSION` from the arguments, `CODE_SIGNING_ALLOWED=NO`, then an **ad-hoc** `codesign --deep --sign -` (no hardened runtime — see the comment), verify, `lipo -archs`, DMG with an Applications link (`hdiutil`, UDZO), `.sha256`.
- `.github/workflows/release.yml`: tag `v*` → tests, DMG, GitHub Release (notes = that version's CHANGELOG section + `docs/release-notes-footer.md`; uploads `Citron-<v>.dmg`, `.sha256` and `Citron.dmg` for a stable download link; `--latest`, not a prerelease, so `releases/latest/download/Citron.dmg` works). Run by hand → test DMG as a run artifact, nothing published.
- `docs/release-notes-footer.md` (install + Open Anyway steps), `docs/RELEASING.md` (test build, release, how to switch on Developer ID signing later).

Steps
- First: check the Batch 16a CI and Pages runs passed (rule 10).
- Run `scripts/make-dmg.sh 0.1.0 1 build` locally once: it must build, sign ad-hoc, verify, report `x86_64 arm64`, and produce the DMG. Fix anything in the script that doesn't work, keeping its behaviour (tell Claude what changed). Don't commit `build/` — add it to `.gitignore` if it isn't ignored.
- Use the current major versions of `actions/checkout` and `actions/upload-artifact` (move off Node 20 if newer majors exist; same for `pages.yml`). Keep `runs-on: xcode-27` like `ci.yml`.
- Don't tag anything yet. Don't change `MARKETING_VERSION` in the project (the script sets it).
- `CHANGELOG.md` under [Unreleased] → Added: "Release workflow: a DMG for each tagged version, and test builds on demand (Batch 16b)".
- Commit `Release pipeline: DMG build`, push `main`, then start a **test run**: `gh workflow run release.yml -f version=0.1.0`. Hand off with the CI link and the test run link ("CI running").
- User checks: download the test DMG from the run's Artifacts (unzip), open it, drag Citron to Applications, open it → macOS warns → System Settings → Privacy & Security → Open Anyway → Citron opens with your servers. Keep the Xcode build closed while testing (Debug and Release share the bundle ID).

### Batch 16c — Updates with Sparkle
**Status:** Done (tested: Check for Updates… → up to date; Settings → General → Updates; Sparkle asked on the second launch).

Decisions (Riaz, 8 Dec): automatic update checks (Sparkle asks once on the second launch), Check for Updates…, critical updates, and a gentle "this copy is a few months old" bar. No expiry date for betas.

Claude has written (read, don't redesign):
- New `App/Citron/Updater.swift`: `@Observable` wrapper around `SPUStandardUpdaterController` — off in Debug builds and demo mode; `checkForUpdates()`, `automaticallyChecks`; the old-build reminder (build older than 90 days, automatic checks off, "Not Now" snoozes 30 days; build date from `CitronBuildDate` in Info.plist).
- `AppDelegate.swift` starts it in `applicationDidFinishLaunching`. `CitronCommands.swift`: **Citron → Check for Updates…** (after About). `SettingsView.swift`: Settings → General → Updates (toggle + Check Now). `BufferView.swift` + `WelcomeView.swift`: `OldBuildBar` under the notifications bar.
- `Info.plist`: `SUFeedURL` = https://ridzria.github.io/citron-irc/appcast.xml and `SUPublicEDKey` = `REPLACE_WITH_SPARKLE_PUBLIC_KEY` (you replace it, below).
- `scripts/make-dmg.sh`: adds `CitronBuildDate` to Info.plist before signing. `site/appcast.xml`: empty feed. `scripts/update-appcast.py`: adds a release item (notes from the CHANGELOG section; `**Critical update**` in the notes marks it critical).
- `.github/workflows/release.yml`: on a tag, signs the DMG with Sparkle's `sign_update` (secret `SPARKLE_PRIVATE_KEY`), adds the item to `site/appcast.xml`, commits it to `main` and starts `pages.yml` (pushes with GITHUB_TOKEN don't trigger workflows). Permissions now include `actions: write`.
- `site/help/privacy.html` and the FAQ on `site/index.html`: mention the optional daily update check.

Steps
- First: check the Batch 16b CI and test-release runs passed (rule 10).
- Add the **Sparkle** Swift package (https://github.com/sparkle-project/Sparkle, latest 2.x, "Up to Next Major") to the Citron target; add `Updater.swift` to the target.
- **Keys** (on Riaz's Mac, once): run Sparkle's `generate_keys` (in `…/SourcePackages/artifacts/sparkle/Sparkle/bin/`). It stores the private key in the login Keychain and prints the public key → put the public key in `Info.plist` `SUPublicEDKey`. Export the private key (`generate_keys -x sparkle-private.key`), add it as the repository secret `SPARKLE_PRIVATE_KEY` (`gh secret set SPARKLE_PRIVATE_KEY < sparkle-private.key`), then delete the file. **Tell Riaz to keep a backup of the private key** (e.g. in his password manager): if it's lost, existing copies of Citron can never be updated again.
- Check `sign_update` accepts `--ed-key-file -` (key on stdin) in the Sparkle version you added; if not, use what it does accept (never write the key into the repo or the logs). Fix the workflow if needed and tell Claude.
- Bump `actions/upload-artifact` to its current major (16b still used v4, Node 20 warning).
- `scripts/make-dmg.sh 0.1.0 2 build` locally: Sparkle.framework is inside Citron.app, the ad-hoc signature verifies, and the app launches. Run `swift test` (181), Debug and Release builds, no new warnings.
- `CHANGELOG.md` under [Unreleased] → Added: "Automatic updates: Citron → Check for Updates…, Settings → General → Updates; a gentle reminder when a copy is a few months old and update checks are off (Batch 16c)".
- Commit `Updates with Sparkle`, push `main`, start a test release run (`gh workflow run release.yml -f version=0.1.0`), hand off with the links.
- User checks: test DMG (from the run's Artifacts) → install over the old one → Citron → Check for Updates… says Citron is up to date (empty feed). Settings → General shows Updates. In Xcode (Debug), Check for Updates… says updates are off in this build. A real update is tested after v0.1.0, with v0.1.1.

### Batch 16d — Release day: About pane, website download, v0.1.0
**Status:** Done (v0.1.0 released 8 Dec; Sparkle update 0.1.0 (1) → (3) installed fine).

Claude has written (read, don't redesign):
- New `App/Citron/AboutSettingsView.swift`: **Settings → About** (icon, version + build, Check for Updates…, Website, Citron Help, Report a Bug…, Join #citron, Support Citron on Ko-fi, Acknowledgments sheet). `SettingsView.swift`: the About tab; the Updates caption now starts "When on, …".
- New `App/Citron/Acknowledgments.txt` (bundle resource): Citron's notice + a placeholder for Sparkle's licence.
- `.github/workflows/release.yml`: test artifact named "Citron test build" (Finder cut "Citron-0.1.0-test" at the first dot). `docs/RELEASING.md` updated to match.
- `site/index.html`: hero button and Download section link to `releases/latest/download/Citron.dmg`, with install steps (Done — not Move to Trash; Open Anyway in Privacy & Security), why the warning, Ko-fi, "Homebrew: coming once Citron is signed"; features intro says v0.1 is a free public beta. `site/assets/style.css`: list padding in the download card. `site/help/getting-started.html`: download link. `site/help/troubleshooting.html`: "Citron Not Opened" and the Keychain prompt after updates. `README.md`: status → free public beta with the download link.

Steps
- First: check the Batch 16c CI, Pages and test-release runs passed (rule 10).
- Add `AboutSettingsView.swift` and `Acknowledgments.txt` (as a resource) to the Citron target.
- In `Acknowledgments.txt`, replace the placeholder with Sparkle's `LICENSE` file, unchanged, from the resolved package checkout (it lists the licences of the code Sparkle bundles). Check the sheet shows it.
- Run `swift test` (181). Build Debug and Release; `scripts/make-dmg.sh 0.1.0 3 build` locally. No new warnings.
- `CHANGELOG.md`: add under [Unreleased] → Added: "Settings → About with version, links and acknowledgments (Batch 16d)". Then **rename `## [Unreleased]` to `## [0.1.0] - 2026-12-08`** and add a new empty `## [Unreleased]` above it. Put a short intro line at the top of the 0.1.0 section: "First public beta. Free and open source." (the Release workflow uses this section as release notes and in the update feed).
- Commit `Citron 0.1.0`, push `main`. Then tag and push: `git tag v0.1.0 && git push origin v0.1.0`. The Release workflow publishes the GitHub Release (Citron-0.1.0.dmg, .sha256, Citron.dmg), signs it for Sparkle, commits `site/appcast.xml` to `main` and starts the Pages deploy. Pull afterwards (the workflow pushed to `main`).
- Hand off with the CI, Release and Pages links. If any step of the Release workflow fails after the GitHub Release was created, report exactly which step — don't delete the release or the tag without asking.
- User checks: the website's Download button downloads Citron.dmg; it installs with Open Anyway; Settings → About shows "Version 0.1.0" and the acknowledgments; https://ridzria.github.io/citron-irc/appcast.xml lists Citron 0.1.0.

### Batch 16e — Friendlier 0.1.0 release notes
**Status:** Done.

The 0.1.0 notes shown in Sparkle's update window and on GitHub were our internal batch list ("(Batch 16d)", "Release workflow…"). Rule 8 is updated: user-facing changelog from now on.

Claude has written (read, don't redesign):
- `CHANGELOG.md`: the 0.1.0 section rewritten as highlights + "Good to know". The old detailed list moved to new `docs/DEVELOPMENT-LOG.md`.
- `scripts/update-appcast.py --notes-only VERSION NOTES_MD`: rewrites the notes of an existing feed item.
- Rule 8 in "How Codex works" (above).

Steps
- First: `git pull` (the Release workflow pushed `Update feed: Citron 0.1.0` to `main`). Check the 16d CI, Release and Pages runs passed (rule 10). **Also confirm the test count:** 16d reported 142; it should be 181 (34 IRCKit + 142 SessionKit + 5 LogKit). Report the per-package numbers.
- Extract the 0.1.0 section (same awk as in `release.yml`) to `notes-changelog.md`, then:
  - `python3 scripts/update-appcast.py --notes-only 0.1.0 notes-changelog.md`
  - `cat notes-changelog.md docs/release-notes-footer.md > notes.md && gh release edit v0.1.0 --notes-file notes.md`
  - delete both temporary files.
- No Swift changes: no build needed.
- Commit `Friendlier 0.1.0 release notes`, push `main` (Pages deploys the feed). Hand off with the Pages link.
- User checks: github.com/ridzria/citron-irc/releases shows the new notes; https://ridzria.github.io/citron-irc/appcast.xml has "Highlights".

### Batch 16f — Developer ID signing and notarisation (test build)
**Status:** Done (test build signed + notarised; opened without warning; Keychain asked once more as expected).

Riaz renewed the Apple Developer Program (individual, team **UEC72C3E2Y**, "Riaz Mohideen", until 8 Dec 2027). The **Developer ID Application** certificate (with private key) is in his login keychain — made on developer.apple.com because Xcode shows his role as "Admin". He has an app-specific password for notarisation in his Passwords app. Releases stay as they are until 16g; this batch makes a signed, notarised **test** build.

Claude has written (read, don't redesign):
- `scripts/make-dmg.sh`: with `DEVELOPER_ID_TEAM` set → `xcodebuild archive` (manual signing, "Developer ID Application", hardened runtime, `--timestamp`) + `-exportArchive` with a generated ExportOptions.plist (`developer-id`), verify; DMG signed; with `NOTARY_APPLE_ID`/`NOTARY_PASSWORD` → `notarytool submit --wait`, `stapler staple`, `spctl --assess`. Without → the old ad-hoc path. The build date now comes from the `CITRON_BUILD_DATE` build setting (no more plutil after signing, which would break a real signature).
- `App/Citron/Info.plist`: `CitronBuildDate` = `$(CITRON_BUILD_DATE)` (a string). `Updater.swift`: parses it as ISO 8601; empty in Xcode builds.
- `.github/workflows/release.yml`: `HAS_DEVELOPER_ID` from the secrets; a step that imports the .p12 into a temporary keychain; the build step gets `DEVELOPER_ID_TEAM=UEC72C3E2Y` and the notary secrets; the keychain is deleted at the end.
- `docs/RELEASING.md`: the Signing section (secrets, commands, renewals: membership Dec 2027, certificate Jan 2028).

Steps
- First: check the 16e Pages run passed (rule 10), and report the per-package test counts (expect 34 + 142 + 5 = 181).
- **Don't change `DEVELOPMENT_TEAM` in the project** (Debug builds keep using the personal team; releases pass the team on the command line).
- Local check on Riaz's Mac first: `DEVELOPER_ID_TEAM=UEC72C3E2Y scripts/make-dmg.sh 0.1.1 4 build` (no notary variables). It must archive, export, verify with `Authority=Developer ID Application: Riaz Mohideen (UEC72C3E2Y)` and `Runtime`, and the app must launch from `build/export/Citron.app` (Sparkle loads under the hardened runtime). Fix the script if needed, keep the behaviour, tell Claude. macOS may ask to allow codesign to use the key — that's for Riaz to click **Always Allow**.
- **Secrets — Riaz runs these himself; never ask for, print or handle the values:** tell him exactly:
  1. Keychain Access → login → My Certificates → right-click **Developer ID Application: Riaz Mohideen (UEC72C3E2Y)** → **Export…** → save as `DeveloperID.p12` on the Desktop, file format .p12, with a new password (save that password in Passwords as "Citron Developer ID .p12").
  2. In Terminal, in the repo folder, the five commands from `docs/RELEASING.md` → Signing (`gh secret set …`, then `rm ~/Desktop/DeveloperID.p12`). `NOTARY_APPLE_ID` is the Account Holder email; `NOTARY_PASSWORD` is the app-specific password.
  Then check with `gh secret list` that the four names exist.
- `swift test` (181), Debug build. No new warnings.
- Commit `Developer ID signing and notarisation`, push `main`, start a test run `gh workflow run release.yml -f version=0.1.1`. In the run log, confirm the notarisation status is **Accepted** and `spctl` says **accepted, source=Notarized Developer ID**. Hand off with the links. If notarisation is rejected, get the log (`xcrun notarytool log <id> …`) and report what it says.
- No CHANGELOG line (nothing users see yet). No tag.
- User checks: download "Citron test build" from the run → open the DMG → drag Citron to Applications (replace) → it opens **without** any "Not Opened" warning (at most macOS's normal "downloaded from the Internet — Open?" question). macOS asks for the Keychain passwords once more (new signature) → Always Allow.

### Batch 16g — Release 0.1.1 (signed and notarised)
**Status:** Done (0.1.1 released; but see 16h).

Claude has written (read, don't redesign):
- `CHANGELOG.md` [Unreleased]: the 0.1.1 notes (signed and notarised; the one-time Keychain question after updating).
- `docs/release-notes-footer.md`: install steps without Open Anyway.
- `site/index.html` (Download: two steps, a note for 0.1.0 users, "Homebrew: coming soon"; the "Why the warning?" note removed), `site/help/getting-started.html`, `site/help/troubleshooting.html` (Not Opened → only 0.1.0; Keychain → once after updating from 0.1.0), `README.md` status line.

Steps
- First: check the 16f CI and the signed test release run passed (rule 10). Tell Claude why the first 16f test run needed a rerun.
- No Swift changes: no build needed beyond what the Release workflow does.
- `CHANGELOG.md`: rename `## [Unreleased]` to `## [0.1.1] - 2026-12-08` and add a new empty `## [Unreleased]` above it.
- Commit `Citron 0.1.1`, push `main`, tag and push `v0.1.1`. The Release workflow signs, notarises, staples, publishes the GitHub Release, updates the feed and starts the Pages deploy. Pull afterwards.
- In the Release run log, confirm notarisation **Accepted** and `source=Notarized Developer ID`. Hand off with the links.
- User checks: a 0.1.0 copy → Check for Updates… offers 0.1.1 → Install Update → relaunches (Keychain asks once more → Always Allow); Settings → About shows 0.1.1. The website's Download button gets 0.1.1 and it opens without any warning.

### Batch 16h — Fix the build number (update offered forever) and release 0.1.2
**Status:** Done (0.1.2 (7) installed; Check for Updates says up to date). **Urgent:** every 0.1.0/0.1.1 user is offered 0.1.1 again after installing it.

Cause: `App/Citron/Info.plist` had `CFBundleVersion` hard-coded to `1`, so `CURRENT_PROJECT_VERSION` from `make-dmg.sh` never reached the app. Every build says "(1)"; Sparkle compares that with `sparkle:version` (the run number, 6 for 0.1.1) and keeps offering the update. Riaz's /Applications/Citron.app shows 0.1.1 (1) after installing 0.1.1 (6).

Claude has written (read, don't redesign):
- `Info.plist`: `CFBundleVersion` = `$(CURRENT_PROJECT_VERSION)`.
- `scripts/make-dmg.sh`: after building, fails if the app's version/build differ from the arguments.
- `CHANGELOG.md` [Unreleased] → Fixed.

Steps
- First: check the v0.1.1 Release run and its Pages deploy passed (rule 10). Also answer: why did the first 16f test run need a rerun?
- Check the project's `CURRENT_PROJECT_VERSION` (Debug/Release) is a number (it is 1 today; fine for Xcode builds — Xcode builds don't update themselves).
- Local: `scripts/make-dmg.sh 0.1.2 99 build` (ad-hoc is fine) must print `Version: 0.1.2 (99)`. Delete `build/` afterwards.
- `swift test` (181), Debug build. No new warnings.
- `CHANGELOG.md`: rename `## [Unreleased]` to `## [0.1.2] - 2026-12-08`, new empty `## [Unreleased]` above.
- Commit `Citron 0.1.2: fix the build number`, push `main`, tag and push `v0.1.2`. Confirm in the Release run log: `Version: 0.1.2 (<run number>)`, notarisation Accepted, feed updated. Hand off with links.
- User checks: Check for Updates… offers 0.1.2 → Install → Settings → About shows `0.1.2 (<run number>)` → Check for Updates… now says **up to date**.

### Batch 16i — 0.1.3: fixes from the first day of real use
**Status:** Done (0.1.3 released; icon packaging fine — the blank icon was a cache, cleared by a restart).

Found while setting up #citron on Libera and Rizon with Citron itself.

Claude has written (read, don't redesign):
- **Scroll position** (`MessageLogView.swift`): switching back to a conversation opened at the top, because `scrollToEndOfDocument` ran in `makeNSView` before the view had its size. Now `restorePosition()` scrolls after the first layout pass (a `Task` on the main actor), and `dismantleNSView` calls `rememberPosition()`: at the bottom → back at the newest line; scrolled up → back to the first visible character (`MessageLog.savedTopCharacter`).
- **Password masking** (new `SessionKit/SecretMasking.swift`, used in `NetworkState.route` for our own messages): passwords in IDENTIFY/LOGIN, REGISTER, GHOST/RECOVER/RELEASE/REGAIN/GROUP, SET PASSWORD, VERIFY/CONFIRM codes to NickServ/ChanServ/… show as "••••••" in the window and logs; the server gets the real text. Tests: `SecretMaskingTests.swift`.
- **Paste** (`AppModel.sendPasted`, `pastedLineAction`): lines starting with a known command run as typed (`server.execute`); `//text` sends "/text"; other lines are messages. The paste dialog works in the server window too (text lines are skipped there). `BufferView.swift`, `showPasteDialog`. Help: `site/help/channels.html`.
- **Links** (new `SessionKit/LinkRules.swift`, used in `LineRenderer.addLinks` and `TopicBar.formatted`): only text with "://", "www." or "mailto:" becomes a link — not `~nick@host` masks or bare server names. Tests: `LinkRulesTests.swift`.
- `CHANGELOG.md` [Unreleased] → Fixed (user-facing).

Steps
- First: `git pull` (the 0.1.2 Release workflow pushed the feed). Check the 0.1.2 Release and Pages runs passed (rule 10). Answer from 16h: why the first 16f test run needed a rerun.
- Add the two new SessionKit files and tests are picked up by SwiftPM automatically; nothing to add to the Xcode project for them.
- `swift test` (expect 181 + 7 = 188). Debug and Release builds. Fix any Swift 6 warning in `restorePosition()`/`rememberPosition()` without changing what they do. No new warnings.
- **Icon investigation (report only, don't change):** Riaz's notifications and Stage Manager show a blank icon for Citron even from /Applications. Report from a Release build (`scripts/make-dmg.sh 0.1.3 99 build`): `Info.plist` values `CFBundleIconFile` and `CFBundleIconName`, whether `Contents/Resources/AppIcon.icns` and `Assets.car` exist, and what `ASSETCATALOG_COMPILER_APPICON_NAME` and the app icon source (.icon / asset catalog) are in the project. Delete `build/` afterwards.
- Then release: `CHANGELOG.md` rename `## [Unreleased]` → `## [0.1.3] - 2026-12-08`, new empty `## [Unreleased]`. Commit `Citron 0.1.3`, push, tag `v0.1.3`, push the tag. Confirm `Version: 0.1.3 (<run>)` and notarisation Accepted in the log. Hand off with links.
- User checks (after updating via Check for Updates): switch channel → server → channel: each opens at the newest line; scroll up in a channel, switch away and back: same place. `/msg NickServ IDENTIFY test` shows `IDENTIFY ••••••`. Paste two lines `/msg NickServ INFO ridzria` and `hello` into a test channel: the first runs, the second is sent. A server notice with `~nick@host` shows no link.

### Batch 16j — Re-runnable website deploy; hide server mode lines
**Status:** Done (2ee2746). Cause: run #23 uploaded two `github-pages` artifacts; #24 paired upload v5 with deploy v4. Now upload-pages-artifact@v3 + deploy-pages@v4. Commit only — no tag; these go out with the next release.

The 0.1.3 feed deploy (Deploy website #23, started by the Release workflow) failed with "Fetching artifact metadata failed" and then "Multiple artifacts named github-pages … Artifact count is 2". Riaz started a fresh run by hand.

Claude has written (read, don't redesign):
- `.github/workflows/pages.yml`: rebuilt as two jobs (`build` uploads, `deploy` needs it — the layout deploy-pages recommends), a `pages` concurrency group, and the artifact named `github-pages-${{ github.run_attempt }}` with the same `artifact_name` for `deploy-pages`, so a re-run works. Riaz's manual run #24 failed too: "No artifacts named github-pages were found" right after uploading in the same job (and "Fetching artifact metadata failed").
- `App/Citron/BufferView.swift`: `isServerModeLine` — with "Show joins, parts and quits" off, mode lines set by a server (first word contains a dot) are hidden too.
- `CHANGELOG.md` [Unreleased] → Changed.

Steps
- First: `git pull`. Check the 0.1.3 Release run passed and the latest Deploy website run passed (rule 10).
- **Find the cause first:** read the failed deploy logs — `gh run list --workflow pages.yml --limit 5`, then `gh run view <id> --log-failed` for runs #23 (48023253585) and #24 — and compare with the last successful deploy (which versions ran, what the upload step reported, the artifact id/name). Tell Claude what you find, in a sentence or two.
- Check `actions/upload-pages-artifact` and `actions/deploy-pages`: use a pair that the deploy-pages README documents as working together (16c moved upload to v5 but left deploy at v4 — that mismatch may be the cause). Prefer current majors of both; if deploy-pages has no newer major, use the upload-pages-artifact major its README pairs with v4. Keep the `name`/`artifact_name` pair.
- If `.github/workflows/release.yml` also starts the Pages deploy, nothing else changes there.
- `swift test` (189), Debug build. No new warnings.
- Commit `Reliable website deploy; hide server mode lines`, push `main`. The push starts a Pages deploy — it must pass: it also publishes the 0.1.3 update feed, which hasn't gone live yet. If it fails, don't loop: report the exact error. Hand off with the links.
- User check: Settings → Appearance → untick "Show joins, parts and quits" → an empty test channel shows no "… sets mode +Cnst" lines.

### Batch 16k — Pointing hand over links
**Status:** Done (6a2603a). Commit only — no tag; goes out with the next release.

In 0.1.3 links open on click, but the pointer stays an I-beam over them. The `.cursor` attribute isn't enough in this scroll view.

Claude has written (read, don't redesign):
- `App/Citron/MessageLogView.swift`, `MessageTextView`: a tracking area (`.mouseMoved`, `.activeInActiveApp`, `.inVisibleRect`) and `mouseMoved` that sets `NSCursor.pointingHand` over `.link`, `.citronChannel` and (when the menu is available) `.citronNick`; `isClickable(_:)` reuses `clickedCharacter(_:)`.
- `CHANGELOG.md` [Unreleased] → Fixed.

Steps
- First: `git pull`. Check the latest Deploy website run passed (rule 10).
- `swift test` (189), Debug build. No new warnings (Swift 6 concurrency included).
- Commit `Pointing hand over links, channels and nicknames`, push `main`. Hand off with the links.
- User check: hover a link, a #channel and a nickname in a channel → hand; plain text → I-beam; selecting text still works; clicking a link still opens it.

### Batch 16l — Links and #channels in the topic bar
**Status:** Done (2f86a18). Known gap: no pointing hand over topic links (SwiftUI Text has no per-link cursor) — v0.2, with an AppKit topic bar. Commit only — no tag; goes out with the next release.

Topic links open on click but look like plain text (the topic's own colour overrides the link tint), and #channels in a topic aren't clickable.

Claude has written (read, don't redesign):
- `App/Citron/BufferView.swift`, `TopicBar`: `formatted(…, link:)` gives web links and #channels the theme's link colour and an underline; #channels get a `citron-channel:` URL, handled by an `openURL` environment action that calls the new `onChannel` closure (`joinAndShow`, same as the chat). Channel matches inside a web link are skipped.
- `App/Citron/MessageLogView.swift`: `LineRenderer.channelPattern` is no longer private (the topic bar reuses it).
- `CHANGELOG.md` [Unreleased] → Fixed.

Steps
- First: `git pull`. Check the latest CI run passed (rule 10).
- `swift test` (189), Debug build. No new warnings (Swift 6 concurrency included). If `LineRenderer.channelPattern` trips a Sendable/isolation error from the topic bar, fix it minimally and say how.
- Commit `Links and channels in the topic bar`, push `main`. Hand off with the links.
- User check: in #ubuntu on Libera the topic's links are link-coloured and underlined and open in the browser; `#ubuntu-next` is underlined and joins that channel when clicked; in #citron, `#citron` is a link too; the "Copy Topic" right-click still works.

### Batch 16m — Release 0.1.4
**Status:** Done (0.1.4 released 10 Dec 2026).

Steps
- First: `git pull`. Check the latest CI and Deploy website runs passed (rule 10).
- `swift test` (189 unless a later batch added tests), Debug build. No new warnings.
- `CHANGELOG.md`: rename `## [Unreleased]` → `## [0.1.4] - <today>`, new empty `## [Unreleased]`. Commit `Citron 0.1.4`, push, tag `v0.1.4`, push the tag.
- Watch the Release run: `Version: 0.1.4 (<run>)`, notarisation Accepted, appcast committed, Deploy website started and passed. If the deploy fails, start one new run (`gh workflow run pages.yml`); if that fails too, report the exact error — don't loop. Hand off with links.
- User check: installed Citron → Check for Updates offers 0.1.4 → install → Settings → About shows 0.1.4; links/#channels/nicknames show the hand; topic links are coloured.

### Batch 16n — Calmer reconnect after waking the Mac
**Status:** Done (7600dfa; CI #108 passed on re-run — first run hung on GitHub's side). Commit only — no tag; goes out with the next release.

After a long sleep, Riaz's Rizon server window showed: four reconnect attempts within a second (each "network back" signal cancelled the backoff and started a new attempt while Wi-Fi was still settling), then 15 red "You have not registered" lines (451). Cause of the 451s: every further network signal made `networkMayHaveChanged()` send a PING while the connection was open but not yet registered; servers (Rizon's hybrid/plexus) answer an unregistered PING with 451, which counted as activity and cleared `pingDeadline`, so the next signal PINGed again.

Claude has written (read, don't redesign):
- `Packages/CitronKit/Sources/SessionKit/IRCSession.swift`: `networkMayHaveChanged()` PINGs only when `core.phase == .registered`; the watchdog's `.sendPing` sets the deadline but sends the PING only when registered (an unregistered silent connection still times out).
- `App/Citron/AppModel.swift`: `checkConnectionsSoon()` is debounced — a `checkConnectionsTask` waits 2 s after the last wake/network signal, then calls `networkMayHaveChanged()` once per server.
- `CHANGELOG.md` [Unreleased] → Fixed.

Steps
- First: `git pull`. Check the 0.1.4 Release and Deploy website runs passed (rule 10).
- If `core` isn't reachable from the watchdog code path as written, keep the behaviour and fix it minimally.
- `swift test` (189 — the watchdog timing tests don't change), Debug build. No new warnings (Swift 6 concurrency included).
- Commit `Calmer reconnect after waking the Mac`, push `main`. Hand off with the links.
- User check: with Citron connected, close the lid for 10+ minutes, open it: the server window shows at most one or two reconnect attempts and no "You have not registered" lines.

### Batch 16o — Release 0.1.5
**Status:** Done (0.1.5 released 24 Dec 2026).

Steps
- First: `git pull`. Check the latest CI run passed (rule 10).
- `swift test` (189), Debug build. No new warnings.
- `CHANGELOG.md`: rename `## [Unreleased]` → `## [0.1.5] - <today>`, new empty `## [Unreleased]`. Commit `Citron 0.1.5`, push, tag `v0.1.5`, push the tag.
- Watch the Release run: `Version: 0.1.5 (<run>)`, notarisation Accepted, appcast committed, Deploy website started and passed. If the deploy fails, start one new run (`gh workflow run pages.yml`); if that fails too, report the exact error — don't loop. Hand off with links.
- User check: installed Citron → Check for Updates offers 0.1.5 → install → About shows 0.1.5. Then close the lid 10+ min and open it: one or two reconnect lines, no "You have not registered".

### Batch 16p — Lime # for channels; Server Properties sections
**Status:** Done (8582eb5; CI 110 green after re-runs — GitHub's xcode-27 hosted runners were unavailable over Christmas).

Riaz liked the coloured # in another client's sidebar. Citron's channel rows used the `dot.radiowaves.left.and.right` symbol.

Claude has written (read, don't redesign):
- `App/Citron/ContentView.swift`, `BufferRow`: channel rows show SF Symbol `number` (semibold) in `Color.citronLime`, dimmed to 45% for channels you're not in; on the selected row of the focused sidebar (`backgroundProminence == .increased`) it uses `.primary` so it doesn't clash with the highlight. Server and private-chat icons unchanged.
- `App/Citron/Theme.swift`: `Color.citronLime` — dynamic: #B0E033 in Dark mode, #5C8C0D in Light mode.
- `App/Citron/ServerSettingsView.swift`: the sheet's `TabView` (General/Details/On Login/Ignores) is replaced by a segmented `Picker` + `switch` over a private `Pane` enum. On Riaz's MacBook Air (macOS 27.0) the TabView's tabs rendered as a tiny collapsed icon at the top of the sheet. Content views are unchanged.
- `CHANGELOG.md` [Unreleased] → Fixed + Changed.

Steps
- First: `git pull`. Check the 0.1.5 Release and Deploy website runs passed (rule 10). CI run 51608746183 was cancelled while queued on GitHub's runners (no steps ran) and re-run; once it (or any later main CI run) is green, rule 10 is satisfied.
- `swift test` (189), Debug build. No new warnings.
- If the website or help shows the sidebar's channel icon in words ("antenna"/"broadcast"), say so — don't retake screenshots.
- Commit `Lime # for channels; segmented Server Properties`, push `main`. Hand off with the links.
- User check (Xcode build, installed Citron quit first): channels show a lime #, in Light and Dark mode; a channel you've left shows a faded #; the selected channel's # is readable on the highlight; servers and private chats look as before. Server Properties (⌘I or the gear): a segmented control with General / Details / On Login / Ignores at the top, each section shows its fields, Save still works. Check on macOS 27 (MacBook Air) too.

### Batch 16q — Release 0.1.6
**Status:** Done (0.1.6 released 29 Dec 2026; installed via Sparkle on the main Mac).

Steps
- First: `git pull`. Check the latest CI run on main passed (rule 10). If a job was cancelled with "The job was not acquired by Runner of type hosted", that's GitHub capacity, not a failure: re-run the failed jobs once and wait; if it's still not acquired, stop and report.
- `swift test` (189), Debug build. No new warnings.
- `CHANGELOG.md`: rename `## [Unreleased]` → `## [0.1.6] - <today>`, new empty `## [Unreleased]`. Commit `Citron 0.1.6`, push, tag `v0.1.6`, push the tag.
- Watch the Release run: `Version: 0.1.6 (<run>)`, notarisation Accepted, appcast committed, Deploy website started and passed. If the Release job isn't acquired by a runner, re-run it once; if the deploy fails, start one new run (`gh workflow run pages.yml`). If either still fails, report the exact error — don't loop. Hand off with links.
- User check: on both Macs, Check for Updates offers 0.1.6 → install → About shows 0.1.6. On the MacBook Air (macOS 27): Server Properties shows the segmented General / Details / On Login / Ignores control; sidebar channels show the lime #.

### Batch 16r — README badges
**Status:** Done (3cfa00d). Docs only — commit, no tag.

Claude has written (read, don't redesign): `README.md` — a centred row of four shields.io badges under the tagline: latest release (lime), platform macOS 26+, Swift 6, license MIT. Deliberately no CI-status badge (GitHub's xcode-27 runners were unavailable over Christmas and the badge would show "failing" for capacity, not code) and no downloads badge yet (add once the count is meaningful).

Steps
- First: `git pull`. Check the latest CI run on main (rule 10; capacity cancellations as in 16q).
- Preview: check each badge URL returns an image (e.g. `curl -sI <url>` → 200, `image/svg+xml`) and that the release badge shows v0.1.6.
- No app code changed, so no test run needed; don't touch CHANGELOG.
- Commit `README badges`, push `main`. Hand off with the README link.

### Batch 16s — Custom domain citronirc.com
**Status:** Done (168ce70; HTTPS enforced, old site and appcast URLs 301 to citronirc.com).

Riaz bought **citronirc.com** (Cloudflare Registrar). DNS (Cloudflare, all "DNS only"/grey cloud): A `@` → 185.199.108.153 / .109.153 / .110.153 / .111.153; CNAME `www` → ridzria.github.io. The site is deployed by `.github/workflows/pages.yml` (Actions), so the custom domain is a Pages setting, not a CNAME file.

Steps
- First: `git pull`. Check the latest CI run on main (rule 10; capacity cancellations as in 16q).
- Check DNS from here: `dig +short citronirc.com` → the four 185.199.x.153 addresses; `dig +short www.citronirc.com` → ridzria.github.io + those addresses. If not, stop and report (propagation can take a few minutes).
- Set the custom domain: `gh api -X PUT repos/ridzria/citron-irc/pages -f cname=citronirc.com`. Then poll `gh api repos/ridzria/citron-irc/pages` until the certificate is approved/`https_certificate.state` is `approved` (can take up to ~30 min; check every few minutes, don't loop forever — report if it isn't approved after ~45 min). Then enforce HTTPS: `gh api -X PUT repos/ridzria/citron-irc/pages -F https_enforced=true` (keep cname).
- Verify:
  - `curl -sI https://citronirc.com/` → 200; `curl -sI https://www.citronirc.com/` → redirects to https://citronirc.com/.
  - `curl -sI https://ridzria.github.io/citron-irc/` → 301 to https://citronirc.com/.
  - **Update feed for existing installs (critical):** `curl -sIL https://ridzria.github.io/citron-irc/appcast.xml` ends in 200 with XML at https://citronirc.com/appcast.xml. Installed copies (0.1.0–0.1.6) have the old SUFeedURL and must keep getting updates via this redirect.
- Replace `https://ridzria.github.io/citron-irc/` with `https://citronirc.com/` (keep paths, e.g. `/help/`, `/appcast.xml`) in: `App/Citron/Info.plist` (SUFeedURL), `App/Citron/AppModel.swift` (websiteURL), `App/Citron/HelpView.swift` (link + the "help pages are missing" text), `App/Citron/DemoData.swift` (demo topic), `site/appcast.xml` (`<link>`), `docs/release-notes-footer.md`, `site/README-site.md`, and `scripts/update-appcast.py` if it writes the site URL. Leave `LinkRulesTests.swift` strings and older workplan history as they are. README.md links stay GitHub links; add the website link near the top if there isn't one ("Website: https://citronirc.com").
- `CHANGELOG.md` [Unreleased] → Changed: "Citron's website is now at citronirc.com (the old address redirects)."
- `swift test` (189), Debug build. No new warnings.
- Commit `Website at citronirc.com`, push `main` (no tag — the app changes ship in the next release; the push redeploys the site). Confirm the Deploy website run passed and https://citronirc.com/ still loads afterwards. Hand off with the links and the curl results.

### Batch 16t — Stop reconnecting when refused; ↑/↓ history past commands
**Status:** Done (ed362fa; 191 tests). History fix confirmed by Riaz (Xcode build).

On Riaz's MacBook Air, Libera answered `465 :You are banned from this server- SASL authentication to a verified NickServ account is required…`, then `ERROR :Closing Link: … (K-Lined)`. Citron showed the generic "banned" advice (not the SASL one) and reconnected every few seconds — which only gets refused again and can lengthen a ban.

Claude has written (read, don't redesign):
- `SessionCore.handle`: `465` → `phase = .idle` + `.fatal(reason: SessionCore.bannedStopReason)` so `IRCSession` stops reconnecting (wantsConnection = false).
- `NetworkState`: explicit `465` case shows the server's text and `advice(forClosing:)` for it (the SASL advice when the text mentions SASL required); a private `refusalExplained` flag (reset on `.connecting`) stops the following ERROR line from adding the generic "banned" advice too.
- Tests: `SessionCoreTests.swift` → suite "Refused connections" (2 tests).
- **History bug (also in this batch):** with ↑/↓ recalling a sent line that starts with a command (e.g. `/clear`), the command helper popped up and took over ↑/↓, so history got stuck. `BufferView.swift`: `@State recalledText` is set from `onHistory`'s result; `visibleMatches` stays empty while `input == recalledText`; `onChange(of: input)` clears it once the text differs (the user edits). Return on a recalled `/clear` still runs it.
- `CHANGELOG.md` [Unreleased] → Fixed.

Steps
- First: `git pull`. Check the latest CI run on main (rule 10; capacity cancellations as in 16q).
- `swift test` (expect 189 + 2 = 191), Debug build. No new warnings. If `NetworkState.serverBufferID` or `buffer(id:)` isn't accessible from the test as written, adjust the test minimally.
- Check the app side: after a `.fatal` from 465, the server row shows not connected (no "retrying in…"), and Server → Connect starts a fresh attempt.
- Commit `Stop reconnecting when refused; arrow-key history past commands`, push `main`. Hand off with links.
- User check (Air, Xcode not needed — goes out in 0.1.7): connect to Libera without SASL from the Air → one red refusal line, one SASL explanation, one "Citron stopped reconnecting…" line, and no further attempts. History (main Mac, Xcode build): send `/clear`, then two normal messages; ↑ ↑ ↑ walks back through all three and ↓ walks forward again with no popup; editing a recalled `/cl` shows the helper again.

### Batch 16u — Release 0.1.7
**Status:** Done (0.1.7 build 12, released 31 Dec 2026 after a manual re-run; both feed URLs list 0.1.7).

0.1.7 = website at citronirc.com (SUFeedURL now https://citronirc.com/appcast.xml), stop reconnecting when the network refuses the connection (465), ↑/↓ history past commands.

Steps
- First: `git pull`. Check the latest CI run on main passed (rule 10; if a job wasn't acquired by a hosted runner, re-run once, then stop and report).
- `swift test` (191), Debug build. No new warnings.
- Confirm `App/Citron/Info.plist` SUFeedURL is `https://citronirc.com/appcast.xml` and that `scripts/update-appcast.py` writes to `site/appcast.xml` as before.
- `CHANGELOG.md`: rename `## [Unreleased]` → `## [0.1.7] - <today>`, new empty `## [Unreleased]`. Commit `Citron 0.1.7`, push, tag `v0.1.7`, push the tag.
- Watch the Release run: `Version: 0.1.7 (<run>)`, notarisation Accepted, appcast committed, Deploy website passed. Then verify both feed URLs serve the 0.1.7 item: `curl -sL https://ridzria.github.io/citron-irc/appcast.xml | grep 0.1.7` and `curl -s https://citronirc.com/appcast.xml | grep 0.1.7`. Hand off with links.
- User check: on both Macs (0.1.6 installed, old feed URL) Check for Updates offers 0.1.7 → install → About shows 0.1.7. This proves the redirect path for existing installs.

### Batch 16v — Keep unread counts across restarts; clearer log divider
**Status:** Done (f143dba; 194 tests). Commit only — no tag; goes out with 0.1.8.

Riaz updated to 0.1.7 in the morning and all overnight unread counts were gone: counts lived only in memory, and every update relaunches Citron. Also, "— Earlier messages from your logs —" sits *after* the restored lines and read like a heading for what follows.

Claude has written (read, don't redesign):
- `SessionKit/ChatModels.swift`: `public struct UnreadCounts: Codable, Equatable, Sendable { unread, highlights }`.
- `SessionKit/NetworkState.swift`: `unreadSnapshot` (non-server windows with counts > 0, keyed by buffer ID); `restoreUnread(_:)` applies saved counts to existing windows and keeps the rest in `pendingUnread`, applied when `channelIndex`/`queryIndex` creates that window (e.g. on JOIN); the active window stays at zero; `restoredUnreadVersion` bumps when counts are applied. Divider text → "— Above: earlier messages from your logs —".
- `App/Citron/AppModel.swift`: `saveUnreadCounts()` (all servers' snapshots → `UnreadStore`, UserDefaults key `unread.v1`, JSON keyed by server UUID string), called when Citron goes to the background (`appActiveChanged(false)`); `connection.onCountsRestored` → `updateDockBadge()`; `UnreadStore` enum at the end of the file.
- `App/Citron/AppDelegate.swift`: `applicationShouldTerminate` calls `model.saveUnreadCounts()` first (Sparkle's relaunch goes through it too).
- `App/Citron/ServerConnection.swift`: `restoreUnreadIfNeeded()` once per launch (`unreadRestored`, not reset on reconnect) right after `restoreHistoryIfNeeded()`; `handle(_:from:)` calls `onCountsRestored` when `restoredUnreadVersion` changed (a channel created on JOIN got its counts).
- Tests: `NetworkStateTests.swift` divider text updated; new suite "Unread counts across restarts" (3 tests).
- `CHANGELOG.md` [Unreleased] → Fixed (2 lines).

Steps
- First: `git pull`. Check the latest CI run on main (rule 10; capacity cancellations as in 16q).
- `swift test` (expect 191 + 3 = 194), Debug build. No new warnings (Swift 6: `UnreadStore` is a caseless enum with static funcs; mark `nonisolated` or `@MainActor` only if the compiler asks).
- Check the website/help for the old divider text ("Earlier messages from your logs"); update any mention.
- Commit `Keep unread counts across restarts; clearer log divider`, push `main`. Hand off with links.
- User check (Xcode build; quit the installed Citron first): leave a busy channel unread until it shows a count (and a mention, if possible), quit Citron (⌘Q), relaunch from Xcode → the same counts are back in the sidebar and the Dock badge; open the channel → counts clear; the divider line reads "— Above: earlier messages from your logs —".

### Batch 16w — Help home page: no longer "before its first release"
**Status:** Done (47c3a17; live on citronirc.com/help). Website text only — commit, no tag (the push redeploys the site; the in-app Help copy ships with 0.1.8).

Claude has written: `site/help/index.html` lead paragraph → "These pages describe Citron 0.1, the current free public beta." (was "Citron is still before its first release (v0.1), so these pages describe the current development version."). Claude checked the other site and help pages: no other pre-release wording.

Steps
- First: `git pull`. Check the latest CI run on main (rule 10; capacity cancellations as in 16q — a docs-only change may proceed once the previous run's Package tests passed).
- No app code changed: no test run needed. Don't touch CHANGELOG.
- Commit `Help: Citron 0.1 is out`, push `main`. Confirm the Deploy website run passed and https://citronirc.com/help/ shows the new sentence. Hand off with links.

### Batch 16x — Release 0.1.8
**Status:** Done (f531557, v0.1.8 build 13, appcast a6b86c7).

0.1.8 = unread and mention counts survive restarts and updates (16v, tested by Riaz in the Xcode build), clearer log divider, Help home page wording (16w).

Steps
- First: `git pull`. Check the latest CI run on main passed (rule 10; if a job wasn't acquired by a hosted runner, re-run once — if GitHub says it can't be re-run because it's still queued, wait for it to finish or be cancelled, then re-run; stop and report if it still can't run).
- `swift test` (194), Debug build. No new warnings.
- `CHANGELOG.md`: rename `## [Unreleased]` → `## [0.1.8] - <today>`, new empty `## [Unreleased]`. Commit `Citron 0.1.8`, push, tag `v0.1.8`, push the tag.
- Watch the Release run: `Version: 0.1.8 (<run>)`, notarisation Accepted, appcast committed, Deploy website passed; `curl -s https://citronirc.com/appcast.xml | grep 0.1.8`. If the Release job stays queued, tell Riaz (he can re-run it from the GitHub app) rather than retrying in a loop. Hand off with links.
- User check: on both Macs, Check for Updates offers 0.1.8 → install → About shows 0.1.8. (0.1.7 doesn't save unread counts, so this one update still starts at zero; from 0.1.8 on, counts survive updates — check that on the next release.)

### Batch 16y — Date dividers in windows
**Status:** Done (73c50ed; 199 tests). Confirmed by Riaz in the Xcode build (date lines, midnight, "Above" divider).

Problem (Riaz, 1 Jan): restored lines show only the time, so a private message window reopened after 10 days shows 21:40, then 20:42, 20:43 … with no way to tell which day each message was from. It looks out of order. The same happens live when a window stays open past midnight.

Fix: a day divider line, like LimeChat/Textual (look described below).

- `NetworkState` (SessionKit): one private helper, e.g. `insertDayDividerIfNeeded(at index:, before date:)`. It appends a `.info` divider line (`isDivider: true`, text e.g. `Tuesday, 22 December 2026`) when the buffer's last line is on a different calendar day from `date`. Call it:
  - in `restoreHistory`: before the **first** restored line always (so you know the day of the oldest line), and before every restored line whose day differs from the previous one;
  - in the private `append(...)`: before appending, when the buffer already has lines and the last line's day differs (this covers midnight and the first live line after restored history).
- Divider lines are display only: **not** added to `appendedLines` (so never written to the logs), never unread, never a highlight. Don't add a new `ChatLine.Kind` (raw values are stored in logs) — use `.info`.
- Text: full weekday, day, month and year in the user's locale (`Date.FormatStyle` with `.weekday(.wide).day().month(.wide).year()`). Use an injectable calendar/locale/time zone on `NetworkState` (default `.current`) so tests are stable.
- The existing "Above: earlier messages from your logs" line stays after the restored lines, but becomes a divider too (same look as the date lines, below).

**Look (Riaz asked for this): a line across the whole width with the text in the middle**, like `──────── Tuesday, 22 December 2026 ────────`. No timestamp on divider lines.
- `ChatLine`: add `public let isDivider: Bool` (init parameter, default `false`). Date lines and the "Above: earlier messages from your logs" line set it; their text no longer has the "— … —" dashes (the drawn lines replace them). Dividers are never logged, so nothing changes in the log format.
- `MessageLogView.render` (App/Citron/MessageLogView.swift): for `isDivider` lines, no timestamp; centred paragraph; secondary text colour of the theme, same font; mark the range with a custom attribute (e.g. `NSAttributedString.Key("CitronDivider")`).
- The log already uses its own `NSLayoutManager` (TextKit 1, line 44). Subclass it (e.g. `DividerLayoutManager`) and override `drawBackground(forGlyphRange:at:)`: for each line fragment carrying the divider attribute, draw a 1-pt hairline (theme's secondary colour at ~40% opacity) vertically centred on the text, from the fragment's left edge to ~8 pt before the text and from ~8 pt after the text to the right edge. It must redraw correctly when the window is resized (the container tracks the view width) and in light and dark themes. Selecting/copying a divider copies just its text.
- Mark Scrollback's existing line keeps its own look.
- Tests (SessionKit, fixed UTC calendar + en_US_POSIX-style locale): restored lines across two days → a divider before the first line and one where the day changes; live lines across midnight → one divider; two lines on the same day → no divider; dividers are not in `drainAppendedLines()` and don't change unread counts. Update the existing restore test's expected lines.
- `swift test`, Debug build, no new warnings. CHANGELOG [Unreleased] → Fixed: "Windows show a date line when the day changes, so older messages from your logs show which day they're from." Commit, push, check CI (rule 10).
- User check (Riaz): open a private message window with old messages, quit and reopen Citron → full-width date lines with the date centred between days; the "Above: earlier messages" line looks the same; resize the window and switch light/dark — the lines still span the width.

### Batch 16z — Release 0.1.9
**Status:** To do.

0.1.9 = date lines when the day changes (restored messages and live, at midnight), drawn full width with the date in the middle; "Above: earlier messages from your logs" in the same style (16y, confirmed by Riaz).

Steps
- First: `git pull`. Check CI run 53067200210 (16y) passed (rule 10: if cancelled/queued, re-run once and carry on; if it failed, stop and report).
- `swift test` (199), Debug + Release builds. No new warnings.
- `CHANGELOG.md`: rename `## [Unreleased]` → `## [0.1.9] - <today>`, new empty `## [Unreleased]`. Commit `Citron 0.1.9`, push, tag `v0.1.9`, push the tag.
- Watch the Release run: `Version: 0.1.9 (<run>)`, notarisation Accepted, appcast committed, Deploy website passed; `curl -s https://citronirc.com/appcast.xml | grep 0.1.9`. If the Release job stays queued, tell Riaz (he can re-run it from the GitHub app) rather than retrying in a loop. Hand off with links.
- User check: on both Macs, Check for Updates offers 0.1.9 → install → About shows 0.1.9; **unread counts in the sidebar are the same after the update as before it** (first update that carries them over, since 0.1.8 saves them).

### Batch 17a — Member panel: steady width, long nicknames
**Status:** Done (8563c0c). Long nicknames fixed (Riaz); width still followed the content → 17b.

Riaz (2 Jan, #MacOSX, 338 members): after switching channels and back, the member panel came back narrower (~140 pt instead of ~180), and at that width the long nick `bez649448038086` was drawn shifted left, past the panel's edge.

Causes: `.inspectorColumnWidth` was inside the `if let … buffer.kind == .channel`, so while the content was briefly empty during a switch the inspector had no width preference and fell to its minimum. And the member label's horizontal compression resistance (750) beat the cell's trailing constraint, so a nick wider than the cell pushed the label out instead of truncating.

**Claude has written (uncommitted):**
- `ContentView.swift`: the inspector content is wrapped in a `Group`; `.inspectorColumnWidth(min: 160, ideal: 200, max: 320)` is on the `Group`, outside the `if`.
- `MemberListView.swift`: member label `setContentCompressionResistancePriority(.defaultLow, for: .horizontal)`, so long nicknames end in "…"; every row's tooltip is the full nickname ("nick is away" for away members, as before).

Steps: `swift test` (199, no package changes), Debug build, no new warnings. CHANGELOG [Unreleased] → Fixed: "The member list keeps its width when you switch channels, and very long nicknames are shortened with “…” instead of being drawn out of place (hover for the full name)." Commit, push, CI.

User check (Riaz): in a big channel, switch to another channel (and to a private message) and back several times → the member panel keeps its width; drag it wider/narrower → stays; a very long nickname ends in "…" at narrow widths and shows the full name on hover.

### Batch 17b — Member panel: stop resizing to fit the longest nickname
**Status:** Done (43c9196). Width still changed between #MacOSX (long topic) and #citron (short topic) → 17c.

Riaz (2 Jan, Xcode build of 17a): long nicknames now end in "…", and the panel can be resized, but switching to another channel resizes the panel to fit that channel's longest nickname — the user's width isn't kept.

Cause: `MemberTableView` (NSViewRepresentable wrapping an NSScrollView + NSTableView) let SwiftUI ask the AppKit views for their preferred size, which follows the widest cell, so the inspector column took that as its width each time the content changed.

**Claude has written (uncommitted), `App/Citron/MemberListView.swift` only:**
- `MemberTableView.sizeThatFits(_:nsView:context:)` returns the proposed size (fallback 200 × 400), so the table never asks for a width of its own.
- `MemberListView.body`: `.frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)` on the VStack.
- The single column: `minWidth = 40`; after `reloadData()` the table calls `sizeLastColumnToFit()`, so the column always matches the panel width.

Steps: `swift test` (199, no package changes), Debug build, no new warnings. CHANGELOG: no new line (17a's "keeps its width" line covers it). Commit, push, CI.

User check (Riaz): drag the member panel to a width, switch between a big channel (long nicknames), a small channel, a private message and back → the panel stays at the width you set; long nicknames still end in "…".

### Batch 17c — Member panel width: don't let the topic decide it
**Status:** Done (committed by Codex). Didn't steady the width (Riaz: still snaps to the longest nickname) → parked for v0.2 (own resizable member panel, width saved).

Riaz (2 Jan, Xcode build of 17b): the member panel is narrow in #MacOSX and much wider in #citron. #MacOSX has a very long topic, #citron a short one. The topic bar's `Text` reports its one-line length as its ideal width, so the middle column's ideal width follows the topic, and the split view gives the member panel whatever is left.

**Claude has written (uncommitted), `App/Citron/ContentView.swift` only:** on the detail `Group` (before `.inspector`), `.frame(minWidth: 360, idealWidth: 560, maxWidth: .infinity)`, so the middle column's ideal width no longer depends on the topic.

Steps: `swift test` (199), Debug build, no new warnings. No CHANGELOG line (17a's covers it). Commit, push, CI.

User check (Riaz): set the member panel width, switch between #MacOSX (long topic), #citron (short topic), a private message and back → the panel keeps its width. Also check the window's minimum size still feels right (middle column at least ~360 pt).

Known, not fixed here (v0.2): the member panel's width isn't remembered after quitting Citron. SwiftUI's `.inspector` doesn't expose its width, so remembering it means replacing the inspector with our own resizable panel (save the width in UserDefaults). If 17c doesn't steady the width between channels either, stop there and fold it into the same v0.2 change.

### Batch 17d — New website screenshots
**Status:** Done (3bebb95; live). Website only — commit, no tag (the push redeploys the site).

Riaz took new demo-mode screenshots with 0.1.9 (lime # channel icons, citronirc.com in the topic). **Claude has put them in place (uncommitted):** `site/assets/shots/main-window(-dark).webp`, `command-helper(-dark).webp`, `formatting(-dark).webp` — 1520 × 1149 WebP (they now include the window shadow, so they're taller) — and updated their `height` from 1015 to 1149 in `site/index.html`, `site/help/commands.html`, `site/help/formatting.html`.

Steps: check the six files are valid WebP, 1520 wide; `git diff --stat` shows only these 9 files. Commit `Website: new screenshots`, push, check Deploy website passed and https://citronirc.com shows the new main window.

### Batch 17e — Home page: formatting section
**Status:** To do. Website only — commit, no tag.

**Claude has written (uncommitted), `site/index.html` only:** a new feature block "mIRC colours and formatting" after "Commands you don't have to memorise" (class `feature flip`, with the existing `formatting(-dark).webp` screenshot, 1520 × 1149, and a link to help/formatting.html). The following "Logs…" block changed from `feature flip` to `feature` so image sides keep alternating.

Steps: check the page's HTML is valid (no unclosed tags) and `git diff --stat` shows only `site/index.html`. Commit `Website: formatting on the home page`, push, check Deploy website passed and the section shows on https://citronirc.com (light and dark).
