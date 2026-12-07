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

## 9. Launch roadmap (added 2026-12-05)

Where we are: Batches 1–8e done (connect, IRCv3, SASL, multi-server, mIRC commands, menus, notifications, Channel List, fast big channels); 9a (themes) in progress. Honest appeal today ≈ 6.5/10 — the core is strong, but the things strangers judge first are missing (download, icon, saved history, screenshots).

### Compared with the alternatives

| | LimeChat | Textual | Halloy | mIRC | Citron (after this plan) |
|---|---|---|---|---|---|
| Native macOS app | ✅ (dead) | ✅ (sunset) | ❌ | Windows | ✅ |
| Saved logs + search | ✅ | ✅ | ✅ | ✅ | ✅ Batch 10 |
| Bouncer history (soju/ZNC, CHATHISTORY) | ❌ | partial | ✅ | ❌ | ✅ Batch 11 |
| Highlight words, ignore list | ✅ | ✅ | ✅ | ✅ | ✅ Batch 13 |
| Notify (buddy) list | ❌ | ❌ | partial | ✅ | ✅ Batch 13 |
| Mentions window across all servers | ❌ | ❌ | ❌ | ❌ | ✅ Batch 13 — **unique** |
| Import from LimeChat / Textual | — | ❌ | ❌ | — | ✅ Batch 12 — **unique** |
| Inline image/link previews | ❌ | ✅ | ❌ | ❌ | ✅ later (opt-in, privacy-aware) |
| Themes | ✅ | ✅ | ✅ | ✅ | ✅ Batch 9a/9b |
| Built-in help | basic | ✅ | docs site | ✅ excellent | ✅ Batch 15 |

### Batches (small first, in order)

