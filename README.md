<p align="center">🍋</p>

<h1 align="center">Citron</h1>

<p align="center"><b>A native, open-source IRC client for macOS.</b><br>
Built with SwiftUI. Speaks modern IRCv3. Free, forever.</p>

---

> **Status: early development.** Nothing to download yet. Star or watch the repo to follow along.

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

You need Xcode 27 and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
brew install xcodegen
git clone https://github.com/ridzria/citron-irc.git
cd citron-irc
xcodegen            # generates Citron.xcodeproj
open Citron.xcodeproj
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
project.yml             XcodeGen project definition
```

## Contributing

Contributions are welcome. Start with [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE) © 2026 ridzria
