# Focus — CloudKit Private Database Schema & Synchronization Design

**Status:** Design only (implementation lands in the CloudKit milestone, **M7** in [ARCHITECTURE.md §3.2](ARCHITECTURE.md)). Nothing here is implemented or has been run against CloudKit; no iCloud-capable provisioning profile exists yet ([ENTITLEMENTS.md](ENTITLEMENTS.md)).
**Container:** `iCloud.dev.sadhana.focus` · **Database:** private only (`privateCloudDatabase`) · **Zone:** `FocusPersonalZone` (custom zone, enables atomic batches and change-token fetches).
**Sync endpoint:** `Focus-iOS` only. Extensions, widgets and the Watch never import CloudKit.
**Source of truth for field definitions:** [DATA_MODEL.md](DATA_MODEL.md) §2 and §4. This document defines only the CloudKit mapping and merge behavior.

---

## 1. Principles

1. **No custom authentication.** The owner's Apple Account is the only identity. No public or shared database.
2. **CloudKit is never in the enforcement path.** Local commits happen first; blocking, schedules and sessions are unaffected by offline, signed-out, over-quota, or failing CloudKit.
3. **Local-first, one sync engine.** Exactly one mechanism is active. Default decision: explicit `CKSyncEngine` (iOS 17+) with SwiftData configured `cloudKitDatabase: .none`. SwiftData automatic mirroring is allowed only if it passes the same tests (truthful status, tombstones, deterministic merge, no duplicates); **never both**.
4. **Truthful status.** The UI shows real sync state, never a decorative "synced".
5. **Additive schema only** once deployed to Production.

---

## 2. Synced vs. Local-Only

### 2.1 Synced (17 record types)
`Subject`, `StudyBoard`, `BoardColumn`, `StudyItem`, `StudyTask`, `Lecture`, `LectureProgress`, `Note`, `NoteBlock`, `DSASheet`, `DSATopic`, `DSAProblem`, `RevisionRecord`, `StudySession`, `FocusSettings`, `FocusSchedule`, `ProgressEvent`.

The logical entity `Task` is the record type **`StudyTask`** (avoids shadowing `Swift.Task`; see DATA_MODEL.md D9).

### 2.2 Strictly local-only — **never uploaded, never put in any record, field, asset, or key-value store**

| Data | Why |
| :--- | :--- |
| `FamilyActivitySelection` and all `ApplicationToken` / `ActivityCategoryToken` / `WebDomainToken` bytes | Opaque, device-bound; sensitive enforcement configuration |
| Family Controls authorization state | Per-device OS state |
| `ManagedSettingsStore` configuration, named-store registry, active shields | Per-device enforcement |
| `DeviceActivity` registrations, activity names, monitor-extension state | Per-device, OS-managed |
| `EnforcementSnapshot`, reconciliation info, device recovery metadata, `StorageLocation` | Per-device |
| Selection summary files (`selection-summary.json`) | Derived from tokens; stays beside them |
| Thumbnail image bytes (cached from `i.ytimg.com`) | Re-downloadable; avoid bloating the owner's iCloud quota. Only the `thumbnailURL` string syncs. |
| oEmbed HTTP responses (raw) | Only the extracted text fields sync (on `Lecture`) |
| CloudKit change tokens, pending-queue state, tombstone-compaction bookkeeping | Per-device sync state |
| WatchConnectivity queues, command-ID ring buffer | Per-device transport state |
| `originDeviceID` source value (install UUID) | Stored locally; only the *value* is written into records as the merge tie-breaker (a random UUID, not a hardware ID) |

> A synced `FocusSchedule`/`StudySession` carries only the booleans `enforceBlocking` / `blockingRequested`. On a device with no local selection or authorization, that schedule is shown as "needs app selection on this iPhone" and enforces nothing.

---

## 3. Mapping Rules (SwiftData ⇄ CKRecord)

