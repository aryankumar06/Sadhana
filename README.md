# Sadhana (Focus)

A local-first native Apple study workspace, distraction blocker, and Apple Watch companion built with Swift 6, SwiftUI, SwiftData, and private CloudKit synchronization.

## What's Inside

- **Today & Planning (`Focus-iOS`, `Focus-Mac`)** — Horizontally scrollable calendar, daily routine planning, automatic incomplete-task backlog carryover, and 20-minute pre-study reminders.
- **Focus Engine & iPhone Screen Time Blocking** — Deep Study, Lecture, DSA Practice, Revision, and Custom focus modes with Pomodoro breaks, `FamilyControls` (`.individual`), `ManagedSettings`, and `DeviceActivity`. App blocking stays strictly on iPhone; Mac runs without Screen Time blocking.
- **Study Workspace & Notes** — Subjects, Kanban/List boards, subtasks, and an Apple Notes-inspired two-pane notes workspace (`MacNotesView`) linking general study notes and lecture notes with autosave.
- **YouTube Lecture Tracker** — Paste YouTube links for public oEmbed title/thumbnail previews (no API key or HTML scraping), track multi-hour watched intervals, jump back to saved timestamps, and keep timestamped notes and todos.
- **DSA Sheet & Revision Tracker** — Create sheets manually or import structured CSV files, track topic coverage, spaced revision schedules, practice sessions, and optional public coding profiles (GitHub, LeetCode, Codeforces, CodeChef). Built-in offline templates reference public problem links from Striver A2Z, Blind 75, and NeetCode 150.
- **Apple Watch & Widgets (`Focus-Watch`, `Focus-Widgets`, `Focus-WatchWidgets`)** — Phone-acknowledged session controls via `WatchConnectivity` and Home/Lock Screen/Watch widgets backed by minimal App Group snapshots.
- **Private iCloud Sync** — Uses only the user's `CKContainer.privateCloudDatabase` with deterministic conflict resolution, tombstones, and zero device-bound Screen Time tokens leaving the iPhone.

## Project Structure

```text
Focus/
├── Applications/
│   ├── iOS/          # Primary iPhone app (SwiftUI, SwiftData, Screen Time, CloudKit)
│   ├── Mac/          # Native macOS companion (Study Workspace, Notes, Lectures, DSA, Pomodoro)
│   └── Watch/        # watchOS companion app
├── Extensions/
│   ├── iOSWidgets/   # iOS Home & Lock Screen widgets
│   └── WatchWidgets/ # watchOS complications
├── Packages/
│   └── FocusCore/    # Platform-independent Swift 6 domain models, state machine, analytics, sync logic
├── Infrastructure/   # SwiftData schema/repositories, CloudKit transport, App Groups, oEmbed, notifications
├── Config/           # SharedSigning.xcconfig, LocalSigning.example.xcconfig, ExportOptions example
├── Scripts/          # build_mac_dmg.sh (macOS .app / .dmg builder)
├── Tests/            # Unit, SQLite Integration, and Screen Time Enforcement test suites
└── Documentation/    # Architecture, Data Model, CloudKit Schema, Entitlements, Security, Test Plan
```

## Setup & Local Signing

1. Copy the gitignored signing template:
   ```bash
   cp Focus/Config/LocalSigning.example.xcconfig Focus/Config/LocalSigning.xcconfig
   ```
2. Set your Apple Developer Team ID and (optionally) your reverse-DNS bundle prefix inside `Focus/Config/LocalSigning.xcconfig`:
   ```xcconfig
   DEVELOPMENT_TEAM = YOUR_APPLE_TEAM_ID
   FOCUS_BUNDLE_PREFIX = com.yourname.focus
   ```
   Defaults live in `Focus/Config/SharedSigning.xcconfig` (`dev.sadhana.focus`, `group.dev.sadhana.focus`, `group.dev.sadhana.focus.watch`, `iCloud.dev.sadhana.focus`).
3. Open `Focus/Focus.xcodeproj` in Xcode.
   - Simulator builds and unit/integration tests run without a paid Developer profile (`CODE_SIGNING_ALLOWED=NO`).
   - Physical iPhone Screen Time blocking requires `Family Controls` capability on your App ID (and Apple approval for Distribution/App Store builds).
   - Cross-device iCloud sync requires `iCloud` (`CloudKit`) provisioning on your Apple Developer team for both `Focus-iOS` and `Focus-Mac`.

## Building & Testing

### `FocusCore` Swift Package Tests
```bash
cd Focus/Packages/FocusCore
swift test -Xswiftc -warnings-as-errors
```

### iOS Unit, Integration & Enforcement Simulator Tests
```bash
xcodebuild -project Focus/Focus.xcodeproj \
  -scheme Focus-iOS \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  CODE_SIGNING_ALLOWED=NO test
```

### Apple Watch Build
```bash
xcodebuild -project Focus/Focus.xcodeproj \
  -scheme Focus-Watch \
  -sdk watchos \
  -configuration Debug \
  CODE_SIGNING_ALLOWED=NO build
```

### macOS App & `.dmg` Installer
```bash
# Local ad-hoc build (no Apple Developer provisioning required; runs offline/local-only)
./Focus/Scripts/build_mac_dmg.sh --output ./build/Focus-Mac.dmg

# Signed build with CloudKit iCloud sync enabled (after configuring LocalSigning.xcconfig)
./Focus/Scripts/build_mac_dmg.sh --signed --output ./build/Focus-Mac.dmg
```

## Notes on Third-Party References

Curated DSA templates in `DSACuratedSheetsCatalog.swift` only store problem titles, topic groupings, difficulty tags, and public external URLs (TakeUForward / Striver A2Z, Blind 75, NeetCode 150, LeetCode) as study references. All trademarks and problem content belong to their respective owners.

## License

Licensed under the [Apache License, Version 2.0](LICENSE).
