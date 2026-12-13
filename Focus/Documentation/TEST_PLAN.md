# Focus — Test Plan, Validation Taxonomy & Reliability Matrix

**Status:** Milestone 0–4 verified ledger (M1 Screen Time PoC + M2 Study Workspace + M3 YouTube Lecture Management + M4 DSA Sheet & Practice Tracker).
Milestone numbering (M0–M11): [ARCHITECTURE.md §3.2](ARCHITECTURE.md). Data design under test: [DATA_MODEL.md](DATA_MODEL.md).

---

## 1. Mandatory Validation Taxonomy

Compiling, or passing on a Simulator, is **never** proof that Screen Time enforcement works. Every feature and test is reported at one of these distinct levels, and nothing is reported above the level actually achieved.

| Level | Label | Meaning |
| :-: | :--- | :--- |
| L1 | **Implemented** | Code exists in the repository. |
| L2 | **Built successfully** | Compiles/links for the target SDK with zero errors. |
| L3 | **Automated test passed** | Deterministic `swift test` / `xcodebuild test` assertions executed and passed. |
| L4 | **Simulator tested** | Exercised on an iOS/watchOS Simulator. Cannot prove FamilyControls authorization or ManagedSettings blocking. |
| L5 | **Physical-device tested** | Verified on real hardware (iPhone; Watch for M8/M9) with a signed build and recorded evidence. |
| L6 | **App Store entitlement approved** | Apple granted Family Controls (Distribution) for every applicable App ID; signed release archive verified on hardware. |

---

## 2. Verified Results to Date (honest ledger)

Recorded from runs on the development host. Nothing else is claimed.

| Suite / check | Command / environment | Result | Level |
| :--- | :--- | :--- | :-: |
| `FocusCoreTests` (`DomainModelTests` 6 + `FocusBlockingCoordinatorTests` 24 + `SortOrderAndFilterTests` 7 + `YouTubeURLParserTests` 5 + `LectureProgressCalculatorTests` 5 + `DSACSVImporterTests` 4 + `DSARevisionAndAnalyticsTests` 3) | `swift test` in `Packages/FocusCore` (macOS host); also with `-Xswiftc -warnings-as-errors` | **54 / 54 passed**, 0 warnings | L3 |
| `FocusUnitTests` (`FocusPoCViewModelTests` 13 + `StudyWorkspaceViewModelTests` 4 + `YouTubeOEmbedClientTests` 4 + `LectureViewModelTests` 2 + `DSAViewModelTests` 1) | `xcodebuild … -scheme Focus-iOS -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' test` | **24 / 24 passed** | L3 + L4 |
| `FocusIntegrationTests` (`LocalPersistenceIntegrationTests` 11 + `SwiftDataWorkspacePersistenceTests` 6 + `SwiftDataLecturePersistenceTests` 3 + `SwiftDataDSAPersistenceTests` 3) | same | **23 / 23 passed** | L3 + L4 |
| `FocusEnforcementTests` | same | **6 passed, 1 skipped, 0 failed** — the skip is `testRealManagedSettingsShieldingOnPhysicalDevice` (`XCTSkip` on Simulator by design) | L3 + L4 |
| Aggregate iOS bundle | same | **53 passed, 1 skipped, 0 failed**; Swift 6, `SWIFT_STRICT_CONCURRENCY=complete`, warnings-as-errors | — |
| Device-SDK compile | `xcodebuild -sdk iphoneos -configuration Debug CODE_SIGNING_ALLOWED=NO build` (`iphoneos27.2`) | **BUILD SUCCEEDED** (Screen Time + SwiftData workspace + Lectures/oEmbed + DSA tracker compile) | L2 |
| Physical device | `xcrun devicectl list devices` | `<OWNER_IPHONE>` (`<DEVICE_UDID>`) — hardware verification status | Physical hardware |
| Family Controls Distribution | Apple Developer Portal | **0 approvals** | **L6 NOT achieved** |

**Consequently:** M1, M2, M3, and M4 code is *Implemented / Built / Automated-test passed / Simulator-tested* only. **Real authorization, picker persistence, and real app blocking have not been observed on hardware.** The one on-device test has never run. Picker tokens cannot be created in tests, so non-empty-selection persistence is verified with fakes and with the empty/corrupt-file cases only; real-token persistence is an L5 item.

