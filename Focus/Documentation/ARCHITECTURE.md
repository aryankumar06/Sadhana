# Focus — Personal Study OS: System Architecture & Milestone 0 Audit

**Status:** Milestone 0 (environment audit, capability readiness, architecture). Documentation only — no Swift source or Xcode project changes are part of this milestone.
**Product:** *Focus — Personal Study OS, Focus Engine & Apple Watch Companion*
**Scope:** one owner, one personal iPhone (authority), one paired Apple Watch (companion).
**Companion documents:** [DATA_MODEL.md](DATA_MODEL.md) · [CLOUDKIT_SCHEMA.md](CLOUDKIT_SCHEMA.md) · [ENTITLEMENTS.md](ENTITLEMENTS.md) · [SECURITY.md](SECURITY.md) · [TEST_PLAN.md](TEST_PLAN.md)

---

## 1. Product Scope & Non-Negotiable Boundaries

- **Single owner, single iPhone.** The iPhone is the primary device and the only enforcement authority. The Apple Watch requests actions and displays **iPhone-acknowledged** state; it never blocks apps and never shows a session as active before the iPhone acknowledges it.
- **Explicit exclusions:** no macOS/iPad/other-person targets (`TARGETED_DEVICE_FAMILY = 1`); no multi-user accounts, family groups, child accounts, parent dashboards, guardian approval, organization or device management.
- **FamilyControls is a technical dependency, not a feature.** Personal app restriction requires `FamilyControls`. Only individual authorization is used:
  `AuthorizationCenter.shared.requestAuthorization(for: .individual)`. No child authorization, no Family Sharing flows, no parental-control wording anywhere in UI or App Store copy.
- **No custom backend or third-party SDKs.** No custom login, no email/password, no Firebase/Supabase/Node server, no analytics or tracking SDK. Sync = the owner's Apple Account + CloudKit **Private** Database only.
- **One network exception, by design:** YouTube oEmbed metadata lookup (Module B) over HTTPS to `www.youtube.com`, user-initiated, cache-first, with a manual fallback. Thumbnails are loaded over HTTPS from `i.ytimg.com`. Nothing else leaves the device except Apple-managed iCloud traffic.
- **Honest costs/approvals:** App Store/TestFlight distribution needs a paid Apple Developer Program membership; the Family Controls **Distribution** entitlement requires Apple approval per App ID (none exists today); CloudKit depends on the owner's iCloud account and storage quota. Focus is **not** described as cost-free.

---

## 2. Verified Environment Audit

All values below were audited on the development host and are recorded unchanged.

| Category | Verified finding |
| :--- | :--- |
| Host | macOS 27.2.1 (Build `26B131`, arm64) |
| Xcode | Xcode 27.2 (Build `27B52`) at `/Applications/Xcode.app/Contents/Developer` |
| Swift | Apple Swift 6.4.2 (`swiftlang-6.4.2.1.9`) |
| Installed SDKs | `iphoneos27.2`, `iphonesimulator27.2`, `watchos27.2`, `watchsimulator27.2` |
| Simulator runtimes | `iOS 26.5` (`23F77`) **only**. No `iOS 27.2` runtime; **no watchOS simulator runtime** (`xcodebuild -downloadPlatform watchOS` is required before any watchOS simulator run). |
| Physical iPhone | Owner's physical iPhone (`iPhone`, iOS 27.2.1), UDID `<DEVICE_UDID>` |
| Physical Apple Watch | **None detected** |
| Signing identities | Configured via untracked `Focus/Config/LocalSigning.xcconfig` (`DEVELOPMENT_TEAM`) |
| Provisioning profiles | 10 local profiles for unrelated apps. **Zero Focus profiles**; **zero** profiles containing `com.apple.developer.family-controls`, `application-groups`, or `icloud-container-identifiers` |
| Family Controls Distribution approvals | **Zero** |
| Deployment targets | iOS 17.0 (iPhone-only), watchOS 10.0 |
| Network probe of YouTube oEmbed (this host, Milestone 0) | `GET https://www.youtube.com/oembed?url=<watch URL>&format=json` → `HTTP 200` JSON for a public video; `HTTP 400` (`Bad Request`) for a non-existent video ID |

