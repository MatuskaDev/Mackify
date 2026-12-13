<p align="center">
  <img src="Mackify/Assets.xcassets/AppIcon.appiconset/256.png" width="128" height="128" alt="Mackify icon">
</p>

<h1 align="center">Mackify</h1>

<p align="center">
  A native macOS menu bar app for <a href="https://clockify.me">Clockify</a> time tracking.<br>
  Start, stop and continue timers from the menu bar, Spotlight, Shortcuts or Siri.
</p>

<p align="center">
  <a href="https://github.com/MatuskaDev/Mackify/releases/latest"><img src="https://img.shields.io/github/v/release/MatuskaDev/Mackify?label=download" alt="Latest release"></a>
  <a href="https://github.com/MatuskaDev/Mackify/actions/workflows/build.yml"><img src="https://github.com/MatuskaDev/Mackify/actions/workflows/build.yml/badge.svg" alt="Build status"></a>
  <img src="https://img.shields.io/badge/macOS-15%2B-blue" alt="macOS 15+">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-green" alt="MIT License"></a>
</p>

---

## Features

- **Menu bar timer.** See the running timer and its elapsed time at a glance, and stop it with one click.
- **Recent timers.** Your most recent tasks, grouped by description and project, ready to continue with one click.
- **Spotlight.** Type a task name in Spotlight and continue that timer without opening anything.
- **Shortcuts and Siri.** *Start Timer*, *Stop Timer* and *Continue Timer* actions for the Shortcuts app, plus Siri phrases like "Stop timer in Mackify".
- **Default project.** Pick a default project once and skip the project picker when you start a timer.
- **Reminders.** Optional notifications when you've forgotten to start a timer.
- **Works with your whole account.** Switch between any of your Clockify workspaces.
- **Stays in sync.** Timers started or stopped on the web or another device show up as soon as you open the menu.
- **Private by design.** Your API key is stored in the macOS Keychain, and Mackify only talks to the Clockify API.

## Installation

