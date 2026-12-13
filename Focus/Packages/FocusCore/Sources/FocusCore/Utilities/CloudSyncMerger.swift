import Foundation

/// Pure deterministic conflict resolution and safety guards (`CLOUDKIT_SCHEMA.md` §5–§7).
public enum CloudSyncMerger {
    /// Forbidden device-local Screen Time, enforcement, and large cache keys that must NEVER enter CloudKit.
    public static let forbiddenFieldKeysLowercased: Set<String> = [
        "selection",
        "familyactivityselection",
        "applicationtokens",
        "categorytokens",
        "webdomaintokens",
        "authorizationstate",
        "managedsettingsstore",
        "enforcementsnapshot",
        "enforcementsnapshotdata",
        "thumbnaildata",
        "oembedraw",
        "deviceactivityname",
    ]

    /// Enforces `CLOUDKIT_SCHEMA.md` §2.2 & §6 upload safety rules.
    public static func isEligibleForUpload(_ record: CloudSyncRecordPayload) -> Bool {
        if record.isReadOnlyUnsupportedSchema {
            return false
        }

        for (key, value) in record.fields {
            if forbiddenFieldKeysLowercased.contains(key.lowercased()) {
                return false
            }
            if let data = value.dataValue, data.count > CloudSyncConstants.maxPayloadBytes {
                return false
            }
        }

        if record.entityType == .studySession {
            let stateRaw = record.fields["stateRaw"]?.stringValue ?? ""
            let terminalStates: Set<String> = ["completed", "cancelled", "interrupted", "failed"]
            if !record.isDeleted && !terminalStates.contains(stateRaw) {
                return false
            }
        }

        return true
    }

    public static func sortForDependencyPush(_ records: [CloudSyncRecordPayload]) -> [CloudSyncRecordPayload] {
        records.sorted { lhs, rhs in
            if lhs.entityType.pushOrder != rhs.entityType.pushOrder {
                return lhs.entityType.pushOrder < rhs.entityType.pushOrder
            }
            if lhs.updatedAt != rhs.updatedAt {
                return lhs.updatedAt < rhs.updatedAt
            }
            return lhs.recordName < rhs.recordName
        }
    }

    /// Deterministic merge function `merge(local, remote) -> merged` per `CLOUDKIT_SCHEMA.md` §5.
    public static func merge(
        local: CloudSyncRecordPayload,
        remote: CloudSyncRecordPayload
    ) -> CloudSyncRecordPayload {
        // 1. Forward schema tolerance: never strip or overwrite records with newer schema versions.
        if remote.isReadOnlyUnsupportedSchema && !local.isReadOnlyUnsupportedSchema {
            return remote
        }
        if local.isReadOnlyUnsupportedSchema && !remote.isReadOnlyUnsupportedSchema {
            return local
        }

        // 2. Tombstone vs edit (`tombstone.updatedAt >= edit.updatedAt` preserves deletion).
        if local.isDeleted != remote.isDeleted {
            let tombstone = local.isDeleted ? local : remote
            let live = local.isDeleted ? remote : local
            if tombstone.updatedAt >= live.updatedAt {
                var result = tombstone
                result.systemFieldsArchive = remote.systemFieldsArchive ?? local.systemFieldsArchive
                return result
            } else {
                var result = live
                result.isDeleted = false
                result.deletedAt = nil
                result.systemFieldsArchive = remote.systemFieldsArchive ?? local.systemFieldsArchive
                return result
            }
        }

        if local.isDeleted && remote.isDeleted {
            var winner = lwwWinner(local: local, remote: remote)
            winner.systemFieldsArchive = remote.systemFieldsArchive ?? local.systemFieldsArchive
            return winner
        }

        // 3. Entity-specific deterministic field-aware merges.
        var merged: CloudSyncRecordPayload
        switch local.entityType {
        case .lectureProgress:
            merged = mergeLectureProgress(local: local, remote: remote)
        case .dsaProblem:
            merged = mergeDSAProblem(local: local, remote: remote)
        case .studySession:
            merged = mergeStudySession(local: local, remote: remote)
        case .revisionRecord:
            merged = mergeRevisionRecord(local: local, remote: remote)
        case .progressEvent:
            merged = mergeImmutableEvent(local: local, remote: remote)
        case .focusSettings:
            merged = mergeFocusSettings(local: local, remote: remote)
        default:
            merged = lwwWinner(local: local, remote: remote)
        }

        merged.systemFieldsArchive = remote.systemFieldsArchive ?? local.systemFieldsArchive
        return merged
    }

    // MARK: - Entity-Specific Merges