### Verified `iPhoneOS27.2.sdk` Screen Time constraints
- `AuthorizationCenter.shared.requestAuthorization(for: .individual)` — iOS 16+, unavailable on watchOS.
- `FamilyActivitySelection: Codable, Equatable` — opaque, device-local tokens.
- `ManagedSettingsStore(named:)` — max **50** named stores, max **50** tokens per shield rule; the OS **unions** restrictions across named stores; `.stores` and `.deleteStores(_:)` exist.
- `ShieldActionDelegate.handle(action:for:completionHandler:)` receives `ApplicationToken` / `ActivityCategoryToken` / `WebDomainToken`.
- `DeviceActivityCenter.startMonitoring` — max **20** concurrent activities (`MonitoringError.excessiveActivities`).
- Screen Time extensions have strict memory caps (~6 MB): they **must not** load SwiftData or CloudKit.

---

## 3. Repository Status & Milestone Roadmap

### 3.1 What already exists in `Focus/` (verified; never blindly rewritten)

| Area | Content | Verified validation level (see TEST_PLAN.md taxonomy) |
| :--- | :--- | :--- |
| `Packages/FocusCore` | Pure Swift 6 package (Foundation only): `AuthorizationState`, `LocalSelectionSummary`, `EnforcementSnapshot`, `EnforcementReconciliationAction`, `FocusError`, `StorageLocation`, `FocusPoCState`, `FocusClock`, protocols `FamilyControlsAuthorizing` / `AppSelectionPersisting` / `ShieldEnforcing` / `EnforcementSnapshotStoring`, and `actor FocusBlockingCoordinator` (persist-before-enforce, idempotent start/stop, reconcile on launch, revocation handling) | Implemented · Built · **Automated test passed: 30/30** (`swift test`, also with `-warnings-as-errors`) |
| `Infrastructure/AppGroups` | `AppGroupContainer` (App Group `FocusState/`, truthful `.localFallback` when no App Group, atomic writes with `completeFileProtectionUntilFirstUserAuthentication`, injectable base URL), `FileEnforcementSnapshotStore` | Implemented · Built · Automated test passed (integration) |
| `Infrastructure/ScreenTime` | `ScreenTimeAuthorizationService` (`.individual` only, live `$authorizationStatus` stream), `LocalFamilySelectionStore` (`selection.plist` + `selection-summary.json`), `ManagedSettingsShieldService` (named store `focus.manual.poc`), `FamilySelectionStoring`, `FamilyActivitySelection+Sendable` (documented `@retroactive @unchecked Sendable`) | Implemented · Built (Simulator + `iphoneos27.2`) · Automated tests passed · **not physical-device tested** |
| `Applications/iOS` | SwiftUI PoC (`FocusApp`, `AppEnvironment`, `RootNavigationView`, `FocusPoCView`, `FocusPoCViewModel`) and `Focus-iOS.entitlements` (family-controls + `group.dev.sadhana.focus`) | Implemented · Built · Simulator-launched in tests only |
| `Tests` | `FocusUnitTests` 13/13, `FocusIntegrationTests` 11/11, `FocusEnforcementTests` 6 passed + **1 skipped** (`XCTSkip` on Simulator: real ManagedSettings shielding is hardware-gated) | iOS 26.5 Simulator, iPhone 17: 30 passed, 1 skipped, 0 failed |
| `Focus.xcodeproj` | Targets `Focus-iOS`, `FocusUnitTests`, `FocusIntegrationTests`, `FocusEnforcementTests`; Swift 6, `SWIFT_STRICT_CONCURRENCY=complete`, warnings as errors | `iphoneos27.2` compile with `CODE_SIGNING_ALLOWED=NO`: **passed** |

