# JoyoSukmo Privacy Policy

Last updated: 2026-10-27

JoyoSukmo ("we", "the app") is a prayer-time companion for macOS, iOS, and watchOS. We are built privacy-first. This policy explains what data each feature touches and where it goes.

## Core principle: prayer times are computed on your device

Prayer times are calculated locally using your coordinates and the [Adhan](https://github.com/batoulapps/Adhan-Swift) library. **Your location coordinates never leave your device.** No server receives your location.

## Data we process

| Feature                                                             | What happens                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                   | Leaves your device?                        |
| ------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------ |
| **Location**                                                        | Used only to compute prayer times. Coordinates stay in memory/on-device.                                                                                                                                                                                                                                                                                                                                                                                                                                                                       | No                                         |
| **Calendar**                                                        | With your permission, JoyoSukmo creates and removes "busy" calendar blocks during prayer times using EventKit (Exchange, iCloud, Google). Events live in your calendar only.                                                                                                                                                                                                                                                                                                                                                                       | No (only to your chosen calendar provider) |
| **iCloud sync**                                                     | Your settings and prayer streak sync across **your own** devices via `NSUbiquitousKeyValueStore`. Stored in your iCloud account, not on our servers.                                                                                                                                                                                                                                                                                                                                                                                           | Only to your iCloud                        |
| **App Group**                                                       | Prayer data is shared between the app and its widgets/watchOS companion so widgets can display it. Stored in an on-device shared container.                                                                                                                                                                                                                                                                                                                                                                                                    | No                                         |
| **Slack status** _(optional, direct-distribution macOS build only)_ | If you enable it, JoyoSukmo sets your Slack status to "Praying" during prayer times using a Slack API token **you provide**. The token is stored in your macOS Keychain.                                                                                                                                                                                                                                                                                                                                                                           | To Slack (api.slack.com), using your token |
| **Google Calendar** _(optional, macOS)_                             | OAuth via Apple's `ASWebAuthenticationSession`. JoyoSukmo only creates/lists/deletes its own prayer-block events.                                                                                                                                                                                                                                                                                                                                                                                                                                  | To Google, via OAuth                       |
| **JoyoSukmo account and Premium**                                       | If you sign in, your account id and premium status are read from our server (`api.getwaqtu.com`). A subscription bought in the Mac App Store build is sent to the server as Apple's signed transaction so it unlocks your other devices.                                                                                                                                                                                                                                                                                                       | To our server                              |
| **Muhasabah journal**                                               | Your daily reflection notes and 1-10 ratings are stored in the app's on-device database. They stay on your Mac unless you turn on **Sync muhasabah to the cloud** in Settings (signed-in account). Once enabled they are stored on JoyoSukmo's servers tied to your account so they sync between your Mac and phone. They are private to your account: never shown to other people, not in Circles, not used for ads or analytics. Turning the setting off stops syncing and lets you delete the cloud copy; deleting your account deletes it too. | Only if you turn on cloud sync             |
| **Purchases (Mac App Store build)**                                 | Handled by Apple StoreKit.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                     | To Apple                                   |

## Data we do NOT collect

- No analytics or usage tracking.
- No advertising SDKs.
- No third-party trackers.
- We do not sell or share data.

## Mac App Store build

The Mac App Store build runs inside the macOS App Sandbox. It does **not** include the Slack integration, Google Calendar integration, Polar licensing, or Sparkle auto-update — only the sandbox-compatible subset (prayer times, calendar blocks, iCloud sync, widgets, StoreKit In-App Purchase).

## Your choices

- Muhasabah cloud sync is off by default. Turn it on or off in Settings; when you turn it off you can also delete the cloud copy. Local entries are never deleted by toggling it.
- Grant or revoke Location and Calendar access any time in System Settings / Settings.
- Disable iCloud sync by signing out of iCloud.
- The Slack and Google Calendar features are off by default.

## Contact

Questions: open an issue at the JoyoSukmo source repository.
