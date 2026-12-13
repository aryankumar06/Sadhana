import FocusCore
import Foundation
import XCTest
@testable import FocusiOS

@MainActor
final class FocusSessionViewModelTests: XCTestCase {
    func testModeSelectionAppliesDefaultsAndEnforcesLectureDSAMutualExclusion() async {
        let clock = StubViewModelClock(now: Date(timeIntervalSince1970: 1_750_000_000))
        let harness = makeHarness(clock: clock)
        let vm = harness.viewModel

        let lectureID = UUID()
        let problemID = UUID()

        vm.selectMode(.lecture)
        XCTAssertEqual(vm.selectedDurationMinutes, 90)
        XCTAssertEqual(vm.selectedBreakMinutes, 15)
        vm.selectedLectureID = lectureID
        XCTAssertEqual(vm.selectedLectureID, lectureID)
        XCTAssertNil(vm.selectedDSAProblemID)

        vm.selectedDSAProblemID = problemID
        XCTAssertEqual(vm.selectedDSAProblemID, problemID)
        XCTAssertNil(vm.selectedLectureID)

        vm.selectMode(.dsaPractice)
        XCTAssertEqual(vm.selectedDurationMinutes, 60)
        XCTAssertEqual(vm.selectedBreakMinutes, 15)

        vm.selectMode(.revision)
        XCTAssertEqual(vm.selectedDurationMinutes, 45)

        vm.selectMode(.custom)
        XCTAssertEqual(vm.selectedDurationMinutes, 25)
    }

    func testCompletingDSASessionRecordsExactFocusedSecondsAndOutcome() async {
        let start = Date(timeIntervalSince1970: 1_750_000_000)
        let clock = StubViewModelClock(now: start)
        let harness = makeHarness(clock: clock)
        let problemID = await harness.dsaRepo.seedProblem(title: "Merge Intervals")

        let vm = harness.viewModel
        vm.selectMode(.dsaPractice)
        vm.selectedDurationMinutes = 60
        vm.selectedBreakMinutes = 15
        vm.selectedDSAProblemID = problemID
        vm.blockDistractions = false

        await vm.startSession()
        XCTAssertEqual(vm.activeSession?.state, .active)

        // Focus 35 minutes
        clock.now = start.addingTimeInterval(35 * 60)
        await vm.startBreak()
        XCTAssertEqual(vm.activeSession?.state, .onBreak)

        // Break 15 minutes
        clock.now = start.addingTimeInterval(50 * 60)
        await vm.resumeFromBreak()
        XCTAssertEqual(vm.activeSession?.state, .active)

        // Focus 10 more minutes (total focused = 45m = 2700s; break = 900s; planned = 3600s)
        clock.now = start.addingTimeInterval(60 * 60)
        await vm.completeSession(dsaOutcome: .solved, incrementDSAAttempt: true)

        XCTAssertNil(vm.activeSession)
        let calls = await harness.dsaRepo.recordedCalls
        XCTAssertEqual(calls.count, 1)
        XCTAssertEqual(calls.first?.problemID, problemID)
        XCTAssertEqual(calls.first?.additionalSeconds, 45 * 60)
        XCTAssertEqual(calls.first?.incrementAttempt, true)
        XCTAssertEqual(calls.first?.newStatus, .solved)
    }

    func testTodayFocusedSecondsBreakSecondsAndGoalProgressAreStrictlySeparated() async {
        let start = Date(timeIntervalSince1970: 1_750_000_000)
        let clock = StubViewModelClock(now: start)
        let harness = makeHarness(clock: clock)
        let vm = harness.viewModel

        vm.selectMode(.deepStudy)
        vm.selectedDurationMinutes = 90
        vm.selectedBreakMinutes = 15
        vm.blockDistractions = false

        await vm.startSession()

        // 30 minutes into live focus block
        let t1 = start.addingTimeInterval(30 * 60)
        clock.now = t1
        XCTAssertEqual(vm.todayFocusedSeconds(at: t1), 1800)
        XCTAssertEqual(vm.todayBreakSeconds(at: t1), 0)
        // Goal is default 6h (21600s) -> 1800 / 21600 = 1/12
        XCTAssertEqual(vm.todayGoalFraction(at: t1), 1.0 / 12.0, accuracy: 0.0001)

        // Enter break: closed focus event is 1800s; advance 10m break
        await vm.startBreak()
        let t2 = t1.addingTimeInterval(10 * 60)
        clock.now = t2
        XCTAssertEqual(vm.todayFocusedSeconds(at: t2), 1800)
        XCTAssertEqual(vm.todayBreakSeconds(at: t2), 600)
        XCTAssertEqual(vm.todayGoalFraction(at: t2), 1.0 / 12.0, accuracy: 0.0001)
    }