**Not done / explicitly unverified:** no signed install on `<OWNER_IPHONE>` (device offline); **no real-device Screen Time authorization, picker, or blocking has been observed**; no DeviceActivityMonitor / ShieldConfiguration / ShieldAction extensions exist yet; no Focus provisioning profiles or Portal App IDs exist; no App Store entitlement approval. Nothing in this table may be reported above its stated level.

### 3.2 Milestone roadmap (M0–M11)

Each milestone stops and reports before the next begins.

| # | Milestone | Key outcome | Hard external gate |
| :-: | :--- | :--- | :--- |
| **M0** | Environment and Apple capability audit; Study OS architecture & documentation | This document set; blockers recorded | — |
| **M1** | Screen Time proof of concept: individual FamilyControls authorization, `FamilyActivityPicker`, local persistence, ManagedSettings, minimal shield, DeviceActivity monitoring where required, **physical-device verification** (PoC code is complete and simulator-verified; extensions and the device gate remain) | Selection survives force-quit; a real app is blocked/unblocked on `<OWNER_IPHONE>` | Portal setup (ENTITLEMENTS.md Phase A), device online |
| **M2** | Study data model & workspace foundation: `Subject`, `StudyBoard`, `BoardColumn`, `StudyItem`, `StudyTask`, SwiftData persistence (all 17 entities modeled per DATA_MODEL.md, `VersionedSchema`, deletion/tombstone services), Kanban + List views, filters, search | Single-source-of-truth tasks; CloudKit-compatible local store | — |
| **M3** | YouTube lecture management (Module B): URL parsing, oEmbed + cache + manual fallback, lecture preview cards, manual progress & timestamps, structured lecture notes with timestamp links, lecture-specific todos linked to board tasks | Lectures usable offline after first fetch/manual entry | Network for first metadata fetch only |
| **M4** | DSA sheet & practice tracker (Module C): `DSASheet`, `DSAProblem`, `DSATopic`, manual + CSV import, attempts/time/notes/solution approach, `RevisionRecord`, real-data analytics | No fabricated numbers | — |
| **M5** | Focus & study session engine (Module D): Deep Study / Lecture / DSA Practice / Revision / Custom modes, configurable blocks and breaks (e.g. 90 min / 15 min), state machine, Screen Time enforcement + DeviceActivity, daily goals, notifications | Overlap-safe enforcement | M1 physical gate passed |
| **M6** | Study analytics & dashboard (Module E): today's plan, current session, daily progress, priority tasks, continue learning, DSA summary, upcoming revisions, subject progress, weekly overview; strict metric separation; persisted streaks | Truthful numbers | — |
| **M7** | Personal iCloud synchronization: CloudKit Private DB for all 17 entities, offline recovery, account/quota/conflict handling; Screen Time state stays local | Offline-first; enforcement unaffected | iCloud-enabled profile |
| **M8** | Apple Watch companion: watchOS target, WatchConnectivity, iPhone-acknowledged start/stop, stale/duplicate handling, haptics | iPhone-acknowledged state only | watchOS simulator runtime + physical Watch |
| **M9** | Widgets & complications: iPhone Home Screen, Lock Screen, Watch complications (display only) | Truthful, staleness-aware widgets | Physical devices |
| **M10** | UI/UX refinement: native Apple polish across all screens; serious personal study-workspace aesthetic | Consistent, accessible UI | — |
| **M11** | Production reliability & App Store preparation: full reliability matrix (TEST_PLAN.md §6), security/privacy review, archive, TestFlight and distribution-entitlement readiness | No unresolved Critical/High | **Family Controls Distribution approval**, Apple Developer Program |

---

## 4. Target & Extension Inventory

`<PREFIX>` = `dev.sadhana.focus` (configurable via xcconfig). Only **Focus-iOS** exists as a project target today.

