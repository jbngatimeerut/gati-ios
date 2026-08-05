# JITO GATI — Native iOS app (Swift + SwiftUI, iOS 26 / Liquid Glass)

A real native iOS app (no web view) that talks to your existing JITO API, styled with
iOS 26 **Liquid Glass**.

## Requirements
- A **Mac** with **Xcode 26** (ships the iOS 26 SDK). iOS apps can only be built on a Mac.
- An iPhone on **iOS 26** (or the iOS 26 Simulator).

## Fastest way — XcodeGen (optional)
```
brew install xcodegen
cd ios
xcodegen            # creates JitoGati.xcodeproj from project.yml
open JitoGati.xcodeproj
```
Then jump to "Set your server" and "Run" below.

## Manual way (no extra tools)
1. Open Xcode → **File ▸ New ▸ Project… ▸ iOS ▸ App**.
   - Product Name: **JitoGati**
   - Interface: **SwiftUI**, Language: **Swift**
   - Uncheck Core Data / Tests.
2. In the new project, **delete** the auto-created `ContentView.swift` (and the default
   `JitoGatiApp.swift`).
3. Drag **all the .swift files from the `JitoGati/` folder** in this download into the
   project (check "Copy items if needed", add to the JitoGati target).
4. Select the project ▸ target ▸ **General** ▸ set **Minimum Deployments = iOS 26.0**.

## Set your server
Open `APIClient.swift` and change:
```swift
static let apiBase = "https://34-9-69-227.sslip.io/"   // your domain later; keep the trailing slash
```

## Run
- Signing: target ▸ **Signing & Capabilities** ▸ check "Automatically manage signing" ▸
  pick your Apple ID **Team** ▸ set a unique Bundle Identifier if asked.
- Choose an **iOS 26** simulator (or your iPhone) ▸ **Run ▶**.
- On a device with a free Apple ID the app runs for 7 days; a paid account allows TestFlight.

## What's implemented
- **Login** (email + password, with the OTP step when `OTP_CHANNEL=email`)
- **Home** — greeting, chapter leadership, upcoming meetings, broadcasts (live)
- **Search** — the iOS 26 search tab that morphs into a search field
- **My Card** — digital card, native **Share** sheet, and a **QR** (generated on-device)
- **Inbox** — announcements + leads
- **More** — profile, change password, sign out

## iOS 26 features used
- **Liquid Glass** tab bar & navigation bars (automatic on iOS 26)
- `.glassEffect(in:)` on cards and text fields
- `.buttonStyle(.glass)` and `.buttonStyle(.glassProminent)` buttons
- `.tabBarMinimizeBehavior(.onScroll)` — the tab bar gets out of the way as you scroll
- `Tab(role: .search)` search tab, native `ShareLink`

> Note: these APIs require the iOS 26 SDK. If you set a lower deployment target they won't compile.

## Next iOS iterations
Setu (needs/offers + replies), the blocking Payments banner + confirm, attendance,
referrals detail, push notifications, and true **NFC** tap-to-share via Core NFC.
