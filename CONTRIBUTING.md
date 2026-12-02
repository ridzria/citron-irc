# Contributing to Citron

Thanks for helping! Citron is young, so the most useful things right now are:

- Bug reports and feature ideas (open an issue)
- IRC protocol work in `Packages/CitronKit` (well-tested, no UI knowledge needed)
- Testing against your favourite network or bouncer

## Getting set up

See "Building from source" in the [README](README.md).

## Ground rules

1. **Open an issue first** for anything bigger than a small fix, so we can agree on the approach.
2. **Keep `IRCKit` UI-free.** It must build without AppKit/SwiftUI so it can be reused on iOS later.
3. **Add tests** for protocol changes: `swift test --package-path Packages/CitronKit`.
4. **Swift 6, strict concurrency.** No new warnings.
5. **Small pull requests** are reviewed faster than big ones.

## Commit messages

Short imperative summary line (`Add SASL PLAIN support`), blank line, then details if needed.

## License

By contributing you agree that your contributions are licensed under the [MIT License](LICENSE).

## Code of conduct

This project follows the [Contributor Covenant 2.1](https://www.contributor-covenant.org/version/2/1/code_of_conduct/). Be kind; report problems to the maintainer via GitHub.