| Target | Platform / min OS | Bundle ID | Role / extension point | Milestone | Exists today |
| :--- | :--- | :--- | :--- | :-: | :-: |
| `Focus-iOS` | iOS 17.0, iPhone only | `dev.sadhana.focus.ios` | Main app: all modules, authorization, picker, SwiftData, CloudKit, WatchConnectivity authority | M1+ | ✅ (PoC) |
| `Focus-ActivityMonitor` | iOS 17.0 | `…ios.activitymonitor` | `com.apple.deviceactivity.monitor-extension` | M1 (minimal) / M5 | ❌ |
| `Focus-ShieldConfiguration` | iOS 17.0 | `…ios.shieldconfiguration` | `com.apple.ManagedSettingsUI.shield-configuration-service` | M1 (minimal) / M5 | ❌ |
| `Focus-ShieldAction` | iOS 17.0 | `…ios.shieldaction` | `com.apple.ManagedSettings.shield-action-service` | M1 (minimal) / M5 | ❌ |
| `Focus-Widgets` | iOS 17.0 | `…ios.widgets` | WidgetKit (display only) | M9 | ❌ |
| `Focus-Watch` | watchOS 10.0 | `…ios.watchkitapp` | Watch companion | M8 | ❌ |
| `Focus-WatchWidgets` | watchOS 10.0 | `…ios.watchkitapp.widgets` | Watch widgets/complications (display only) | M9 | ❌ |

Containers: iOS App Group `group.dev.sadhana.focus` · watchOS App Group `group.dev.sadhana.focus.watch` · CloudKit private container `iCloud.dev.sadhana.focus` (accessed **only** by `Focus-iOS`). Entitlement details: [ENTITLEMENTS.md](ENTITLEMENTS.md).

---

## 5. Product Modules

```text
┌────────────────────────────── Focus-iOS (SwiftUI MVVM) ──────────────────────────────┐
│ A Study Workspace │ B Lectures │ C DSA Tracker │ D Focus & Study Session Engine │ E Analytics │
└──────────┬────────┴─────┬──────┴──────┬────────┴────────────────┬───────────────┴──────┬──────┘
           │   Repositories (SwiftData, iOS only)               Enforcement (local)       │
           ▼                                                    ▼                         ▼
   SwiftData store ──(M7)──► CloudKit Private DB      FamilyControls/ManagedSettings/   Read-only
   (17 entities)                                       DeviceActivity + App Group JSON   derived stats
```

### Module A — Study Workspace
Subjects → Boards (Kanban and List views over the same rows) → Columns → Items (cards) → Tasks. **Task completion is stored only on `StudyTask`**; a card is a placement of a task, never a copy ([DATA_MODEL.md §5](DATA_MODEL.md)). Drag-reorder uses fractional `sortOrder`.

### Module B — YouTube Lecture Management
- **URL parsing (pure, in `FocusCore`):** accept only `https` URLs whose host is exactly `youtube.com`, `www.youtube.com`, `m.youtube.com`, or `youtu.be`; extract the 11-character video ID from `watch?v=`, `youtu.be/<id>`, `/embed/<id>`, `/shorts/<id>`, `/live/<id>`; parse `t=`/`start=` (`90`, `90s`, `1h2m3s`). Canonicalize to `https://www.youtube.com/watch?v=<id>`. Everything else is rejected before any network call.
- **Metadata:** `GET https://www.youtube.com/oembed?url=<percent-encoded canonical URL>&format=json` (no API key).
  - **Returns:** `title`, `author_name`, `author_url`, `thumbnail_url`, `html` (plus type/size/provider fields).
  - **Does NOT return duration.** Duration is optional **manual** entry; the app never scrapes YouTube HTML, never calls undocumented endpoints, never embeds a tracking player.
  - **Failure modes:** `HTTP 400` for a non-existent ID (probed on this host); `HTTP 400/403/404` (and any other 4xx except 429) for private, deleted, or embed-restricted videos → mark `metadataStatus = failed` and offer **manual title/channel entry**; `429`/5xx/timeouts → retry with exponential backoff and jitter, serial requests, 10 s timeout. No quota is documented for oEmbed, so it is treated as **best-effort and rate-limitable**.
  - **Caching:** the response fields are persisted on `Lecture` (synced as text); thumbnail bytes are cached on-device (never synced). A cached lecture never re-fetches unless the owner asks. Lectures work fully offline after the first fetch or after manual entry.
