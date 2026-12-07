# Changelog

All notable changes to Citron are listed here.
The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and Citron follows [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added
- Server Properties has tabs like LimeChat: login name, alternative nicknames, leaving (quit) message, a channel table with passwords and a Join column, commands to run on login, invisible mode (Batch 12e)
- LimeChat import brings these settings too (Batch 12e)
- Servers with the same name show the nickname in the sidebar (Batch 12e)
- LimeChat import is now a step-by-step assistant: choose servers, switch to secure connections (TLS) where the network supports it, copy passwords from LimeChat's Keychain with your permission, review and import (Batch 12b3)
- LimeChat import keeps every channel: ones LimeChat didn't join automatically stay in the sidebar; right-click → Join (Batch 12b2)
- Server → Import from LimeChat…: copies your LimeChat servers, nicknames and auto-join channels into Citron (Batch 12b)
- App icon (working version; the final icon comes before v0.1) (Batch 14a)
- Chat logs: every channel and private conversation is saved on this Mac (SQLite), with a per-server on/off switch (Batch 10)
- Search All Logs (⇧⌘F): search every server and conversation, see the conversation around a result, double-click to open it (Batch 10)
- Earlier messages are shown after a restart (Settings → Logs: none / 100 / 300 / 1000 lines) (Batch 10)
- Citron remembers the channels you were in and rejoins them next time, like LimeChat (Batch 10)
- Settings → Logs: Open Logs Folder, Delete All Logs (Batch 10)
- Custom themes: duplicate any theme, edit every colour and the nickname palette, choose its font; import and export .citrontheme files (Batch 9b)
- Settings window (⌘,) with Appearance: 8 built-in themes (Citron, Matrix, mIRC Classic, Lime Night, Solarized Light/Dark, Monokai, High Contrast), font and size, line spacing, timestamp format, nickname style, nickname colours on/off, show/hide joins, parts and quits, with a live preview (Batch 9a)
- Member list: double-click a name to open a private conversation; right-click for Whois, Copy, Insert, CTCP and Op/Voice/Kick/Ban (Batch 8e)
- Channel List window (⌘L or /list): download a server's channels, search names and topics, sort by users, filter by minimum users, double-click to join; the list is saved per server (Batch 8)
- Command helper: typing / shows matching commands with descriptions; ↑↓ to choose, Tab or Return to pick; usage hint while typing a command (Batch 7)
- Formatting keys in the input box: Ctrl+B bold, Ctrl+K colour, Ctrl+U underline, Ctrl+I italic, Ctrl+R reverse, Ctrl+O plain (Batch 7)
- LimeChat-style right-click menu on servers, including Add Channel… (Batch 7)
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

### Fixed
- Unticking Join for a channel in Server Properties stops Citron rejoining it (Batch 12f)
- Your quit message (Leaving comment) is sent reliably when disconnecting (Batch 12f)
- Equal-size + / − buttons in Server Properties → On Login (Batch 12f)
- Channels are joined after NickServ accepts your password (up to 5 s), so ChanServ auto-voice/op and identified-only channels work like in LimeChat (Batch 12d)
- LimeChat import shows port numbers without a thousands separator (Batch 12d)
- Saved (not auto-joined) channels stay in the sidebar after connecting, and can be edited in Server Properties → Other channels (Batch 12b4)
- Removed Swift concurrency warnings in the message box (Batch 12a)

### Changed
- Themes now cover the topic bar, input box and member list (Batch 9b)
- /list no longer floods the server window (Batch 8)
- Channels in the sidebar use a radio-waves icon instead of "#" (Batch 5b)
- Error messages are in plain English instead of network error codes (Batch 3)

### Fixed
- Exported .citrontheme files can be imported again (the file type is now registered) (Batch 9c)
- Member list nickname colours now match the messages (Batch 9b)
- Switching to and from channels with thousands of members is instant (member list uses a native table) (Batch 8d)
- Switching to busy channels is instant (formatted text is kept per channel) (Batch 8c)
- Hostmasks in join/quit lines are no longer shown as email links (Batch 8c)
- Busy channels (thousands of members) no longer slow the app down (Batch 8a)
- Double-click in the Channel List joins the channel (Batch 8a)
- Member list stayed closed after visiting the server window (Batch 7)
- Dock badge now shows unread mentions and private messages (Batch 6b)
- Member list is hidden for the server window and private conversations (Batch 6b)
- Duplicate SASL lines in the server window (Batch 6)
- Status dot stayed green while still connecting (Batch 5c)
- Sidebar rows couldn't be selected with two servers connected (Batch 5a)
- CTCP VERSION reported version 1.0 instead of 0.0.1 (Batch 5)
- Save & Connect didn't switch to the joined channel, and changed settings weren't applied while connected (Batch 4)
