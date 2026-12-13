# Focus — Local-First Data Model (SwiftData, CloudKit-Compatible)

**Status:** Milestone 0 design document. **No model code exists yet**; the only persisted state in the repository today is the Milestone 1 Screen Time PoC (JSON/plist files in the App Group, see §9).
**Owner scope:** one owner, one iPhone (authority), one paired Apple Watch (display/command only).
**Related:** [ARCHITECTURE.md](ARCHITECTURE.md) · [CLOUDKIT_SCHEMA.md](CLOUDKIT_SCHEMA.md) · [SECURITY.md](SECURITY.md) · [TEST_PLAN.md](TEST_PLAN.md)

---

## 1. Design Rules (apply to every `@Model`)

| # | Rule | Reason |
| :-: | :--- | :--- |
| D1 | Identity is a stable `id: UUID` (default `UUID()`), **never** `@Attribute(.unique)`. Deduplication is done by deterministic IDs and repository upserts. | CloudKit cannot enforce uniqueness across devices. |
| D2 | **Every non-optional stored property has a default value**, or is optional. | Required by SwiftData+CloudKit; also required for additive migration. |
| D3 | **All relationships are optional** (`T?` / `[T]?`) and declare an **explicit inverse**. | CloudKit compatibility. |
| D4 | Enumerations are stored as `String` raw values (`modeRaw`, `statusRaw`) with a typed computed accessor that falls back to a safe default on unknown raw values. Structured payloads (intervals, ranges) are stored as `Data` (JSON). No arrays of primitives/structs as stored properties. | Forward compatibility; unknown future cases never crash older builds. |
| D5 | Every entity carries the **common envelope**: `id`, `createdAt`, `updatedAt`, `schemaVersion`, `isDeleted`, `deletedAt`, `originDeviceID`. | Sync, conflict resolution, tombstones (see §2). |
| D6 | **Soft delete only** on user-visible entities: set `isDeleted = true`, `deletedAt`, bump `updatedAt`. Hard deletion happens only in tombstone compaction (≥ 30 days, after successful sync) via the repository. All queries filter `isDeleted == false`. | Prevents resurrection of deleted data by an offline device. |
| D7 | Ordering uses an explicit `sortOrder: Double` (fractional indexing: midpoint insert) with `id` as tie-breaker. Never rely on collection order. | Deterministic ordering after merge. |
| D8 | Timestamps are absolute UTC `Date`s. Calendar-day attribution uses a stored `calendarDayKey: String` (`yyyy-MM-dd`, device calendar at event time). Durations are `Int` seconds. | Stable across timezone/DST changes and travel. |
| D9 | Swift type for the logical entity `Task` is **`StudyTask`** (the SwiftData entity name and CloudKit record type are `StudyTask`). | Avoids shadowing `Swift.Task` from Swift Concurrency. |
| D10 | `@Model` types live in a dedicated Apple-only module and are used by the iOS app only. **Extensions (DeviceActivityMonitor, ShieldConfiguration, ShieldAction) and Widgets never instantiate a `ModelContainer`** (~6 MB extension memory cap). They read small JSON snapshots from the App Group. | See ARCHITECTURE.md §8. |
| D11 | Pure value-type domain logic (state machines, streak math, revision scheduling, CSV parsing, YouTube URL parsing, interval merging) lives in `FocusCore` (Foundation-only, `swift test` on macOS). `@Model` classes are thin persistence shells mapped to/from `FocusCore` value types by repositories. | Deterministic testing; business logic out of views and out of persistence. |
| D12 | Schema is versioned with `VersionedSchema` + `SchemaMigrationPlan`; changes are **additive** (new optional/defaulted properties). Renames/type changes are forbidden after the first CloudKit Production deployment. | CloudKit Production schema is additive-only. |

> **Naming note:** Foreign keys below are written as relationship names. In the CloudKit mapping each relationship becomes a `<name>ID` UUID-string field (see CLOUDKIT_SCHEMA.md §4); no `CKReference` cascade semantics are relied upon.

---

## 2. Common Envelope (all 17 entities)