- **Resume:** open `https://www.youtube.com/watch?v=<id>&t=<seconds>s` via the system URL opener (YouTube app / Safari). Progress is **manual** (`LectureProgress`) and is never counted as focused time.
- **ATS:** all calls are standard HTTPS to `www.youtube.com` and `i.ytimg.com`; **no `NSAllowsArbitraryLoads` or domain exceptions are needed or permitted.**

### Module C — DSA Preparation Tracker
`DSASheet` → `DSATopic` / `DSAProblem` → `RevisionRecord`. Manual entry and CSV import (idempotent via `importKey`; ≤ 5 MB / 20,000 rows; line-numbered row errors). Revision workflow is a pure scheduling function (default 1/3/7/14/30 days; `forgot` resets, `hard` repeats, `easy` advances) with deterministic record IDs. Analytics are computed **only from persisted rows**; no placeholder or estimated figures.

### Module D — Focus & Study Session Engine
- **Modes:** Deep Study, Lecture, DSA Practice, Revision, Custom. Configurable block/break (default 90 min / 15 min; presets and custom values).
- **State machine** (pure, in `FocusCore`; invalid transitions are rejected):
  ```text
  idle → starting → active ⇄ break
                      ├── completed
                      ├── cancelled
                      ├── interrupted
                      └── failed
  ```
  `break` returns to `active` (next block) or ends in `completed`. Terminal states are immutable. Remaining time is **derived from persisted timestamps**, never from an in-memory timer; notifications are reminders only.
- **Enforcement is independent of CloudKit and of the network.** See §7.

### Module E — Study Analytics & Dashboard
Nine sections (Today, Daily target, Streak, Focus by subject, Focus by mode, Lecture progress, DSA progress, Revisions due, History). Strict metric separation per [DATA_MODEL.md §6](DATA_MODEL.md): planned vs actual focused vs break vs lecture progress vs DSA practice time are separate series. Daily target is owner-editable (presets 6 / 8 / 10 h + custom). Streaks are derived from persisted sessions and the configured minimum, not stored counters.

---

## 6. Layering, Concurrency & Directory Layout

```text
Focus/
├── Applications/
│   ├── iOS/
│   │   ├── App/                          (exists: FocusApp, AppEnvironment, entitlements)
│   │   ├── Features/
│   │   │   ├── AppSelection/             (exists: M1 PoC view + view model)
│   │   │   ├── Dashboard/  StudyWorkspace/  Subjects/  Boards/
│   │   │   ├── Lectures/  Notes/  DSA/  Focus/  Statistics/  Settings/
│   │   └── Navigation/                   (exists)
│   └── Watch/                            (M8)
├── Packages/FocusCore/                   (exists) Foundation-only: Domain · Models · UseCases · Utilities
├── Infrastructure/
│   ├── AppGroups/  ScreenTime/           (exist)
│   ├── Persistence/                      SwiftData models + repositories (iOS app only)
│   ├── CloudKit/                         (M7)
│   ├── YouTubeMetadata/                  oEmbed client + cache (URLSession, https only)
│   ├── WatchConnectivity/  Notifications/
├── Extensions/  DeviceActivityMonitor · ShieldConfiguration · ShieldAction · Widgets
├── Tests/  UnitTests · IntegrationTests · EnforcementTests
└── Documentation/  ARCHITECTURE · DATA_MODEL · ENTITLEMENTS · CLOUDKIT_SCHEMA · SECURITY · TEST_PLAN
```

