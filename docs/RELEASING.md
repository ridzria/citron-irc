# Releasing Citron

## A test build (nothing is published)

GitHub → **Actions → Release → Run workflow** (enter a version, e.g. `0.1.0`).
When it finishes, download **Citron test build** from the run's Artifacts,
open the DMG and check Citron installs and opens (Open Anyway the first time).

## A release

1. `CHANGELOG.md`: rename `## [Unreleased]` to `## [0.1.0] - YYYY-MM-DD` and start a new empty `## [Unreleased]` above it. The release notes are taken from this section.
2. Commit, then tag and push: `git tag v0.1.0 && git push origin v0.1.0`.
3. The **Release** workflow builds `Citron-0.1.0.dmg` (plus `Citron.dmg`, the same file, for the website's download button) and publishes the GitHub Release with the notes and install steps (`docs/release-notes-footer.md`).
4. The version comes from the tag (`MARKETING_VERSION`), the build number from the run number (`CURRENT_PROJECT_VERSION`).

## Signing (not switched on yet)

v0.1 is a free beta with an **ad-hoc** signature (`scripts/make-dmg.sh`): people confirm once with **Open Anyway**. Because an ad-hoc signature changes with every build, macOS may ask again for access to Citron's saved passwords after an update ("Citron wants to use your confidential information…" → **Always Allow**).

When the Apple Developer membership is active:

1. Create a **Developer ID Application** certificate; export it as a .p12.
2. Add repository secrets: `DEVELOPER_ID_P12` (base64), `DEVELOPER_ID_P12_PASSWORD`, `NOTARY_APPLE_ID`, `NOTARY_TEAM_ID`, `NOTARY_PASSWORD` (an app-specific password).
3. In `scripts/make-dmg.sh`, replace the ad-hoc step with: import the certificate into a temporary keychain, `codesign --force --deep --options runtime --timestamp --sign "Developer ID Application: …"`, then sign the DMG, `xcrun notarytool submit --wait`, and `xcrun stapler staple` the DMG.
4. Remove the Open Anyway steps from `docs/release-notes-footer.md` and the website.
5. Then Citron can be submitted to the official Homebrew casks (casks must pass Gatekeeper since September 2026).