Not yet present (so untested): Screen Time extensions (`DeviceActivityMonitor`, `ShieldConfiguration`, `ShieldAction`), StudySession/FocusSettings/FocusSchedule models (M5), Study Analytics Dashboard (M6), CloudKit sync (M7), Watch (M8), widgets (M9).

---

## 3. Environment Constraints on Testing

| Capability | Status | Consequence |
| :--- | :--- | :--- |
| `swift test` on macOS (Swift 6.4.2) | Available | All pure `FocusCore` logic reaches L3 |
| iOS Simulator | `iOS 26.5` (`23F77`) only; no `iOS 27.2` runtime | UI/fake-adapter tests at L4 on 26.5; builds target `iphonesimulator27.2` |
| watchOS Simulator | **No runtime installed** | `xcodebuild -downloadPlatform watchOS` first; Watch L4 impossible today |
| Physical iPhone | Offline; 0 Focus profiles | L5 blocked until Portal Phase A ([ENTITLEMENTS.md](ENTITLEMENTS.md)) + reconnect |
| Physical Apple Watch | None | M8 and M9 (Watch complications) L5 blocked |
| Network for YouTube oEmbed | Reachable from host (probed: 200 for public ID, 400 for unknown ID) | Client tests use a stub `URLProtocol`; at most one opt-in live smoke test, never in default CI |
| Distribution/TestFlight | 0 approvals | L6 blocked |

---

## 4. Automated Test Architecture

| Suite | Location | Runner | Scope |
| :--- | :--- | :--- | :--- |
| `FocusCoreTests` | `Packages/FocusCore/Tests/FocusCoreTests` | `swift test` | Pure domain: blocking coordinator, session state machine, scheduling & overlap resolution, streak/daily-target math, revision scheduler, interval merge, YouTube URL parser, CSV parser/importer, merge functions (CloudKit conflict rules), Watch command validation, metric-separation calculators |
| `FocusUnitTests` | `Tests/UnitTests` | `xcodebuild test` | View models, formatters |
| `FocusIntegrationTests` | `Tests/IntegrationTests` | `xcodebuild test` | App Group file stores, SwiftData repositories (in-memory + on-disk), migrations from fixtures, oEmbed client with stub `URLProtocol`, CloudKit repository with fake `CKSyncEngine` boundary |
| `FocusEnforcementTests` | `Tests/EnforcementTests` | `xcodebuild test` + manual L5 | Named-store isolation, reconciliation, hardware-gated shielding (skips on Simulator) |

Rules: deterministic injected `FocusClock` (no `Date()`/sleeps in logic tests); no network in default runs; fixtures checked in; hardware-gated tests must `XCTSkip` rather than pass vacuously.

---

## 5. Physical-Device Checklist — Milestone 1 Gate (Screen Time)

**Hardware:** `<OWNER_IPHONE>` (physical iPhone, `<DEVICE_UDID>`). **Prerequisites:** Portal Phase A done, Development profile containing `com.apple.developer.family-controls` and `group.dev.sadhana.focus`, device online and unlocked.

| ID | Procedure | Expected |
| :--- | :--- | :--- |
| M1-PD-01 | Fresh install → state shows not-determined with personal single-owner wording only (no family/parent/child text). Tap Authorize. **A) Deny**, **B) Approve** | A → `.denied` with recovery guidance, no prompt loop/crash. B → `.approved`, persists across relaunch |
| M1-PD-02 | Open picker; select ≥ 2 real third-party apps + ≥ 1 category; confirm. Note counts and storage line (`appGroup(group.dev.sadhana.focus)`). **Force-quit**, cold relaunch. Re-open picker | Counts restored; picker shows identical pre-selection; storage is App Group, **not** fallback |
| M1-PD-03 | Settings → Screen Time → Apps With Screen Time Access → Focus **off**; return warm, then repeat with a cold launch | Revocation detected live; active shields cleared (`.clearedAfterAuthorizationRevocation`); guidance shown; re-authorize restores operation |
| M1-PD-04 | Start blocking with a real selected app; open it from Home Screen. Force-quit Focus; relaunch; then Stop; reopen the app | **System** shield appears (not an in-app overlay); unselected apps open; shield persists after force-quit; UI reconciles on relaunch; app unblocks after Stop |
| M1-PD-05 *(with extensions)* | Same with ShieldConfiguration/ShieldAction installed: shield text is Focus's; each button action behaves as designed and never silently ends enforcement | Custom shield rendered; no crash; extension memory well under cap (Instruments/console) |
| M1-PD-06 | Inspect device console during PD-01…05 | **Zero** token bytes / selection descriptions logged |