| Property | Type | Default | Notes |
| :--- | :--- | :--- | :--- |
| `id` | `UUID` | `UUID()` | Stable identifier. Some entities use a **deterministic UUIDv5** (called out below) so two devices creating "the same" logical row converge. |
| `createdAt` | `Date` | `Date()` | UTC. Never modified after creation. |
| `updatedAt` | `Date` | `Date()` | UTC. Bumped on **every** user-visible mutation; authoritative for last-writer-wins. |
| `schemaVersion` | `Int` | `1` | Row schema revision; see §10. |
| `isDeleted` | `Bool` | `false` | Tombstone flag. |
| `deletedAt` | `Date?` | `nil` | Set when tombstoned; drives compaction. |
| `originDeviceID` | `String` | `""` | Random per-install UUID string (not a hardware identifier, not PII); stored locally, used only as a deterministic conflict tie-breaker. |

---

## 3. Entity Relationship Overview

```mermaid
erDiagram
    Subject ||--o{ StudyBoard : owns
    Subject ||--o{ Lecture : owns
    Subject ||--o{ Note : owns
    Subject ||--o{ StudyTask : "classifies (nullify)"
    Subject ||--o{ DSASheet : "classifies (nullify)"
    StudyBoard ||--o{ BoardColumn : owns
    StudyBoard ||--o{ StudyItem : owns
    BoardColumn ||--o{ StudyItem : "places (nullify)"
    StudyItem |o--o| StudyTask : "card for (1:1)"
    StudyTask }o--o| Lecture : "about (nullify)"
    StudyTask }o--o| StudyTask : "subtask of"
    Lecture ||--o| LectureProgress : owns
    Lecture ||--o{ Note : "linked (nullify)"
    Note ||--o{ NoteBlock : owns
    DSASheet ||--o{ DSATopic : owns
    DSASheet ||--o{ DSAProblem : owns
    DSATopic ||--o{ DSAProblem : "groups (nullify)"
    DSAProblem ||--o{ RevisionRecord : owns
    StudySession }o--o| Subject : "for (nullify)"
    StudySession }o--o| Lecture : "for (nullify)"
    StudySession }o--o| DSAProblem : "for (nullify)"
    StudySession }o--o| StudyTask : "for (nullify)"
    StudySession }o--o| FocusSchedule : "started by (nullify)"
    FocusSchedule }o--o| Subject : "for (nullify)"
    ProgressEvent }o--o| Subject : "for (nullify)"
```

`FocusSettings` is a singleton with no relationships.

---

## 4. Entity Definitions

Properties listed **in addition to** the common envelope (§2). "Raw" enums are `String` (D4).

### 4.1 Subject
A course, exam, or topic area. Root of the study workspace.

| Property | Type | Default | Notes |
| :--- | :--- | :--- | :--- |
| `name` | `String` | `""` | Required non-empty at the use-case layer. |
| `colorToken` | `String` | `"gray"` | Semantic color name, not an RGB blob. |
| `symbolName` | `String` | `"book"` | SF Symbol name. |
| `sortOrder` | `Double` | `0` | |
| `isArchived` | `Bool` | `false` | Archive ≠ delete. |
| **rel** `boards` | `[StudyBoard]?` | `nil` | inverse `StudyBoard.subject` · **logical cascade** |
| **rel** `lectures` | `[Lecture]?` | `nil` | inverse `Lecture.subject` · **logical cascade** |
| **rel** `notes` | `[Note]?` | `nil` | inverse `Note.subject` · **logical cascade** |
| **rel** `tasks` | `[StudyTask]?` | `nil` | inverse `StudyTask.subject` · nullify |
| **rel** `dsaSheets` | `[DSASheet]?` | `nil` | inverse `DSASheet.subject` · nullify |
| **rel** `sessions` | `[StudySession]?` | `nil` | inverse `StudySession.subject` · nullify (history preserved) |
| **rel** `schedules` | `[FocusSchedule]?` | `nil` | inverse `FocusSchedule.subject` · nullify |
| **rel** `progressEvents` | `[ProgressEvent]?` | `nil` | inverse `ProgressEvent.subject` · nullify |

### 4.2 StudyBoard
A Kanban board (also rendered as a List view over the same data — one data model, two presentations).

| Property | Type | Default | Notes |
| :--- | :--- | :--- | :--- |
| `title` | `String` | `""` | |
| `defaultViewRaw` | `String` | `"kanban"` | `kanban` \| `list` |
| `sortOrder` | `Double` | `0` | |
| `isArchived` | `Bool` | `false` | |
| **rel** `subject` | `Subject?` | `nil` | |
| **rel** `columns` | `[BoardColumn]?` | `nil` | inverse `BoardColumn.board` · **cascade** |
| **rel** `items` | `[StudyItem]?` | `nil` | inverse `StudyItem.board` · **cascade** |

### 4.3 BoardColumn

