# BawiBrowser

![](https://img.shields.io/badge/version-0.1.10-blue)
![](https://img.shields.io/badge/license-MIT-green)
![](https://img.shields.io/badge/last%20updated-September%202021-orange)

### Description

A companion mac app for [천년바위](https://www.bawi.org/main/login.cgi)

- Minimum requirement: an account to log in 천년바위[^1], macOS Big Sur
- [The binary file is available](https://drive.google.com/file/d/1i-OtEbw6vaAfqGPzOOXfc77Ne6W0aS3p/view?usp=sharing)
- The app intercepts what a user posts (article, comment, note) and stores it locally as a backup.
- The app supports iCloud.
- The app includes a Safari extension. 

#### History

- Version 0.1.5
   - The dark mode feature is thanks to [dark_bawi.css](https://gist.github.com/yonghah/52749989e30741238cc14b4a43146b89) by [yonhghah](https://github.com/yonghah)[^2]

### Distributing a DMG

`scripts/make-dmg.sh` packages an exported app into a drag-to-Applications disk image, then signs, notarizes and staples it.

**One-time setup** (stores your notarization login in the Keychain):

1. Create an app-specific password at [account.apple.com](https://account.apple.com) → Sign-In and Security → App-Specific Passwords.
2. Run, with your Apple ID:
   ```sh
   xcrun notarytool store-credentials "BawiBrowser-notary" \
     --apple-id "<your Apple ID>" --team-id U8VSJXRJTQ --password "<app-specific password>"
   ```

**Each release:**

1. In Xcode: Product → Archive → Distribute App → Direct Distribution, and export the app.
2. Run:
   ```sh
   scripts/make-dmg.sh /path/to/exported/BawiBrowser.app
   ```
   The DMG is written to `dist/BawiBrowser-<version>.dmg`. Notarization usually takes a few minutes.
   Use `--skip-notarize` for a quick local build.

After installing, users open the app once from `/Applications`, then enable the extension in Safari → Settings → Extensions. Then, under **Edit Websites…** (or from the extension's toolbar button), allow it on both `beta.bawi.org` and `bawi.org`. Until then Safari doesn't run the extension's script on the site, and nothing gets saved.

[^1]: You need to attend [Seoul Science High School](https://en.wikipedia.org/wiki/Seoul_Science_High_School) to get an account.

[^2]: Deprecated since version 0.1.9