| SwiftData / domain | CloudKit field type | Rule |
| :--- | :--- | :--- |
| `UUID` `id` | `recordName` string `"<RecordType>_<uuid>"` | Deterministic; duplicate deliveries upsert the same record |
| `String`, raw-enum `String` | `String` | Unknown raw values are preserved on write-back |
| `Int` | `Int(64)` | |
| `Bool` | `Int(64)` 0/1 | |
| `Double` (`sortOrder`) | `Double` | |
| `Date` | `Date/Time` | UTC |
| `Data` payloads (`intervalsData`, `watchedRangesData`, `revisionIntervalsData`) | `Bytes` (≤ 64 KB each; larger is rejected at the domain layer) | JSON with its own `version` key |
| Optional relationship `foo: Foo?` | `String` field `fooID` (UUID string, **no `CKReference`**) | Avoids server-side cascade surprises; orphans are tolerated (below) |
| to-many relationship | none (derived from children's `…ID`) | |
| `CKAsset` | **not used** | |

**Envelope on every record** (DATA_MODEL.md §2): `schemaVersion` (Int64), `createdAt`, `updatedAt`, `isDeleted` (Int64), `deletedAt` (Date, optional), `originDeviceID` (String).

**Parent-first ordering and orphans.** Pushes are batched in dependency order (Subject → Board/Lecture/DSASheet → Column/Topic → Item/Problem/Task → …). On receive, a record whose parent has not arrived is stored with its `…ID` and **kept hidden** (not dropped); it attaches when the parent arrives. A parent tombstone arriving later hides its children through the logical-cascade rule (DATA_MODEL.md §7.1) — children also receive their own tombstones from the deleting device.

### 3.1 Per-record-type summary

| Record type | Deterministic `recordName` key | Parent fields | Notes |
| :--- | :--- | :--- | :--- |
| `Subject` | random UUID | — | |
| `StudyBoard` | random UUID | `subjectID` | |
| `BoardColumn` | random UUID | `boardID` | `isDoneColumn` uniqueness repaired on merge |
| `StudyItem` | random UUID | `boardID`, `columnID`, `taskID` | no completion state |
| `StudyTask` | random UUID | `subjectID`, `lectureID`, `cardID`, `parentID` | sole completion state |
| `Lecture` | random UUID | `subjectID` | `thumbnailURL` string only; no image |
| `LectureProgress` | UUIDv5(`lectureID`, "progress") | `lectureID` | one per lecture ⇒ concurrent creates converge |
| `Note` | random UUID | `subjectID`, `lectureID` | |
| `NoteBlock` | random UUID | `noteID` | per-block merge |
| `DSASheet` | random UUID | `subjectID` | |
| `DSATopic` | UUIDv5(`sheetID`, normalized name) | `sheetID` | dedupes concurrent imports |
| `DSAProblem` | UUIDv5(`sheetID`, `importKey`) for imported rows; random for manual | `sheetID`, `topicID` | |
| `RevisionRecord` | UUIDv5(`problemID`, `sequenceNumber`) | `problemID` | |
| `StudySession` | random UUID | `subjectID`, `lectureID`, `dsaProblemID`, `taskID`, `scheduleID` | uploaded **only when terminal** |
| `FocusSettings` | UUIDv5("FocusSettings.singleton") | — | singleton |
| `FocusSchedule` | random UUID | `subjectID` | |
| `ProgressEvent` | UUIDv5(kind, `sourceEntityID`, discriminator) | `subjectID` | append-only |

Field lists: DATA_MODEL.md §4 (each stored property maps one-to-one by the rules above).

---

## 4. SwiftData Compatibility Constraints (applied from the first model, M2)

1. **No `@Attribute(.unique)`** anywhere; uniqueness comes from deterministic IDs + repository upserts.
2. **Every non-optional stored property has a default value.**
3. **Relationships are optional with explicit inverses**; no `.deny` delete rule (all rules are `.nullify`; logical cascade is done by the deletion service, DATA_MODEL.md §7.1).
4. No reliance on collection ordering (`sortOrder` + `id`).
5. No stored `[String]` / array-of-struct properties (use `Data` JSON or a joined `String`).
6. Additive-only evolution after Production deployment; no renames or type changes.

---

## 5. Deterministic Conflict Resolution

Resolution is a **pure function in `FocusCore`** `merge(local, remote) -> merged`, unit-tested without CloudKit. Applied on `CKError.serverRecordChanged` and on every fetched change.

1. **Tombstones win over edits** when `tombstone.updatedAt >= edit.updatedAt`; a later edit than a tombstone (user intentionally recreated/restored) wins and clears `isDeleted`.
2. **Default (settings, schedules, subjects, boards, columns, items, tasks, lectures, notes, topics, problems):** last-writer-wins on `updatedAt` (UTC); ties broken by lexicographic `originDeviceID`, then `recordName`. **LWW is applied per record**, so keep records small and independent (e.g. `NoteBlock`, not one giant note body).
3. **Field-aware merges (override the default):**
   - `LectureProgress`: `watchedRangesData` = **union** of ranges; `lastPositionSeconds`/`lastWatchedAt` from the later `lastWatchedAt`; `isMarkedComplete` from the later `updatedAt`.
   - `DSAProblem`: `attemptCount` = `max`; `statusRaw`/`solvedAt` from the later `updatedAt`; `solved` is not downgraded by an older `notStarted`.
   - `StudyTask`: `isCompleted`/`completedAt` follow `updatedAt`; moves between columns resolve through `StudyItem` LWW and the single `CompleteTask` rule, then are re-reconciled so card column and task completion agree.
   - `BoardColumn`: if two columns on one board claim `isDoneColumn`, the earliest `createdAt` keeps it.
   - `StudySession`, `ProgressEvent`, `RevisionRecord` (completed): **immutable once terminal/completed**; the same deterministic ID with different content keeps the one with the earlier `endedAt`/`completedAt`, tie → `originDeviceID`. A conflicting *pending* revision resolves by LWW.
   - `FocusSettings` singleton: LWW; if multiple singleton rows ever exist, earliest `createdAt` then lowest `originDeviceID` survives.
4. **Deduplication:** identical `recordName` ⇒ idempotent upsert. Double delivery of the same batch must produce zero extra rows (test REL-15 in [TEST_PLAN.md](TEST_PLAN.md)).
5. **Derived data is never merged, only recomputed:** daily totals, streaks, `focusedSeconds`/`breakSeconds` caches, `LectureProgress.watchedSeconds`, `Note.previewText`.
6. **Tombstones:** soft-delete (`isDeleted`, `deletedAt`) is uploaded before any hard delete. Retention **≥ 30 days** and only after the tombstone has been confirmed uploaded; compaction hard-deletes leaves first. A device offline longer than the retention window triggers a **full re-fetch + merge** (never a blind upload of its stale state).

---

## 6. Session Upload Policy

In-flight session states (`starting`, `active`, `onBreak`) are **local only** — the other devices cannot enforce them, and uploading partial state invites conflicts. A `StudySession` is uploaded once, on reaching `completed`, `cancelled`, `interrupted`, or `failed`. The Watch reads live state from the iPhone through WatchConnectivity, not CloudKit.

---

## 7. Schema Versioning

- Each record has `schemaVersion` (starts at `1`). Clients decode forward-tolerantly: unknown fields ignored but **preserved** (system-fields archive retained) when saving, so an older client never strips newer fields.
- New fields are added to the **Development** schema, then explicitly **deployed to Production** in the CloudKit Dashboard before any TestFlight/App Store build uses them.
- A client receiving `schemaVersion` greater than it supports treats that record as read-only (displays known fields, does not push edits to it) and prompts the owner to update the app.

---

## 8. Error Handling & Truthful Status

| Condition | Behavior | Impact on blocking |
| :--- | :--- | :--- |
| `.notAuthenticated` / no iCloud account | Pause sync; queue local changes; status "iCloud signed out — local only" | None |
| `.restricted`, `couldNotDetermine` | Pause; show unavailable | None |
| `.quotaExceeded` | Pause uploads without retry loops; keep queue; status "iCloud storage full" | None |
| `.networkUnavailable`, `.networkFailure` | Keep queue; automatic retry on connectivity | None |
| `.serviceUnavailable`, `.requestRateLimited`, `.zoneBusy` | Honor `retryAfterSeconds`; exponential backoff + jitter | None |
| `.zoneNotFound`, `.userDeletedZone` | Recreate `FocusPersonalZone`; clear change token; re-enqueue all non-deleted local records | None |
| `.changeTokenExpired` | Drop token; full zone fetch + deterministic merge | None |
| `.partialFailure` | Handle per record (conflict → §5; others retried independently) | None |
| `schemaVersion` newer than supported | Read-only for that record; update prompt | None |

`SyncStatus` shown in Settings: `.idle(lastSyncedAt)`, `.syncing`, `.offline(pendingCount)`, `.accountUnavailable(reason)`, `.quotaExceeded`, `.failed(message, lastSyncedAt)`.

---

## 9. Verification Required Before Claiming Sync Works

No claim of working sync is allowed below these levels (TEST_PLAN.md taxonomy):
- Merge function and mapping: **Automated test passed** (pure `FocusCore`, fake CloudKit).
- Two-device convergence, quota, signed-out behavior: **Physical-device tested** with an iCloud-enabled signed build.
- Production schema deployed and TestFlight verified: needed for M11.