| Property | Type | Default | Notes |
| :--- | :--- | :--- | :--- |
| `title` | `String` | `""` | |
| `kindRaw` | `String` | `"custom"` | `todo` \| `inProgress` \| `done` \| `custom` |
| `isDoneColumn` | `Bool` | `false` | Moving a card here completes its task (§5). At most one per board (use-case invariant, repaired deterministically on merge by earliest `createdAt`). |
| `sortOrder` | `Double` | `0` | |
| **rel** `board` | `StudyBoard?` | `nil` | |
| **rel** `items` | `[StudyItem]?` | `nil` | inverse `StudyItem.column` · nullify; the repository **re-homes** cards to a neighbouring column before tombstoning a column |

### 4.4 StudyItem
A **card** on a board. It carries presentation and placement only; **it holds no completion state** (see §5).

| Property | Type | Default | Notes |
| :--- | :--- | :--- | :--- |
| `title` | `String` | `""` | |
| `details` | `String` | `""` | Plain text / short markdown. Long-form writing belongs in `Note`. |
| `kindRaw` | `String` | `"general"` | `general` \| `lecture` \| `dsa` \| `revision` |
| `priorityRaw` | `String` | `"none"` | `none` \| `low` \| `medium` \| `high` |
| `sortOrder` | `Double` | `0` | Order within its column. |
| **rel** `board` | `StudyBoard?` | `nil` | |
| **rel** `column` | `BoardColumn?` | `nil` | `nil` = "Inbox" of the board. |
| **rel** `task` | `StudyTask?` | `nil` | inverse `StudyTask.card` · **1:1**, nullify. The task is canonical. |

### 4.5 StudyTask  (logical name: Task)
The **single source of truth** for to-do state (title, completion, due date, planned effort).

| Property | Type | Default | Notes |
| :--- | :--- | :--- | :--- |
| `title` | `String` | `""` | |
| `isCompleted` | `Bool` | `false` | **Only** place completion is stored. |
| `completedAt` | `Date?` | `nil` | |
| `dueDate` | `Date?` | `nil` | |
| `plannedMinutes` | `Int` | `0` | **Planned** effort only. Never summed with actual time. |
| `priorityRaw` | `String` | `"none"` | |
| `sortOrder` | `Double` | `0` | |
| **rel** `subject` | `Subject?` | `nil` | |
| **rel** `lecture` | `Lecture?` | `nil` | inverse `Lecture.tasks` · "this task is about that lecture" |
| **rel** `card` | `StudyItem?` | `nil` | inverse `StudyItem.task` · optional board placement |
| **rel** `parent` | `StudyTask?` | `nil` | subtask hierarchy, **one level only** (enforced in use case) |
| **rel** `subtasks` | `[StudyTask]?` | `nil` | inverse `parent` · **cascade** |
| **rel** `sessions` | `[StudySession]?` | `nil` | inverse `StudySession.task` · nullify |

### 4.6 Lecture
A YouTube lecture (or any single video) tracked inside a subject.

| Property | Type | Default | Notes |
| :--- | :--- | :--- | :--- |
| `canonicalURL` | `String` | `""` | Always `https://www.youtube.com/watch?v=<videoID>` after parsing. |
| `videoID` | `String` | `""` | 11-char `[A-Za-z0-9_-]`; dedupe key per subject. |
| `title` | `String` | `""` | From oEmbed `title` or **manual entry**. |
| `channelName` | `String` | `""` | oEmbed `author_name` or manual. |
| `channelURL` | `String` | `""` | oEmbed `author_url` or manual. |
| `thumbnailURL` | `String` | `""` | oEmbed `thumbnail_url` string. **Image bytes are cached on-device only, never synced.** |
| `durationSeconds` | `Int?` | `nil` | **Manual only.** oEmbed does not provide duration; the app never scrapes it. `nil` ⇒ percent-complete is not shown. |
| `metadataStatusRaw` | `String` | `"pending"` | `pending` \| `fetched` \| `manual` \| `failed` |
| `metadataFetchedAt` | `Date?` | `nil` | |
| `sortOrder` | `Double` | `0` | Order inside a series/playlist-like grouping. |
| `seriesTitle` | `String` | `""` | Optional user label grouping lectures. |
| **rel** `subject` | `Subject?` | `nil` | |
| **rel** `progress` | `LectureProgress?` | `nil` | inverse `LectureProgress.lecture` · **cascade** |
| **rel** `tasks` | `[StudyTask]?` | `nil` | nullify |
| **rel** `notes` | `[Note]?` | `nil` | inverse `Note.lecture` · nullify |
| **rel** `sessions` | `[StudySession]?` | `nil` | inverse `StudySession.lecture` · nullify |

