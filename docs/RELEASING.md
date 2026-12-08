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

## Signing

Since Batch 16f, releases are signed with **Developer ID** (team `UEC72C3E2Y`, "Developer ID Application: Riaz Mohideen") and **notarised** by Apple when these repository secrets exist:

| Secret | What |
|---|---|
| `DEVELOPER_ID_P12` | The certificate + private key, exported from Keychain Access as .p12, base64 |
| `DEVELOPER_ID_P12_PASSWORD` | The password chosen when exporting the .p12 |
| `NOTARY_APPLE_ID` | The Account Holder's Apple ID (email) |
| `NOTARY_PASSWORD` | An app-specific password from account.apple.com ("Citron notarisation") |

Without them, `scripts/make-dmg.sh` falls back to an ad-hoc signature (Open Anyway needed).

Setting or replacing the secrets (run these yourself in Terminal, in the repo folder — the values never appear on screen or in chat):

```
base64 -i ~/Desktop/DeveloperID.p12 | gh secret set DEVELOPER_ID_P12
gh secret set DEVELOPER_ID_P12_PASSWORD
gh secret set NOTARY_APPLE_ID
gh secret set NOTARY_PASSWORD
rm ~/Desktop/DeveloperID.p12
```

`gh secret set NAME` without a value asks for it, hidden.

**Renewals:**
- The Apple Developer Program membership renews every year (current: until 8 Dec 2027). If it lapses, new builds can't be notarised; copies already released keep working.
- The Developer ID certificate expires in **January 2028**. Before then: create a new one (developer.apple.com → Certificates → + → Developer ID Application, with a request from Keychain Access), export it as .p12 and replace `DEVELOPER_ID_P12` and `DEVELOPER_ID_P12_PASSWORD`. Released copies keep working after it expires (signatures are timestamped).
- The Sparkle update key never expires; its backup is in Riaz's Passwords app.

Note: Xcode's Accounts settings show the role as "Admin" even for the Account Holder; create Developer ID certificates on developer.apple.com instead.