    func testScheduleLifecycleAndSettingsUpdate() async {
        let start = Date(timeIntervalSince1970: 1_750_000_000)
        let clock = StubViewModelClock(now: start)
        let harness = makeHarness(clock: clock)
        let vm = harness.viewModel

        var settings = vm.settings
        settings.dailyFocusGoalSeconds = 8 * 3600
        settings.strictMode = true
        await vm.updateSettings(settings)
        XCTAssertEqual(vm.settings.dailyFocusGoalSeconds, 8 * 3600)
        XCTAssertTrue(vm.settings.strictMode)

        await vm.createSchedule(
            CreateFocusScheduleInput(
                title: "Evening Study",
                mode: .deepStudy,
                startHour: 19,
                startMinute: 0,
                endHour: 22,
                endMinute: 0,
                weekdaysMask: FocusScheduleDTO.allWeekdaysMask
            )
        )
        XCTAssertEqual(vm.schedules.count, 1)
        let created = vm.schedules[0]
        XCTAssertTrue(created.isEnabled)

        await vm.toggleScheduleEnabled(created)
        XCTAssertFalse(vm.schedules[0].isEnabled)

        await vm.deleteSchedule(id: created.id)
        XCTAssertTrue(vm.schedules.isEmpty)
    }

    func testPomodoroDefaultsAndQuickStart() async {
        let start = Date(timeIntervalSince1970: 1_750_000_000)
        let clock = StubViewModelClock(now: start)
        let harness = makeHarness(clock: clock)
        let vm = harness.viewModel

        vm.selectMode(.pomodoro)
        XCTAssertEqual(vm.selectedDurationMinutes, 25)
        XCTAssertEqual(vm.selectedBreakMinutes, 5)
        XCTAssertEqual(vm.selectedTargetCycles, 4)

        await vm.startQuickPomodoro(title: "Morning Pomodoro")
        XCTAssertEqual(vm.activeSession?.mode, .pomodoro)
        XCTAssertEqual(vm.activeSession?.state, .active)
        XCTAssertEqual(vm.activeSession?.plannedBlockSeconds, 25 * 60)
        XCTAssertEqual(vm.activeSession?.plannedBreakSeconds, 5 * 60)
        XCTAssertEqual(vm.activeSession?.targetCycles, 4)
        XCTAssertEqual(vm.activeSession?.title, "Morning Pomodoro")
    }

    // MARK: - Harness

    private struct Harness {
        let viewModel: FocusSessionViewModel
        let sessionRepo: StubSessionRepository
        let dsaRepo: StubSessionDSARepository
    }

    private func makeHarness(clock: StubViewModelClock) -> Harness {
        let sessionRepo = StubSessionRepository(clock: clock)
        let workspaceRepo = StubSessionWorkspaceRepository()
        let lectureRepo = StubSessionLectureRepository()
        let dsaRepo = StubSessionDSARepository()

        let coordinator = SessionEngineCoordinator(
            repository: sessionRepo,
            authorizer: StubSessionAuthorizer(),
            selectionStore: StubSessionSelectionStore(),
            shieldEnforcer: StubScopedEnforcer(),
            scheduleMonitor: StubScheduleMonitor(),
            notificationScheduler: StubNotificationScheduler(),
            clock: clock
        )

        let vm = FocusSessionViewModel(
            coordinator: coordinator,
            sessionRepository: sessionRepo,
            workspaceRepository: workspaceRepo,
            lectureRepository: lectureRepo,
            dsaRepository: dsaRepo,
            clock: clock
        )

        return Harness(viewModel: vm, sessionRepo: sessionRepo, dsaRepo: dsaRepo)
    }
}

// MARK: - Test Doubles

private final class StubViewModelClock: FocusClock, @unchecked Sendable {
    var now: Date
    init(now: Date) { self.now = now }
}

private actor StubSessionAuthorizer: FamilyControlsAuthorizing {
    func currentAuthorizationState() async -> AuthorizationState { .approved }
    func requestIndividualAuthorization() async throws -> AuthorizationState { .approved }
    nonisolated func authorizationStateStream() -> AsyncStream<AuthorizationState> {
        AsyncStream { $0.finish() }
    }
}

