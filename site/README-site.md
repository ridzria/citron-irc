# Citron website

Plain static HTML for Citron's public website and help pages. No build step, no JavaScript, no external fonts, CDNs or trackers. All links between pages are relative, so the site works at `https://ridzria.github.io/citron-irc/` or any other path.

## Layout

```
index.html                 One-page home: hero, features, LimeChat, comparison, download, FAQ
assets/style.css           The only stylesheet (Light + Dark via prefers-color-scheme)
assets/icon.svg            Copy of design/icon/citron-icon.svg (working icon)
help/index.html            Help home, links to every help page
help/getting-started.html
help/servers.html
help/limechat.html
help/channels.html
help/commands.html         Command table generated from CommandCatalog.swift
help/shortcuts.html
help/formatting.html
help/themes.html
help/notifications.html
help/logs.html
help/settings-backup.html
help/privacy.html
help/troubleshooting.html
help/coming-soon.html      Planned features only (from docs/PLAN.md)
```

Every page has the same header, footer and skip link. Help pages share a sidebar (`.help-nav`) and previous/next links. To add a help page, copy an existing one and add a link to the sidebar on **every** help page (and to the cards on `help/index.html`).

When features ship, move them from `help/coming-soon.html` into the right help page, and update the comparison table and Download section on `index.html`.

## To do before launch

- `href="#support"` in every footer is a placeholder (marked `TODO` in an HTML comment). Point it at GitHub Sponsors / Ko-fi once it exists.
- Download section: replace "Coming soon with v0.1" with real links when v0.1 is released.
- `#citron on Libera.Chat` links to `https://web.libera.chat/#citron`; register the channel (PLAN Batch 16) before launch.
- Replace screenshot placeholders (below).
- Re-check the comparison table facts at launch time.

## Screenshot placeholders

Each placeholder is a `<figure class="shot">` with a comment `<!-- SCREENSHOT: file.png — description -->`. Replace the `<div class="shot-box">` with an `<img>` (16:10, with `width`/`height` attributes and real `alt` text). Ideally use demo mode (PLAN Batch 15) so no real nicknames appear. Capture Light and Dark where useful.

| File | Page | What to capture |
|---|---|---|
| main-window.png | index.html | Main window: sidebar with two servers, a busy channel selected, topic bar, member list on the right |
| server-properties.png | index.html | Server Properties sheet, General tab, with the Libera.Chat preset filled in |
| command-helper.png | index.html | Input box with "/k" typed, command helper popup listing /kick, /kickban |
| search-all-logs.png | index.html | Search All Logs window with a search, results list and the conversation around the selected result |
| settings-appearance.png | index.html | Settings → Appearance with the live preview, Lime Night theme selected |
| channel-list.png | index.html | Channel List window for Libera.Chat with a search term and results sorted by users |
| notification.png | index.html | A macOS notification banner for a mention, with the Dock badge visible |
| limechat-import.png | index.html | Import from LimeChat assistant on step 1 (Servers) with three servers listed |
| add-server.png | help/getting-started.html | Add Server sheet, General tab, Network picker open showing Libera.Chat, Rizon, OFTC, Other… |
| server-properties-general.png | help/servers.html | Server Properties, General tab, filled in for Libera.Chat |
| server-properties-on-login.png | help/servers.html | Server Properties, On Login tab: channel table with a password and an unticked Join box, login commands, invisible checkbox |
| limechat-import-passwords.png | help/limechat.html | Import from LimeChat, step 3 (Passwords) after clicking Read Passwords from LimeChat… |
| member-menu.png | help/channels.html | Member list with the right-click menu open on a nickname, CTCP submenu visible |
| channel-list-search.png | help/channels.html | Channel List with a search term typed, Min users set, sorted by Users |
| settings-appearance-full.png | help/themes.html | Settings → Appearance: preview, Theme, Font and Messages sections |
| notification-banner.png | help/notifications.html | macOS notification banner from Citron for a private message |
| search-all-logs-context.png | help/logs.html | Search All Logs: results list and the conversation around the selected result |

## Facts used, and where they were verified

Paths are relative to the Citron repository.

**General**
- Free, MIT licence, © 2026 ridzria — `LICENSE`, `README.md`
- macOS 26 Tahoe or later, Apple silicon and Intel (Universal) — `README.md`, `docs/PLAN.md` §3
- Status: early development, nothing to download yet — `README.md`
- Build from source with Xcode 27 — `README.md`
- LimeChat: no release since 2020, Intel-only, runs through Rosetta — `README.md`
- Textual sunset July 2026, repository archived — `README.md`, `docs/PLAN.md` §1
- Halloy: active, Apple silicon native, GPL, Rust/iced cross-platform look — `docs/PLAN.md` §1 (Windows/Linux availability is general knowledge)
- LimeChat: GPL, Cocoa — `docs/PLAN.md` §1
- Homebrew cask name `citron-irc`, GitHub Releases, no App Store at launch — `docs/PLAN.md` §5, Batch 16

