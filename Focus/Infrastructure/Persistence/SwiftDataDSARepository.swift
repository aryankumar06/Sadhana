import FocusCore
import Foundation
import SwiftData

/// SwiftData-backed local-first repository for DSA sheets, topics, problems, revisions, and CSV import.
actor SwiftDataDSARepository: ModelActor, DSARepository {
    nonisolated let modelContainer: ModelContainer
    nonisolated let modelExecutor: any ModelExecutor

    private let clock: any FocusClock
    private let originDeviceID: String

    init(
        modelContainer: ModelContainer,
        clock: any FocusClock = SystemFocusClock(),
        originDeviceID: String = OriginDeviceIdentifier.current()
    ) {
        self.modelContainer = modelContainer
        let context = ModelContext(modelContainer)
        self.modelExecutor = DefaultSerialModelExecutor(modelContext: context)
        self.clock = clock
        self.originDeviceID = originDeviceID
    }

    // MARK: - Sheets

    func fetchSheetSummaries(includeArchived: Bool) async throws -> [DSASheetSummary] {
        let now = clock.now
        let sheets = try fetch(FetchDescriptor<DSASheetRecord>(predicate: #Predicate { $0.isDeleted == false }))
            .filter { includeArchived || !$0.isArchived }
            .sorted(by: PersistenceRecordHelpers.sortByOrderThenID)

        return sheets.map { sheet in
            let activeTopics = (sheet.topics ?? []).filter { !$0.isDeleted }
            let activeProblems = (sheet.problems ?? []).filter { !$0.isDeleted }.map(Self.mapProblem)
            let solved = activeProblems.filter { $0.status == .solved }.count
            let mastered = activeProblems.filter { $0.status == .mastered }.count
            let needsRevision = activeProblems.filter { $0.status == .needsRevision }.count
            let dueRevisions = activeProblems.filter { $0.isRevisionDue(asOf: now) }.count
            let totalSeconds = activeProblems.reduce(0) { $0 + $1.timeSpentSeconds }

            return DSASheetSummary(
                sheet: Self.mapSheet(sheet),
                totalProblems: activeProblems.count,
                solvedProblems: solved,
                masteredProblems: mastered,
                needsRevisionProblems: needsRevision,
                dueRevisionsCount: dueRevisions,
                topicCount: activeTopics.count,
                totalPracticeSeconds: totalSeconds
            )
        }
    }

    func fetchSheet(id: UUID) async throws -> DSASheetDTO? {
        try findActiveSheet(id: id).map(Self.mapSheet)
    }

    func createSheet(_ input: CreateDSASheetInput) async throws -> DSASheetDTO {
        let name = input.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            throw StudyWorkspaceError.emptyTitle(entity: "DSA Sheet")
        }

        let subject: SubjectRecord?
        if let subjectID = input.subjectID {
            guard let found = try findActiveSubject(id: subjectID) else {
                throw StudyWorkspaceError.notFound(entity: "Subject", id: subjectID)
            }
            subject = found
        } else {
            subject = nil
        }

        let now = clock.now
        let existing = try fetch(FetchDescriptor<DSASheetRecord>(predicate: #Predicate { $0.isDeleted == false }))
        let maxOrder = existing.map(\.sortOrder).max()
        let sheet = DSASheetRecord(
            createdAt: now,
            updatedAt: now,
            originDeviceID: originDeviceID,
            name: name,
            details: input.details.trimmingCharacters(in: .whitespacesAndNewlines),
            sourceLabel: input.sourceLabel.trimmingCharacters(in: .whitespacesAndNewlines),
            targetCompletionDate: input.targetCompletionDate,
            sortOrder: SortOrderCalculator.nextOrder(after: maxOrder),
            subject: subject
        )
        modelContext.insert(sheet)
        try saveContext()
        return Self.mapSheet(sheet)
    }

    func updateSheet(_ input: UpdateDSASheetInput) async throws -> DSASheetDTO {
        let name = input.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            throw StudyWorkspaceError.emptyTitle(entity: "DSA Sheet")
        }
        guard let sheet = try findActiveSheet(id: input.id) else {
            throw StudyWorkspaceError.notFound(entity: "DSA Sheet", id: input.id)
        }

        if let subjectID = input.subjectID {
            guard let found = try findActiveSubject(id: subjectID) else {
                throw StudyWorkspaceError.notFound(entity: "Subject", id: subjectID)
            }
            sheet.subject = found
        } else {
            sheet.subject = nil
        }

        sheet.name = name
        sheet.details = input.details.trimmingCharacters(in: .whitespacesAndNewlines)
        sheet.sourceLabel = input.sourceLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        sheet.targetCompletionDate = input.targetCompletionDate
        sheet.isArchived = input.isArchived
        PersistenceRecordHelpers.touch(sheet, at: clock.now, originDeviceID: originDeviceID)
        try saveContext()
        return Self.mapSheet(sheet)
    }

    func deleteSheet(id: UUID) async throws {
        guard let sheet = try findActiveSheet(id: id) else {
            throw StudyWorkspaceError.notFound(entity: "DSA Sheet", id: id)
        }
        PersistenceRecordHelpers.tombstoneDSASheetTree(sheet, at: clock.now, originDeviceID: originDeviceID)
        try saveContext()
    }

    // MARK: - Topics

    func fetchTopics(sheetID: UUID) async throws -> [DSATopicDTO] {
        let topics = try fetch(FetchDescriptor<DSATopicRecord>(predicate: #Predicate { $0.isDeleted == false }))
            .filter { $0.sheet?.id == sheetID }
            .sorted(by: PersistenceRecordHelpers.sortByOrderThenID)
        return topics.map(Self.mapTopic)
    }

    func createTopic(sheetID: UUID, name: String) async throws -> DSATopicDTO {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw StudyWorkspaceError.emptyTitle(entity: "Topic")
        }
        guard let sheet = try findActiveSheet(id: sheetID) else {
            throw StudyWorkspaceError.notFound(entity: "DSA Sheet", id: sheetID)
        }

        let existing = (sheet.topics ?? []).filter { !$0.isDeleted }
        if let duplicate = existing.first(where: {
            $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == trimmed.lowercased()
        }) {
            return Self.mapTopic(duplicate)
        }

        let now = clock.now
        let maxOrder = existing.map(\.sortOrder).max()
        let topic = DSATopicRecord(
            createdAt: now,
            updatedAt: now,
            originDeviceID: originDeviceID,
            name: trimmed,
            sortOrder: SortOrderCalculator.nextOrder(after: maxOrder),
            sheet: sheet
        )
        modelContext.insert(topic)
        try saveContext()
        return Self.mapTopic(topic)
    }

    func deleteTopic(id: UUID) async throws {
        guard let topic = try findActiveTopic(id: id) else {
            throw StudyWorkspaceError.notFound(entity: "Topic", id: id)
        }
        let now = clock.now
        for problem in (topic.problems ?? []) where !problem.isDeleted {
            problem.topic = nil
            PersistenceRecordHelpers.touch(problem, at: now, originDeviceID: originDeviceID)
        }
        PersistenceRecordHelpers.tombstone(topic, at: now, originDeviceID: originDeviceID)
        try saveContext()
    }

    // MARK: - Problems

    func fetchProblems(sheetID: UUID?) async throws -> [DSAProblemDTO] {
        let problems = try fetch(FetchDescriptor<DSAProblemRecord>(predicate: #Predicate { $0.isDeleted == false }))
            .filter { sheetID == nil || $0.sheet?.id == sheetID }
            .sorted(by: PersistenceRecordHelpers.sortByOrderThenID)
        return problems.map(Self.mapProblem)
    }

    func fetchProblem(id: UUID) async throws -> DSAProblemDTO? {
        try findActiveProblem(id: id).map(Self.mapProblem)
    }

    func createProblem(_ input: CreateDSAProblemInput) async throws -> DSAProblemDTO {
        let title = input.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else {
            throw StudyWorkspaceError.emptyTitle(entity: "Problem")
        }
        guard let sheet = try findActiveSheet(id: input.sheetID) else {
            throw StudyWorkspaceError.notFound(entity: "DSA Sheet", id: input.sheetID)
        }

        let topic: DSATopicRecord?
        if let topicID = input.topicID {
            guard let found = try findActiveTopic(id: topicID), found.sheet?.id == sheet.id else {
                throw StudyWorkspaceError.notFound(entity: "Topic", id: topicID)
            }
            topic = found
        } else {
            topic = nil
        }

        let validatedURL = DSACSVImporter.validatedHTTPSURL(input.urlString) ?? ""
        let resolvedPlatform = input.platform ?? DSAPlatform.detect(fromURLString: validatedURL)
        let importKey = DSACSVImporter.makeImportKey(
            title: title,
            topicName: topic?.name ?? "",
            urlString: validatedURL
        )
        let now = clock.now
        let maxOrder = (sheet.problems ?? []).filter { !$0.isDeleted }.map(\.sortOrder).max()
        let solvedAt = input.status.isSolvedOrMastered ? now : nil

        let problem = DSAProblemRecord(
            createdAt: now,
            updatedAt: now,
            originDeviceID: originDeviceID,
            title: title,
            urlString: validatedURL,
            platformRaw: resolvedPlatform.rawValue,
            difficultyRaw: input.difficulty.rawValue,
            statusRaw: input.status.rawValue,
            notesText: input.notesText.trimmingCharacters(in: .whitespacesAndNewlines),
            solutionApproach: input.solutionApproach.trimmingCharacters(in: .whitespacesAndNewlines),
            solvedAt: solvedAt,
            tagsText: SortOrderCalculator.formatTags(input.tags),
            importKey: importKey,
            sortOrder: SortOrderCalculator.nextOrder(after: maxOrder),
            sheet: sheet,
            topic: topic
        )
        modelContext.insert(problem)
        try saveContext()
        return Self.mapProblem(problem)
    }

    func updateProblem(_ input: UpdateDSAProblemInput) async throws -> DSAProblemDTO {
        let title = input.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else {
            throw StudyWorkspaceError.emptyTitle(entity: "Problem")
        }
        guard let problem = try findActiveProblem(id: input.id) else {
            throw StudyWorkspaceError.notFound(entity: "Problem", id: input.id)
        }

        let topic: DSATopicRecord?
        if let topicID = input.topicID {
            guard let found = try findActiveTopic(id: topicID), found.sheet?.id == problem.sheet?.id else {
                throw StudyWorkspaceError.notFound(entity: "Topic", id: topicID)
            }
            topic = found
        } else {
            topic = nil
        }

        let now = clock.now
        let validatedURL = DSACSVImporter.validatedHTTPSURL(input.urlString) ?? ""
        let resolvedPlatform = input.platform == .other ? DSAPlatform.detect(fromURLString: validatedURL) : input.platform

        problem.title = title
        problem.topic = topic
        problem.urlString = validatedURL
        problem.platformRaw = resolvedPlatform.rawValue
        problem.difficultyRaw = input.difficulty.rawValue
        problem.statusRaw = input.status.rawValue
        problem.notesText = input.notesText
        problem.solutionApproach = input.solutionApproach
        problem.tagsText = SortOrderCalculator.formatTags(input.tags)
        problem.importKey = DSACSVImporter.makeImportKey(
            title: title,
            topicName: topic?.name ?? "",
            urlString: validatedURL
        )

        if input.status.isSolvedOrMastered && problem.solvedAt == nil {
            problem.solvedAt = now
        }
        PersistenceRecordHelpers.touch(problem, at: now, originDeviceID: originDeviceID)
        try saveContext()
        return Self.mapProblem(problem)
    }

    func recordPractice(
        problemID: UUID,
        additionalSeconds: Int,
        incrementAttempt: Bool,
        newStatus: DSAProblemStatus?
    ) async throws -> DSAProblemDTO {
        guard let problem = try findActiveProblem(id: problemID) else {
            throw StudyWorkspaceError.notFound(entity: "Problem", id: problemID)
        }

        let now = clock.now
        problem.timeSpentSeconds += max(0, additionalSeconds)
        if incrementAttempt {
            problem.attemptCount += 1
        }
        problem.lastAttemptedAt = now

        if let newStatus {
            problem.statusRaw = newStatus.rawValue
            if newStatus.isSolvedOrMastered && problem.solvedAt == nil {
                problem.solvedAt = now
            }
            if newStatus == .solved || newStatus == .needsRevision {
                let hasPending = (problem.revisions ?? []).contains {
                    !$0.isDeleted && $0.completedAt == nil && $0.outcomeRaw == RevisionOutcome.pending.rawValue
                }
                if !hasPending && problem.nextRevisionDate == nil {
                    let nextSeq = ((problem.revisions ?? []).filter { !$0.isDeleted }.map(\.sequenceNumber).max() ?? 0) + 1
                    let firstInterval = DSARevisionScheduler.defaultIntervals[0]
                    let scheduled = Calendar.current.date(
                        byAdding: .day,
                        value: firstInterval,
                        to: Calendar.current.startOfDay(for: now)
                    ) ?? now.addingTimeInterval(TimeInterval(firstInterval * 86_400))
                    let revID = DSARevisionScheduler.deterministicRevisionID(problemID: problem.id, sequenceNumber: nextSeq)
                    let rev = RevisionRecordEntity(
                        id: revID,
                        createdAt: now,
                        updatedAt: now,
                        originDeviceID: originDeviceID,
                        sequenceNumber: nextSeq,
                        scheduledFor: scheduled,
                        intervalDays: firstInterval,
                        sortOrder: Double(nextSeq) * SortOrderCalculator.defaultStep,
                        problem: problem
                    )
                    modelContext.insert(rev)
                    problem.nextRevisionDate = scheduled
                }
            }
        }

        PersistenceRecordHelpers.touch(problem, at: now, originDeviceID: originDeviceID)
        try saveContext()
        return Self.mapProblem(problem)
    }

    func deleteProblem(id: UUID) async throws {
        guard let problem = try findActiveProblem(id: id) else {
            throw StudyWorkspaceError.notFound(entity: "Problem", id: id)
        }
        PersistenceRecordHelpers.tombstoneDSAProblemTree(problem, at: clock.now, originDeviceID: originDeviceID)
        try saveContext()
    }

    // MARK: - Revisions

    func scheduleManualRevision(problemID: UUID, scheduledFor: Date) async throws -> RevisionRecordDTO {
        guard let problem = try findActiveProblem(id: problemID) else {
            throw StudyWorkspaceError.notFound(entity: "Problem", id: problemID)
        }
        let now = clock.now
        let normalizedDay = Calendar.current.startOfDay(for: scheduledFor)
        let activeRevisions = (problem.revisions ?? []).filter { !$0.isDeleted }

        let targetRevision: RevisionRecordEntity
        if let pending = activeRevisions.first(where: {
            $0.completedAt == nil && $0.outcomeRaw == RevisionOutcome.pending.rawValue
        }) {
            pending.scheduledFor = normalizedDay
            PersistenceRecordHelpers.touch(pending, at: now, originDeviceID: originDeviceID)
            targetRevision = pending
        } else {
            let nextSeq = (activeRevisions.map(\.sequenceNumber).max() ?? 0) + 1
            let revID = DSARevisionScheduler.deterministicRevisionID(problemID: problem.id, sequenceNumber: nextSeq)
            let created = try upsertRevisionRecord(
                id: revID,
                problem: problem,
                sequenceNumber: nextSeq,
                scheduledFor: normalizedDay,
                intervalDays: DSARevisionScheduler.defaultIntervals[0],
                at: now
            )
            targetRevision = created
        }

        problem.nextRevisionDate = normalizedDay
        PersistenceRecordHelpers.touch(problem, at: now, originDeviceID: originDeviceID)
        try saveContext()
        return Self.mapRevision(targetRevision)
    }

    func completeRevision(
        revisionID: UUID,
        outcome: RevisionOutcome,
        customIntervals: [Int]?
    ) async throws -> DSAProblemDTO {
        guard let revision = try findActiveRevision(id: revisionID),
              let problem = revision.problem,
              !problem.isDeleted else {
            throw StudyWorkspaceError.notFound(entity: "Revision", id: revisionID)
        }

        let now = clock.now
        revision.completedAt = now
        revision.outcomeRaw = outcome.rawValue
        PersistenceRecordHelpers.touch(revision, at: now, originDeviceID: originDeviceID)

        let next = DSARevisionScheduler.nextSchedule(
            after: revision.intervalDays,
            currentSequence: revision.sequenceNumber,
            outcome: outcome,
            completedAt: now,
            intervals: customIntervals ?? DSARevisionScheduler.defaultIntervals
        )
        let nextID = DSARevisionScheduler.deterministicRevisionID(problemID: problem.id, sequenceNumber: next.sequenceNumber)
        _ = try upsertRevisionRecord(
            id: nextID,
            problem: problem,
            sequenceNumber: next.sequenceNumber,
            scheduledFor: next.scheduledFor,
            intervalDays: next.intervalDays,
            at: now
        )

        problem.nextRevisionDate = next.scheduledFor
        problem.lastAttemptedAt = now
        if outcome == .forgot {
            problem.statusRaw = DSAProblemStatus.needsRevision.rawValue
        } else if problem.statusRaw == DSAProblemStatus.needsRevision.rawValue && outcome == .easy {
            problem.statusRaw = DSAProblemStatus.solved.rawValue
        }
        PersistenceRecordHelpers.touch(problem, at: now, originDeviceID: originDeviceID)
        try saveContext()
        return Self.mapProblem(problem)
    }

    // MARK: - CSV Import

    func importCSV(
        _ csvText: String,
        intoSheetID: UUID,
        overwriteProgress: Bool
    ) async throws -> DSACSVImportReport {
        guard let sheet = try findActiveSheet(id: intoSheetID) else {
            throw StudyWorkspaceError.notFound(entity: "DSA Sheet", id: intoSheetID)
        }

        let parsed = try DSACSVImporter.parse(csvText, sheetID: intoSheetID)
        let now = clock.now

        var topicsByNormalizedName: [String: DSATopicRecord] = [:]
        var nextTopicOrder = (sheet.topics ?? []).filter { !$0.isDeleted }.map(\.sortOrder).max()
        for topic in (sheet.topics ?? []) where !topic.isDeleted {
            let key = topic.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            topicsByNormalizedName[key] = topic
        }

        var activeProblemsByKey: [String: DSAProblemRecord] = [:]
        var nextProblemOrder = (sheet.problems ?? []).filter { !$0.isDeleted }.map(\.sortOrder).max()
        for problem in (sheet.problems ?? []) where !problem.isDeleted {
            if !problem.importKey.isEmpty {
                activeProblemsByKey[problem.importKey] = problem
            }
        }

        var createdTopicCount = 0
        var insertedCount = 0
        var updatedCount = 0
        var seenImportKeys = Set<String>()
        var warnings = parsed.warnings
        var skippedCount = 0

        for row in parsed.rows {
            if !seenImportKeys.insert(row.importKey).inserted {
                skippedCount += 1
                warnings.append(
                    DSACSVRowWarning(
                        lineNumber: row.lineNumber,
                        message: "Duplicate problem '\(row.title)' in CSV; later row skipped."
                    )
                )
                continue
            }

            let topic: DSATopicRecord?
            if !row.topicName.isEmpty {
                let key = row.topicName.lowercased()
                if let existingTopic = topicsByNormalizedName[key] {
                    topic = existingTopic
                } else {
                    let order = SortOrderCalculator.nextOrder(after: nextTopicOrder)
                    nextTopicOrder = order
                    let newTopic = DSATopicRecord(
                        createdAt: now,
                        updatedAt: now,
                        originDeviceID: originDeviceID,
                        name: row.topicName,
                        sortOrder: order,
                        sheet: sheet
                    )
                    modelContext.insert(newTopic)
                    topicsByNormalizedName[key] = newTopic
                    createdTopicCount += 1
                    topic = newTopic
                }
            } else {
                topic = nil
            }

            if let existing = activeProblemsByKey[row.importKey] {
                existing.title = row.title
                if let topic { existing.topic = topic }
                if !row.urlString.isEmpty {
                    existing.urlString = row.urlString
                    existing.platformRaw = row.platform.rawValue
                }
                if row.difficulty != .unrated {
                    existing.difficultyRaw = row.difficulty.rawValue
                }
                if !row.tags.isEmpty {
                    existing.tagsText = SortOrderCalculator.formatTags(row.tags)
                }
                if !row.notesText.isEmpty {
                    existing.notesText = row.notesText
                }
                if !row.solutionApproach.isEmpty {
                    existing.solutionApproach = row.solutionApproach
                }
                if overwriteProgress {
                    existing.statusRaw = row.status.rawValue
                    existing.solvedAt = row.status.isSolvedOrMastered ? (existing.solvedAt ?? now) : nil
                }
                PersistenceRecordHelpers.touch(existing, at: now, originDeviceID: originDeviceID)
                updatedCount += 1
            } else {
                let order = SortOrderCalculator.nextOrder(after: nextProblemOrder)
                nextProblemOrder = order
                let solvedAt = row.status.isSolvedOrMastered ? now : nil

                let targetID = row.deterministicID
                if let tombstoned = try fetch(
                    FetchDescriptor<DSAProblemRecord>(predicate: #Predicate { $0.id == targetID })
                ).first {
                    tombstoned.isDeleted = false
                    tombstoned.deletedAt = nil
                    tombstoned.sheet = sheet
                    tombstoned.topic = topic
                    tombstoned.title = row.title
                    tombstoned.urlString = row.urlString
                    tombstoned.platformRaw = row.platform.rawValue
                    tombstoned.difficultyRaw = row.difficulty.rawValue
                    tombstoned.statusRaw = row.status.rawValue
                    tombstoned.notesText = row.notesText
                    tombstoned.solutionApproach = row.solutionApproach
                    tombstoned.solvedAt = solvedAt
                    tombstoned.tagsText = SortOrderCalculator.formatTags(row.tags)
                    tombstoned.importKey = row.importKey
                    tombstoned.sortOrder = order
                    PersistenceRecordHelpers.touch(tombstoned, at: now, originDeviceID: originDeviceID)
                    activeProblemsByKey[row.importKey] = tombstoned
                } else {
                    let record = DSAProblemRecord(
                        id: row.deterministicID,
                        createdAt: now,
                        updatedAt: now,
                        originDeviceID: originDeviceID,
                        title: row.title,
                        urlString: row.urlString,
                        platformRaw: row.platform.rawValue,
                        difficultyRaw: row.difficulty.rawValue,
                        statusRaw: row.status.rawValue,
                        notesText: row.notesText,
                        solutionApproach: row.solutionApproach,
                        solvedAt: solvedAt,
                        tagsText: SortOrderCalculator.formatTags(row.tags),
                        importKey: row.importKey,
                        sortOrder: order,
                        sheet: sheet,
                        topic: topic
                    )
                    modelContext.insert(record)
                    activeProblemsByKey[row.importKey] = record
                }
                insertedCount += 1
            }
        }

        sheet.importedAt = now
        PersistenceRecordHelpers.touch(sheet, at: now, originDeviceID: originDeviceID)
        try saveContext()

        return DSACSVImportReport(
            insertedCount: insertedCount,
            updatedCount: updatedCount,
            skippedCount: skippedCount,
            createdTopicCount: createdTopicCount,
            warnings: warnings,
            ignoredColumnCount: parsed.ignoredColumnCount
        )
    }

    // MARK: - Private Helpers

    private func upsertRevisionRecord(
        id: UUID,
        problem: DSAProblemRecord,
        sequenceNumber: Int,
        scheduledFor: Date,
        intervalDays: Int,
        at now: Date
    ) throws -> RevisionRecordEntity {
        if let existing = try fetch(
            FetchDescriptor<RevisionRecordEntity>(predicate: #Predicate { $0.id == id })
        ).first {
            existing.isDeleted = false
            existing.deletedAt = nil
            existing.problem = problem
            existing.sequenceNumber = sequenceNumber
            existing.scheduledFor = scheduledFor
            existing.completedAt = nil
            existing.outcomeRaw = RevisionOutcome.pending.rawValue
            existing.intervalDays = intervalDays
            PersistenceRecordHelpers.touch(existing, at: now, originDeviceID: originDeviceID)
            return existing
        }

        let created = RevisionRecordEntity(
            id: id,
            createdAt: now,
            updatedAt: now,
            originDeviceID: originDeviceID,
            sequenceNumber: sequenceNumber,
            scheduledFor: scheduledFor,
            intervalDays: intervalDays,
            sortOrder: Double(sequenceNumber) * SortOrderCalculator.defaultStep,
            problem: problem
        )
        modelContext.insert(created)
        return created
    }

    private func findActiveSubject(id: UUID) throws -> SubjectRecord? {
        try fetch(FetchDescriptor<SubjectRecord>(predicate: #Predicate { $0.id == id && $0.isDeleted == false })).first
    }

    private func findActiveSheet(id: UUID) throws -> DSASheetRecord? {
        try fetch(FetchDescriptor<DSASheetRecord>(predicate: #Predicate { $0.id == id && $0.isDeleted == false })).first
    }

    private func findActiveTopic(id: UUID) throws -> DSATopicRecord? {
        try fetch(FetchDescriptor<DSATopicRecord>(predicate: #Predicate { $0.id == id && $0.isDeleted == false })).first
    }

    private func findActiveProblem(id: UUID) throws -> DSAProblemRecord? {
        try fetch(FetchDescriptor<DSAProblemRecord>(predicate: #Predicate { $0.id == id && $0.isDeleted == false })).first
    }

    private func findActiveRevision(id: UUID) throws -> RevisionRecordEntity? {
        try fetch(FetchDescriptor<RevisionRecordEntity>(predicate: #Predicate { $0.id == id && $0.isDeleted == false })).first
    }

    private func fetch<T: PersistentModel>(_ descriptor: FetchDescriptor<T>) throws -> [T] {
        do {
            return try modelContext.fetch(descriptor)
        } catch {
            throw StudyWorkspaceError.persistenceFailed(error.localizedDescription)
        }
    }

    private func saveContext() throws {
        guard modelContext.hasChanges else { return }
        do {
            try modelContext.save()
        } catch {
            throw StudyWorkspaceError.persistenceFailed(error.localizedDescription)
        }
    }

    // MARK: - Mappers

    private static func mapSheet(_ record: DSASheetRecord) -> DSASheetDTO {
        DSASheetDTO(
            id: record.id,
            subjectID: record.subject?.isDeleted == false ? record.subject?.id : nil,
            name: record.name,
            details: record.details,
            sourceLabel: record.sourceLabel,
            targetCompletionDate: record.targetCompletionDate,
            importedAt: record.importedAt,
            isArchived: record.isArchived,
            sortOrder: record.sortOrder,
            metadata: PersistenceRecordHelpers.mapMetadata(record)
        )
    }

    private static func mapTopic(_ record: DSATopicRecord) -> DSATopicDTO {
        DSATopicDTO(
            id: record.id,
            sheetID: record.sheet?.id ?? UUID(),
            name: record.name,
            sortOrder: record.sortOrder,
            metadata: PersistenceRecordHelpers.mapMetadata(record)
        )
    }

    private static func mapRevision(_ record: RevisionRecordEntity) -> RevisionRecordDTO {
        RevisionRecordDTO(
            id: record.id,
            problemID: record.problem?.id ?? UUID(),
            sequenceNumber: record.sequenceNumber,
            scheduledFor: record.scheduledFor,
            completedAt: record.completedAt,
            outcome: RevisionOutcome.fromRaw(record.outcomeRaw),
            intervalDays: record.intervalDays,
            sortOrder: record.sortOrder,
            metadata: PersistenceRecordHelpers.mapMetadata(record)
        )
    }

    private static func mapProblem(_ record: DSAProblemRecord) -> DSAProblemDTO {
        let activeTopic = record.topic.flatMap { $0.isDeleted ? nil : $0 }
        let activeRevisions = (record.revisions ?? [])
            .filter { !$0.isDeleted }
            .sorted { $0.sequenceNumber < $1.sequenceNumber }
            .map(mapRevision)

        return DSAProblemDTO(
            id: record.id,
            sheetID: record.sheet?.id ?? UUID(),
            topicID: activeTopic?.id,
            topicName: activeTopic?.name ?? "",
            title: record.title,
            urlString: record.urlString,
            platform: DSAPlatform.fromRaw(record.platformRaw),
            difficulty: DSADifficulty.fromRaw(record.difficultyRaw),
            status: DSAProblemStatus.fromRaw(record.statusRaw),
            notesText: record.notesText,
            solutionApproach: record.solutionApproach,
            timeSpentSeconds: record.timeSpentSeconds,
            attemptCount: record.attemptCount,
            lastAttemptedAt: record.lastAttemptedAt,
            solvedAt: record.solvedAt,
            nextRevisionDate: record.nextRevisionDate,
            tags: SortOrderCalculator.parseTags(record.tagsText),
            importKey: record.importKey,
            sortOrder: record.sortOrder,
            revisions: activeRevisions,
            metadata: PersistenceRecordHelpers.mapMetadata(record)
        )
    }
}