private actor StubSessionSelectionStore: AppSelectionPersisting {
    func loadSelectionSummary() async throws -> (summary: LocalSelectionSummary, storage: StorageLocation) {
        (LocalSelectionSummary(applicationCount: 1, categoryCount: 0, webDomainCount: 0, updatedAt: Date()), .appGroup(identifier: "group.dev.sadhana.focus"))
    }
    func clearSelection() async throws {}
}

private actor StubScopedEnforcer: ScopedShieldEnforcing {
    private var active: Set<EnforcementScope> = []
    func applyShields(scope: EnforcementScope) async throws { active.insert(scope) }
    func clearShields(scope: EnforcementScope) async throws { active.remove(scope) }
    func hasActiveShields(scope: EnforcementScope) async -> Bool { active.contains(scope) }
}

private actor StubScheduleMonitor: DeviceActivityScheduleMonitoring {
    func syncSchedules(_ schedules: [FocusScheduleDTO]) async throws {}
}

private actor StubNotificationScheduler: StudyNotificationScheduling {
    func scheduleIntervalEndNotification(sessionID: UUID, mode: StudySessionMode, isBreak: Bool, endsAt: Date) async {}
    func cancelNotifications(sessionID: UUID) async {}
}

private actor StubSessionRepository: StudySessionRepository {
    private let clock: StubViewModelClock
    private var sessions: [UUID: StudySessionDTO] = [:]
    private var schedules: [UUID: FocusScheduleDTO] = [:]
    private var events: [UUID: ProgressEventDTO] = [:]
    private var settings: FocusSettingsDTO

    init(clock: StubViewModelClock) {
        self.clock = clock
        self.settings = FocusSettingsDTO(metadata: RecordMetadata(createdAt: clock.now, updatedAt: clock.now))
    }

    func fetchActiveSession() async throws -> StudySessionDTO? {
        sessions.values.first { $0.state.isOngoing }
    }

    func fetchSession(id: UUID) async throws -> StudySessionDTO? { sessions[id] }

    func fetchRecentSessions(limit: Int) async throws -> [StudySessionDTO] {
        Array(sessions.values.sorted { $0.startedAt > $1.startedAt }.prefix(limit))
    }

    func saveSession(_ session: StudySessionDTO) async throws -> StudySessionDTO {
        sessions[session.id] = session
        return session
    }

    func fetchSettings() async throws -> FocusSettingsDTO { settings }

    func updateSettings(_ settings: FocusSettingsDTO) async throws -> FocusSettingsDTO {
        self.settings = settings
        return settings
    }

    func fetchSchedules(includeDisabled: Bool) async throws -> [FocusScheduleDTO] {
        schedules.values.filter { includeDisabled || $0.isEnabled }.sorted { $0.title < $1.title }
    }

    func createSchedule(_ input: CreateFocusScheduleInput) async throws -> FocusScheduleDTO {
        let dto = FocusScheduleDTO(
            title: input.title,
            mode: input.mode,
            startHour: input.startHour,
            startMinute: input.startMinute,
            endHour: input.endHour,
            endMinute: input.endMinute,
            weekdaysMask: input.weekdaysMask,
            isEnabled: input.isEnabled,
            subjectID: input.subjectID,
            lectureID: input.lectureID,
            dsaProblemID: input.dsaProblemID,
            metadata: RecordMetadata(createdAt: clock.now, updatedAt: clock.now)
        )
        schedules[dto.id] = dto
        return dto
    }

    func updateSchedule(_ input: UpdateFocusScheduleInput) async throws -> FocusScheduleDTO {
        var existing = schedules[input.id]!
        existing.title = input.title
        existing.mode = input.mode
        existing.startHour = input.startHour
        existing.startMinute = input.startMinute
        existing.endHour = input.endHour
        existing.endMinute = input.endMinute
        existing.weekdaysMask = input.weekdaysMask
        existing.isEnabled = input.isEnabled
        schedules[existing.id] = existing
        return existing
    }

    func deleteSchedule(id: UUID) async throws {
        schedules.removeValue(forKey: id)
    }

    func recordProgressEvent(_ event: ProgressEventDTO) async throws -> ProgressEventDTO {
        events[event.id] = event
        return event
    }

    func fetchProgressEvents(calendarDayKey: String) async throws -> [ProgressEventDTO] {
        events.values.filter { $0.calendarDayKey == calendarDayKey }
    }

    func fetchProgressEvents(sinceDayKey: String?) async throws -> [ProgressEventDTO] {
        events.values
            .filter { !$0.metadata.isDeleted && (sinceDayKey == nil || $0.calendarDayKey >= sinceDayKey!) }
            .sorted { $0.occurredAt < $1.occurredAt }
    }

    func fetchSessions(since: Date?) async throws -> [StudySessionDTO] {
        sessions.values
            .filter { !$0.metadata.isDeleted && (since == nil || $0.startedAt >= since!) }
            .sorted { $0.startedAt > $1.startedAt }
    }

    func fetchTotalFocusedSeconds(calendarDayKey: String) async throws -> Int {
        events.values
            .filter { $0.calendarDayKey == calendarDayKey && $0.kind == .focusBlockCompleted }
            .reduce(0) { $0 + $1.durationSeconds }
    }

    func fetchTotalBreakSeconds(calendarDayKey: String) async throws -> Int {
        events.values
            .filter { $0.calendarDayKey == calendarDayKey && $0.kind == .breakBlockCompleted }
            .reduce(0) { $0 + $1.durationSeconds }
    }
}