- **9b — Custom themes.** Duplicate a theme, edit every colour with colour pickers, rename/delete, import/export `.citrontheme` files (JSON), share them.
- **10 — Saved logs and search (essential).** Every channel and conversation logged to disk (SQLite with FTS5 via the system `SQLite3` library — no new dependency), last ~500 lines restored on launch, "Search All Logs" window (⇧⌘F) across servers with jump-to-context, Open Logs Folder, per-server "don't log" switch, plain-text export.
- **11 — Bouncer & history (modern IRC).** IRCv3 `chathistory` (load history on join and when scrolling up), `draft/read-marker` (unread state synced across devices), soju `bouncer-networks` (one login → all networks), ZNC playback, `labeled-response`. "Load older messages" at the top of the log.
- **12 — Switch from LimeChat / Textual (our pitch), and settings export.** File → Export Settings… / Import Settings… (`.citronsettings`: server list, appearance, custom themes; later highlight words, ignore and notify lists; **never passwords** — those stay in the Keychain and are asked for after import; import can merge or replace). First-run "Import from LimeChat" (servers, nicknames, channels, autojoin; passwords into Keychain where readable), also Textual 7 preferences. A "Coming from LimeChat?" page in Help.
- **13 — Everyday essentials.** Highlight words (beyond your nick), ignore list (/ignore, per-user, with masks), notify list via IRCv3 `MONITOR` (friends online/offline in the sidebar), **Mentions window** (every mention and private message from all servers in one place, click to jump), URL list window, mIRC colour palette popup on Ctrl+K, clickable nicks and #channels in messages, /alias for simple command shortcuts, away indicator (`away-notify`) in the member list. **Quit confirmation** (asked for 2026-12-07, like LimeChat): "Quit Citron?" with the app icon, Cancel / Quit, only while connected to a server, "Don't ask again" checkbox, setting in Settings → General; ⌘Q twice quits at once.
- **13b — LimeChat menu and window parity** (from the user's LimeChat screenshots, 2026-12-07).
  - Server Properties with tabs (General / Details / On Login / Ignores): login name, alt. nicknames, leaving comment, channel table with password + "Join" column, perform commands on login, invisible (+i); proxy (SOCKS 5 / System), fallback encoding, certificate verification. Import all of these from LimeChat.
  - Channel menu: Join / Leave, **Mode…** (⌘O: checkboxes +s +p +n +t +i +m, +k key, +l limit), Topic… (⌘T), Add Channel… / Delete Channel, **Channel Properties…** (⌘I: password, join on connect, notify, modes and topic used when creating the channel).
  - View menu: Make Text Bigger / Smaller (⌘+ / ⌘−), **Mark Scrollback** (⌘L: a line marking where you stopped reading; Clear / Go To Mark), **Mark All as Read** (⇧⌘R), Reload Theme.
  - Edit menu: Paste Dialog (⇧⌘V: preview a multi-line paste before sending, flood-safe), Search in Google (selected text), Logs submenu.
  - Window title like LimeChat: `(nick) @#channel (+modes)`.
  - Settings → **Events** (LimeChat Preferences → Event): a table of events — logged in, disconnected, highlight, new private message, kicked, invited, channel message, channel notice, private message, private notice — each with **Notify** (Notification Center) and **Sound** (macOS sounds: Basso, Blow, Bottle, Frog, Funk, Glass, Hero, Morse, Ping, Pop, Purr, Sosumi, Submarine, Tink); bounce the Dock icon on private messages; don't notify while Citron is active; join automatically when invited; rejoin to get op back. Import these choices from LimeChat.
  - Settings → Advanced: ping (pong) interval.
  - DCC file transfers stay in "Later".

- **14 — App icon and first-run.** Icon options (citrus + chat bubble), user picks one; first-run welcome: pick network(s) or import from LimeChat, choose nickname, choose theme.
- **15 — Help, docs and screenshots.**
  - Help menu: **Citron Help** (searchable in-app help window: Getting Started, Connecting & Servers, Channels & Conversations, Commands (generated from `CommandCatalog`), Formatting & Colours, Themes, Keyboard Shortcuts, Notifications, Privacy & Passwords, Coming from LimeChat/mIRC, Troubleshooting), **Keyboard Shortcuts** sheet, **Commands Reference**, **What's New** (from CHANGELOG), **Report a Bug…** (opens a prefilled GitHub issue with version/macOS), **Citron Website**, **#citron on Libera.Chat**.
  - **Demo mode** (launch argument `-CitronDemo`): fake servers, channels, people and messages, no network — so screenshots never show real nicknames or private chats.
  - **Automated screenshots**: a UI-test target that launches demo mode in each theme and captures the main window, Channel List, Settings, member menu and command helper at fixed sizes into `docs/screenshots/` (Light and Dark).
  - README rewrite with a hero screenshot, feature list with screenshots, install instructions; a GitHub Pages site (`docs/`) with the same help pages.
- **16 — Release v0.1.0.** Renew Apple Developer ID ($99/yr — needed for any download that opens without the "unidentified developer" warning, App Store or not); Developer ID signing + notarization in CI; DMG; Sparkle updates; Homebrew cask `citron-irc`; GitHub Release with notes from CHANGELOG; register `#citron` on Libera (ChanServ) as the support channel.
  - **Support model (decided 2026-12-05): free, no nagging.** Citron is free and fully featured. Support is asked for gently and never blocks anything:
    - Help menu and About window: **"Support Citron ♥"** (GitHub Sponsors and/or Ko-fi).
    - **One** friendly message after ~30 days of use (and optionally once after a major update), with "Don't ask again". **Never on quit, never repeated, never a feature limit.** (Explicitly *not* the Cyberduck "donate on every quit" model.)
    - **Later:** an optional paid Mac App Store build (e.g. $4.99) with exactly the same features, for people who prefer App Store updates or want to support the project. MIT allows it; the developer membership is already paid.

- **17 — Launch & marketing** (Claude helps set this up after v0.1.0; remind the maintainer when Batch 16 is done).
  - **Where the users are:** Libera `#libera`; Reddit r/macapps and r/irc; Hacker News "Show HN"; AlternativeTo (list Citron as an alternative to LimeChat and Textual); MacUpdate.
  - **Client lists:** ask IRC networks to add Citron (Libera.Chat guides, Rizon wiki, OFTC); ircdocs/irctoday-style "awesome IRC" lists.
  - **The article we started from:** contact the author of ircbits.com "Best IRC clients for macOS" — a mention there reaches exactly the right readers.
  - **Pitch:** "LimeChat stops working on macOS 28 and Textual is gone — Citron is the native, open-source replacement, with one-click LimeChat import."
  - **Assets to prepare:** screenshots and a short screen recording (from demo mode, Batch 15), a one-paragraph description, release notes, the support link.

### Later (after v0.1)
Inline image/link previews (opt-in), DCC chat and file transfer, scripting (JavaScriptCore) building on /alias, Spotlight-indexed logs, Shortcuts actions, iOS/iPadOS app sharing CitronKit, App Store build.