**Menus and shortcuts** — `App/Citron/CitronCommands.swift`
- File: Import from LimeChat…, Export Settings…, Import Settings…
- Edit: Find… ⌘F, Find Next ⌘G, Find Previous ⇧⌘G, Search All Logs… ⇧⌘F, Open Logs Folder
- Server: Connect, Disconnect, Cancel Reconnecting, Nickname… ⌘N, Channel List… ⇧⌘J, Add Server…, Import from LimeChat…, Copy Server, Delete Server…, Server Properties… ⌘U
- Channel: Join Channel… ⌘J, Leave Channel, Topic…, Clear Window ⇧⌘K, Close Window, Show/Hide Members ⌥⌘M
- Settings ⌘, — `App/Citron/SettingsView.swift` (comment) and CHANGELOG
- Server right-click menu incl. Add Channel…; channel right-click Join / Close / Leave and Close; toolbar Connect/Disconnect, Server Properties, Members; status dot colours; delete-server dialog text; Join Channel accepts `#a,#b`; same-name servers show nickname — `App/Citron/ContentView.swift`
- Message box keys: Return, ↑/↓ history, Tab completion, Ctrl+B/K/U/I/R/O — `App/Citron/ChatInputField.swift`
- Command helper: ↑↓, Tab/Return, Esc; usage hint — `App/Citron/BufferView.swift`
- ⌘A/⌘C, Find, clickable links, scroll stays put — `CHANGELOG.md` (Batch 6)

**Commands** — `Packages/CitronKit/Sources/SessionKit/CommandCatalog.swift` (table copied exactly, 30 commands)
- `//text`, unknown commands sent as typed, Ctrl+K "then a number 0–15" — `InputParser.helpLines`
- /op etc. only in a channel; /me only in channel or conversation; ban mask `nick!*@*`; `#` added to /join; long messages split — `InputParser.swift`

**Servers** — `App/Citron/ServerSettingsView.swift`
- Tabs General / Details / On Login; every field name and prompt; Add / Add & Connect / Save / Save & Connect; "Passwords are stored in your Keychain."
- Presets Libera.Chat, Rizon, OFTC, Other… (fill name, address, port, TLS; keep nickname)
- Channel table Channel / Password / Join, + / −, "Unticked channels stay in the sidebar without joining."
- Perform commands on login (one per line); Set invisible (+i) mode on login
- SASL with NickServ IDENTIFY fallback; wait up to 5 s for NickServ before joining — `CHANGELOG.md` (Batch 5, 12d)
- Reconnect with backoff, on Wi-Fi return / wake, dead connections; rejoin channels — `CHANGELOG.md` (Batch 2, 3, 10)
- CTCP VERSION, PING, TIME, CLIENTINFO with flood protection — `CHANGELOG.md` (Batch 4)

**LimeChat import** — `App/Citron/LimeChatImportView.swift`, `CHANGELOG.md` (12b–12e)
- Four steps Servers / Security / Passwords / Review; Choose File…; `net.limechat.LimeChat….plist`; "already in Citron"; LimeChat isn't changed
- TLS upgrade only for known networks; otherwise kept, change later with ⌘U
- Read Passwords from LimeChat…, macOS asks per password (Allow, maybe login password); password source labels
- LimeChat-still-running warning; Import / Import and Connect
- Imported settings: login name, alt nicknames, leaving comment, channel passwords, login commands, invisible; non-autojoin channels kept greyed out

**Channels** — `App/Citron/BufferView.swift`, `MemberListView.swift`, `ChannelList.swift`
- Topic bar: arrow for topics over 80 characters, hover to read, clickable links, Copy Topic
- Member list: double-click → conversation; menu Open Conversation, Whois, Copy Nickname, Insert Name into Message, CTCP (Version, Ping, Time), Op, Deop, Voice, Devoice, Kick, Ban, Kick + Ban; op actions greyed out unless operator
- Channel List: Download/Refresh, Min users, search "channels and topics", sort, double-click/Join, Copy Channel Name, Copy Topic, saved per server

**Themes and appearance** — `App/Citron/Theme.swift`, `SettingsView.swift`
- 8 built-in themes: Citron (follows macOS), Matrix, mIRC Classic, Lime Night, Solarized Light, Solarized Dark, Monokai, High Contrast
- Duplicate / Edit… / Delete… / Import… / Export…; `.citrontheme`; editor colour names; nickname colours (Add Colour / Remove Last); font + size 9–32 pt
- Line spacing Compact/Normal/Relaxed; Timestamps Off/14:05/14:05:09; Nicknames nick/<nick>/nick:; Colour nicknames; Mark your own messages with ★ (default on); Show joins, parts and quits
- Themes cover topic bar, input box and member list — `CHANGELOG.md` (9b)

**Notifications** — `App/Citron/Notifier.swift`, `CHANGELOG.md` (Batch 6, 6b)
- Mentions and private messages; only for windows you aren't looking at; banners with sound even when Citron is in front; click opens the conversation; Dock badge counts unread mentions and private messages; System Settings → Notifications → Citron → Badges

**Logs** — `App/Citron/LogSearch.swift`, `SettingsView.swift`, `ServerSettingsView.swift`
- SQLite on this Mac; Search All Logs (search messages and nicknames, All servers / per server, context, double-click to open)
- Show earlier messages: None / 100 / 300 / 1000 lines, default 300
- Open Logs Folder, Delete All Logs…, Saved lines, Location; per-server "Save chat logs" (Details tab)

**Settings backup** — `App/Citron/SettingsBackup.swift`
- `.citronsettings`, default name "Citron Settings.citronsettings"; servers, appearance, custom themes; never passwords
- Add (skips existing servers) / Replace… (confirm; removes servers and their saved passwords)