### 4.7 LectureProgress
**Manual** watch progress. It is never inferred from the YouTube player and never counted as focused study time.

| Property | Type | Default | Notes |
| :--- | :--- | :--- | :--- |
| `lastPositionSeconds` | `Int` | `0` | Resume point; resume URL = `watch?v=<id>&t=<lastPositionSeconds>s`. |
| `watchedRangesData` | `Data` | `Data()` | JSON array of merged, non-overlapping `[startSeconds, endSeconds]` ranges the owner marked as watched. |
| `watchedSeconds` | `Int` | `0` | Denormalized sum of ranges (recomputed from ranges on every write). |
| `isMarkedComplete` | `Bool` | `false` | Manual. |
| `lastWatchedAt` | `Date?` | `nil` | |
| **rel** `lecture` | `Lecture?` | `nil` | |

Merge rule on conflict: `watchedRangesData` = **set union** of both sides' ranges; `lastPositionSeconds` / `lastWatchedAt` = side with later `lastWatchedAt`; `isMarkedComplete` = later `updatedAt`.

### 4.8 Note

| Property | Type | Default | Notes |
| :--- | :--- | :--- | :--- |
| `title` | `String` | `""` | |
| `isPinned` | `Bool` | `false` | |
| `previewText` | `String` | `""` | Denormalized first ~140 chars for list rows. |
| **rel** `subject` | `Subject?` | `nil` | |
| **rel** `lecture` | `Lecture?` | `nil` | Optional link; a note may exist without a lecture. |
| **rel** `blocks` | `[NoteBlock]?` | `nil` | inverse `NoteBlock.note` · **cascade** |

### 4.9 NoteBlock
Notes are an ordered list of blocks so that **autosave and sync operate per block** (two devices editing different blocks merge without loss).

| Property | Type | Default | Notes |
| :--- | :--- | :--- | :--- |
| `kindRaw` | `String` | `"paragraph"` | `paragraph` \| `heading` \| `bullet` \| `checklist` \| `code` |
| `text` | `String` | `""` | |
| `isChecked` | `Bool` | `false` | Used by `checklist` blocks only. **Not a task**: a checklist item that needs due dates/board placement is promoted to a `StudyTask` explicitly. |
| `indentLevel` | `Int` | `0` | |
| `lectureTimestampSeconds` | `Int?` | `nil` | Optional jump-back timestamp into the linked lecture. |
| `sortOrder` | `Double` | `0` | |
| **rel** `note` | `Note?` | `nil` | |

### 4.10 DSASheet

| Property | Type | Default | Notes |
| :--- | :--- | :--- | :--- |
| `name` | `String` | `""` | |
| `sourceLabel` | `String` | `""` | Free text (e.g. where the sheet came from). |
| `importedAt` | `Date?` | `nil` | Last successful CSV import. |
| `isArchived` | `Bool` | `false` | |
| **rel** `subject` | `Subject?` | `nil` | |
| **rel** `topics` | `[DSATopic]?` | `nil` | inverse `DSATopic.sheet` · **cascade** |
| **rel** `problems` | `[DSAProblem]?` | `nil` | inverse `DSAProblem.sheet` · **cascade** |

### 4.11 DSATopic

| Property | Type | Default | Notes |
| :--- | :--- | :--- | :--- |
| `name` | `String` | `""` | Case-/whitespace-normalized for import matching. |
| `sortOrder` | `Double` | `0` | |
| **rel** `sheet` | `DSASheet?` | `nil` | |
| **rel** `problems` | `[DSAProblem]?` | `nil` | inverse `DSAProblem.topic` · nullify |

### 4.12 DSAProblem