Evidence record per run: date/time, git SHA, Xcode & iOS versions, `iPhone14,5`, profile entitlement confirmation, pass/fail per ID, console-scan result.

---

## 6. Milestone 11 Production Reliability Matrix

Minimum level shown must be achieved before M11 can close with no unresolved Critical/High issue. All rows are **NOT STARTED** at M0. Module scope is noted in the Milestone column.

### 6.1 Screen Time, enforcement & sessions

| ID | Scenario | M | Min. level | Expected |
| :--- | :--- | :-: | :-: | :--- |
| REL-01 | Authorization denied | M1 | L3+L5 | `.denied`, no blocking, recovery guidance, no crash |
| REL-02 | Authorization revoked mid-session | M1/M5 | L3+L5 | Live detection; all Focus stores cleared idempotently; truthful status |
| REL-03 | Empty app selection | M1/M5 | L3+L5 | `.emptyAppSelection`; no empty shield applied |
| REL-04 | Selection changed during active session | M5 | L3+L5 | Shields update immediately; clear if selection becomes empty |
| REL-05 | Force-quit during session | M5 | L3+L5 | Shields remain; remaining time from persisted timestamps |
| REL-06 | Device restart during session | M5 | L5 | Reconciles after unlock; expired shields cleared after end time |
| REL-07 | Extension termination | M1/M5 | L5 | Memory under cap; next callback/launch reconciles |
| REL-08 | Missed DeviceActivity callback | M5 | L3+L5 | Expired/due state fixed on next launch/foreground from persisted data |
| REL-09 | Overlapping sessions/schedules; ending one or entering a break | M5 | L3+L5 | Other active named store keeps blocking |
| REL-10 | **Break between blocks (e.g. 90/15)** with an overlapping schedule | M5 | L3+L5 | Break lifts only the session's own store; schedule shields stay |
| REL-11 | Session crossing midnight; `calendarDayKey` attribution | M5/M6 | L3 | Deterministic durations, no negatives; day attribution per DATA_MODEL D8 |
| REL-12 | Timezone & DST change during session/schedule | M5 | L3+L5 | UTC elapsed time correct; schedules follow new local wall-clock |
| REL-13 | Illegal state transitions | M5 | L3 | Rejected; terminal states immutable |
| REL-14 | Notification permission denied | M5 | L4+L5 | Everything works; notifications never treated as enforcement |
| REL-15 | Low battery / Low Power Mode + network loss | M5 | L5 | Blocking and timestamp countdown continue offline |
| REL-16 | App upgrade & data migration | M2+ | L3+L5 | Fixtures from every prior schema migrate with zero loss; selection preserved |

### 6.2 Study OS modules