- **FocusCore** imports only `Foundation`: never SwiftUI/UIKit/AppKit/FamilyControls/ManagedSettings/DeviceActivity/CloudKit/SwiftData. It must build for iOS 17, watchOS 10 and macOS (`swift test`).
- **MVVM:** views render immutable state and forward intents to `@MainActor @Observable` view models; no business logic in views. Domain rules (state machines, scheduling, streaks, CSV/URL parsing, merge rules) are pure `FocusCore` functions; infrastructure adapters (SwiftData, CloudKit, ManagedSettings, URLSession) implement `FocusCore` protocols.
- **Swift 6 strict concurrency:** coordinators are `actor`s; cross-isolation values are `Sendable`; `@unchecked Sendable` only for Apple types that lack annotations, each justified in code (today: `FamilyActivitySelection`).
- **Errors are explicit** (`FocusError` and per-domain error enums); no `try?` on authorization, persistence, enforcement, or sync paths.
- **No third-party dependencies** without a documented technical reason (none today).

---

## 7. Enforcement Architecture (Local Only)

**Named stores** (OS unions them, so ending one cannot remove another's shields):
- `focus.manual.poc` — the Milestone 1 PoC store (implemented). In M5 it is superseded by `focus.session.<sessionID-short>` for the active manual session (cleared during breaks only when no other store needs it).
- `focus.schedule.<scheduleID-short>` — one per enabled `FocusSchedule` (bounded far below the 50-store and 20-activity limits).

**Invariants**
1. **Persist-before-enforce:** save the intended `EnforcementSnapshot` before touching `ManagedSettingsStore` or `DeviceActivityCenter`; roll back and surface `.enforcementFailed` on error (implemented in `FocusBlockingCoordinator`).
2. **Idempotent** apply/clear; clearing an already-clear store is a no-op.
3. **Reconcile** persisted intent vs actual store/`authorizationStatus` on launch, foreground, authorization change, and extension wake: revoked → clear; empty selection → clear; missing shields → reapply; stale shields → clear (implemented for the single PoC store; extended to N stores in M5). Orphaned Focus stores are removed with `deleteStores(_:)`.
4. **Never remove a restriction still required elsewhere:** a store is cleared only when no active session/schedule maps to it.
5. **DeviceActivity is system-managed:** callbacks may be late, missed, or absent after reboot; expiry is always re-checked from persisted timestamps. ≤ ~20 concurrent registrations (guarded).
6. **Token budget:** warn as the selection nears 50 tokens per rule; prefer category tokens.
7. **CloudKit is never in the enforcement path;** airplane mode, iCloud sign-out, quota exhaustion, or sync failure cannot disable or delay blocking.

---

## 8. App Group IPC & Extension Memory Discipline

- Extensions and widgets read **small versioned JSON/plist files** from `group.dev.sadhana.focus`, written atomically with `completeFileProtectionUntilFirstUserAuthentication`:
  - `FocusState/enforcement-snapshot.json` (intent, counts, no tokens)
  - `FocusState/selection.plist` (opaque tokens; read only by the app and Screen Time extensions, **never widgets**)
  - `FocusState/selection-summary.json` (counts only)
  - later: `widget-display-snapshot.json` (status, end timestamp, daily progress, next schedule — no tokens)
- **Prohibited in extensions:** SwiftData `ModelContainer`, CloudKit, networking, long timers, heavy SwiftUI. Extensions assume they may be terminated at any time.
- **Widgets are display-only:** date-based timer presentation (`Text(date, style: .timer)`), no per-second refresh promises, explicit stale-state UI, never import ManagedSettings/DeviceActivity.
- The watchOS App Group is separate (`group.dev.sadhana.focus.watch`).

---

## 9. Data, Sync & Offline-First

- SwiftData is the local store for the 17 study entities ([DATA_MODEL.md](DATA_MODEL.md)). The app is fully usable offline; all writes commit locally first.
- **Sync decision (open, closes in M7; default shown):** explicit `CKSyncEngine` repository for the 17 entities with `ModelConfiguration(cloudKitDatabase: .none)`, because it gives truthful sync status, tombstones, and deterministic merge. SwiftData automatic CloudKit mirroring is acceptable only if it demonstrably meets the same tests. **Never both.** Details: [CLOUDKIT_SCHEMA.md](CLOUDKIT_SCHEMA.md).
- iPhone is the sole CloudKit endpoint. The Watch receives state via WatchConnectivity (`updateApplicationContext` latest state, `sendMessage` when reachable, `transferUserInfo` for queued commands) and has no CloudKit stack.
- Watch commands carry a version, a unique `commandID`, `issuedAt`/`expiresAt`; the iPhone validates, persists and enforces **before** acknowledging; the Watch shows "active" only after the acknowledgement.
- Device-local, never synced: `FamilyActivitySelection` tokens, authorization state, `ManagedSettingsStore` config, `DeviceActivity` registrations, enforcement snapshot, thumbnails, sync tokens.

---

## 10. Risk & Dependency Register

| ID | Risk / dependency | Sev. | Impact | Status | Mitigation / next action |
| :-: | :--- | :-: | :--- | :--- | :--- |
| R-01 | **Family Controls Distribution entitlement** needs Apple approval per App ID | Critical | Blocks TestFlight/App Store (M11) | **Open — 0 approvals** | File request early for app + 3 Screen Time extensions ([ENTITLEMENTS.md](ENTITLEMENTS.md) Phase B) |
| R-02 | No Focus Portal App IDs / profiles / capabilities exist | High | No signed device build with Family Controls, App Groups, iCloud | **Open** | Phase A Portal actions |
| R-03 | `<OWNER_IPHONE>` offline | High | M1 physical gate (auth, picker persistence, real blocking) unverified; M5 depends on it | **Blocked on hardware** | Reconnect; run TEST_PLAN §5 |
| R-04 | No physical Watch; no watchOS simulator runtime | High | M8–M9 (Watch, complications) untestable | Open | `xcodebuild -downloadPlatform watchOS`; pair a Watch |
| R-05 | Extension ~6 MB memory cap | High | Jetsam if extensions load SwiftData/CloudKit | Design-mitigated | JSON/plist snapshots only |
| R-06 | DeviceActivity: 20-activity cap, late/missed callbacks | Med | `excessiveActivities`; stale shields | Design-mitigated | Cap registrations; reconcile from timestamps |
| R-07 | ManagedSettings 50-store / 50-token limits | Med | Shield rule failure | Design-mitigated | Bounded stores; token-count warning |
| R-08 | **SwiftData vs explicit CKSyncEngine for 17 entities** (relationships, ordering, tombstones) | High | Silent duplication/loss or heavy mapping cost | **Decision open (M7)** | Apply CloudKit-safe schema rules from M2 so either path works; prototype with fake CloudKit before committing |
| R-09 | **YouTube oEmbed**: no duration; private/deleted/embed-restricted → 4xx; undocumented rate limiting; may change | Med | Missing metadata, throttling | Design-mitigated | Manual fallback, cache-first, backoff, no scraping, no API-key dependency; lectures never *require* metadata |
| R-10 | **CSV import edge cases** (encoding, quoting, duplicates, huge files, hostile URLs) | Med | Corrupt or duplicated sheets | Design-mitigated | Pure parser + fuzz/fixture tests; size limits; https-only URLs; idempotent `importKey` |
| R-11 | Misleading metrics (mixing planned/actual/lecture time) | Med | Untrustworthy dashboard | Design-mitigated | Separate fields/types; tests assert separation |
| R-12 | Note autosave data loss on kill / sync overwrite | Med | Lost writing | Design-mitigated | Per-block debounced writes, flush on `scenePhase` change, per-block merge |
| R-13 | iOS 27.2 simulator runtime absent (only 26.5) | Low | Simulator runs on 26.5 while building against 27.2 SDK | Accepted | Device on 27.2.1 is the source of truth |
| R-14 | WidgetKit refresh budgets | Low | Stale widgets | Design-mitigated | Timer-style dates, explicit staleness |
| R-15 | iCloud storage quota / account state | Med | Sync pauses | Design-mitigated | Truthful status; local-first |
| R-16 | Apple Developer Program cost; Apple may change Screen Time rules | Med | Cost / rejection | Open | Document honestly; re-review Apple requirements at M11 |
