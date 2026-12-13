# Focus — Security, Privacy & Privilege Boundary Specification

**Status:** Milestone 0 (Security & Privacy Baseline; formally audited again in Milestone 11). Milestone numbering: [ARCHITECTURE.md §3.2](ARCHITECTURE.md).  
**Product Scope:** Single-owner personal iPhone + paired Apple Watch  
**Third-Party Dependencies:** None (Zero analytics, zero tracking SDKs, zero external servers, zero custom authentication)

---

## 1. Security & Privacy Principles

1. **Zero external backend or third-party SDKs:** Focus communicates exclusively with Apple platform frameworks (`FamilyControls`, `ManagedSettings`, `DeviceActivity`, `WatchConnectivity`, `WidgetKit`, `UserNotifications`, and `CloudKit` Private Database in M7). The **single documented network exception** is the user-initiated YouTube oEmbed metadata lookup and thumbnail download described in §8.
2. **Zero custom authentication:** No passwords, email addresses, OAuth tokens, or API keys are collected or stored. Identity is strictly the owner's local Apple Account on iOS.
3. **Zero analytics or behavioral tracking:** No telemetry, ad attribution, crash-reporting third-party SDKs, or behavioral profiling.
4. **Device-local enforcement authority:** All app-selection tokens and Screen Time enforcement configurations remain strictly on the owner's iPhone.
5. **Least privilege across targets:** Every target and extension receives only the minimum entitlements and App Group files required for its role.

---

## 2. Local-Only Screen Time Token Storage

Apple's `FamilyActivitySelection` contains opaque `ApplicationToken`, `ActivityCategoryToken`, and `WebDomainToken` values cryptographically bound to the local iOS device.