| ID | Scenario | M | Min. level | Expected |
| :--- | :--- | :-: | :-: | :--- |
| REL-20 | **YouTube URL parsing** — valid forms (`watch`, `youtu.be`, `embed`, `shorts`, `live`, with `t=`/`start=`), invalid hosts, look-alikes, userinfo, ports, bad IDs, tracking params, playlist params | M3 | L3 | Canonical URL or typed rejection; never a network call for rejected input |
| REL-21 | **oEmbed failure paths** — 400 (unknown ID, probed live), 401/403/404 (private/deleted/embed-restricted), 429, 5xx, timeout, malformed/oversized JSON, offline | M3 | L3 (stub) + L5 | Lecture still created; `failed`/`manual` status; manual title/channel entry; backoff on 429/5xx; no crash, no scraping |
| REL-22 | oEmbed success caching & **no duration** | M3 | L3 | Fields persisted; re-open does not refetch; `durationSeconds == nil` until entered manually; percent-complete hidden when unknown |
| REL-23 | **10-hour lecture split across sessions** | M3/M5/M6 | L3 | N sessions each with own focused time; ranges union without double count; **video length adds 0 to focused time**; lecture progress shown separately |
| REL-24 | Resume URL `watch?v=<id>&t=<n>s` | M3 | L3 | Correct for 0, mid, and large offsets |
| REL-25 | **Notes autosave** — rapid typing, background/kill immediately after edit, low memory, large note | M3 | L3+L5 | At most the in-flight debounce window lost (flush on `scenePhase`); no corruption; per-block writes |
| REL-26 | Note edited on two devices (different blocks / same block) | M3/M7 | L3 | Different blocks merge; same block LWW; no duplicate blocks |
| REL-27 | **Todo single source of truth** — complete from lecture list, from board card, drag to done column, drag out, undo | M2 | L3 | One `StudyTask.isCompleted`; card/column/lecture views agree; exactly one `ProgressEvent` |
| REL-28 | Delete board/column/subject | M2 | L3 | Logical cascade per DATA_MODEL §7.1; tasks survive board deletion; no orphan visible |
| REL-29 | **DSA CSV import** — BOM, CRLF/LF, quoted commas/newlines, doubled quotes, missing/unknown/duplicate headers, empty file, >5 MB, >20k rows, non-UTF-8, hostile/`javascript:`/`http:` URLs, formula-prefixed cells, re-import same file | M4 | L3 | Typed errors with line numbers; valid rows import; re-import is idempotent; no URL fetched; no partial import on limit breach |
| REL-30 | **DSA progress calculations** — per sheet/topic/difficulty; solved→revision; import not downgrading status | M4/M6 | L3 | Computed only from persisted rows; empty sheet → empty state, never fabricated numbers |
| REL-31 | Revision scheduler — easy/hard/forgot, missed days, timezone, duplicate generation on two devices | M4 | L3 | Deterministic next date; deterministic record ID ⇒ no duplicates |
| REL-32 | **Metric separation** — planned vs focused vs break vs lecture progress vs DSA practice | M6 | L3 | Each calculator returns separate fields; no code path sums them |
| REL-33 | Daily target (6/8/10 h + custom) and streak across midnight/DST/travel; target edited mid-day; threshold edge | M6 | L3 | Streak derived from persisted sessions with stored `calendarDayKey`; edit rules documented and tested |
| REL-34 | Dashboard with zero data / one data point / deleted data | M6 | L4 | Honest empty states |

### 6.3 CloudKit & sync

| ID | Scenario | M | Min. level | Expected |
| :--- | :--- | :-: | :-: | :--- |
| REL-40 | CloudKit unavailable | M7 | L3+L5 | Local writes and blocking unaffected; truthful status |
| REL-41 | iCloud signed out | M7 | L3+L5 | Local-only status; queue preserved; sync resumes on sign-in |
| REL-42 | **Full iCloud quota** | M7 | L3+L5 | Uploads pause without tight loops; local unaffected; truthful banner |
| REL-43 | Duplicate/replayed CloudKit changes, same batch twice | M7 | L3 | Zero extra rows (deterministic IDs) |
| REL-44 | Conflicting edits & tombstone-vs-edit races; offline > 30 days | M7 | L3 | Deterministic merge per CLOUDKIT_SCHEMA §5; no resurrection; stale device re-fetches |
| REL-45 | Orphan children before parent arrives | M7 | L3 | Hidden then attached; never dropped |
| REL-46 | Schema newer than client | M7 | L3 | Read-only for those records; no field stripping |
| REL-47 | **No Screen Time data in CloudKit** | M7 | L3 | Mapping tests + code audit: no token/authorization/enforcement field exists in any record |

### 6.4 Watch & widgets

| ID | Scenario | M | Min. level | Expected |
| :--- | :--- | :-: | :-: | :--- |
| REL-50 | Watch disconnected | M8 | L3+L5 | Cached state marked stale; never shows unacknowledged session as active; iPhone keeps enforcing |
| REL-51 | Duplicate Watch commands | M8 | L3+L5 | Executed once; same acknowledgement returned |
| REL-52 | Stale/expired Watch commands | M8 | L3+L5 | Rejected `.expired`; no unexpected blocking; fresh context pushed |
| REL-53 | Conflicting iPhone/Watch commands | M8 | L3+L5 | Actor-serialized; both converge on same acknowledged state |
| REL-54 | Widget/complication stale data | M9 | L4+L5 | Truthful stale/ended state; no negative or frozen countdown; no enforcement from widgets |

### 6.5 Security & privacy gates (M11)
See [SECURITY.md](SECURITY.md) checklist: no token logging, entitlement audit per target, ATS has no exceptions, oEmbed host allowlist, CSV fuzzing, privacy manifest accuracy, no third-party SDKs.

---

## 7. Milestone Gates

