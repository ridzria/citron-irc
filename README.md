<p align="center">🍋</p>

<h1 align="center">Citron</h1>

<p align="center"><b>A native, open-source IRC client for macOS.</b><br>
Built with SwiftUI. Speaks modern IRCv3. Free, forever.</p>

<p align="center">
  <a href="https://github.com/ridzria/citron-irc/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/ridzria/citron-irc?display_name=tag&sort=semver&style=flat&label=release&color=84cc16"></a>
  <a href="https://github.com/ridzria/citron-irc/releases/latest"><img alt="Platform: macOS 26 or later" src="https://img.shields.io/badge/platform-macOS%2026%2B-475569?style=flat"></a>
  <a href="https://www.swift.org"><img alt="Swift 6" src="https://img.shields.io/badge/Swift-6-F05138?style=flat"></a>
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/github/license/ridzria/citron-irc?style=flat&label=license&color=2563eb"></a>
</p>

---

> **Status: free public beta (v0.1).** [Download Citron.dmg](https://github.com/ridzria/citron-irc/releases/latest/download/Citron.dmg) — macOS 26 Tahoe or later, Apple silicon and Intel.
> Signed and notarised by Apple; updates itself (Citron → Check for Updates…).
> See [CHANGELOG.md](CHANGELOG.md) for what's new.

## Why Citron?

**LimeChat is running out of time.** It hasn't had a release since 2020 and is Intel-only, so on Apple silicon it runs through Rosetta. macOS 27 is the last major release with full Rosetta, which means LimeChat will most likely stop launching on macOS 28.

**Textual is gone too.** It was sunset in July 2026 and its repository archived.

That leaves Mac users without a maintained, open-source, *truly native* graphical IRC client. Citron is meant to fill that gap: the next step after LimeChat (lime → citron 🍋).

## Goals

- **Native.** SwiftUI and AppKit. System fonts, dark mode, VoiceOver, keyboard navigation, Notification Center.
- **Modern IRC by default.** TLS, SASL, IRCv3 (`server-time`, `chathistory`, `read-marker`, `echo-message` …) and first-class bouncer support (soju, ZNC).
- **Your data stays on your Mac.** Local logs with full-text search. Passwords in Keychain. No telemetry.
- **Easy to switch.** Import your servers and channels from LimeChat (and later Textual).

See the full [plan and roadmap](docs/PLAN.md).

## Requirements

- macOS 26 Tahoe or later (Apple silicon and Intel)

## Building from source

You need Xcode 27.

```sh
git clone https://github.com/ridzria/citron-irc.git
cd citron-irc
open Citron.xcodeproj

Press Run in Xcode to build and launch Citron.
```

Run the protocol library tests on their own:

```sh
swift test --package-path Packages/CitronKit
```

## Project layout

```
App/                    The macOS app (SwiftUI)
Packages/CitronKit/     Swift package
  Sources/IRCKit/       IRC protocol: message parsing, IRCv3 tags (no UI)
  Tests/IRCKitTests/    Unit tests
docs/PLAN.md            Roadmap and decisions
Citron.xcodeproj        Xcode project
```

## Contributing

Contributions are welcome. Start with [CONTRIBUTING.md](CONTRIBUTING.md).

## Supporting Citron

Citron is an independent project, made by one developer. It's free and open source, and it will stay that way: no ads, no locked features, no nagging. If it's useful to you, you can [leave a tip on Ko-fi](https://ko-fi.com/ridzria) — thank you! Reporting bugs and sharing ideas in [Issues](https://github.com/ridzria/citron-irc/issues) or [#citron on Libera.Chat](https://web.libera.chat/#citron) helps just as much.

## License

[MIT](LICENSE) © 2026 ridzria