### Storage Rules
- **Allowed location:** Stored exclusively on the owner's iPhone inside the iOS App Group container (`group.dev.sadhana.focus`) using atomic writes (`Data.WritingOptions.atomic`) with iOS Data Protection (`completeFileProtectionUntilFirstUserAuthentication` so background `DeviceActivityMonitor` callbacks can read the selection after unlock while remaining encrypted at rest before first unlock).
- **Local fallback rule (development/misconfiguration only):** If the App Group container is unavailable during local non-entitled simulator testing, fallback storage is explicitly labeled `StorageLocation.localFallback(reason:)` so tests and diagnostics never silently masquerade as App Group persistence.
- **Strictly prohibited destinations:**
  - NEVER upload `FamilyActivitySelection` or any token bytes to CloudKit (`iCloud.dev.sadhana.focus`).
  - NEVER transmit `FamilyActivitySelection` or token bytes over `WatchConnectivity` to Apple Watch.
  - NEVER store token payloads inside `WidgetKit` timeline entries or `widget-display-snapshot.json`.
  - NEVER write token payloads into iCloud Key-Value Store (`NSUbiquitousKeyValueStore`) or standard unencrypted export files.
  - Exclude local selection/enforcement files from iCloud device backups (`isExcludedFromBackup = true`) if desired to prevent stale cross-device token restoration failures after hardware migration (re-selection on a new iPhone is required by Apple's token model anyway).

---

## 3. Zero Token & Sensitive Data Logging Policy

All logging MUST use Apple's unified logging (`os.Logger`) with strict redaction rules:

### Forbidden in Logs, Error Messages, Crash Reports & Analytics
- Raw `FamilyActivitySelection` descriptions, `String(describing: selection)`, or encoded `Data` blobs.
- Individual `ApplicationToken`, `ActivityCategoryToken`, or `WebDomainToken` objects or their hashes.
- Any attempt to infer or persist installed app bundle identifiers or user browsing/domain history.
- Raw `CKRecord` dumps containing personal schedule titles or custom user strings in unredacted public log levels.

### Permitted Diagnostic Logging
- Aggregate, non-identifying counts only (`applicationCount`, `categoryCount`, `webDomainCount`).
- State enum values (`AuthorizationState`, `FocusSessionState`, `EnforcementReconciliationAction`, `SyncStatus`).
- Sanitized `FocusError` cases, `OSStatus` / `CKError.Code` integers, and non-PII UUIDs (`sessionID`, `commandID`, `scheduleID`).
- Always rely on `os.Logger`'s default `.private` redaction for dynamic strings; only mark strictly non-sensitive enum cases or integer counts as `privacy: .public`.

---

## 4. Minimal App Group Exposure & Privilege Separation

Focus maintains two completely separate App Groups with minimal data surfaces:

### 4.1 iOS App Group (`group.dev.sadhana.focus`)
| File / Artifact | Writer(s) | Reader(s) | Contents | Sensitivity |
| :--- | :--- | :--- | :--- | :--- |
| `FocusState/selection.plist` | `Focus-iOS` | `Focus-iOS`, `Focus-ActivityMonitor` | Encoded `FamilyActivitySelection` (device-local opaque tokens) | **High** (device-local only; never read by Widgets) |
| `enforcement-snapshot.json` | `Focus-iOS`, `Focus-ActivityMonitor` | `Focus-iOS`, `Focus-ActivityMonitor`, `Focus-ShieldConfiguration`, `Focus-ShieldAction` | `schemaVersion`, `isBlockingEnabled`, `startedAt`, `plannedEndAt`, active schedule IDs, aggregate selection counts | **Medium** (no raw tokens) |
| `widget-display-snapshot.json` | `Focus-iOS` | `Focus-Widgets` | `schemaVersion`, status enum, `plannedEndAt`, daily focus minutes/goal, next schedule timestamp | **Low** (display-only; zero tokens, zero enforcement config) |

### 4.2 watchOS App Group (`group.dev.sadhana.focus.watch`)
| File / Artifact | Writer(s) | Reader(s) | Contents |
| :--- | :--- | :--- | :--- |
| `watch-state-snapshot.json` | `Focus-Watch` | `Focus-Watch`, `Focus-WatchWidgets` | Last iPhone-acknowledged focus status, `plannedEndAt`, daily progress, `acknowledgedAt` timestamp (for staleness indicator) |

### Extension Privilege Guardrails
- `Focus-Widgets` and `Focus-WatchWidgets` MUST NOT hold `com.apple.developer.family-controls` or CloudKit entitlements and MUST NOT import `ManagedSettings` or `DeviceActivity`.
- `Focus-ActivityMonitor`, `Focus-ShieldConfiguration`, and `Focus-ShieldAction` MUST NOT hold CloudKit entitlements and MUST NOT access the network or SwiftData.
- `Focus-ShieldAction` MUST NOT silently disable active enforcement unless explicitly allowed by a user-configured policy in the main app (and any shield action must update persisted `EnforcementSnapshot` deterministically).

---

## 5. CloudKit Private Database Security Boundary (M7)

- **Database isolation:** Uses `CKContainer(identifier: "iCloud.dev.sadhana.focus").privateCloudDatabase` exclusively. Neither the Public Database nor the Shared Database is ever used.
- **Transport & storage encryption:** Protected end-to-end by Apple's iCloud TLS transport and Apple-managed private database encryption scoped to the owner's Apple Account.
- **Data minimization:** Only non-device-specific focus preferences, schedule definitions (no tokens), completed session history, and daily progress are synced (see [CLOUDKIT_SCHEMA.md](CLOUDKIT_SCHEMA.md)).
- **No silent privilege escalation:** CloudKit records can never modify `FamilyControls` authorization or directly bypass local enforcement checks; synced schedules still require local authorization and local app selection on the iPhone before enforcement can run.

---

## 6. WatchConnectivity Command Validation Model (M8)

Because the iPhone is the sole enforcement authority and WatchConnectivity operates over an asynchronous, intermittently connected channel (Bluetooth / local Wi-Fi managed and encrypted by Apple's paired-device transport):

### Command Envelope Requirements
Every command sent from `Focus-Watch` to `Focus-iOS` (`sendMessage` when reachable, `transferUserInfo` for queued delivery) MUST include:
- `schemaVersion: Int` — Rejects incompatible payload versions cleanly.
- `commandID: UUID` — Unique per user tap; guarantees **idempotency and duplicate-command rejection**.
- `action: WatchCommandAction` — Explicit typed action (`.startFocus(durationSeconds:)`, `.stopFocus`, `.requestStateSync`).
- `issuedAt: Date` — UTC timestamp when the user tapped the Watch control.
- `expiresAt: Date` — Strict expiry window (e.g., 2 minutes for `.startFocus` / `.stopFocus`) so stale queued commands delivered hours after disconnection are **rejected rather than unexpectedly blocking apps**.

### iPhone Authority Validation Rules
Before executing any Watch command, `Focus-iOS` MUST validate all of the following in order:
1. **Schema check:** Verify `schemaVersion` is supported.
2. **Duplicate check:** Check `commandID` against a persisted ring buffer of recently processed command IDs. If already processed, return the original acknowledgement without re-executing.
3. **Freshness check:** Reject commands where `clock.now > command.expiresAt` with `.expired` and push fresh state via `updateApplicationContext`.
4. **Authorization & Selection check (for `.startFocus`):** Verify `AuthorizationCenter` is `.approved` and local `FamilyActivitySelection` is non-empty; otherwise return `.rejected(reason:)` explicitly.
5. **State-machine & conflict check:** Validate transition against current session state (e.g., reject `.startFocus` if a session is already active unless idempotently matching the same `commandID`; handle simultaneous iPhone/Watch conflicting commands deterministically via the coordinator actor).
6. **Persist-and-enforce before acknowledge:** For `.startFocus`, persist session + `EnforcementSnapshot` and apply `ManagedSettings` shields **before** returning `.acknowledged(state:)`. For `.stopFocus`, update persisted state and clear manual store (preserving any overlapping schedule stores) **before** acknowledging.
7. **Truthful Watch UI rule:** `Focus-Watch` MUST NEVER show a focus session as active until it receives explicit acknowledgement from `Focus-iOS`. When disconnected, the Watch displays its cached state clearly marked as potentially stale.

---

## 7. App Store Privacy Disclosures & Pre-Release Security Audit Checklist

### Expected App Privacy Nutrition Label (M11)
- **Data Used to Track You:** **None.**
- **Data Linked to You / Third-Party Collection:** Focus does **not** transmit any user data to developer-controlled servers or third parties. All synced personal focus data resides strictly in the owner's private iCloud database (Apple's App Store Connect guidance must be verified at submission time regarding whether private-only CloudKit data requires disclosure as "Data Not Collected").
- **Privacy Manifest (`PrivacyInfo.xcprivacy`):** Include a valid `PrivacyInfo.xcprivacy` declaring zero tracking (`NSPrivacyTracking = false`), zero collected data types (`NSPrivacyCollectedDataTypes = []`), and accurate Required Reason API declarations (e.g., `UserDefaults` `CA92.1` if used for App Group metadata or preferences).

### Milestone 11 Security Audit Checklist
- [ ] Static code audit confirms zero logging of `FamilyActivitySelection` or token types.
- [ ] Static code audit confirms zero CloudKit uploads of enforcement state or tokens.
- [ ] Entitlement audit confirms only the 4 Screen Time targets hold `com.apple.developer.family-controls`.
- [ ] Entitlement audit confirms only `Focus-iOS` holds `iCloud.dev.sadhana.focus`.
- [ ] Entitlement audit confirms `Focus-Widgets`, `Focus-Watch`, and `Focus-WatchWidgets` have zero Screen Time or iCloud entitlements.
- [ ] File protection attributes verified on `FocusState/selection.plist` inside `group.dev.sadhana.focus`.
- [ ] Zero third-party analytics, tracking, or networking SDKs in SwiftPM / Xcode project dependencies.
- [ ] `PrivacyInfo.xcprivacy` verified across main app and extensions.

- [ ] YouTube/oEmbed client audit: host allowlist enforced, no redirect to non-allowlisted hosts, no `NSAllowsArbitraryLoads`/`NSExceptionDomains` in any `Info.plist`, no WebView with scripts.
- [ ] CSV import fuzz/fixture suite passes (size, encoding, quoting, hostile URLs).
- [ ] Study content (notes, lectures, DSA data) verified to appear only in the iCloud **private** database and local store; none in logs, widgets (beyond display snapshot), or analytics.

---

## 8. Study OS Inputs: YouTube oEmbed, Pasted URLs & CSV Files

User-supplied strings (pasted URLs, CSV files, note text) are **untrusted input**. They are validated in pure `FocusCore` functions before any I/O, and never executed, rendered as HTML, or used to build arbitrary network requests.

### 8.1 YouTube metadata (Module B)
| Control | Requirement |
| :--- | :--- |
| **Strict host allowlist** | Parse with `URLComponents`; require scheme `https` and host **exactly** one of `youtube.com`, `www.youtube.com`, `m.youtube.com`, `youtu.be`. Reject userinfo (`user:pass@`), non-default ports, IP-literal hosts, look-alikes (`youtube.com.evil.example`, `youtube.example`), and punycode/IDN variants. |
| **Extract, then rebuild** | Extract only the 11-character video ID (`[A-Za-z0-9_-]{11}`) and a numeric start time. The outgoing request URL is **rebuilt from the ID** (`https://www.youtube.com/oembed?url=<percent-encoded https://www.youtube.com/watch?v=<id>>&format=json`); the user's original string is never forwarded. Fetch destination host is therefore always the constant `www.youtube.com` — **no SSRF / arbitrary-URL fetching** is possible. |
| **Thumbnails** | Accept `thumbnail_url` only if scheme `https` and host `i.ytimg.com` (or `*.ytimg.com`); otherwise discard the thumbnail. Downloaded through `URLSession` with a size cap (e.g. 2 MB) and image-type check; stored in the local cache only. |
| **Response handling** | `JSONDecoder` into a minimal struct (`title`, `author_name`, `author_url`, `thumbnail_url`); ignore `html`. **The `html` field is never rendered, never loaded into a `WKWebView`.** Strings are length-capped (title ≤ 300, channel ≤ 120) and control characters stripped. `author_url` is stored but opened only after re-validation against the allowlist. |
| **No scraping** | The app never fetches or parses YouTube HTML/JS and never calls undocumented endpoints. |
| **No embedded player / trackers** | No in-app YouTube iframe or `WKWebView`; playback/resume opens `https://www.youtube.com/watch?v=<id>&t=<n>s` through the system (`openURL`), keeping the owner's cookies/consent outside Focus. No third-party scripts anywhere. |
| **ATS** | Standard HTTPS only. **No ATS exceptions**; TLS validation is never overridden (no custom `URLSessionDelegate` trust bypass). |
| **Network hygiene** | User-initiated or explicit-retry only; ephemeral `URLSessionConfiguration` (no cookies, no shared credential storage, no cache of authenticated data); 10 s timeout; max response size cap (256 KB for JSON); exponential backoff on 429/5xx; serial queue. Sends no identifiers (no auth header, no device ID, minimal `User-Agent`). |
| **Privacy statement** | The only data sent to Google/YouTube is the video URL the owner typed, over HTTPS, in response to the owner's action. Disclose accurately in the App Privacy answers and privacy policy at submission. |

### 8.2 CSV import (Module C) & other file/URL input
- Read via the system document picker (`UIDocumentPicker`, `UTType.commaSeparatedText`); **security-scoped access** is opened for the minimum time and released; the file is copied into memory and never retained. Reject files > 5 MB or > 20,000 rows before parsing.
- Decode as UTF-8 (BOM stripped); on failure, report an error — never guess an encoding silently.
- Parser is a bounded state machine (no regex backtracking, no recursion); cell length capped (e.g. 2,000 characters); control characters stripped.
- **No formula/command semantics:** cell text is stored as plain text and is never evaluated. If data is ever **exported** to CSV, cells beginning with `=`, `+`, `-`, `@` are prefixed with `'` to prevent spreadsheet formula injection.
- Problem URLs: accepted only as `https` with a non-empty host and no userinfo; stored as text and **never fetched** by the app; opened only by explicit user tap through the system.
- Import is atomic per file-level validation (limits) and reports line-numbered errors per row; nothing is silently dropped or invented.
- Pasted lecture URLs, DSA URLs, and note text are treated as data; SwiftUI `Text`/`AttributedString(markdown:)` with link detection limited to `https`.

### 8.3 Notes and study content
- Stored in the local SwiftData store (iOS file protection `completeUntilFirstUserAuthentication` for the store files) and, in M7, in the owner's **private** iCloud database only.
- Never written to logs (`os.Logger` with `.private` for any dynamic content), never placed in widget snapshots beyond the minimal display fields, never sent to any third party.
- Deletion is real: tombstone → sync → compaction; "delete all my data" removes local store and (when signed in) CloudKit zone `FocusPersonalZone`.

### 8.4 Dependency & privacy-manifest implications
- Zero third-party packages (no SwiftSoup/Alamofire/analytics). HTTP is `URLSession`; JSON is `Codable`; CSV is in-house.
- `PrivacyInfo.xcprivacy` must declare accurate Required Reason APIs actually used (file timestamp, `UserDefaults`, disk space, if any) for the app **and** each extension target.