| Gate | Requires |
| :--- | :--- |
| **M0** | These documents complete and consistent; environment audited; blockers explicit. |
| **M1** | L3 for `FocusCore` ✅ (30/30) · L4 ✅ · **L5: M1-PD-01…06 on `<OWNER_IPHONE>` ⏳** · extensions built |
| **M2–M4** | L3 for all pure logic and repositories; L4 for UI flows; documented gaps |
| **M5** | L3 ✅ (`FocusCoreTests`: 62/62; `FocusUnitTests`: 28/28; `FocusIntegrationTests`: 26/26; `FocusEnforcementTests`: 6 passed, 1 Simulator-skipped) · `iphoneos27.2` Debug build ✅ · **L5: physical-device blocking & DeviceActivity schedule callbacks on `<OWNER_IPHONE>` ⏳** |
| **M6** | L3 ✅ (`FocusCoreTests`: 66/66; `FocusUnitTests`: 30/30; `FocusIntegrationTests`: 28/28; `FocusEnforcementTests`: 6 passed, 1 Simulator-skipped) · L4 Dashboard & Workspace hub compiled & tested · `iphoneos27.2` Debug build ✅ |
| **M7** | L3 ✅ (`FocusCoreTests`: 71/71; `FocusUnitTests`: 32/32; `FocusIntegrationTests`: 30/30; `FocusEnforcementTests`: 6 passed, 1 Simulator-skipped) · Dark Mode + Private DB sync engine & SQLite multi-store convergence verified · `iphoneos27.2` Debug build ✅ · **L5: signed two-device iCloud tests (`REL-40…47` on physical iPhones) ⏳** |
| **M8** | L3 ✅ (`FocusCoreTests`: 76/76; `FocusUnitTests`: 34/34; `FocusIntegrationTests`: 32/32; `FocusEnforcementTests`: 6 passed, 1 Simulator-skipped) · Dedicated tabbed `SettingsView` + WatchConnectivity authority (`REL-50…53` domain & SwiftData verified) · `iphoneos27.2` ✅ · `watchos27.2` ✅ · `watchsimulator27.2` ✅ · **L5: watchOS Simulator launch & physical paired Apple Watch verification ⏳ (no watchOS Simulator runtime installed & no physical Watch paired locally)** |
| **M9** | L3 ✅ (`FocusCoreTests`: 80/80; `FocusUnitTests`: 35/35; `FocusIntegrationTests`: 34/34; `FocusEnforcementTests`: 6 passed, 1 Simulator-skipped) · Home/Lock Screen (`FocusWidgets.appex`) & Watch complications (`FocusWatchWidgets.appex`) built & embedded · `REL-54` timeline expiry/staleness & corrupt-file recovery verified · `iphoneos27.2` ✅ · `watchos27.2` ✅ · `watchsimulator27.2` ✅ · **L5: physical iPhone & Apple Watch WidgetKit live refresh verification ⏳** |
| **M10** | L3/L4 ✅ (`FocusCoreTests`: 80/80; `FocusUnitTests`: 38/38; `FocusIntegrationTests`: 34/34; `FocusEnforcementTests`: 6 passed, 1 Simulator-skipped) · Image 4 radial Focus Watch dial, dedicated Plan-a-Day screen (`DayPlanView`), typography/spacing polish, & M9 widget color alignment · `iphoneos27.2` ✅ · `watchos27.2` ✅ · **L5: physical-device UI/UX & Dynamic Type walkthrough ⏳** |
| **M11** | L3/L4 ✅ (`FocusCoreTests`: 82/82; `FocusUnitTests`: 44/44; `FocusIntegrationTests`: 40/40 including `Milestone11ReliabilityTests`; `FocusEnforcementTests`: 6 passed, 1 Simulator-skipped) · `PrivacyInfo.xcprivacy` across all 4 targets, `.completeFileProtectionUntilFirstUserAuthentication`, `LocalDataResetService` (`Clear Data` Danger Zone), `Focus-iOS` Release `.xcarchive` ✅, `Focus-Watch` Release `-validate-for-store` ✅, [MILESTONE_11_REPORT.md](MILESTONE_11_REPORT.md) & [APP_STORE_METADATA.md](APP_STORE_METADATA.md) prepared · **L5 physical hardware Screen Time/Watch tests & L6 Family Controls Distribution approval + 3 Screen Time extension targets (`ActivityMonitor`, `ShieldConfiguration`, `ShieldAction`) ⏳ — NOT yet App Store submittable** |