| Property | Type | Default | Notes |
| :--- | :--- | :--- | :--- |
| `title` | `String` | `""` | |
| `urlString` | `String` | `""` | Validated `https` URL or empty. Never fetched by the app. |
| `platformRaw` | `String` | `"other"` | `leetcode` \| `gfg` \| `codeforces` \| `other` (derived from URL host for display only). |
| `difficultyRaw` | `String` | `"unrated"` | `easy` \| `medium` \| `hard` \| `unrated` |
| `statusRaw` | `String` | `"notStarted"` | `notStarted` \| `attempted` \| `solved` \| `needsRevision` |
| `solvedAt` | `Date?` | `nil` | |
| `attemptCount` | `Int` | `0` | |
| `tagsText` | `String` | `""` | Comma-separated; no `[String]` stored property (D4). |
| `notesText` | `String` | `""` | |
| `importKey` | `String` | `""` | Normalized dedupe key from CSV import (§7.3). |
| `sortOrder` | `Double` | `0` | |
| **rel** `sheet` | `DSASheet?` | `nil` | |
| **rel** `topic` | `DSATopic?` | `nil` | |
| **rel** `revisions` | `[RevisionRecord]?` | `nil` | inverse `RevisionRecord.problem` · **cascade** |
| **rel** `sessions` | `[StudySession]?` | `nil` | inverse `StudySession.dsaProblem` · nullify |

### 4.13 RevisionRecord
One scheduled revision of one problem. **`id` is deterministic UUIDv5** over `(problemID, sequenceNumber)`, so two devices that both generate "revision #3 for problem X" produce the same row.

| Property | Type | Default | Notes |
| :--- | :--- | :--- | :--- |
| `sequenceNumber` | `Int` | `1` | 1-based. |
| `scheduledFor` | `Date` | `Date()` | Start of the due day (local calendar). |
| `completedAt` | `Date?` | `nil` | |
| `outcomeRaw` | `String` | `"pending"` | `pending` \| `easy` \| `hard` \| `forgot` |
| `intervalDays` | `Int` | `1` | Interval that produced `scheduledFor`. |
| **rel** `problem` | `DSAProblem?` | `nil` | |

Scheduling (pure function in `FocusCore`): intervals default `[1, 3, 7, 14, 30]` days; `forgot` resets to the first interval; `hard` repeats the current interval; `easy` advances. Next record is created only when the current one is completed.

### 4.14 StudySession
A focus/study session. Written by the iPhone only (single writer), then immutable once terminal.

| Property | Type | Default | Notes |
| :--- | :--- | :--- | :--- |
| `modeRaw` | `String` | `"deepStudy"` | `deepStudy` \| `lecture` \| `dsaPractice` \| `revision` \| `custom` |
| `stateRaw` | `String` | `"idle"` | `starting` \| `active` \| `onBreak` \| `completed` \| `cancelled` \| `interrupted` \| `failed` (transient states are local-only until terminal; see CLOUDKIT_SCHEMA.md §6) |
| `sourceRaw` | `String` | `"manual"` | `manual` \| `schedule` \| `watch` |
| `plannedFocusSeconds` | `Int` | `0` | **Planned** block length (e.g. 5400). |
| `plannedBreakSeconds` | `Int` | `0` | **Planned** break length (e.g. 900). |
| `startedAt` | `Date?` | `nil` | |
| `endedAt` | `Date?` | `nil` | |
| `intervalsData` | `Data` | `Data()` | JSON array of `{kind: focus\|break, start, end?}`; the **only** source for actual time. |
| `focusedSeconds` | `Int` | `0` | **Actual** focus time; denormalized from `intervalsData` when the session reaches a terminal state. |
| `breakSeconds` | `Int` | `0` | **Actual** break time; likewise. |
| `blockingRequested` | `Bool` | `false` | Whether Screen Time blocking was requested for this session. Token-free. |
| `calendarDayKey` | `String` | `""` | Day of `startedAt`. |
| `lectureStartPositionSeconds` | `Int?` | `nil` | Optional manual record of where in a lecture the session began. |
| `lectureEndPositionSeconds` | `Int?` | `nil` | Optional; feeds `LectureProgress` only through an explicit user action. |
| **rel** `subject` / `lecture` / `dsaProblem` / `task` / `schedule` | optional | `nil` | nullify; at most one of `lecture` / `dsaProblem` per session (use-case invariant). |

### 4.15 FocusSettings  *(singleton)*
Deterministic ID: UUIDv5 over the fixed string `"FocusSettings.singleton"`; duplicates are collapsed by **earliest `createdAt`, then lowest `originDeviceID`**.