    private static func mergeLectureProgress(
        local: CloudSyncRecordPayload,
        remote: CloudSyncRecordPayload
    ) -> CloudSyncRecordPayload {
        var winner = lwwWinner(local: local, remote: remote)

        let localRanges = LectureProgressCalculator.decodeRanges(from: local.fields["watchedRangesData"]?.dataValue ?? Data())
        let remoteRanges = LectureProgressCalculator.decodeRanges(from: remote.fields["watchedRangesData"]?.dataValue ?? Data())
        let unionedRanges = LectureProgressCalculator.mergeRanges(localRanges + remoteRanges, maxDurationSeconds: nil)
        if let encodedUnion = try? LectureProgressCalculator.encodeRanges(unionedRanges) {
            winner.fields["watchedRangesData"] = .bytes(encodedUnion)
            winner.fields["watchedSeconds"] = .int64(Int64(LectureProgressCalculator.totalWatchedSeconds(from: unionedRanges)))
        }

        let localLastWatched = local.fields["lastWatchedAt"]?.dateValue ?? .distantPast
        let remoteLastWatched = remote.fields["lastWatchedAt"]?.dateValue ?? .distantPast
        let positionOwner = remoteLastWatched > localLastWatched ? remote : local
        if let pos = positionOwner.fields["lastPositionSeconds"] {
            winner.fields["lastPositionSeconds"] = pos
        }
        if let watchedAt = positionOwner.fields["lastWatchedAt"] {
            winner.fields["lastWatchedAt"] = watchedAt
        }

        let markCompleteOwner = remote.updatedAt > local.updatedAt ? remote : local
        if let marked = markCompleteOwner.fields["isMarkedComplete"] {
            winner.fields["isMarkedComplete"] = marked
        }

        return winner
    }

    private static func mergeDSAProblem(
        local: CloudSyncRecordPayload,
        remote: CloudSyncRecordPayload
    ) -> CloudSyncRecordPayload {
        var winner = lwwWinner(local: local, remote: remote)

        let maxAttempts = max(local.fields["attemptCount"]?.intValue ?? 0, remote.fields["attemptCount"]?.intValue ?? 0)
        winner.fields["attemptCount"] = .int64(Int64(maxAttempts))

        let maxTime = max(local.fields["timeSpentSeconds"]?.intValue ?? 0, remote.fields["timeSpentSeconds"]?.intValue ?? 0)
        winner.fields["timeSpentSeconds"] = .int64(Int64(maxTime))

        // Prevent an older/untouched `notStarted` row from downgrading a `solved` or `mastered` problem.
        let localStatus = local.fields["statusRaw"]?.stringValue ?? "notStarted"
        let remoteStatus = remote.fields["statusRaw"]?.stringValue ?? "notStarted"
        let winnerStatus = winner.fields["statusRaw"]?.stringValue ?? "notStarted"
        if winnerStatus == "notStarted" {
            let preserved = (localStatus == "solved" || localStatus == "mastered")
                ? local
                : ((remoteStatus == "solved" || remoteStatus == "mastered") ? remote : nil)
            if let preserved {
                winner.fields["statusRaw"] = preserved.fields["statusRaw"]
                winner.fields["solvedAt"] = preserved.fields["solvedAt"]
            }
        }

        return winner
    }

    private static func mergeStudySession(
        local: CloudSyncRecordPayload,
        remote: CloudSyncRecordPayload
    ) -> CloudSyncRecordPayload {
        let localEnd = local.fields["endedAt"]?.dateValue ?? local.updatedAt
        let remoteEnd = remote.fields["endedAt"]?.dateValue ?? remote.updatedAt
        if localEnd != remoteEnd {
            return localEnd < remoteEnd ? local : remote
        }
        return deterministicTieBreak(local: local, remote: remote)
    }

    private static func mergeRevisionRecord(
        local: CloudSyncRecordPayload,
        remote: CloudSyncRecordPayload
    ) -> CloudSyncRecordPayload {
        let localCompleted = local.fields["completedAt"]?.dateValue
        let remoteCompleted = remote.fields["completedAt"]?.dateValue
        switch (localCompleted, remoteCompleted) {
        case let (l?, r?):
            if l != r { return l < r ? local : remote }
            return deterministicTieBreak(local: local, remote: remote)
        case (_?, nil):
            return local
        case (nil, _?):
            return remote
        case (nil, nil):
            return lwwWinner(local: local, remote: remote)
        }
    }

    private static func mergeImmutableEvent(
        local: CloudSyncRecordPayload,
        remote: CloudSyncRecordPayload
    ) -> CloudSyncRecordPayload {
        let localAt = local.fields["occurredAt"]?.dateValue ?? local.createdAt
        let remoteAt = remote.fields["occurredAt"]?.dateValue ?? remote.createdAt
        if localAt != remoteAt {
            return localAt < remoteAt ? local : remote
        }
        return deterministicTieBreak(local: local, remote: remote)
    }

    private static func mergeFocusSettings(
        local: CloudSyncRecordPayload,
        remote: CloudSyncRecordPayload
    ) -> CloudSyncRecordPayload {
        var winner = lwwWinner(local: local, remote: remote)
        winner.createdAt = min(local.createdAt, remote.createdAt)
        return winner
    }

    private static func lwwWinner(
        local: CloudSyncRecordPayload,
        remote: CloudSyncRecordPayload
    ) -> CloudSyncRecordPayload {
        if local.updatedAt != remote.updatedAt {
            return remote.updatedAt > local.updatedAt ? remote : local
        }
        return deterministicTieBreak(local: local, remote: remote)
    }

    private static func deterministicTieBreak(
        local: CloudSyncRecordPayload,
        remote: CloudSyncRecordPayload
    ) -> CloudSyncRecordPayload {
        if local.originDeviceID != remote.originDeviceID {
            return local.originDeviceID < remote.originDeviceID ? local : remote
        }
        return local.recordName <= remote.recordName ? local : remote
    }
}
