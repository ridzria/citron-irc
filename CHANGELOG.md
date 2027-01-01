# Changelog

All notable changes to Citron are listed here.
The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and Citron follows [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Fixed
- The member list keeps its width when you switch channels, and very long nicknames are shortened with “…” instead of being drawn out of place (hover for the full name).

## [0.1.9] - 2027-01-01

### Fixed
- Windows show a date line when the day changes, so older messages from your logs show which day they're from.

## [0.1.8] - 2026-12-31

### Fixed
- Unread and mention counts survive a restart or an update: the numbers in the sidebar and the Dock badge come back as they were.
- The line after messages restored from your logs now reads "— Above: earlier messages from your logs —", so it's clear which messages are old.

## [0.1.7] - 2026-12-30

### Fixed
- ↑ and ↓ in the message box keep moving through what you sent before, even past a command like `/clear`; the command list no longer pops up and takes over the arrow keys.
- When a network refuses the connection (for example Libera asking you to log in with SASL from your current connection), Citron stops reconnecting every few seconds and shows one clear explanation of how to fix it.

### Changed
- Citron's website is now at citronirc.com (the old address redirects).

## [0.1.6] - 2026-12-29

### Fixed
- Server Properties shows its General, Details, On Login and Ignores sections as a clear segmented control; on macOS 27 the tabs had collapsed into a tiny icon.

### Changed
- Channels in the sidebar show a # in Citron's lime green instead of the broadcast icon, so they're easy to tell apart from private chats.

## [0.1.5] - 2026-12-24

### Fixed
- After waking your Mac, Citron waits for Wi-Fi to settle before reconnecting, instead of trying several times in a row, and no longer shows a run of red "You have not registered" lines while it signs in.

## [0.1.4] - 2026-12-10

### Changed
- With "Show joins, parts and quits" off, the modes a server sets on a new channel ("… sets mode +Cnst") are hidden too.

### Fixed
- The pointer turns into a hand over links, #channels and nicknames in the chat, so you can see what's clickable.
- Links in a channel's topic look like links (link colour, underlined), and #channels in the topic join the channel when clicked.

## [0.1.3] - 2026-12-08

### Fixed
- Coming back to a channel, conversation or server window shows the newest messages again — or the place you'd scrolled up to — instead of the top.
- Passwords you send to NickServ or ChanServ (IDENTIFY, REGISTER, GHOST, SET PASSWORD…) show as •••••• in the window and in your logs.
- Pasting several lines runs the ones that start with a command (such as `/msg ChanServ …` or `/topic …`) instead of sending them as text. Start a line with `//` to send it as text. The paste dialog now works in the server window too.
- Host names and `user@host` masks in server messages are no longer shown as web or email links; only real links (with `https://`, `www.` or `mailto:`) are clickable.

## [0.1.2] - 2026-12-08

### Fixed
- Citron no longer offers the same update again after you've installed it.

## [0.1.1] - 2026-12-08

Citron is now signed and notarised by Apple.

### Changed
- Citron opens straight away — no more "Citron Not Opened" warning or Open Anyway step for new downloads.
- **After this update, macOS asks one last time** for access to Citron's saved passwords (once for each password). Enter your Mac password and click **Always Allow**. Future updates won't ask again.

## [0.1.0] - 2026-12-08

Citron's first public beta — a native IRC client for macOS. Free and open source.

### Highlights
- **Feels at home on your Mac:** all your servers, channels and private conversations in one sidebar, with Light and Dark mode, 8 themes (or make your own) and a native, fast message view.
- **Coming from LimeChat?** Import your servers, channels, passwords, ignore list and sounds in a few steps. Menus and shortcuts will feel familiar.
- **Secure and reliable:** secure connections (TLS), SASL and NickServ login with passwords in the macOS Keychain, modern IRCv3, and instant reconnect when your Wi-Fi returns or your Mac wakes.
- **Notifications that matter:** mentions, highlight words and private messages, with a sound for each kind of event; the Dock badge counts only what's meant for you; the Mentions window collects them all.
- **Colours and formatting:** bold, italic, underline and the mIRC colour palette (Ctrl+K), shown as you type; hard-to-read colours are adjusted automatically.
- **Logs on your Mac:** every conversation saved locally, and Search All Logs (⇧⌘F) across every server.
- **Commands you don't have to memorise:** type / to see them all with descriptions; Tab completes nicknames and channels.
- **Also:** Channel List with search, member list with Whois / Op / Voice / Kick / Ban, ignore list, Mark Scrollback, a paste dialog for multi-line pastes, settings export and import, built-in help, and automatic updates.

### Good to know
- This beta isn't signed by Apple yet: the first time, confirm with **System Settings → Privacy & Security → Open Anyway**. After an update, macOS may ask once more for access to Citron's saved passwords — click **Always Allow**.
- Found a bug or have an idea? **Help → Report a Bug…**, or say hello in #citron on Libera.Chat.
