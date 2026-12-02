# Citron — a modern open-source IRC client for macOS

_Repo / Homebrew name: `citron-irc` · App name: **Citron**_

_Status: draft v0.1 · 2026-12-02_

## 1. Why build this (the gap)

Audit of the current macOS field (source: ircbits.com, "Best IRC clients for macOS", July 2026):

| Client | State | Open source | Native Mac UI | Problem |
|---|---|---|---|---|
| LimeChat (what we use now) | Last release 2020, Intel-only (Rosetta) | GPL | Cocoa | Dead. No builds being shipped, README still points to freenode |
| Textual | Sunset July 2026, repo archived | Partially | Cocoa | Final build may break on a future macOS |
| Colloquy | Last release 2014 | — | Cocoa | Dead |
| Mango 3.0 | Unreleased, TestFlight only, missed its date | No | SwiftUI | Closed, vapourware for now |
| IRCCloud | Hosted, $6/mo for always-on | No | iOS app / PWA | Your history lives on their servers |
| Halloy | Active, Apple Silicon native | GPL | **No** (Rust/iced, cross-platform look) | Good, but not a Mac app |
| WeeChat / Irssi | Active / dormant | GPL | Terminal | Not a GUI |

**The gap:** no actively maintained, open-source, *truly native* (SwiftUI/AppKit) IRC client for macOS with first-class IRCv3 + bouncer support. LimeChat and Textual users have nowhere native to go. That is the pitch.

**Urgency:** macOS 27 is the last release with full Rosetta, so Intel-only LimeChat stops running on macOS 28.

**One-liner:** _A native, open-source IRC client for macOS: feels like Messages, works like a bouncer-aware IRCv3 client._

## 2. Product principles

1. **Native first.** SwiftUI + AppKit where needed. Respects system font, dark mode, accessibility, keyboard nav, Notification Center, Shortcuts, Spotlight.
2. **Modern IRC by default.** TLS on 6697, SASL, IRCv3 caps, history via bouncer/chathistory. Sensible defaults (Libera.Chat, OFTC), not freenode.
3. **Your data stays local.** Logs in local SQLite; passwords in Keychain. No telemetry.
4. **Easy to leave LimeChat/Textual.** Import their server lists and settings on first run.
5. **Small, readable codebase.** Easy for contributors to pick up.

## 3. Tech stack (recommended)

| Layer | Choice | Why |
|---|---|---|
| Language | Swift 6 (strict concurrency) | Native, safe, modern |
| UI | SwiftUI, AppKit for the message view (NSTextView/NSTableView) | SwiftUI lists struggle with 100k-line scrollback; AppKit view keeps it fast |
| Networking | Network.framework (`NWConnection`, TLS, proxy) | No dependencies, handles TLS and network changes |
| Storage | SQLite via GRDB + FTS5 | Fast full-text log search |
| Secrets | Keychain | Standard |
| Updates | Sparkle 2 | Standard for non-App-Store Mac apps |
| Min OS | **macOS 26 Tahoe**, Universal binary (Apple silicon + Intel) | Current + previous release; native Liquid Glass look |

### Architecture (Swift packages in one repo)

```
IRCKit/        Pure protocol lib: parser, message tags, CAP negotiation,
               ISUPPORT, SASL (PLAIN, EXTERNAL, SCRAM-SHA-256), CTCP,
               formatting codes. No UI, fully unit-tested, reusable (iOS later).
SessionKit/    Connection lifecycle, reconnect/backoff, STS, flood control,
               channel/user state, history sync, bouncer network discovery.
Store/         GRDB models, logs, FTS search, settings, importers.
App/           SwiftUI shell: sidebar, buffer view, member list, prefs.
```

## 4. Feature roadmap

### v0.1 — "Daily driver for one person" (≈4–6 weeks)
- Connect to multiple networks, TLS, SASL PLAIN, NickServ fallback
- Join/part/query, topic, nick list with modes, /commands (join, msg, me, nick, quit, mode, kick…)
- mIRC colours/bold/italic, clickable links, nick colours
- Local logs + basic search
- Mentions/highlights → macOS notifications, dock badge
- Auto-reconnect, rejoin, sleep/wake handling
- LimeChat importer (server list, nicks, channels)

