# MyDuet

A native iOS app for two people. Pair with your partner and share one private space for the everyday logistics — and fun — of running a life together.

📱 **On the App Store:** https://apps.apple.com/in/app/myduet/id6763341973

## Features

- **Messaging** — end-to-end encrypted chat between the two of you, with FaceTime audio/video shortcuts
- **Shared calendar** — joint events with partner notifications
- **Chores** — recurring chores, nudges, and a points ledger
- **Rewards** — earn and redeem playful rewards with your points
- **Shared journal** — write entries both partners can read
- **Shopping lists** — shared lists that stay in sync
- **Expenses** — a lightweight shared expense monitor
- **Period tracker** — cycle tracking with an optional partner view and a private mode
- **Steps** — daily step counts, side by side
- **Find** — optional live location sharing on a shared map
- **Rules & Friction** — agree on house rules and log points of friction to talk through
- **Solo mode** — everything useful works before you pair, and merges when you do

## Tech

- Swift 6 (strict concurrency), SwiftUI, iOS 26 Liquid Glass materials
- SwiftData mirrored to CloudKit (`NSPersistentCloudKitContainer`) with a custom shared zone — no third-party backend, data lives in the couple's own iCloud
- CryptoKit end-to-end encryption for messages, keys exchanged during QR pairing
- Swift Testing for the test suite (`Duet/DuetTests`)

## Project layout

```
Duet/            Xcode project
  Duet/          app sources (Features/<Module>/{Views,Models,Services})
  DuetTests/     Swift Testing suite
  Scripts/       build & test helpers (tests run serially — see test.sh)
website/         marketing site (React + Vite)
logo/            brand assets
```

## Building it yourself

Open `Duet/Duet.xcodeproj` in Xcode. You'll need to set your own development team, bundle identifier, and iCloud/CloudKit container in Signing & Capabilities — the shipped identifiers belong to the original app. CloudKit features require a paid Apple Developer account; most of the app also runs in solo mode without pairing.

Run tests with `./Duet/Scripts/test.sh` (keeps parallel testing disabled on purpose).

## License

[MIT](LICENSE) — free to use, modify, and build on.
