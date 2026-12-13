# Focus — App Store Connect Metadata, Privacy Disclosures & Review Notes

**Status:** Release preparation draft (M11). Do **not** submit for App Store Review or External TestFlight before Apple approves the **Family Controls (Distribution)** entitlement for all Screen Time App IDs.

---

## 1. App Store Connect Listing

| Field | Value |
| :--- | :--- |
| **App Name** | Focus — Study OS & Blocker |
| **Subtitle** | Lectures, DSA Sheets & Focus |
| **Bundle Identifier** | `dev.sadhana.focus.ios` |
| **SKU** | `dev.sadhana.focus.ios` |
| **Primary Category** | Productivity (`public.app-category.productivity`) |
| **Secondary Category** | Education |
| **Marketing Version** | `0.1.0` (bump to `1.0.0` at first public release) |
| **Supported Platforms** | iPhone (iOS 17.0+, portrait), Apple Watch (watchOS 10.0+) |
| **Age Rating** | 4+ |
| **Pricing** | Free (no IAP, no subscriptions, no ads) |

### Keywords (<= 100 chars)
`focus,pomodoro,study,dsa,leetcode,lectures,screen time,app blocker,kanban,revision`

### Promotional Text
Organize your CS subjects, long YouTube lectures, DSA practice sheets, and distraction-free focus sessions with iCloud sync and Apple Watch controls.

### Description
Focus combines a local-first computer science study workspace with native Apple Screen Time focus blocking:

- **Today & Plan-a-Day:** Horizontal scrollable calendar for planning upcoming days, automatic backlog carryover for unfinished tasks, and 20-minute pre-start study alerts.
- **Focus & Pomodoro Engine:** Deep Study, Lecture, DSA Practice, Revision, and Custom blocks with configurable breaks and native iPhone distraction shielding (`FamilyControls` + `ManagedSettings`).
- **YouTube Lectures:** Paste any public YouTube lecture URL to create a study card, track watched ranges across long multi-hour courses, keep timestamped notes, and convert lecture todos into workspace tasks.
- **DSA Practice Tracker:** Pre-loaded Striver A2Z, Blind 75, and NeetCode 150 templates plus custom sheets and CSV import, with topic coverage, difficulty filters, spaced revision scheduling, and public coding profile stats.
- **Private iCloud Sync & Apple Watch:** Syncs your study workspace, lectures, notes, DSA progress, and session history across your devices via your personal iCloud Private Database, while Apple Watch displays live session progress and dispatches phone-acknowledged start/stop controls.

---

## 2. App Privacy Disclosures (`PrivacyInfo.xcprivacy`)

Privacy Manifests (`PrivacyInfo.xcprivacy`) are bundled in `Focus-iOS`, `Focus-Widgets`, `Focus-Watch`, and `Focus-WatchWidgets`:

- **Tracking (`NSPrivacyTracking`):** `false` (no IDFA, no third-party SDKs, no ads, no analytics).
- **Collected Data (`NSPrivacyCollectedDataTypes`):** `[]` — Focus runs no developer backend and collects zero personal or telemetry data.
- **Required Reason APIs:**
  - `NSPrivacyAccessedAPICategoryUserDefaults`: `CA92.1` (`Focus-iOS`, `Focus-Watch`) + `1C8F.1` (`Focus-Watch` App Group defaults).
- **Network Calls (User-Initiated Only):**
  - `https://www.youtube.com/oembed` and `https://i.ytimg.com` when the user pastes a YouTube lecture URL.
  - Public coding profile lookups (GitHub/LeetCode/Codeforces) only when the user enters a handle and taps Save/Sync.
- **iCloud Private Database (`iCloud.dev.sadhana.focus`):** Scoped strictly to the owner's Apple Account. Device-bound `FamilyActivitySelection` tokens never leave the iPhone.

---

## 3. Screenshots Plan

Capture on physical hardware or Xcode Simulator frames before submission:

1. **iPhone 6.9" & 6.3" (5 required/recommended):**
   - Today Dashboard (scrollable date ribbon + active Watch Focus Dial card + Daily routine timeline)
   - Focus Dial (countdown + Mode picker + Break policy + Screen Time blocking)
   - DSA Sheet Detail (Progress Ring + Easy/Medium/Hard interactive pills + Topic Accordions)
   - Lecture Detail (Thumbnail preview + watched range progress + timestamped notes)
   - Study Workspace Boards (Subjects + Kanban columns)
2. **Apple Watch (`Series 10 / Ultra`):**
   - Watch companion active session countdown & complication widget

---

## 4. App Review Notes

> **Reviewer Notes for Focus (`dev.sadhana.focus.ios`):**
>
> 1. **Individual Screen Time Usage Only:** Focus uses `FamilyControls` (`AuthorizationCenter.shared.requestAuthorization(for: .individual)`) strictly so adult individual users can voluntarily shield distracting apps during study sessions. It contains **no** parental-control, child, or family-sharing functionality.
> 2. **How to Test Screen Time Blocking:**
>    - Open **Today** or **Focus** -> tap **Select Apps** (or open Settings -> Focus -> Select Apps to Block).
>    - Approve Screen Time access on device, select any installed distraction app in `FamilyActivityPicker`, and tap **Start Focus** (or **Start Pomodoro**).
>    - Return to the Home Screen and open the selected app to confirm the system shield appears. End the session inside Focus to lift the shield.
> 3. **YouTube Links:** Focus fetches only public `oEmbed` titles/thumbnails (`https://www.youtube.com/oembed`) and opens video playback externally via system `openURL`. No HTML scraping or custom WebView player is used.
> 4. **Data Management / Deletion:** Settings -> Sync -> Danger Zone -> **Clear Data** erases all local study data, caches, profiles, selections, and active shields on device. No developer-hosted account exists to delete.

---

## 5. TestFlight & Transporter Export Steps

1. Confirm `Focus/Config/LocalSigning.xcconfig` contains `DEVELOPMENT_TEAM = <YOUR_TEAM_ID>` and Distribution signing profiles include approved capabilities (`com.apple.developer.family-controls` for Distribution, `iCloud.dev.sadhana.focus`, `group.dev.sadhana.focus`, `group.dev.sadhana.focus.watch`).
2. Copy `Focus/Config/ExportOptions-AppStore.example.plist` -> gitignored `ExportOptions-AppStore.plist` and replace `REPLACE_WITH_TEAM_ID`.
3. Run Release archive:
   ```bash
   xcodebuild -project Focus/Focus.xcodeproj \
     -scheme Focus-iOS \
     -configuration Release \
     -destination 'generic/platform=iOS' \
     archive \
     -archivePath build/Focus-iOS.xcarchive
   ```
4. Export signed `.ipa` for App Store Connect / Transporter:
   ```bash
   xcodebuild -exportArchive \
     -archivePath build/Focus-iOS.xcarchive \
     -exportPath build/Export \
     -exportOptionsPlist Focus/Config/ExportOptions-AppStore.plist
   ```
5. Upload via Transporter or Xcode Organizer -> Internal Testing first -> External TestFlight after Apple approves Distribution entitlements.