| Property | Type | Default | Notes |
| :--- | :--- | :--- | :--- |
| `dailyTargetMinutes` | `Int` | `480` | Owner-editable; presets 360 / 480 / 600 plus custom. |
| `defaultFocusSeconds` | `Int` | `5400` | 90 min. |
| `defaultBreakSeconds` | `Int` | `900` | 15 min. |
| `longBreakSeconds` | `Int` | `1800` | Optional Pomodoro-style long break. |
| `blocksBeforeLongBreak` | `Int` | `4` | |
| `streakMinimumMinutes` | `Int` | `60` | A day counts toward the streak at ≥ this many focused minutes. |
| `blockingDefaultEnabled` | `Bool` | `false` | Preference only; **no tokens**. |
| `completionNotificationsEnabled` | `Bool` | `true` | |
| `watchHapticsEnabled` | `Bool` | `true` | |
| `revisionIntervalsData` | `Data` | `Data()` | JSON `[Int]`; empty ⇒ built-in default. |
| `weekStartsOnRaw` | `String` | `"locale"` | |

### 4.16 FocusSchedule
Recurring schedule **intent**. The OS-level registration (`DeviceActivityName`, monitor state) is device-local and is *derived* from these rows (see §9).

| Property | Type | Default | Notes |
| :--- | :--- | :--- | :--- |
| `name` | `String` | `""` | |
| `isEnabled` | `Bool` | `true` | |
| `modeRaw` | `String` | `"deepStudy"` | |
| `weekdayMask` | `Int` | `0` | Bit 0 = Sunday … bit 6 = Saturday. |
| `startMinuteOfDay` / `endMinuteOfDay` | `Int` | `0` | `end < start` ⇒ crosses midnight. |
| `timeZoneIdentifier` | `String` | `""` | IANA ID captured at edit time (audit only; schedules follow the device's current zone). |
| `enforceBlocking` | `Bool` | `false` | Request blocking during the window; the selection used is the device-local one. |
| **rel** `subject` | `Subject?` | `nil` | |
| **rel** `sessions` | `[StudySession]?` | `nil` | inverse `StudySession.schedule` · nullify |

### 4.17 ProgressEvent
Append-only fact log used for streaks, charts, and "what did I do on day X". **Never edited**, only tombstoned. **`id` is deterministic UUIDv5** over `(kind, sourceEntityID, discriminator)` so replays and duplicate deliveries collapse into one row.

| Property | Type | Default | Notes |
| :--- | :--- | :--- | :--- |
| `kindRaw` | `String` | `"sessionCompleted"` | `sessionCompleted` \| `lectureProgressed` \| `problemSolved` \| `revisionCompleted` \| `taskCompleted` \| `dailyTargetMet` |
| `occurredAt` | `Date` | `Date()` | |
| `calendarDayKey` | `String` | `""` | |
| `sourceEntityTypeRaw` | `String` | `""` | e.g. `StudySession` |
| `sourceEntityID` | `UUID?` | `nil` | |
| `valueSeconds` | `Int` | `0` | Seconds where the kind is time-based (focused seconds for sessions). |
| `valueCount` | `Int` | `0` | Count where count-based. |
| **rel** `subject` | `Subject?` | `nil` | |

---

## 5. Single Source of Truth for Tasks

```text
Lecture ──(StudyTask.lecture)──▶ StudyTask ◀──(StudyItem.task)── StudyItem ──▶ BoardColumn ──▶ StudyBoard
 "Watch L3", "Notes for L3"      isCompleted                     card (placement only)
```

1. `StudyTask.isCompleted` / `completedAt` is the **only** stored completion flag in the entire model. `StudyItem` has none.
2. A card's displayed completion = `task?.isCompleted ?? (column?.isDoneColumn ?? false)`.
3. A task can be **linked to a lecture** (`task.lecture`) and **placed on a board** (`task.card → StudyItem`) simultaneously. Both views read the same row; there is no copy to keep in sync.
4. One use case, `CompleteTask`, is the only writer of completion state. It (a) sets `isCompleted`/`completedAt`, (b) moves the card, if any, into the board's done column (and the reverse when a card is dragged into/out of the done column), (c) emits one `ProgressEvent` (deterministic ID ⇒ idempotent), all in one transaction.
5. Promoting a note checklist line or a lecture to-do onto a board **creates one `StudyItem` pointing at the existing `StudyTask`** — it never duplicates the task.
6. Subtasks are `StudyTask` rows with `parent` set (one level). Completing the last open subtask does not auto-complete the parent unless the owner enables that behavior in the use case; the rule lives in `FocusCore`, not in views.

---

## 6. Strictly Separated Metrics

Five measurements exist. They are stored in different places and **must never be added together or substituted for each other**.

| Metric | Stored in | Definition | Must not be |
| :--- | :--- | :--- | :--- |
| **Planned study time** | `StudyTask.plannedMinutes`, `StudySession.plannedFocusSeconds` / `plannedBreakSeconds`, `FocusSchedule` windows | What the owner intends | Shown as achieved |
| **Actual focused time** | `StudySession.intervalsData` (`kind == focus`) → `focusedSeconds` | Real wall-clock focus intervals of sessions that ran | Inflated by planned time or video length |
| **Break time** | `StudySession.intervalsData` (`kind == break`) → `breakSeconds` | Real break intervals | Counted as focus or discarded silently |
| **Lecture progress** | `LectureProgress.watchedRangesData`, `lastPositionSeconds`, `isMarkedComplete` | What the owner marked as watched | **Ever counted as focused time.** A 10-hour lecture marked fully watched adds **0** focused seconds. |
| **DSA practice time** | `StudySession` with `modeRaw == dsaPractice` (linked `dsaProblem`) | Focused time spent practicing | Derived from problem counts or difficulty |

Rules:
- Focused time by mode is a **partition** of total focused time (each session has exactly one mode). "DSA practice time" is that partition's `dsaPractice` slice, not an additional amount.
- A 10-hour lecture studied across several sessions produces several `StudySession` rows (each with its own actual focus time) plus **one** `LectureProgress` whose ranges accumulate. Percent-complete = `watchedSeconds / durationSeconds` only when `durationSeconds` was entered manually.
- Totals shown in the UI always label which metric they are; the statistics layer exposes them as separate fields, not one combined number.
- Daily target progress and streaks use **actual focused time only**.
- Streaks are **derived** from `StudySession`/`ProgressEvent` and `FocusSettings.streakMinimumMinutes` on demand (optionally cached locally); they are not stored counters that can drift.

---

## 7. Ownership, Deletion & Integrity Rules

### 7.1 Deletion matrix
SwiftData `deleteRule` is `.nullify` for **every** relationship. Logical cascade is performed by a `DeletionService` that writes a tombstone for **each** affected row in one transaction, so every child is deleted on other devices too. Hard deletion only occurs in compaction (D6), leaves-first.

| Deleting… | Cascades (tombstoned) | Nullified / re-homed |
| :--- | :--- | :--- |
| `Subject` | `StudyBoard` (→ columns, items), `Lecture` (→ progress), `Note` (→ blocks) | `StudyTask.subject`, `DSASheet.subject`, `StudySession.subject`, `FocusSchedule.subject`, `ProgressEvent.subject` |
| `StudyBoard` | `BoardColumn`, `StudyItem` | Tasks behind the cards are **kept** (`task.card = nil`); they remain reachable from their lecture/subject |
| `BoardColumn` | — | Cards re-homed to a neighbouring column (or board inbox) first |
| `StudyItem` | — | `StudyTask.card = nil` (task survives) |
| `StudyTask` | its `subtasks` | `StudyItem.task`, `StudySession.task` |
| `Lecture` | `LectureProgress` | `StudyTask.lecture`, `Note.lecture`, `StudySession.lecture` (session history preserved) |
| `Note` | `NoteBlock` | — |
| `DSASheet` | `DSATopic`, `DSAProblem` (→ `RevisionRecord`) | `StudySession.dsaProblem` |
| `DSATopic` | — | `DSAProblem.topic = nil` |
| `DSAProblem` | `RevisionRecord` | `StudySession.dsaProblem` |
| `FocusSchedule` | — | `StudySession.schedule` (history preserved) |
| `StudySession`, `ProgressEvent` | — | Deleting history is an explicit owner action; tombstoned like any row |

### 7.2 Invariants enforced in use cases (and re-verified after every merge)
- Subtask depth ≤ 1; no `StudyTask` is its own ancestor.
- A `StudySession` links at most one of `lecture` / `dsaProblem`.
- A board has at most one done column; if a merge produces two, the earlier-created wins and the other becomes `custom`.
- `LectureProgress.watchedRangesData` ranges are sorted, merged, within `[0, durationSeconds]` when a duration is known.
- Terminal `StudySession` rows are immutable except for tombstoning.
- Orphans (child whose parent tombstone or row has not arrived yet) are **retained and hidden**, never discarded; they re-attach when the parent arrives.

### 7.3 CSV import (DSA)
Import is a pure `FocusCore` function over `String` input; the repository applies the resulting upserts.
- `importKey` = lowercase(normalized URL without query/fragment/trailing slash) if a URL is present, else `lowercase(trimmed title) + "|" + normalized topic`. Rows with an existing `importKey` in the target sheet are **updated, not duplicated** (re-importing is idempotent). The `DSAProblem.id` for a *new* import row is UUIDv5 over `(sheetID, importKey)`.
- Required column: `title`. Optional: `topic`, `difficulty`, `url`, `status`, `tags`, `notes`. Header matching is case-insensitive; unknown columns are ignored with a warning count.
- Handles quoted fields, embedded commas/newlines, doubled quotes, UTF-8 BOM, CRLF/LF, empty lines, trailing delimiters. Limits: ≤ 5 MB and ≤ 20,000 rows per file; over-limit input is rejected whole (nothing partially imported). A row that fails validation is **reported with its line number**, and valid rows still import.
- Non-`https` or non-parseable URLs are rejected for that field (row imports without a URL).
- The import never overwrites `statusRaw`/`solvedAt` of an existing problem unless the owner chooses "update progress from file".
- Analytics use **only persisted data**: no estimated, placeholder, or sample figures.

---

## 8. Sync Classification

| Entity | Synced (private CloudKit DB) | Notes |
| :--- | :---: | :--- |
| `Subject`, `StudyBoard`, `BoardColumn`, `StudyItem`, `StudyTask`, `Lecture`, `LectureProgress`, `Note`, `NoteBlock`, `DSASheet`, `DSATopic`, `DSAProblem`, `RevisionRecord`, `FocusSettings`, `FocusSchedule`, `ProgressEvent` | ✅ | All 16 contain no device-specific enforcement data. |
| `StudySession` | ✅ (terminal state only) | In-flight sessions stay local until finalized. |
| Thumbnail image bytes | ❌ | On-device cache only; `thumbnailURL` string is synced. |
| `FamilyActivitySelection`, authorization state, `ManagedSettingsStore`, `DeviceActivity` registrations, enforcement snapshot, reconciliation info | ❌ **never** | See §9. |

---

## 9. Device-Local Screen Time State (outside SwiftData, never synced)

These are **not** SwiftData models and never enter any `ModelContainer` or CloudKit mapping:

| State | Location today | Notes |
| :--- | :--- | :--- |
| `FamilyActivitySelection` (opaque tokens) | `FocusState/selection.plist` in the App Group (or `Application Support/FocusFallback/` + truthful `.localFallback` when no App Group) | Milestone 1 PoC: `LocalFamilySelectionStore`. |
| Selection summary (counts only) | `selection-summary.json` | `LocalSelectionSummary`; counts only, no tokens. |
| Enforcement snapshot | `enforcement-snapshot.json` | `EnforcementSnapshot` (`schemaVersion`, `isBlockingEnabled`, `startedAt`, `updatedAt`, summary). |
| Authorization state | `AuthorizationCenter` (live) | Never persisted as truth; re-read on every launch/foreground. |
| `ManagedSettingsStore` named stores | OS-managed | PoC store `focus.manual.poc`. |
| `DeviceActivity` registrations & monitor state | OS-managed + derived from `FocusSchedule` | Re-derived/reconciled on launch; never mirrored to CloudKit. |

Bridge between the synced domain and local enforcement: a `StudySession`/`FocusSchedule` row carries only `blockingRequested` / `enforceBlocking` booleans. At enforcement time the **local** selection is used. A schedule synced to a device with no local selection or no authorization is displayed as "needs app selection on this iPhone" and enforces nothing.

---

## 10. Schema Versioning & Migration

- `schemaVersion` per row (starts at `1`) + SwiftData `VersionedSchema` per release. Only additive lightweight migrations after first CloudKit Production deploy.
- Decoders for `Data` payloads (`intervalsData`, `watchedRangesData`, `revisionIntervalsData`) carry their own `version` key and ignore unknown keys.
- Unknown `…Raw` values map to a safe default but the raw string is **preserved** on write-back so an older client never destroys a newer client's value.
- Migration tests (TEST_PLAN.md) run against checked-in fixtures of each prior schema version.

---

## 11. Open Decisions (to be closed before Milestone 2 starts)

| ID | Decision | Default if undecided |
| :--- | :--- | :--- |
| DM-1 | Automatic SwiftData CloudKit mirroring vs explicit `CKSyncEngine` repository for 17 entities | Explicit `CKSyncEngine` (truthful status, tombstones, deterministic merge). Never both. |
| DM-2 | Whether auto-complete of a parent task when all subtasks are done is on by default | Off |
| DM-3 | Whether a `StudySession` may link both a task and a lecture | Yes (task + lecture allowed; lecture + DSA problem not) |
