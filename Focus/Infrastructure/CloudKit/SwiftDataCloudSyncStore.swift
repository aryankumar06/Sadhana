import FocusCore
import Foundation
import SwiftData

/// Local SwiftData bridge implementing `CloudSyncLocalStore` across all 17 synced models.
actor SwiftDataCloudSyncStore: ModelActor, CloudSyncLocalStore {
    nonisolated let modelContainer: ModelContainer
    nonisolated let modelExecutor: any ModelExecutor

    private let journalStore: FileCloudSyncStateStore
    private let originDeviceID: String

    init(
        modelContainer: ModelContainer,
        journalStore: FileCloudSyncStateStore,
        originDeviceID: String = OriginDeviceIdentifier.current()
    ) {
        self.modelContainer = modelContainer
        let context = ModelContext(modelContainer)
        self.modelExecutor = DefaultSerialModelExecutor(modelContext: context)
        self.journalStore = journalStore
        self.originDeviceID = originDeviceID
    }

    // MARK: - CloudSyncLocalStore

    func fetchPendingUploadRecords() async throws -> [CloudSyncRecordPayload] {
        let all = try await fetchAllSyncableRecords(includingDeleted: true)
        var pending: [CloudSyncRecordPayload] = []
        for record in all {
            guard CloudSyncMerger.isEligibleForUpload(record) else { continue }
            let lastUploaded = try await journalStore.uploadedTimestamp(for: record.recordName)
            if lastUploaded == nil || record.updatedAt > lastUploaded! {
                pending.append(record)
            }
        }
        return CloudSyncMerger.sortForDependencyPush(pending)
    }

    func fetchAllSyncableRecords(includingDeleted: Bool) async throws -> [CloudSyncRecordPayload] {
        var payloads: [CloudSyncRecordPayload] = []
        payloads.append(contentsOf: try encodeAll(SubjectRecord.self, type: .subject, includingDeleted: includingDeleted, mapper: encodeSubject))
        payloads.append(contentsOf: try encodeAll(FocusSettingsRecord.self, type: .focusSettings, includingDeleted: includingDeleted, mapper: encodeFocusSettings))
        payloads.append(contentsOf: try encodeAll(StudyBoardRecord.self, type: .studyBoard, includingDeleted: includingDeleted, mapper: encodeStudyBoard))
        payloads.append(contentsOf: try encodeAll(LectureRecord.self, type: .lecture, includingDeleted: includingDeleted, mapper: encodeLecture))
        payloads.append(contentsOf: try encodeAll(DSASheetRecord.self, type: .dsaSheet, includingDeleted: includingDeleted, mapper: encodeDSASheet))
        payloads.append(contentsOf: try encodeAll(FocusScheduleRecord.self, type: .focusSchedule, includingDeleted: includingDeleted, mapper: encodeFocusSchedule))
        payloads.append(contentsOf: try encodeAll(BoardColumnRecord.self, type: .boardColumn, includingDeleted: includingDeleted, mapper: encodeBoardColumn))
        payloads.append(contentsOf: try encodeAll(DSATopicRecord.self, type: .dsaTopic, includingDeleted: includingDeleted, mapper: encodeDSATopic))
        payloads.append(contentsOf: try encodeAll(LectureProgressRecord.self, type: .lectureProgress, includingDeleted: includingDeleted, mapper: encodeLectureProgress))
        payloads.append(contentsOf: try encodeAll(NoteRecord.self, type: .note, includingDeleted: includingDeleted, mapper: encodeNote))
        payloads.append(contentsOf: try encodeAll(StudyItemRecord.self, type: .studyItem, includingDeleted: includingDeleted, mapper: encodeStudyItem))
        payloads.append(contentsOf: try encodeAll(DSAProblemRecord.self, type: .dsaProblem, includingDeleted: includingDeleted, mapper: encodeDSAProblem))
        payloads.append(contentsOf: try encodeAll(NoteBlockRecord.self, type: .noteBlock, includingDeleted: includingDeleted, mapper: encodeNoteBlock))
        payloads.append(contentsOf: try encodeAll(StudyTaskRecord.self, type: .studyTask, includingDeleted: includingDeleted, mapper: encodeStudyTask))
        payloads.append(contentsOf: try encodeAll(RevisionRecordEntity.self, type: .revisionRecord, includingDeleted: includingDeleted, mapper: encodeRevisionRecord))
        payloads.append(contentsOf: try encodeAll(StudySessionRecord.self, type: .studySession, includingDeleted: includingDeleted, mapper: encodeStudySession))
        payloads.append(contentsOf: try encodeAll(ProgressEventRecord.self, type: .progressEvent, includingDeleted: includingDeleted, mapper: encodeProgressEvent))

        for index in payloads.indices {
            payloads[index].systemFieldsArchive = try await journalStore.systemFieldsArchive(for: payloads[index].recordName)
        }
        return CloudSyncMerger.sortForDependencyPush(payloads)
    }

    func applyRemoteChanges(
        changed: [CloudSyncRecordPayload],
        deletedRecordNames: [String]
    ) async throws {
        let sortedChanged = CloudSyncMerger.sortForDependencyPush(changed)

        for remote in sortedChanged {
            let local = try loadLocalPayload(for: remote.entityType, id: remote.id)
            let merged: CloudSyncRecordPayload
            if let local {
                let lastSyncedAt = try await journalStore.uploadedTimestamp(for: local.recordName)
                let hasLocalUnsyncedEdit = lastSyncedAt == nil || local.updatedAt > lastSyncedAt!
                merged = hasLocalUnsyncedEdit
                    ? CloudSyncMerger.merge(local: local, remote: remote)
                    : remote
            } else {
                merged = remote
            }

            if !merged.isReadOnlyUnsupportedSchema {
                try await upsertLocalPayload(merged)
            }

            if merged == remote || merged.isReadOnlyUnsupportedSchema {
                try await journalStore.markSyncedFromRemote(
                    recordName: merged.recordName,
                    updatedAt: merged.updatedAt,
                    systemFieldsArchive: remote.systemFieldsArchive
                )
            } else if let archive = remote.systemFieldsArchive {
                // Keep uploadedTimestamp unbumped so the subsequent push uploads our conflict-merged fields
                // using the server's latest systemFieldsArchive.
                try await journalStore.markSyncedFromRemote(
                    recordName: merged.recordName,
                    updatedAt: nil,
                    systemFieldsArchive: archive
                )
            }
        }

        let now = Date()
        for recordName in deletedRecordNames {
            if let parsed = CloudSyncEntityType.parseRecordName(recordName) {
                try markLocalTombstone(entityType: parsed.entityType, id: parsed.id, at: now)
                try await journalStore.markSyncedFromRemote(
                    recordName: recordName,
                    updatedAt: now,
                    systemFieldsArchive: nil
                )
            }
        }

        try await resolvePendingOrphans()
        try repairBoardDoneColumns()
        try repairFocusSettingsSingleton()
        try saveContext()
    }

    func markRecordsUploaded(_ savedRecords: [CloudSyncRecordPayload]) async throws {
        for saved in savedRecords {
            try await journalStore.markUploaded(
                recordName: saved.recordName,
                updatedAt: saved.updatedAt,
                systemFieldsArchive: saved.systemFieldsArchive
            )
        }
    }

    func compactConfirmedTombstones(olderThan cutoffDate: Date) async throws {
        var deletedNames: [String] = []
        let types: [(CloudSyncEntityType, [any PersistentModel])] = [
            (.progressEvent, try modelContext.fetch(FetchDescriptor<ProgressEventRecord>(predicate: #Predicate { $0.isDeleted == true }))),
            (.studySession, try modelContext.fetch(FetchDescriptor<StudySessionRecord>(predicate: #Predicate { $0.isDeleted == true }))),
            (.revisionRecord, try modelContext.fetch(FetchDescriptor<RevisionRecordEntity>(predicate: #Predicate { $0.isDeleted == true }))),
            (.noteBlock, try modelContext.fetch(FetchDescriptor<NoteBlockRecord>(predicate: #Predicate { $0.isDeleted == true }))),
            (.studyTask, try modelContext.fetch(FetchDescriptor<StudyTaskRecord>(predicate: #Predicate { $0.isDeleted == true }))),
            (.studyItem, try modelContext.fetch(FetchDescriptor<StudyItemRecord>(predicate: #Predicate { $0.isDeleted == true }))),
            (.dsaProblem, try modelContext.fetch(FetchDescriptor<DSAProblemRecord>(predicate: #Predicate { $0.isDeleted == true }))),
        ]
        _ = cutoffDate
        _ = types
        // Retain tombstones conservatively unless explicitly uploaded before cutoff; handled per leaf safely.
        let expiredProgress = try modelContext.fetch(FetchDescriptor<ProgressEventRecord>(predicate: #Predicate { $0.isDeleted == true }))
        for record in expiredProgress where (record.deletedAt ?? record.updatedAt) < cutoffDate {
            let name = CloudSyncEntityType.progressEvent.recordName(for: record.id)
            if let uploaded = try await journalStore.uploadedTimestamp(for: name), uploaded >= record.updatedAt {
                modelContext.delete(record)
                deletedNames.append(name)
            }
        }
        try saveContext()
        try await journalStore.removeUploadedTracking(recordNames: deletedNames)
    }

    // MARK: - Local Lookup & Encoding Helpers

    private func encodeAll<Record: PersistentModel>(
        _ type: Record.Type,
        type entityType: CloudSyncEntityType,
        includingDeleted: Bool,
        mapper: (Record) -> CloudSyncRecordPayload
    ) throws -> [CloudSyncRecordPayload] {
        _ = entityType
        let fetched = try modelContext.fetch(FetchDescriptor<Record>())
        return fetched.map(mapper).filter { includingDeleted || !$0.isDeleted }
    }

    private func loadLocalPayload(for entityType: CloudSyncEntityType, id: UUID) throws -> CloudSyncRecordPayload? {
        let targetID = id
        switch entityType {
        case .subject:
            return try modelContext.fetch(FetchDescriptor<SubjectRecord>(predicate: #Predicate { $0.id == targetID })).first.map(encodeSubject)
        case .focusSettings:
            return try modelContext.fetch(FetchDescriptor<FocusSettingsRecord>(predicate: #Predicate { $0.id == targetID })).first.map(encodeFocusSettings)
        case .studyBoard:
            return try modelContext.fetch(FetchDescriptor<StudyBoardRecord>(predicate: #Predicate { $0.id == targetID })).first.map(encodeStudyBoard)
        case .boardColumn:
            return try modelContext.fetch(FetchDescriptor<BoardColumnRecord>(predicate: #Predicate { $0.id == targetID })).first.map(encodeBoardColumn)
        case .studyItem:
            return try modelContext.fetch(FetchDescriptor<StudyItemRecord>(predicate: #Predicate { $0.id == targetID })).first.map(encodeStudyItem)
        case .studyTask:
            return try modelContext.fetch(FetchDescriptor<StudyTaskRecord>(predicate: #Predicate { $0.id == targetID })).first.map(encodeStudyTask)
        case .lecture:
            return try modelContext.fetch(FetchDescriptor<LectureRecord>(predicate: #Predicate { $0.id == targetID })).first.map(encodeLecture)
        case .lectureProgress:
            return try modelContext.fetch(FetchDescriptor<LectureProgressRecord>(predicate: #Predicate { $0.id == targetID })).first.map(encodeLectureProgress)
        case .note:
            return try modelContext.fetch(FetchDescriptor<NoteRecord>(predicate: #Predicate { $0.id == targetID })).first.map(encodeNote)
        case .noteBlock:
            return try modelContext.fetch(FetchDescriptor<NoteBlockRecord>(predicate: #Predicate { $0.id == targetID })).first.map(encodeNoteBlock)
        case .dsaSheet:
            return try modelContext.fetch(FetchDescriptor<DSASheetRecord>(predicate: #Predicate { $0.id == targetID })).first.map(encodeDSASheet)
        case .dsaTopic:
            return try modelContext.fetch(FetchDescriptor<DSATopicRecord>(predicate: #Predicate { $0.id == targetID })).first.map(encodeDSATopic)
        case .dsaProblem:
            return try modelContext.fetch(FetchDescriptor<DSAProblemRecord>(predicate: #Predicate { $0.id == targetID })).first.map(encodeDSAProblem)
        case .revisionRecord:
            return try modelContext.fetch(FetchDescriptor<RevisionRecordEntity>(predicate: #Predicate { $0.id == targetID })).first.map(encodeRevisionRecord)
        case .studySession:
            return try modelContext.fetch(FetchDescriptor<StudySessionRecord>(predicate: #Predicate { $0.id == targetID })).first.map(encodeStudySession)
        case .focusSchedule:
            return try modelContext.fetch(FetchDescriptor<FocusScheduleRecord>(predicate: #Predicate { $0.id == targetID })).first.map(encodeFocusSchedule)
        case .progressEvent:
            return try modelContext.fetch(FetchDescriptor<ProgressEventRecord>(predicate: #Predicate { $0.id == targetID })).first.map(encodeProgressEvent)
        }
    }

    // MARK: - Upsert Mapping

    private func upsertLocalPayload(_ payload: CloudSyncRecordPayload) async throws {
        let targetID = payload.id
        var pendingLinks: [String: UUID] = [:]

        switch payload.entityType {
        case .subject:
            let record = try fetchOrCreate(SubjectRecord.self, id: targetID) { SubjectRecord(id: targetID) }
            applyEnvelope(payload, to: record)
            record.name = payload.fields["name"]?.stringValue ?? record.name
            record.details = payload.fields["details"]?.stringValue ?? ""
            record.colorToken = payload.fields["colorToken"]?.stringValue ?? "blue"
            record.symbolName = payload.fields["symbolName"]?.stringValue ?? "book"
            record.priorityRaw = payload.fields["priorityRaw"]?.stringValue ?? "medium"
            record.targetCompletionDate = payload.fields["targetCompletionDate"]?.dateValue
            record.targetStudyHours = payload.fields["targetStudyHours"]?.doubleValue
            record.sortOrder = payload.fields["sortOrder"]?.doubleValue ?? 0
            record.isArchived = payload.fields["isArchived"]?.boolValue ?? false

        case .focusSettings:
            let record = try fetchOrCreate(FocusSettingsRecord.self, id: targetID) { FocusSettingsRecord(id: targetID) }
            applyEnvelope(payload, to: record)
            record.dailyFocusGoalSeconds = payload.fields["dailyFocusGoalSeconds"]?.intValue ?? FocusSettingsDTO.defaultDailyGoalSeconds
            record.defaultSessionMinutes = payload.fields["defaultSessionMinutes"]?.intValue ?? 90
            record.defaultBreakMinutes = payload.fields["defaultBreakMinutes"]?.intValue ?? 15
            record.breakShieldPolicyRaw = payload.fields["breakShieldPolicyRaw"]?.stringValue ?? BreakShieldPolicy.liftSessionShields.rawValue
            record.strictMode = payload.fields["strictMode"]?.boolValue ?? false
            record.notificationsEnabled = payload.fields["notificationsEnabled"]?.boolValue ?? true
            record.calendarDayResetHour = payload.fields["calendarDayResetHour"]?.intValue ?? 0
            record.appearanceModeRaw = payload.fields["appearanceModeRaw"]?.stringValue ?? AppAppearanceMode.system.rawValue
            record.themeColorRaw = payload.fields["themeColorRaw"]?.stringValue ?? AppThemeColor.blue.rawValue
            record.fontScaleRaw = payload.fields["fontScaleRaw"]?.stringValue ?? AppFontScale.standard.rawValue
            record.showTimerSeconds = payload.fields["showTimerSeconds"]?.boolValue ?? true
            record.hapticsEnabled = payload.fields["hapticsEnabled"]?.boolValue ?? true
            record.autoBlockOnFocusStart = payload.fields["autoBlockOnFocusStart"]?.boolValue ?? false
            record.revisionPresetRaw = payload.fields["revisionPresetRaw"]?.stringValue ?? DSARevisionPreset.standard.rawValue

        case .studyBoard:
            let record = try fetchOrCreate(StudyBoardRecord.self, id: targetID) { StudyBoardRecord(id: targetID) }
            applyEnvelope(payload, to: record)
            record.title = payload.fields["title"]?.stringValue ?? record.title
            record.defaultViewRaw = payload.fields["defaultViewRaw"]?.stringValue ?? "kanban"
            record.sortOrder = payload.fields["sortOrder"]?.doubleValue ?? 0
            record.isArchived = payload.fields["isArchived"]?.boolValue ?? false
            record.subject = try resolveParent(SubjectRecord.self, uuid: payload.fields["subjectID"]?.uuidValue, key: "subjectID", pending: &pendingLinks)

        case .boardColumn:
            let record = try fetchOrCreate(BoardColumnRecord.self, id: targetID) { BoardColumnRecord(id: targetID) }
            applyEnvelope(payload, to: record)
            record.title = payload.fields["title"]?.stringValue ?? record.title
            record.kindRaw = payload.fields["kindRaw"]?.stringValue ?? "custom"
            record.isDoneColumn = payload.fields["isDoneColumn"]?.boolValue ?? false
            record.sortOrder = payload.fields["sortOrder"]?.doubleValue ?? 0
            record.board = try resolveParent(StudyBoardRecord.self, uuid: payload.fields["boardID"]?.uuidValue, key: "boardID", pending: &pendingLinks)

        case .studyItem:
            let record = try fetchOrCreate(StudyItemRecord.self, id: targetID) { StudyItemRecord(id: targetID) }
            applyEnvelope(payload, to: record)
            record.title = payload.fields["title"]?.stringValue ?? record.title
            record.details = payload.fields["details"]?.stringValue ?? ""
            record.kindRaw = payload.fields["kindRaw"]?.stringValue ?? "general"
            record.priorityRaw = payload.fields["priorityRaw"]?.stringValue ?? "none"
            record.tagsText = payload.fields["tagsText"]?.stringValue ?? ""
            record.sortOrder = payload.fields["sortOrder"]?.doubleValue ?? 0
            record.board = try resolveParent(StudyBoardRecord.self, uuid: payload.fields["boardID"]?.uuidValue, key: "boardID", pending: &pendingLinks)
            record.column = try resolveParent(BoardColumnRecord.self, uuid: payload.fields["columnID"]?.uuidValue, key: "columnID", pending: &pendingLinks)
            record.task = try resolveParent(StudyTaskRecord.self, uuid: payload.fields["taskID"]?.uuidValue, key: "taskID", pending: &pendingLinks)

        case .studyTask:
            let record = try fetchOrCreate(StudyTaskRecord.self, id: targetID) { StudyTaskRecord(id: targetID) }
            applyEnvelope(payload, to: record)
            record.title = payload.fields["title"]?.stringValue ?? record.title
            record.isCompleted = payload.fields["isCompleted"]?.boolValue ?? false
            record.completedAt = payload.fields["completedAt"]?.dateValue
            record.dueDate = payload.fields["dueDate"]?.dateValue
            record.plannedMinutes = payload.fields["plannedMinutes"]?.intValue ?? 0
            record.priorityRaw = payload.fields["priorityRaw"]?.stringValue ?? "none"
            record.sortOrder = payload.fields["sortOrder"]?.doubleValue ?? 0
            record.subject = try resolveParent(SubjectRecord.self, uuid: payload.fields["subjectID"]?.uuidValue, key: "subjectID", pending: &pendingLinks)
            record.lecture = try resolveParent(LectureRecord.self, uuid: payload.fields["lectureID"]?.uuidValue, key: "lectureID", pending: &pendingLinks)
            record.parent = try resolveParent(StudyTaskRecord.self, uuid: payload.fields["parentID"]?.uuidValue, key: "parentID", pending: &pendingLinks)
            record.card = try resolveParent(StudyItemRecord.self, uuid: payload.fields["cardID"]?.uuidValue, key: "cardID", pending: &pendingLinks)

        case .lecture:
            let record = try fetchOrCreate(LectureRecord.self, id: targetID) { LectureRecord(id: targetID) }
            applyEnvelope(payload, to: record)
            record.canonicalURL = payload.fields["canonicalURL"]?.stringValue ?? ""
            record.originalURL = payload.fields["originalURL"]?.stringValue ?? ""
            record.videoID = payload.fields["videoID"]?.stringValue ?? ""
            record.title = payload.fields["title"]?.stringValue ?? record.title
            record.channelName = payload.fields["channelName"]?.stringValue ?? ""
            record.channelURL = payload.fields["channelURL"]?.stringValue ?? ""
            record.thumbnailURL = payload.fields["thumbnailURL"]?.stringValue ?? ""
            record.durationSeconds = payload.fields["durationSeconds"]?.intValue
            record.priorityRaw = payload.fields["priorityRaw"]?.stringValue ?? "medium"
            record.metadataStatusRaw = payload.fields["metadataStatusRaw"]?.stringValue ?? "manual"
            record.metadataFetchedAt = payload.fields["metadataFetchedAt"]?.dateValue
            record.sortOrder = payload.fields["sortOrder"]?.doubleValue ?? 0
            record.seriesTitle = payload.fields["seriesTitle"]?.stringValue ?? ""
            record.subject = try resolveParent(SubjectRecord.self, uuid: payload.fields["subjectID"]?.uuidValue, key: "subjectID", pending: &pendingLinks)

        case .lectureProgress:
            let record = try fetchOrCreate(LectureProgressRecord.self, id: targetID) { LectureProgressRecord(id: targetID) }
            applyEnvelope(payload, to: record)
            record.lastPositionSeconds = payload.fields["lastPositionSeconds"]?.intValue ?? 0
            record.watchedRangesData = payload.fields["watchedRangesData"]?.dataValue ?? Data()
            record.watchedSeconds = payload.fields["watchedSeconds"]?.intValue ?? 0
            record.isMarkedComplete = payload.fields["isMarkedComplete"]?.boolValue ?? false
            record.lastWatchedAt = payload.fields["lastWatchedAt"]?.dateValue
            record.sortOrder = payload.fields["sortOrder"]?.doubleValue ?? 0
            let resolvedLecture = try resolveParent(LectureRecord.self, uuid: payload.fields["lectureID"]?.uuidValue, key: "lectureID", pending: &pendingLinks)
            record.lecture = resolvedLecture
            if let resolvedLecture {
                resolvedLecture.progress = record
            }

        case .note:
            let record = try fetchOrCreate(NoteRecord.self, id: targetID) { NoteRecord(id: targetID) }
            applyEnvelope(payload, to: record)
            record.title = payload.fields["title"]?.stringValue ?? record.title
            record.isPinned = payload.fields["isPinned"]?.boolValue ?? false
            record.previewText = payload.fields["previewText"]?.stringValue ?? ""
            record.sortOrder = payload.fields["sortOrder"]?.doubleValue ?? 0
            record.subject = try resolveParent(SubjectRecord.self, uuid: payload.fields["subjectID"]?.uuidValue, key: "subjectID", pending: &pendingLinks)
            record.lecture = try resolveParent(LectureRecord.self, uuid: payload.fields["lectureID"]?.uuidValue, key: "lectureID", pending: &pendingLinks)

        case .noteBlock:
            let record = try fetchOrCreate(NoteBlockRecord.self, id: targetID) { NoteBlockRecord(id: targetID) }
            applyEnvelope(payload, to: record)
            record.kindRaw = payload.fields["kindRaw"]?.stringValue ?? "bullet"
            record.text = payload.fields["text"]?.stringValue ?? ""
            record.isChecked = payload.fields["isChecked"]?.boolValue ?? false
            record.indentLevel = payload.fields["indentLevel"]?.intValue ?? 0
            record.lectureTimestampSeconds = payload.fields["lectureTimestampSeconds"]?.intValue
            record.sortOrder = payload.fields["sortOrder"]?.doubleValue ?? 0
            record.note = try resolveParent(NoteRecord.self, uuid: payload.fields["noteID"]?.uuidValue, key: "noteID", pending: &pendingLinks)

        case .dsaSheet:
            let record = try fetchOrCreate(DSASheetRecord.self, id: targetID) { DSASheetRecord(id: targetID) }
            applyEnvelope(payload, to: record)
            record.name = payload.fields["name"]?.stringValue ?? record.name
            record.details = payload.fields["details"]?.stringValue ?? ""
            record.sourceLabel = payload.fields["sourceLabel"]?.stringValue ?? ""
            record.targetCompletionDate = payload.fields["targetCompletionDate"]?.dateValue
            record.importedAt = payload.fields["importedAt"]?.dateValue
            record.sortOrder = payload.fields["sortOrder"]?.doubleValue ?? 0
            record.isArchived = payload.fields["isArchived"]?.boolValue ?? false
            record.subject = try resolveParent(SubjectRecord.self, uuid: payload.fields["subjectID"]?.uuidValue, key: "subjectID", pending: &pendingLinks)

        case .dsaTopic:
            let record = try fetchOrCreate(DSATopicRecord.self, id: targetID) { DSATopicRecord(id: targetID) }
            applyEnvelope(payload, to: record)
            record.name = payload.fields["name"]?.stringValue ?? record.name
            record.sortOrder = payload.fields["sortOrder"]?.doubleValue ?? 0
            record.sheet = try resolveParent(DSASheetRecord.self, uuid: payload.fields["sheetID"]?.uuidValue, key: "sheetID", pending: &pendingLinks)

        case .dsaProblem:
            let record = try fetchOrCreate(DSAProblemRecord.self, id: targetID) { DSAProblemRecord(id: targetID) }
            applyEnvelope(payload, to: record)
            record.title = payload.fields["title"]?.stringValue ?? record.title
            record.urlString = payload.fields["urlString"]?.stringValue ?? ""
            record.platformRaw = payload.fields["platformRaw"]?.stringValue ?? "other"
            record.difficultyRaw = payload.fields["difficultyRaw"]?.stringValue ?? "unrated"
            record.statusRaw = payload.fields["statusRaw"]?.stringValue ?? "notStarted"
            record.notesText = payload.fields["notesText"]?.stringValue ?? ""
            record.solutionApproach = payload.fields["solutionApproach"]?.stringValue ?? ""
            record.timeSpentSeconds = payload.fields["timeSpentSeconds"]?.intValue ?? 0
            record.attemptCount = payload.fields["attemptCount"]?.intValue ?? 0
            record.lastAttemptedAt = payload.fields["lastAttemptedAt"]?.dateValue
            record.solvedAt = payload.fields["solvedAt"]?.dateValue
            record.nextRevisionDate = payload.fields["nextRevisionDate"]?.dateValue
            record.tagsText = payload.fields["tagsText"]?.stringValue ?? ""
            record.importKey = payload.fields["importKey"]?.stringValue ?? ""
            record.sortOrder = payload.fields["sortOrder"]?.doubleValue ?? 0
            record.sheet = try resolveParent(DSASheetRecord.self, uuid: payload.fields["sheetID"]?.uuidValue, key: "sheetID", pending: &pendingLinks)
            record.topic = try resolveParent(DSATopicRecord.self, uuid: payload.fields["topicID"]?.uuidValue, key: "topicID", pending: &pendingLinks)

        case .revisionRecord:
            let record = try fetchOrCreate(RevisionRecordEntity.self, id: targetID) { RevisionRecordEntity(id: targetID) }
            applyEnvelope(payload, to: record)
            record.sequenceNumber = payload.fields["sequenceNumber"]?.intValue ?? 1
            record.scheduledFor = payload.fields["scheduledFor"]?.dateValue ?? Date()
            record.completedAt = payload.fields["completedAt"]?.dateValue
            record.outcomeRaw = payload.fields["outcomeRaw"]?.stringValue ?? "pending"
            record.intervalDays = payload.fields["intervalDays"]?.intValue ?? 1
            record.sortOrder = payload.fields["sortOrder"]?.doubleValue ?? 0
            record.problem = try resolveParent(DSAProblemRecord.self, uuid: payload.fields["problemID"]?.uuidValue, key: "problemID", pending: &pendingLinks)

        case .studySession:
            let record = try fetchOrCreate(StudySessionRecord.self, id: targetID) { StudySessionRecord(id: targetID) }
            applyEnvelope(payload, to: record)
            record.title = payload.fields["title"]?.stringValue ?? ""
            record.modeRaw = payload.fields["modeRaw"]?.stringValue ?? StudySessionMode.deepStudy.rawValue
            record.stateRaw = payload.fields["stateRaw"]?.stringValue ?? StudySessionState.completed.rawValue
            record.startedAt = payload.fields["startedAt"]?.dateValue ?? payload.createdAt
            record.endedAt = payload.fields["endedAt"]?.dateValue
            record.plannedBlockSeconds = payload.fields["plannedBlockSeconds"]?.intValue ?? 5400
            record.plannedBreakSeconds = payload.fields["plannedBreakSeconds"]?.intValue ?? 900
            record.plannedFocusSeconds = payload.fields["plannedFocusSeconds"]?.intValue ?? 5400
            record.targetCycles = payload.fields["targetCycles"]?.intValue ?? 1
            record.completedCycles = payload.fields["completedCycles"]?.intValue ?? 0
            record.focusedSeconds = payload.fields["focusedSeconds"]?.intValue ?? 0
            record.breakSeconds = payload.fields["breakSeconds"]?.intValue ?? 0
            record.intervalsData = payload.fields["intervalsData"]?.dataValue ?? Data()
            record.blockDistractions = payload.fields["blockDistractions"]?.boolValue ?? true
            record.breakShieldPolicyRaw = payload.fields["breakShieldPolicyRaw"]?.stringValue ?? BreakShieldPolicy.liftSessionShields.rawValue
            record.sourceRaw = payload.fields["sourceRaw"]?.stringValue ?? StudySessionSource.iphone.rawValue
            record.subjectID = payload.fields["subjectID"]?.uuidValue
            record.lectureID = payload.fields["lectureID"]?.uuidValue
            record.dsaProblemID = payload.fields["dsaProblemID"]?.uuidValue
            record.studyTaskID = payload.fields["studyTaskID"]?.uuidValue
            record.failureReason = payload.fields["failureReason"]?.stringValue

        case .focusSchedule:
            let record = try fetchOrCreate(FocusScheduleRecord.self, id: targetID) { FocusScheduleRecord(id: targetID) }
            applyEnvelope(payload, to: record)
            record.title = payload.fields["title"]?.stringValue ?? record.title
            record.modeRaw = payload.fields["modeRaw"]?.stringValue ?? StudySessionMode.deepStudy.rawValue
            record.startHour = payload.fields["startHour"]?.intValue ?? 9
            record.startMinute = payload.fields["startMinute"]?.intValue ?? 0
            record.endHour = payload.fields["endHour"]?.intValue ?? 12
            record.endMinute = payload.fields["endMinute"]?.intValue ?? 0
            record.weekdaysMask = payload.fields["weekdaysMask"]?.intValue ?? FocusScheduleDTO.allWeekdaysMask
            record.isEnabled = payload.fields["isEnabled"]?.boolValue ?? true
            record.subjectID = payload.fields["subjectID"]?.uuidValue
            record.lectureID = payload.fields["lectureID"]?.uuidValue
            record.dsaProblemID = payload.fields["dsaProblemID"]?.uuidValue

        case .progressEvent:
            let record = try fetchOrCreate(ProgressEventRecord.self, id: targetID) { ProgressEventRecord(id: targetID) }
            applyEnvelope(payload, to: record)
            record.kindRaw = payload.fields["kindRaw"]?.stringValue ?? ProgressEventKind.focusBlockCompleted.rawValue
            record.occurredAt = payload.fields["occurredAt"]?.dateValue ?? payload.createdAt
            record.calendarDayKey = payload.fields["calendarDayKey"]?.stringValue ?? ""
            record.durationSeconds = payload.fields["durationSeconds"]?.intValue ?? 0
            record.modeRaw = payload.fields["modeRaw"]?.stringValue
            record.sessionID = payload.fields["sessionID"]?.uuidValue
            record.subjectID = payload.fields["subjectID"]?.uuidValue
            record.lectureID = payload.fields["lectureID"]?.uuidValue
            record.dsaProblemID = payload.fields["dsaProblemID"]?.uuidValue
            record.studyTaskID = payload.fields["studyTaskID"]?.uuidValue
        }

        try await journalStore.setPendingParentLinks(pendingLinks, for: payload.recordName)
    }

    private func resolvePendingOrphans() async throws {
        let pendingMap = try await journalStore.pendingLinksSnapshot()
        for (recordName, links) in pendingMap {
            guard let (entityType, id) = CloudSyncEntityType.parseRecordName(recordName) else { continue }
            var remaining = links
            switch entityType {
            case .studyBoard:
                if let record = try findRecord(StudyBoardRecord.self, id: id), let subjectID = links["subjectID"], let subject = try findRecord(SubjectRecord.self, id: subjectID) {
                    record.subject = subject
                    remaining.removeValue(forKey: "subjectID")
                }
            case .boardColumn:
                if let record = try findRecord(BoardColumnRecord.self, id: id), let boardID = links["boardID"], let board = try findRecord(StudyBoardRecord.self, id: boardID) {
                    record.board = board
                    remaining.removeValue(forKey: "boardID")
                }
            case .studyItem:
                if let record = try findRecord(StudyItemRecord.self, id: id) {
                    if let boardID = links["boardID"], let board = try findRecord(StudyBoardRecord.self, id: boardID) {
                        record.board = board; remaining.removeValue(forKey: "boardID")
                    }
                    if let colID = links["columnID"], let col = try findRecord(BoardColumnRecord.self, id: colID) {
                        record.column = col; remaining.removeValue(forKey: "columnID")
                    }
                    if let taskID = links["taskID"], let task = try findRecord(StudyTaskRecord.self, id: taskID) {
                        record.task = task; remaining.removeValue(forKey: "taskID")
                    }
                }
            case .studyTask:
                if let record = try findRecord(StudyTaskRecord.self, id: id) {
                    if let sid = links["subjectID"], let s = try findRecord(SubjectRecord.self, id: sid) { record.subject = s; remaining.removeValue(forKey: "subjectID") }
                    if let lid = links["lectureID"], let l = try findRecord(LectureRecord.self, id: lid) { record.lecture = l; remaining.removeValue(forKey: "lectureID") }
                    if let pid = links["parentID"], let p = try findRecord(StudyTaskRecord.self, id: pid) { record.parent = p; remaining.removeValue(forKey: "parentID") }
                    if let cid = links["cardID"], let c = try findRecord(StudyItemRecord.self, id: cid) { record.card = c; remaining.removeValue(forKey: "cardID") }
                }
            case .lecture:
                if let record = try findRecord(LectureRecord.self, id: id), let sid = links["subjectID"], let s = try findRecord(SubjectRecord.self, id: sid) {
                    record.subject = s; remaining.removeValue(forKey: "subjectID")
                }
            case .lectureProgress:
                if let record = try findRecord(LectureProgressRecord.self, id: id), let lid = links["lectureID"], let l = try findRecord(LectureRecord.self, id: lid) {
                    record.lecture = l; l.progress = record; remaining.removeValue(forKey: "lectureID")
                }
            case .note:
                if let record = try findRecord(NoteRecord.self, id: id) {
                    if let sid = links["subjectID"], let s = try findRecord(SubjectRecord.self, id: sid) { record.subject = s; remaining.removeValue(forKey: "subjectID") }
                    if let lid = links["lectureID"], let l = try findRecord(LectureRecord.self, id: lid) { record.lecture = l; remaining.removeValue(forKey: "lectureID") }
                }
            case .noteBlock:
                if let record = try findRecord(NoteBlockRecord.self, id: id), let nid = links["noteID"], let n = try findRecord(NoteRecord.self, id: nid) {
                    record.note = n; remaining.removeValue(forKey: "noteID")
                }
            case .dsaSheet:
                if let record = try findRecord(DSASheetRecord.self, id: id), let sid = links["subjectID"], let s = try findRecord(SubjectRecord.self, id: sid) {
                    record.subject = s; remaining.removeValue(forKey: "subjectID")
                }
            case .dsaTopic:
                if let record = try findRecord(DSATopicRecord.self, id: id), let sid = links["sheetID"], let s = try findRecord(DSASheetRecord.self, id: sid) {
                    record.sheet = s; remaining.removeValue(forKey: "sheetID")
                }
            case .dsaProblem:
                if let record = try findRecord(DSAProblemRecord.self, id: id) {
                    if let sid = links["sheetID"], let s = try findRecord(DSASheetRecord.self, id: sid) { record.sheet = s; remaining.removeValue(forKey: "sheetID") }
                    if let tid = links["topicID"], let t = try findRecord(DSATopicRecord.self, id: tid) { record.topic = t; remaining.removeValue(forKey: "topicID") }
                }
            case .revisionRecord:
                if let record = try findRecord(RevisionRecordEntity.self, id: id), let pid = links["problemID"], let p = try findRecord(DSAProblemRecord.self, id: pid) {
                    record.problem = p; remaining.removeValue(forKey: "problemID")
                }
            default:
                remaining = [:]
            }
            if remaining.count != links.count {
                try await journalStore.setPendingParentLinks(remaining, for: recordName)
            }
        }
    }

    private func markLocalTombstone(entityType: CloudSyncEntityType, id: UUID, at now: Date) throws {
        switch entityType {
        case .subject: if let r = try findRecord(SubjectRecord.self, id: id) { r.isDeleted = true; r.deletedAt = now; r.updatedAt = now }
        case .studyBoard: if let r = try findRecord(StudyBoardRecord.self, id: id) { r.isDeleted = true; r.deletedAt = now; r.updatedAt = now }
        case .boardColumn: if let r = try findRecord(BoardColumnRecord.self, id: id) { r.isDeleted = true; r.deletedAt = now; r.updatedAt = now }
        case .studyItem: if let r = try findRecord(StudyItemRecord.self, id: id) { r.isDeleted = true; r.deletedAt = now; r.updatedAt = now }
        case .studyTask: if let r = try findRecord(StudyTaskRecord.self, id: id) { r.isDeleted = true; r.deletedAt = now; r.updatedAt = now }
        case .lecture: if let r = try findRecord(LectureRecord.self, id: id) { r.isDeleted = true; r.deletedAt = now; r.updatedAt = now }
        case .lectureProgress: if let r = try findRecord(LectureProgressRecord.self, id: id) { r.isDeleted = true; r.deletedAt = now; r.updatedAt = now }
        case .note: if let r = try findRecord(NoteRecord.self, id: id) { r.isDeleted = true; r.deletedAt = now; r.updatedAt = now }
        case .noteBlock: if let r = try findRecord(NoteBlockRecord.self, id: id) { r.isDeleted = true; r.deletedAt = now; r.updatedAt = now }
        case .dsaSheet: if let r = try findRecord(DSASheetRecord.self, id: id) { r.isDeleted = true; r.deletedAt = now; r.updatedAt = now }
        case .dsaTopic: if let r = try findRecord(DSATopicRecord.self, id: id) { r.isDeleted = true; r.deletedAt = now; r.updatedAt = now }
        case .dsaProblem: if let r = try findRecord(DSAProblemRecord.self, id: id) { r.isDeleted = true; r.deletedAt = now; r.updatedAt = now }
        case .revisionRecord: if let r = try findRecord(RevisionRecordEntity.self, id: id) { r.isDeleted = true; r.deletedAt = now; r.updatedAt = now }
        case .studySession: if let r = try findRecord(StudySessionRecord.self, id: id) { r.isDeleted = true; r.deletedAt = now; r.updatedAt = now }
        case .focusSettings: if let r = try findRecord(FocusSettingsRecord.self, id: id) { r.isDeleted = true; r.deletedAt = now; r.updatedAt = now }
        case .focusSchedule: if let r = try findRecord(FocusScheduleRecord.self, id: id) { r.isDeleted = true; r.deletedAt = now; r.updatedAt = now }
        case .progressEvent: if let r = try findRecord(ProgressEventRecord.self, id: id) { r.isDeleted = true; r.deletedAt = now; r.updatedAt = now }
        }
    }

    private func repairBoardDoneColumns() throws {
        let boards = try modelContext.fetch(FetchDescriptor<StudyBoardRecord>(predicate: #Predicate { $0.isDeleted == false }))
        for board in boards {
            let doneColumns = (board.columns ?? [])
                .filter { !$0.isDeleted && $0.isDoneColumn }
                .sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
            for extra in doneColumns.dropFirst() {
                extra.isDoneColumn = false
            }
        }
    }

    private func repairFocusSettingsSingleton() throws {
        let all = try modelContext.fetch(FetchDescriptor<FocusSettingsRecord>(predicate: #Predicate { $0.isDeleted == false }))
        guard all.count > 1 else { return }
        let sorted = all.sorted {
            if $0.updatedAt != $1.updatedAt { return $0.updatedAt > $1.updatedAt }
            return $0.id.uuidString < $1.id.uuidString
        }
        guard let newest = sorted.first else { return }
        for extra in sorted.dropFirst() {
            if extra.id != FocusSettingsDTO.singletonID {
                modelContext.delete(extra)
            } else {
                extra.dailyFocusGoalSeconds = newest.dailyFocusGoalSeconds
                extra.defaultSessionMinutes = newest.defaultSessionMinutes
                extra.defaultBreakMinutes = newest.defaultBreakMinutes
                extra.breakShieldPolicyRaw = newest.breakShieldPolicyRaw
                extra.strictMode = newest.strictMode
                extra.notificationsEnabled = newest.notificationsEnabled
                extra.calendarDayResetHour = newest.calendarDayResetHour
                extra.appearanceModeRaw = newest.appearanceModeRaw
                extra.updatedAt = newest.updatedAt
                modelContext.delete(newest)
                break
            }
        }
    }

    private func fetchOrCreate<T: PersistentModel>(_ type: T.Type, id: UUID, make: () -> T) throws -> T {
        if let found = try findRecord(type, id: id) {
            return found
        }
        let created = make()
        modelContext.insert(created)
        return created
    }

    private func findRecord<T: PersistentModel>(_ type: T.Type, id: UUID) throws -> T? {
        // Fetch by type without relying on keypath generic capture issues in `#Predicate`.
        let all = try modelContext.fetch(FetchDescriptor<T>())
        return all.first { record in
            if let r = record as? SubjectRecord { return r.id == id }
            if let r = record as? FocusSettingsRecord { return r.id == id }
            if let r = record as? StudyBoardRecord { return r.id == id }
            if let r = record as? BoardColumnRecord { return r.id == id }
            if let r = record as? StudyItemRecord { return r.id == id }
            if let r = record as? StudyTaskRecord { return r.id == id }
            if let r = record as? LectureRecord { return r.id == id }
            if let r = record as? LectureProgressRecord { return r.id == id }
            if let r = record as? NoteRecord { return r.id == id }
            if let r = record as? NoteBlockRecord { return r.id == id }
            if let r = record as? DSASheetRecord { return r.id == id }
            if let r = record as? DSATopicRecord { return r.id == id }
            if let r = record as? DSAProblemRecord { return r.id == id }
            if let r = record as? RevisionRecordEntity { return r.id == id }
            if let r = record as? StudySessionRecord { return r.id == id }
            if let r = record as? FocusScheduleRecord { return r.id == id }
            if let r = record as? ProgressEventRecord { return r.id == id }
            return false
        }
    }

    private func resolveParent<T: PersistentModel>(
        _ type: T.Type,
        uuid: UUID?,
        key: String,
        pending: inout [String: UUID]
    ) throws -> T? {
        guard let uuid else { return nil }
        if let parent = try findRecord(type, id: uuid) {
            return parent
        }
        pending[key] = uuid
        return nil
    }

    private func applyEnvelope(_ payload: CloudSyncRecordPayload, to record: AnyObject) {
        if let r = record as? SubjectRecord {
            r.createdAt = payload.createdAt; r.updatedAt = payload.updatedAt; r.schemaVersion = payload.schemaVersion; r.isDeleted = payload.isDeleted; r.deletedAt = payload.deletedAt; r.originDeviceID = payload.originDeviceID
        } else if let r = record as? FocusSettingsRecord {
            r.createdAt = payload.createdAt; r.updatedAt = payload.updatedAt; r.schemaVersion = payload.schemaVersion; r.isDeleted = payload.isDeleted; r.deletedAt = payload.deletedAt; r.originDeviceID = payload.originDeviceID
        } else if let r = record as? StudyBoardRecord {
            r.createdAt = payload.createdAt; r.updatedAt = payload.updatedAt; r.schemaVersion = payload.schemaVersion; r.isDeleted = payload.isDeleted; r.deletedAt = payload.deletedAt; r.originDeviceID = payload.originDeviceID
        } else if let r = record as? BoardColumnRecord {
            r.createdAt = payload.createdAt; r.updatedAt = payload.updatedAt; r.schemaVersion = payload.schemaVersion; r.isDeleted = payload.isDeleted; r.deletedAt = payload.deletedAt; r.originDeviceID = payload.originDeviceID
        } else if let r = record as? StudyItemRecord {
            r.createdAt = payload.createdAt; r.updatedAt = payload.updatedAt; r.schemaVersion = payload.schemaVersion; r.isDeleted = payload.isDeleted; r.deletedAt = payload.deletedAt; r.originDeviceID = payload.originDeviceID
        } else if let r = record as? StudyTaskRecord {
            r.createdAt = payload.createdAt; r.updatedAt = payload.updatedAt; r.schemaVersion = payload.schemaVersion; r.isDeleted = payload.isDeleted; r.deletedAt = payload.deletedAt; r.originDeviceID = payload.originDeviceID
        } else if let r = record as? LectureRecord {
            r.createdAt = payload.createdAt; r.updatedAt = payload.updatedAt; r.schemaVersion = payload.schemaVersion; r.isDeleted = payload.isDeleted; r.deletedAt = payload.deletedAt; r.originDeviceID = payload.originDeviceID
        } else if let r = record as? LectureProgressRecord {
            r.createdAt = payload.createdAt; r.updatedAt = payload.updatedAt; r.schemaVersion = payload.schemaVersion; r.isDeleted = payload.isDeleted; r.deletedAt = payload.deletedAt; r.originDeviceID = payload.originDeviceID
        } else if let r = record as? NoteRecord {
            r.createdAt = payload.createdAt; r.updatedAt = payload.updatedAt; r.schemaVersion = payload.schemaVersion; r.isDeleted = payload.isDeleted; r.deletedAt = payload.deletedAt; r.originDeviceID = payload.originDeviceID
        } else if let r = record as? NoteBlockRecord {
            r.createdAt = payload.createdAt; r.updatedAt = payload.updatedAt; r.schemaVersion = payload.schemaVersion; r.isDeleted = payload.isDeleted; r.deletedAt = payload.deletedAt; r.originDeviceID = payload.originDeviceID
        } else if let r = record as? DSASheetRecord {
            r.createdAt = payload.createdAt; r.updatedAt = payload.updatedAt; r.schemaVersion = payload.schemaVersion; r.isDeleted = payload.isDeleted; r.deletedAt = payload.deletedAt; r.originDeviceID = payload.originDeviceID
        } else if let r = record as? DSATopicRecord {
            r.createdAt = payload.createdAt; r.updatedAt = payload.updatedAt; r.schemaVersion = payload.schemaVersion; r.isDeleted = payload.isDeleted; r.deletedAt = payload.deletedAt; r.originDeviceID = payload.originDeviceID
        } else if let r = record as? DSAProblemRecord {
            r.createdAt = payload.createdAt; r.updatedAt = payload.updatedAt; r.schemaVersion = payload.schemaVersion; r.isDeleted = payload.isDeleted; r.deletedAt = payload.deletedAt; r.originDeviceID = payload.originDeviceID
        } else if let r = record as? RevisionRecordEntity {
            r.createdAt = payload.createdAt; r.updatedAt = payload.updatedAt; r.schemaVersion = payload.schemaVersion; r.isDeleted = payload.isDeleted; r.deletedAt = payload.deletedAt; r.originDeviceID = payload.originDeviceID
        } else if let r = record as? StudySessionRecord {
            r.createdAt = payload.createdAt; r.updatedAt = payload.updatedAt; r.schemaVersion = payload.schemaVersion; r.isDeleted = payload.isDeleted; r.deletedAt = payload.deletedAt; r.originDeviceID = payload.originDeviceID
        } else if let r = record as? FocusScheduleRecord {
            r.createdAt = payload.createdAt; r.updatedAt = payload.updatedAt; r.schemaVersion = payload.schemaVersion; r.isDeleted = payload.isDeleted; r.deletedAt = payload.deletedAt; r.originDeviceID = payload.originDeviceID
        } else if let r = record as? ProgressEventRecord {
            r.createdAt = payload.createdAt; r.updatedAt = payload.updatedAt; r.schemaVersion = payload.schemaVersion; r.isDeleted = payload.isDeleted; r.deletedAt = payload.deletedAt; r.originDeviceID = payload.originDeviceID
        }
    }

    // MARK: - Encoders

    private func encodeSubject(_ r: SubjectRecord) -> CloudSyncRecordPayload {
        var f: [String: CloudSyncValue] = [
            "name": .string(r.name),
            "details": .string(r.details),
            "colorToken": .string(r.colorToken),
            "symbolName": .string(r.symbolName),
            "priorityRaw": .string(r.priorityRaw),
            "sortOrder": .double(r.sortOrder),
            "isArchived": .bool(r.isArchived),
        ]
        if let d = r.targetCompletionDate { f["targetCompletionDate"] = .date(d) }
        if let h = r.targetStudyHours { f["targetStudyHours"] = .double(h) }
        return payload(id: r.id, type: .subject, createdAt: r.createdAt, updatedAt: r.updatedAt, schemaVersion: r.schemaVersion, isDeleted: r.isDeleted, deletedAt: r.deletedAt, originDeviceID: r.originDeviceID, fields: f)
    }

    private func encodeFocusSettings(_ r: FocusSettingsRecord) -> CloudSyncRecordPayload {
        payload(
            id: r.id,
            type: .focusSettings,
            createdAt: r.createdAt,
            updatedAt: r.updatedAt,
            schemaVersion: r.schemaVersion,
            isDeleted: r.isDeleted,
            deletedAt: r.deletedAt,
            originDeviceID: r.originDeviceID,
            fields: [
                "dailyFocusGoalSeconds": .int64(Int64(r.dailyFocusGoalSeconds)),
                "defaultSessionMinutes": .int64(Int64(r.defaultSessionMinutes)),
                "defaultBreakMinutes": .int64(Int64(r.defaultBreakMinutes)),
                "breakShieldPolicyRaw": .string(r.breakShieldPolicyRaw),
                "strictMode": .bool(r.strictMode),
                "notificationsEnabled": .bool(r.notificationsEnabled),
                "calendarDayResetHour": .int64(Int64(r.calendarDayResetHour)),
                "appearanceModeRaw": .string(r.appearanceModeRaw),
                "themeColorRaw": .string(r.themeColorRaw),
                "fontScaleRaw": .string(r.fontScaleRaw),
                "showTimerSeconds": .bool(r.showTimerSeconds),
                "hapticsEnabled": .bool(r.hapticsEnabled),
                "autoBlockOnFocusStart": .bool(r.autoBlockOnFocusStart),
                "revisionPresetRaw": .string(r.revisionPresetRaw),
            ]
        )
    }

    private func encodeStudyBoard(_ r: StudyBoardRecord) -> CloudSyncRecordPayload {
        var f: [String: CloudSyncValue] = [
            "title": .string(r.title),
            "defaultViewRaw": .string(r.defaultViewRaw),
            "sortOrder": .double(r.sortOrder),
            "isArchived": .bool(r.isArchived),
        ]
        if let sid = r.subject?.id { f["subjectID"] = .uuidString(sid.uuidString) }
        return payload(id: r.id, type: .studyBoard, createdAt: r.createdAt, updatedAt: r.updatedAt, schemaVersion: r.schemaVersion, isDeleted: r.isDeleted, deletedAt: r.deletedAt, originDeviceID: r.originDeviceID, fields: f)
    }

    private func encodeBoardColumn(_ r: BoardColumnRecord) -> CloudSyncRecordPayload {
        var f: [String: CloudSyncValue] = [
            "title": .string(r.title),
            "kindRaw": .string(r.kindRaw),
            "isDoneColumn": .bool(r.isDoneColumn),
            "sortOrder": .double(r.sortOrder),
        ]
        if let bid = r.board?.id { f["boardID"] = .uuidString(bid.uuidString) }
        return payload(id: r.id, type: .boardColumn, createdAt: r.createdAt, updatedAt: r.updatedAt, schemaVersion: r.schemaVersion, isDeleted: r.isDeleted, deletedAt: r.deletedAt, originDeviceID: r.originDeviceID, fields: f)
    }

    private func encodeStudyItem(_ r: StudyItemRecord) -> CloudSyncRecordPayload {
        var f: [String: CloudSyncValue] = [
            "title": .string(r.title),
            "details": .string(r.details),
            "kindRaw": .string(r.kindRaw),
            "priorityRaw": .string(r.priorityRaw),
            "tagsText": .string(r.tagsText),
            "sortOrder": .double(r.sortOrder),
        ]
        if let bid = r.board?.id { f["boardID"] = .uuidString(bid.uuidString) }
        if let cid = r.column?.id { f["columnID"] = .uuidString(cid.uuidString) }
        if let tid = r.task?.id { f["taskID"] = .uuidString(tid.uuidString) }
        return payload(id: r.id, type: .studyItem, createdAt: r.createdAt, updatedAt: r.updatedAt, schemaVersion: r.schemaVersion, isDeleted: r.isDeleted, deletedAt: r.deletedAt, originDeviceID: r.originDeviceID, fields: f)
    }

    private func encodeStudyTask(_ r: StudyTaskRecord) -> CloudSyncRecordPayload {
        var f: [String: CloudSyncValue] = [
            "title": .string(r.title),
            "isCompleted": .bool(r.isCompleted),
            "plannedMinutes": .int64(Int64(r.plannedMinutes)),
            "priorityRaw": .string(r.priorityRaw),
            "sortOrder": .double(r.sortOrder),
        ]
        if let d = r.completedAt { f["completedAt"] = .date(d) }
        if let d = r.dueDate { f["dueDate"] = .date(d) }
        if let id = r.subject?.id { f["subjectID"] = .uuidString(id.uuidString) }
        if let id = r.lecture?.id { f["lectureID"] = .uuidString(id.uuidString) }
        if let id = r.parent?.id { f["parentID"] = .uuidString(id.uuidString) }
        if let id = r.card?.id { f["cardID"] = .uuidString(id.uuidString) }
        return payload(id: r.id, type: .studyTask, createdAt: r.createdAt, updatedAt: r.updatedAt, schemaVersion: r.schemaVersion, isDeleted: r.isDeleted, deletedAt: r.deletedAt, originDeviceID: r.originDeviceID, fields: f)
    }

    private func encodeLecture(_ r: LectureRecord) -> CloudSyncRecordPayload {
        var f: [String: CloudSyncValue] = [
            "canonicalURL": .string(r.canonicalURL),
            "originalURL": .string(r.originalURL),
            "videoID": .string(r.videoID),
            "title": .string(r.title),
            "channelName": .string(r.channelName),
            "channelURL": .string(r.channelURL),
            "thumbnailURL": .string(r.thumbnailURL),
            "priorityRaw": .string(r.priorityRaw),
            "metadataStatusRaw": .string(r.metadataStatusRaw),
            "sortOrder": .double(r.sortOrder),
            "seriesTitle": .string(r.seriesTitle),
        ]
        if let d = r.durationSeconds { f["durationSeconds"] = .int64(Int64(d)) }
        if let d = r.metadataFetchedAt { f["metadataFetchedAt"] = .date(d) }
        if let id = r.subject?.id { f["subjectID"] = .uuidString(id.uuidString) }
        return payload(id: r.id, type: .lecture, createdAt: r.createdAt, updatedAt: r.updatedAt, schemaVersion: r.schemaVersion, isDeleted: r.isDeleted, deletedAt: r.deletedAt, originDeviceID: r.originDeviceID, fields: f)
    }

    private func encodeLectureProgress(_ r: LectureProgressRecord) -> CloudSyncRecordPayload {
        var f: [String: CloudSyncValue] = [
            "lastPositionSeconds": .int64(Int64(r.lastPositionSeconds)),
            "watchedRangesData": .bytes(r.watchedRangesData),
            "watchedSeconds": .int64(Int64(r.watchedSeconds)),
            "isMarkedComplete": .bool(r.isMarkedComplete),
            "sortOrder": .double(r.sortOrder),
        ]
        if let d = r.lastWatchedAt { f["lastWatchedAt"] = .date(d) }
        if let id = r.lecture?.id { f["lectureID"] = .uuidString(id.uuidString) }
        return payload(id: r.id, type: .lectureProgress, createdAt: r.createdAt, updatedAt: r.updatedAt, schemaVersion: r.schemaVersion, isDeleted: r.isDeleted, deletedAt: r.deletedAt, originDeviceID: r.originDeviceID, fields: f)
    }

    private func encodeNote(_ r: NoteRecord) -> CloudSyncRecordPayload {
        var f: [String: CloudSyncValue] = [
            "title": .string(r.title),
            "isPinned": .bool(r.isPinned),
            "previewText": .string(r.previewText),
            "sortOrder": .double(r.sortOrder),
        ]
        if let id = r.subject?.id { f["subjectID"] = .uuidString(id.uuidString) }
        if let id = r.lecture?.id { f["lectureID"] = .uuidString(id.uuidString) }
        return payload(id: r.id, type: .note, createdAt: r.createdAt, updatedAt: r.updatedAt, schemaVersion: r.schemaVersion, isDeleted: r.isDeleted, deletedAt: r.deletedAt, originDeviceID: r.originDeviceID, fields: f)
    }

    private func encodeNoteBlock(_ r: NoteBlockRecord) -> CloudSyncRecordPayload {
        var f: [String: CloudSyncValue] = [
            "kindRaw": .string(r.kindRaw),
            "text": .string(r.text),
            "isChecked": .bool(r.isChecked),
            "indentLevel": .int64(Int64(r.indentLevel)),
            "sortOrder": .double(r.sortOrder),
        ]
        if let ts = r.lectureTimestampSeconds { f["lectureTimestampSeconds"] = .int64(Int64(ts)) }
        if let id = r.note?.id { f["noteID"] = .uuidString(id.uuidString) }
        return payload(id: r.id, type: .noteBlock, createdAt: r.createdAt, updatedAt: r.updatedAt, schemaVersion: r.schemaVersion, isDeleted: r.isDeleted, deletedAt: r.deletedAt, originDeviceID: r.originDeviceID, fields: f)
    }

    private func encodeDSASheet(_ r: DSASheetRecord) -> CloudSyncRecordPayload {
        var f: [String: CloudSyncValue] = [
            "name": .string(r.name),
            "details": .string(r.details),
            "sourceLabel": .string(r.sourceLabel),
            "sortOrder": .double(r.sortOrder),
            "isArchived": .bool(r.isArchived),
        ]
        if let d = r.targetCompletionDate { f["targetCompletionDate"] = .date(d) }
        if let d = r.importedAt { f["importedAt"] = .date(d) }
        if let id = r.subject?.id { f["subjectID"] = .uuidString(id.uuidString) }
        return payload(id: r.id, type: .dsaSheet, createdAt: r.createdAt, updatedAt: r.updatedAt, schemaVersion: r.schemaVersion, isDeleted: r.isDeleted, deletedAt: r.deletedAt, originDeviceID: r.originDeviceID, fields: f)
    }

    private func encodeDSATopic(_ r: DSATopicRecord) -> CloudSyncRecordPayload {
        var f: [String: CloudSyncValue] = [
            "name": .string(r.name),
            "sortOrder": .double(r.sortOrder),
        ]
        if let id = r.sheet?.id { f["sheetID"] = .uuidString(id.uuidString) }
        return payload(id: r.id, type: .dsaTopic, createdAt: r.createdAt, updatedAt: r.updatedAt, schemaVersion: r.schemaVersion, isDeleted: r.isDeleted, deletedAt: r.deletedAt, originDeviceID: r.originDeviceID, fields: f)
    }

    private func encodeDSAProblem(_ r: DSAProblemRecord) -> CloudSyncRecordPayload {
        var f: [String: CloudSyncValue] = [
            "title": .string(r.title),
            "urlString": .string(r.urlString),
            "platformRaw": .string(r.platformRaw),
            "difficultyRaw": .string(r.difficultyRaw),
            "statusRaw": .string(r.statusRaw),
            "notesText": .string(r.notesText),
            "solutionApproach": .string(r.solutionApproach),
            "timeSpentSeconds": .int64(Int64(r.timeSpentSeconds)),
            "attemptCount": .int64(Int64(r.attemptCount)),
            "tagsText": .string(r.tagsText),
            "importKey": .string(r.importKey),
            "sortOrder": .double(r.sortOrder),
        ]
        if let d = r.lastAttemptedAt { f["lastAttemptedAt"] = .date(d) }
        if let d = r.solvedAt { f["solvedAt"] = .date(d) }
        if let d = r.nextRevisionDate { f["nextRevisionDate"] = .date(d) }
        if let id = r.sheet?.id { f["sheetID"] = .uuidString(id.uuidString) }
        if let id = r.topic?.id { f["topicID"] = .uuidString(id.uuidString) }
        return payload(id: r.id, type: .dsaProblem, createdAt: r.createdAt, updatedAt: r.updatedAt, schemaVersion: r.schemaVersion, isDeleted: r.isDeleted, deletedAt: r.deletedAt, originDeviceID: r.originDeviceID, fields: f)
    }

    private func encodeRevisionRecord(_ r: RevisionRecordEntity) -> CloudSyncRecordPayload {
        var f: [String: CloudSyncValue] = [
            "sequenceNumber": .int64(Int64(r.sequenceNumber)),
            "scheduledFor": .date(r.scheduledFor),
            "outcomeRaw": .string(r.outcomeRaw),
            "intervalDays": .int64(Int64(r.intervalDays)),
            "sortOrder": .double(r.sortOrder),
        ]
        if let d = r.completedAt { f["completedAt"] = .date(d) }
        if let id = r.problem?.id { f["problemID"] = .uuidString(id.uuidString) }
        return payload(id: r.id, type: .revisionRecord, createdAt: r.createdAt, updatedAt: r.updatedAt, schemaVersion: r.schemaVersion, isDeleted: r.isDeleted, deletedAt: r.deletedAt, originDeviceID: r.originDeviceID, fields: f)
    }

    private func encodeStudySession(_ r: StudySessionRecord) -> CloudSyncRecordPayload {
        var f: [String: CloudSyncValue] = [
            "title": .string(r.title),
            "modeRaw": .string(r.modeRaw),
            "stateRaw": .string(r.stateRaw),
            "startedAt": .date(r.startedAt),
            "plannedBlockSeconds": .int64(Int64(r.plannedBlockSeconds)),
            "plannedBreakSeconds": .int64(Int64(r.plannedBreakSeconds)),
            "plannedFocusSeconds": .int64(Int64(r.plannedFocusSeconds)),
            "targetCycles": .int64(Int64(r.targetCycles)),
            "completedCycles": .int64(Int64(r.completedCycles)),
            "focusedSeconds": .int64(Int64(r.focusedSeconds)),
            "breakSeconds": .int64(Int64(r.breakSeconds)),
            "intervalsData": .bytes(r.intervalsData),
            "blockDistractions": .bool(r.blockDistractions),
            "breakShieldPolicyRaw": .string(r.breakShieldPolicyRaw),
            "sourceRaw": .string(r.sourceRaw),
        ]
        if let d = r.endedAt { f["endedAt"] = .date(d) }
        if let id = r.subjectID { f["subjectID"] = .uuidString(id.uuidString) }
        if let id = r.lectureID { f["lectureID"] = .uuidString(id.uuidString) }
        if let id = r.dsaProblemID { f["dsaProblemID"] = .uuidString(id.uuidString) }
        if let id = r.studyTaskID { f["studyTaskID"] = .uuidString(id.uuidString) }
        if let reason = r.failureReason { f["failureReason"] = .string(reason) }
        return payload(id: r.id, type: .studySession, createdAt: r.createdAt, updatedAt: r.updatedAt, schemaVersion: r.schemaVersion, isDeleted: r.isDeleted, deletedAt: r.deletedAt, originDeviceID: r.originDeviceID, fields: f)
    }

    private func encodeFocusSchedule(_ r: FocusScheduleRecord) -> CloudSyncRecordPayload {
        var f: [String: CloudSyncValue] = [
            "title": .string(r.title),
            "modeRaw": .string(r.modeRaw),
            "startHour": .int64(Int64(r.startHour)),
            "startMinute": .int64(Int64(r.startMinute)),
            "endHour": .int64(Int64(r.endHour)),
            "endMinute": .int64(Int64(r.endMinute)),
            "weekdaysMask": .int64(Int64(r.weekdaysMask)),
            "isEnabled": .bool(r.isEnabled),
        ]
        if let id = r.subjectID { f["subjectID"] = .uuidString(id.uuidString) }
        if let id = r.lectureID { f["lectureID"] = .uuidString(id.uuidString) }
        if let id = r.dsaProblemID { f["dsaProblemID"] = .uuidString(id.uuidString) }
        return payload(id: r.id, type: .focusSchedule, createdAt: r.createdAt, updatedAt: r.updatedAt, schemaVersion: r.schemaVersion, isDeleted: r.isDeleted, deletedAt: r.deletedAt, originDeviceID: r.originDeviceID, fields: f)
    }

    private func encodeProgressEvent(_ r: ProgressEventRecord) -> CloudSyncRecordPayload {
        var f: [String: CloudSyncValue] = [
            "kindRaw": .string(r.kindRaw),
            "occurredAt": .date(r.occurredAt),
            "calendarDayKey": .string(r.calendarDayKey),
            "durationSeconds": .int64(Int64(r.durationSeconds)),
        ]
        if let mode = r.modeRaw { f["modeRaw"] = .string(mode) }
        if let id = r.sessionID { f["sessionID"] = .uuidString(id.uuidString) }
        if let id = r.subjectID { f["subjectID"] = .uuidString(id.uuidString) }
        if let id = r.lectureID { f["lectureID"] = .uuidString(id.uuidString) }
        if let id = r.dsaProblemID { f["dsaProblemID"] = .uuidString(id.uuidString) }
        if let id = r.studyTaskID { f["studyTaskID"] = .uuidString(id.uuidString) }
        return payload(id: r.id, type: .progressEvent, createdAt: r.createdAt, updatedAt: r.updatedAt, schemaVersion: r.schemaVersion, isDeleted: r.isDeleted, deletedAt: r.deletedAt, originDeviceID: r.originDeviceID, fields: f)
    }

    private func payload(
        id: UUID,
        type: CloudSyncEntityType,
        createdAt: Date,
        updatedAt: Date,
        schemaVersion: Int,
        isDeleted: Bool,
        deletedAt: Date?,
        originDeviceID: String,
        fields: [String: CloudSyncValue]
    ) -> CloudSyncRecordPayload {
        CloudSyncRecordPayload(
            id: id,
            entityType: type,
            schemaVersion: schemaVersion,
            createdAt: createdAt,
            updatedAt: updatedAt,
            isDeleted: isDeleted,
            deletedAt: deletedAt,
            originDeviceID: originDeviceID.isEmpty ? self.originDeviceID : originDeviceID,
            fields: fields
        )
    }

    private func saveContext() throws {
        guard modelContext.hasChanges else { return }
        try modelContext.save()
    }
}