private actor StubSessionDSARepository: DSARepository {
    struct PracticeCall: Equatable, Sendable {
        let problemID: UUID
        let additionalSeconds: Int
        let incrementAttempt: Bool
        let newStatus: DSAProblemStatus?
    }

    private var problems: [UUID: DSAProblemDTO] = [:]
    private(set) var recordedCalls: [PracticeCall] = []

    func seedProblem(title: String) -> UUID {
        let problem = DSAProblemDTO(
            sheetID: UUID(),
            title: title,
            difficulty: .medium,
            status: .inProgress,
            metadata: RecordMetadata(createdAt: Date(), updatedAt: Date())
        )
        problems[problem.id] = problem
        return problem.id
    }

    func fetchSheetSummaries(includeArchived: Bool) async throws -> [DSASheetSummary] { [] }
    func fetchSheet(id: UUID) async throws -> DSASheetDTO? { nil }
    func createSheet(_ input: CreateDSASheetInput) async throws -> DSASheetDTO { fatalError() }
    func updateSheet(_ input: UpdateDSASheetInput) async throws -> DSASheetDTO { fatalError() }
    func deleteSheet(id: UUID) async throws {}
    func fetchTopics(sheetID: UUID) async throws -> [DSATopicDTO] { [] }
    func createTopic(sheetID: UUID, name: String) async throws -> DSATopicDTO { fatalError() }
    func deleteTopic(id: UUID) async throws {}
    func fetchProblems(sheetID: UUID?) async throws -> [DSAProblemDTO] { Array(problems.values) }
    func fetchProblem(id: UUID) async throws -> DSAProblemDTO? { problems[id] }
    func createProblem(_ input: CreateDSAProblemInput) async throws -> DSAProblemDTO { fatalError() }
    func updateProblem(_ input: UpdateDSAProblemInput) async throws -> DSAProblemDTO { fatalError() }
    func deleteProblem(id: UUID) async throws {}
    func scheduleManualRevision(problemID: UUID, scheduledFor: Date) async throws -> RevisionRecordDTO { fatalError() }
    func completeRevision(revisionID: UUID, outcome: RevisionOutcome, customIntervals: [Int]?) async throws -> DSAProblemDTO { fatalError() }
    func importCSV(_ csvText: String, intoSheetID: UUID, overwriteProgress: Bool) async throws -> DSACSVImportReport { fatalError() }

    func recordPractice(
        problemID: UUID,
        additionalSeconds: Int,
        incrementAttempt: Bool,
        newStatus: DSAProblemStatus?
    ) async throws -> DSAProblemDTO {
        recordedCalls.append(
            PracticeCall(
                problemID: problemID,
                additionalSeconds: additionalSeconds,
                incrementAttempt: incrementAttempt,
                newStatus: newStatus
            )
        )
        var existing = problems[problemID]!
        existing.timeSpentSeconds += additionalSeconds
        if incrementAttempt { existing.attemptCount += 1 }
        if let newStatus { existing.status = newStatus }
        problems[problemID] = existing
        return existing
    }
}