### v0.2 — "Modern IRC" (IRCv3 + bouncer)
- CAP 3.2, `cap-notify`, `message-tags`, `server-time`, `batch`, `echo-message`, `labeled-response`
- `account-notify`, `away-notify`, `chghost`, `extended-join`, `multi-prefix`, `userhost-in-names`, `setname`, `invite-notify`, `monitor`, `standard-replies`, `sts`
- `chathistory` + `draft/read-marker` (unread state syncs across devices)
- soju `bouncer-networks` (one login → all networks), ZNC playback
- SASL EXTERNAL (client cert) + SCRAM
- Typing indicators (`+typing`), replies/reactions (`+reply`, `+react`) where supported

### v1.0 — "Public release"
- Signed + notarized DMG, Sparkle updates, Homebrew cask
- Textual importer, full prefs, themes (light/dark + custom CSS-like theme file)
- Inline image/link previews (opt-in, privacy-aware)
- Spotlight-indexed logs, Shortcuts actions, Services menu
- VoiceOver pass, localisation scaffolding
- Docs site + screenshots

### Later
- iOS/iPadOS app sharing IRCKit/SessionKit
- Plugin/scripting (JavaScriptCore or Lua), DCC file transfer, iCloud settings sync

## 5. Open-source and repo setup

- **Host:** GitHub (public repo, issues, Discussions, Actions).
- **License: MIT** (decided). Permissive, so a Mac App Store build stays possible later.
- **Distribution: direct download + Homebrew cask + Sparkle at v1.0** (decided). No App Store at launch; revisit after v1.0.
- **Repo files:** README (pitch + screenshots), LICENSE, CONTRIBUTING, CODE_OF_CONDUCT, SECURITY.md, issue/PR templates, CHANGELOG.
- **CI (GitHub Actions, macOS runner):** build, unit tests, SwiftLint/swift-format, IRC parser conformance against `ircdocs/parser-tests`, integration tests against a local **Ergo** IRC server.
- **Releases:** tag → Actions builds, signs, notarizes, publishes DMG + Sparkle appcast. Needs an **Apple Developer ID ($99/yr)**; without it users get Gatekeeper warnings.
- **Community:** an IRC channel for the project on Libera.Chat (obviously), labelled "good first issue" tasks.

## 6. Milestones

| Week | Deliverable |
|---|---|
| 1 | Repo scaffold, CI, IRCKit parser + tests passing parser-tests |
| 2 | SessionKit: connect, TLS, SASL, CAP, reconnect; tested against Ergo |
| 3 | App shell: sidebar, buffer view, input, nick list |
| 4 | Logs, search, notifications, LimeChat import → **v0.1 dogfood** |
| 5–8 | IRCv3 + bouncer (v0.2), public repo announcement |
| 9–12 | Polish, signing/notarization, Homebrew → **v1.0** |

## 7. Decisions needed from you

1. ~~Name~~ → **Citron** (`citron-irc`). "Finch" rejected: clashes with Pidgin's IRC-capable console client.
2. ~~License~~ → **MIT**.
3. ~~App Store~~ → **Not at launch**; direct + Homebrew first.
4. ~~Min macOS~~ → **macOS 26 Tahoe**, Universal binary.
5. ~~GitHub~~ → **github.com/ridzria/citron-irc** (personal account; can transfer to an org later, GitHub redirects old URLs).
6. ~~Apple Developer ID~~ → Account exists but lapsed. **Renew ($99) just before the first public release (v1.0).** Until then: local dev builds only, early testers get unsigned builds with "Open Anyway" instructions.

## 8. Risks

- **Scrollback performance** in SwiftUI → mitigated by AppKit message view.
- **Scope creep** (scripting, DCC, iOS) → held until after v1.0.
- **Solo-maintainer burnout** (what killed LimeChat/Textual) → small core, good tests, early contributors.