1. Download the latest `Mackify-x.y.z.dmg` from [Releases](https://github.com/MatuskaDev/Mackify/releases/latest).
2. Open the DMG and drag **Mackify** into **Applications**.
3. Launch Mackify. A timer icon appears in the menu bar (there's no Dock icon).

Releases are signed with a Developer ID certificate and notarized by Apple, so they open without Gatekeeper warnings.

**Requirements:** macOS 15 Sequoia or later and a Clockify account (the free plan works).

## Setup

Mackify needs a personal Clockify API key to act on your behalf.

1. In Clockify, open your account menu (top right) and choose **Preferences**.
2. Open the **Advanced** tab and click **Generate** in the **API Key** section. ([Clockify help article](https://clockify.me/help/troubleshooting/api-key-and-authentication/where-to-generate-api-key-for-account))
3. Click the Mackify icon in the menu bar, then **Open Settings**.
4. Paste the key and click **Connect**.
5. Optionally pick a workspace and a default project.

That's it. Mackify checks the key before saving it, then syncs your projects and recent time entries.

## Usage

### Menu bar

Click the timer icon to:

- start a new timer with a description and an optional project (press Return to start),
- continue one of your recent timers with the ▶︎ button,
- stop the running timer.

While a timer runs, the menu bar shows the elapsed time and task name. You can switch to an icon-only display in **Settings › Preferences**.

### Spotlight

Open Spotlight (⌘Space), type part of a task description or project name and pick the result to continue that timer. Recent timers are ranked by how recently you used them.

### Shortcuts and Siri

Mackify adds three actions to the Shortcuts app:

| Action | What it does |
| --- | --- |
| **Start Timer** | Starts a timer with a description and an optional project (falls back to your default project). |
| **Continue Timer** | Restarts one of your recent timers. |
| **Stop Timer** | Stops whatever timer is running, even one started elsewhere. |

You can also ask Siri "Start timer in Mackify", "Continue timer in Mackify" or "Stop timer in Mackify", or bind the actions to a keyboard shortcut in the Shortcuts app.

### Preferences

- **Launch at login**
- **Show timer in menu bar:** elapsed time and task name, or an icon only
- **Reminders:** a notification every 30 minutes to 4 hours while no timer is running

## Privacy

- Your API key is stored in the macOS Keychain and is only sent to `api.clockify.me`.
- Projects and recent time entries are cached locally on your Mac so the menu opens instantly and works offline. Nothing is sent anywhere else, and there's no analytics.
- The app is sandboxed and only requests outgoing network access.

Use **Disconnect** in Settings to remove the API key from your Mac.

## Building from source

Requirements: Xcode 26 or later.

```sh
git clone https://github.com/MatuskaDev/Mackify.git
cd Mackify
open Mackify.xcodeproj
```

To run it on your Mac, select the **Mackify** target, open **Signing & Capabilities** and choose your own team (a free Apple ID works for local builds). You may also need to change the bundle identifier to something unique. Then press ⌘R.

To build from the command line without signing:

```sh
xcodebuild build -project Mackify.xcodeproj -scheme Mackify \
  -destination 'generic/platform=macOS' CODE_SIGNING_ALLOWED=NO
```

### Project structure

```
Mackify/
├── API/           Clockify REST client and response models
├── Intents/       App Intents for Shortcuts, Siri and Spotlight
├── Managers/      App state, sync, notifications, Keychain, Spotlight indexing
├── Models/        SwiftData models (cached time entries, projects, settings)
├── Support/       Logging and launch-at-login helpers
└── Views/         SwiftUI menu bar and settings views
```

## Releasing

Releases are built by [GitHub Actions](.github/workflows/release.yml). Pushing a tag such as `v1.2.0` builds the app, signs it with a Developer ID certificate, notarizes and staples it, and publishes a GitHub Release with a DMG, a ZIP and SHA-256 checksums. The version number comes from the tag. Tags with a suffix, like `v1.2.0-beta.1`, are published as pre-releases.

```sh
git tag v1.2.0
git push origin v1.2.0
```

You can also run the **Release** workflow manually from the Actions tab to get a signed, notarized build as a workflow artifact without publishing a release.

### Required repository secrets

Add these under **Settings › Secrets and variables › Actions** (or with `gh secret set <NAME>`):

| Secret | What it is |
| --- | --- |
| `APPLE_TEAM_ID` | Your 10-character Apple Developer Team ID ([Membership details](https://developer.apple.com/account#MembershipDetailsCard)). |
| `DEVELOPER_ID_CERTIFICATE_P12` | Your **Developer ID Application** certificate *and its private key*, exported as a `.p12` file and base64-encoded. |
| `DEVELOPER_ID_CERTIFICATE_PASSWORD` | The password you set when exporting the `.p12`. |
| `NOTARY_KEY_P8` | An App Store Connect API key (`AuthKey_XXXXXXXXXX.p8`), base64-encoded. |
| `NOTARY_KEY_ID` | The Key ID of that API key. |
| `NOTARY_ISSUER_ID` | The Issuer ID shown above the list of API keys. |

**Developer ID certificate.** If you don't have one yet, create it in Xcode under **Settings › Accounts › Manage Certificates › + › Developer ID Application** (this needs the Account Holder role). Then, in Keychain Access, find the *Developer ID Application* certificate under **My Certificates**, right-click it and choose **Export** to save a `.p12` with a password. Encode it with:

```sh
base64 -i DeveloperID.p12 | pbcopy
```

**Notary API key.** In [App Store Connect › Users and Access › Integrations › App Store Connect API](https://appstoreconnect.apple.com/access/integrations/api), create a team key with the **Developer** role and download the `.p8` file (you can only download it once). Encode it with:

```sh
base64 -i AuthKey_XXXXXXXXXX.p8 | pbcopy
```

## Contributing

Bug reports and pull requests are welcome. Please [open an issue](https://github.com/MatuskaDev/Mackify/issues) first for larger changes. Every pull request is built by CI.

## License

Mackify is available under the [MIT License](LICENSE).

Mackify is an independent project and is not affiliated with, endorsed by or sponsored by Clockify or CAKE.com. Clockify is a trademark of its respective owner.