private actor StubSessionWorkspaceRepository: StudyWorkspaceRepository {
    func fetchSubjectSummaries(includeArchived: Bool) async throws -> [SubjectSummary] { [] }
    func createSubject(_ input: CreateSubjectInput) async throws -> SubjectDTO { fatalError() }
    func updateSubject(_ subject: SubjectDTO) async throws -> SubjectDTO { fatalError() }
    func deleteSubject(id: UUID) async throws {}
    func fetchBoards(subjectID: UUID?, includeArchived: Bool) async throws -> [StudyBoardDTO] { [] }
    func createBoard(title: String, subjectID: UUID?, defaultView: BoardViewMode) async throws -> StudyBoardDTO { fatalError() }
    func updateBoard(_ board: StudyBoardDTO) async throws -> StudyBoardDTO { fatalError() }
    func deleteBoard(id: UUID) async throws {}
    func fetchColumns(boardID: UUID) async throws -> [BoardColumnDTO] { [] }
    func createColumn(boardID: UUID, title: String, kind: BoardColumnKind, isDoneColumn: Bool) async throws -> BoardColumnDTO { fatalError() }
    func renameColumn(id: UUID, title: String) async throws -> BoardColumnDTO { fatalError() }
    func reorderColumns(boardID: UUID, orderedIDs: [UUID]) async throws {}
    func deleteColumn(id: UUID) async throws {}
    func fetchItems(boardID: UUID) async throws -> [StudyItemDTO] { [] }
    func fetchAllItems() async throws -> [StudyItemDTO] { [] }
    func fetchTasks(subjectID: UUID?) async throws -> [StudyTaskDTO] { [] }
    func createCard(_ input: CreateCardInput) async throws -> StudyItemDTO { fatalError() }
    func updateCard(_ input: UpdateCardInput) async throws -> StudyItemDTO { fatalError() }
    func moveCard(itemID: UUID, toColumnID: UUID?, targetSortOrder: Double?) async throws -> StudyItemDTO { fatalError() }
    func reorderCards(boardID: UUID, columnID: UUID?, orderedItemIDs: [UUID]) async throws {}
    func setTaskCompleted(taskID: UUID, isCompleted: Bool) async throws -> StudyTaskDTO { fatalError() }
    func addSubtask(parentTaskID: UUID, title: String) async throws -> StudyTaskDTO { fatalError() }
    func deleteSubtask(id: UUID) async throws {}
    func deleteCard(itemID: UUID, deleteUnderlyingTask: Bool) async throws {}
}

private actor StubSessionLectureRepository: LectureRepository {
    func fetchLectures(subjectID: UUID?) async throws -> [LectureDTO] { [] }
    func fetchLecture(id: UUID) async throws -> LectureDTO? { nil }
    func createLecture(_ input: CreateLectureInput) async throws -> LectureDTO { fatalError() }
    func updateLecture(_ input: UpdateLectureInput) async throws -> LectureDTO { fatalError() }
    func deleteLecture(id: UUID) async throws {}
    func updateLectureProgress(_ input: UpdateLectureProgressInput) async throws -> LectureProgressDTO { fatalError() }
    func addWatchedRange(lectureID: UUID, range: WatchedRange, updateLastPosition: Bool) async throws -> LectureProgressDTO { fatalError() }
    func removeWatchedRange(lectureID: UUID, range: WatchedRange) async throws -> LectureProgressDTO { fatalError() }
    func fetchNotes(lectureID: UUID) async throws -> [NoteDTO] { [] }
    func createNote(lectureID: UUID?, subjectID: UUID?, title: String) async throws -> NoteDTO { fatalError() }
    func updateNoteTitle(noteID: UUID, title: String) async throws -> NoteDTO { fatalError() }
    func deleteNote(id: UUID) async throws {}
    func addNoteBlock(noteID: UUID, input: CreateNoteBlockInput) async throws -> NoteBlockDTO { fatalError() }
    func updateNoteBlock(_ input: UpdateNoteBlockInput) async throws -> NoteBlockDTO { fatalError() }
    func deleteNoteBlock(id: UUID) async throws {}
    func fetchLectureTasks(lectureID: UUID) async throws -> [StudyTaskDTO] { [] }
    func createLectureTask(lectureID: UUID, title: String, priority: StudyPriority, dueDate: Date?) async throws -> StudyTaskDTO { fatalError() }
    func toggleLectureTask(taskID: UUID) async throws -> StudyTaskDTO { fatalError() }
    func deleteLectureTask(taskID: UUID) async throws {}
    func promoteTaskToBoard(taskID: UUID, boardID: UUID, columnID: UUID?) async throws -> StudyItemDTO { fatalError() }
}
