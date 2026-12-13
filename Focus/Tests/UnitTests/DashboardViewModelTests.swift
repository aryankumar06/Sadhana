import FocusCore
import Foundation
import XCTest
@testable import FocusiOS

@MainActor
final class DashboardViewModelTests: XCTestCase {
    func testDashboardLoadSeparatesFocusBreakPlannedAndSupportsGoalEditing() async throws {
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let baseDate = try XCTUnwrap(DateComponents(calendar: utcCal, year: 2026, month: 5, day: 15, hour: 10, minute: 0).date)
        let clock = DashboardTestClock(now: baseDate)

        let sessionRepo = DashboardStubSessionRepository(clock: clock, calendar: utcCal)
        let workspaceRepo = DashboardStubWorkspaceRepository(now: baseDate)
        let lectureRepo = DashboardStubLectureRepository()
        let dsaRepo = DashboardStubDSARepository()

        let dayKey = StudySessionStateMachine.calendarDayKey(for: baseDate, calendar: utcCal)
        let meta = RecordMetadata(createdAt: baseDate, updatedAt: baseDate)

        // Completed earlier focus block (30m) + break block (10m)
        await sessionRepo.seedEvent(
            ProgressEventDTO(
                id: UUID(),
                kind: .focusBlockCompleted,
                occurredAt: baseDate.addingTimeInterval(-3600),
                calendarDayKey: dayKey,
                durationSeconds: 1800,
                mode: .deepStudy,
                metadata: meta
            )
        )
        await sessionRepo.seedEvent(
            ProgressEventDTO(
                id: UUID(),
                kind: .breakBlockCompleted,
                occurredAt: baseDate.addingTimeInterval(-1800),
                calendarDayKey: dayKey,
                durationSeconds: 600,
                mode: .deepStudy,
                metadata: meta
            )
        )

        // Active ongoing session started 15 minutes ago
        let activeStart = baseDate.addingTimeInterval(-900)
        await sessionRepo.seedActiveSession(
            StudySessionDTO(
                title: "OS Theory",
                mode: .deepStudy,
                state: .active,
                startedAt: activeStart,
                plannedBlockSeconds: 5400,
                plannedBreakSeconds: 900,
                plannedFocusSeconds: 5400,
                currentIntervalStartedAt: activeStart,
                currentIntervalEndsAt: activeStart.addingTimeInterval(5400),
                metadata: meta
            )
        )

        let vm = DashboardViewModel(
            sessionRepository: sessionRepo,
            workspaceRepository: workspaceRepo,
            lectureRepository: lectureRepo,
            dsaRepository: dsaRepo,
            clock: clock,
            calendar: utcCal
        )

        await vm.load()
        // 1800 closed + 900 live open = 2700s focus; break = 600s; goal default = 6h (21600s)
        XCTAssertEqual(vm.todayFocusedSeconds(at: baseDate), 2700)
        XCTAssertEqual(vm.todayBreakSeconds(at: baseDate), 600)
        XCTAssertEqual(vm.todayGoalFraction(at: baseDate), 2700.0 / 21600.0, accuracy: 0.0001)
        XCTAssertEqual(vm.snapshot.todayPlannedFocusSeconds, 5400)

        // Edit daily goal to 8h (28800s)
        await vm.updateDailyGoalSeconds(8 * 3600)
        XCTAssertEqual(vm.settings.dailyFocusGoalSeconds, 8 * 3600)
        XCTAssertEqual(vm.todayGoalFraction(at: baseDate), 2700.0 / 28800.0, accuracy: 0.0001)
    }

    func testPriorityTaskCompletionUpdatesWorkspaceAndRemovesFromOpenList() async {
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let clock = DashboardTestClock(now: now)
        let sessionRepo = DashboardStubSessionRepository(clock: clock)
        let workspaceRepo = DashboardStubWorkspaceRepository(now: now)
        let meta = RecordMetadata(createdAt: now, updatedAt: now)

        let urgentTask = StudyTaskDTO(
            title: "Revise Deadlocks",
            isCompleted: false,
            priority: .high,
            sortOrder: 1,
            metadata: meta
        )
        let normalTask = StudyTaskDTO(
            title: "Read Chapter 4",
            isCompleted: false,
            priority: .low,
            sortOrder: 2,
            metadata: meta
        )
        await workspaceRepo.seedTasks([normalTask, urgentTask])

        let vm = DashboardViewModel(
            sessionRepository: sessionRepo,
            workspaceRepository: workspaceRepo,
            lectureRepository: DashboardStubLectureRepository(),
            dsaRepository: DashboardStubDSARepository(),
            clock: clock
        )

        await vm.load()
        XCTAssertEqual(vm.snapshot.priorityTasks.map(\.id), [urgentTask.id, normalTask.id])

        await vm.toggleTaskCompleted(urgentTask)
        XCTAssertEqual(vm.snapshot.priorityTasks.map(\.id), [normalTask.id])
    }

    func testQuickAddTaskCreatesDefaultBoardAndReloadsPriorityTasks() async {
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let clock = DashboardTestClock(now: now)
        let sessionRepo = DashboardStubSessionRepository(clock: clock)
        let workspaceRepo = DashboardStubWorkspaceRepository(now: now)

        let vm = DashboardViewModel(
            sessionRepository: sessionRepo,
            workspaceRepository: workspaceRepo,
            lectureRepository: DashboardStubLectureRepository(),
            dsaRepository: DashboardStubDSARepository(),
            clock: clock
        )

        await vm.load()
        XCTAssertTrue(vm.snapshot.priorityTasks.isEmpty)

        let saved = await vm.quickAddTask(
            title: "Revise Red-Black Trees",
            boardID: nil,
            plannedMinutes: 25,
            priority: .high
        )
        XCTAssertTrue(saved)
        XCTAssertEqual(vm.availableBoards.count, 1)
        XCTAssertEqual(vm.snapshot.priorityTasks.count, 1)
        XCTAssertEqual(vm.snapshot.priorityTasks.first?.title, "Revise Red-Black Trees")
        XCTAssertEqual(vm.snapshot.priorityTasks.first?.plannedMinutes, 25)
        XCTAssertEqual(vm.dayMetric(for: now)?.calendarDayKey, vm.snapshot.todayDayKey)
    }

    func testDayPlanOrdersCompletedSkippedPendingAndSkipsSelectedTask() async {
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let clock = DashboardTestClock(now: now)
        let sessionRepo = DashboardStubSessionRepository(clock: clock)
        let workspaceRepo = DashboardStubWorkspaceRepository(now: now)
        let meta = RecordMetadata(createdAt: now, updatedAt: now)

        let taskA = StudyTaskDTO(title: "Solve Graphs", isCompleted: false, plannedMinutes: 45, priority: .high, sortOrder: 1, metadata: meta)
        let taskB = StudyTaskDTO(title: "Watch OS Lecture", isCompleted: false, plannedMinutes: 25, priority: .medium, sortOrder: 2, metadata: meta)
        let taskDone = StudyTaskDTO(title: "Revise Arrays", isCompleted: true, completedAt: now, plannedMinutes: 15, priority: .low, sortOrder: 3, metadata: meta)
        await workspaceRepo.seedTasks([taskB, taskDone, taskA])

        let vm = DashboardViewModel(
            sessionRepository: sessionRepo,
            workspaceRepository: workspaceRepo,
            lectureRepository: DashboardStubLectureRepository(),
            dsaRepository: DashboardStubDSARepository(),
            clock: clock
        )

        await vm.load()
        await vm.refreshDayPlan()
        vm.resetSkippedToday()

        XCTAssertEqual(vm.dayPlanTasks.map(\.id), [taskDone.id, taskA.id, taskB.id])
        XCTAssertEqual(vm.firstPendingDayPlanTask()?.id, taskA.id)

        // Skipping taskA promotes taskB as the next playable step in Play flow
        vm.toggleSkippedForToday(taskA.id)
        XCTAssertTrue(vm.isSkippedToday(taskA.id))
        XCTAssertEqual(vm.firstPendingDayPlanTask()?.id, taskB.id)
        XCTAssertEqual(vm.dayPlanTasks.map(\.id), [taskDone.id, taskA.id, taskB.id])

        vm.updateDayPlanPreferences(title: "Start of the day", description: "Morning CS block", startMinutes: 8 * 60 + 30)
        XCTAssertEqual(vm.dayPlanTitle, "Start of the day")
        XCTAssertTrue(vm.dayPlanTimeWindowText().hasPrefix("8:30 am"))

        vm.resetSkippedToday()
    }

    func testBacklogCarryoverFuturePlanningAndTwentyMinuteReminderScheduling() async throws {
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let now = try XCTUnwrap(DateComponents(calendar: utcCal, year: 2026, month: 12, day: 13, hour: 10, minute: 0).date)
        let yesterday = try XCTUnwrap(DateComponents(calendar: utcCal, year: 2026, month: 12, day: 12, hour: 16, minute: 0).date)
        let futureDate = try XCTUnwrap(DateComponents(calendar: utcCal, year: 2026, month: 12, day: 15, hour: 12, minute: 0).date)
        let fourPM = try XCTUnwrap(DateComponents(calendar: utcCal, year: 2026, month: 12, day: 15, hour: 16, minute: 0).date)

        let suiteName = "focus.dashboard.planning.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let clock = DashboardTestClock(now: now)
        let sessionRepo = DashboardStubSessionRepository(clock: clock, calendar: utcCal)
        let workspaceRepo = DashboardStubWorkspaceRepository(now: now)
        let scheduler = StubTaskNotificationScheduler()

        let meta = RecordMetadata(createdAt: yesterday, updatedAt: yesterday)
        let missedYesterday = StudyTaskDTO(
            title: "Finish OS Paging",
            isCompleted: false,
            dueDate: yesterday,
            plannedMinutes: 45,
            priority: .high,
            metadata: meta
        )
        await workspaceRepo.seedTasks([missedYesterday])

        let vm = DashboardViewModel(
            sessionRepository: sessionRepo,
            workspaceRepository: workspaceRepo,
            lectureRepository: DashboardStubLectureRepository(),
            dsaRepository: DashboardStubDSARepository(),
            clock: clock,
            calendar: utcCal,
            notificationScheduler: scheduler,
            defaults: defaults
        )

        vm.selectedDate = now
        await vm.load()

        // Missed yesterday task automatically rolls onto Today with Backlog state
        XCTAssertEqual(vm.backlogTaskCount, 1)
        XCTAssertEqual(vm.dayPlanTasks.map(\.id), [missedYesterday.id])
        XCTAssertTrue(vm.isBacklogTask(missedYesterday))
        XCTAssertEqual(vm.backlogDaysOverdue(missedYesterday), 1)

        // Schedule a future study task at 4:00 PM on Dec 15 -> notifies 20 minutes early
        let created = await vm.quickAddTask(
            title: "Striver A2Z Graphs",
            boardID: nil,
            plannedMinutes: 60,
            priority: .high,
            plannedDate: futureDate,
            startTime: fourPM
        )
        XCTAssertTrue(created)

        let plannedKeys = vm.plannedDayKeysForCalendar
        XCTAssertTrue(plannedKeys.contains("2026-12-15"))

        // Today should NOT show Dec 15 future task; only Dec 12 backlog task
        vm.selectedDate = now
        XCTAssertEqual(vm.dayPlanTasks.map(\.title), ["Finish OS Paging"])

        // Selecting Dec 15 shows ONLY the future planned task + schedules 20m notification
        vm.selectedDate = futureDate
        XCTAssertEqual(vm.dayPlanTasks.map(\.title), ["Striver A2Z Graphs"])

        let scheduledRequests = await scheduler.scheduled
        let graphReminder = try XCTUnwrap(scheduledRequests.last)
        XCTAssertEqual(graphReminder.title, "Striver A2Z Graphs")
        XCTAssertEqual(graphReminder.leadMinutes, 20)
        XCTAssertEqual(graphReminder.startsAt, fourPM)

        // Completing the future task cancels its notification cleanly
        let futureTask = try XCTUnwrap(vm.dayPlanTasks.first)
        await vm.toggleTaskCompleted(futureTask)
        let cancelledIDs = await scheduler.cancelledIDs
        XCTAssertTrue(cancelledIDs.contains(futureTask.id))

        // Clearing Backlog moves overdue task to Today and drops backlog flag
        vm.selectedDate = now
        await vm.moveBacklogTaskToToday(missedYesterday)
        XCTAssertEqual(vm.backlogTaskCount, 0)
    }
}

private actor StubTaskNotificationScheduler: TaskNotificationScheduling {
    struct Entry: Sendable {
        let taskID: UUID
        let title: String
        let startsAt: Date
        let leadMinutes: Int
    }

    private(set) var scheduled: [Entry] = []
    private(set) var cancelledIDs: [UUID] = []

    func scheduleTaskReminder(taskID: UUID, title: String, startsAt: Date, leadMinutes: Int) async {
        scheduled.append(Entry(taskID: taskID, title: title, startsAt: startsAt, leadMinutes: leadMinutes))
    }

    func cancelTaskReminder(taskID: UUID) async {
        cancelledIDs.append(taskID)
    }
}

// MARK: - Test Doubles

private final class DashboardTestClock: FocusClock, @unchecked Sendable {
    var now: Date
    init(now: Date) { self.now = now }
}

private actor DashboardStubSessionRepository: StudySessionRepository {
    private let clock: DashboardTestClock
    private var activeSession: StudySessionDTO?
    private var pastSessions: [StudySessionDTO] = []
    private var events: [ProgressEventDTO] = []
    private var settings: FocusSettingsDTO

    init(clock: DashboardTestClock, calendar: Calendar = .current) {
        self.clock = clock
        self.settings = FocusSettingsDTO(metadata: RecordMetadata(createdAt: clock.now, updatedAt: clock.now))
        _ = calendar
    }

    func seedEvent(_ event: ProgressEventDTO) { events.append(event) }
    func seedActiveSession(_ session: StudySessionDTO) { activeSession = session }

    func fetchActiveSession() async throws -> StudySessionDTO? { activeSession }
    func fetchSession(id: UUID) async throws -> StudySessionDTO? {
        if activeSession?.id == id { return activeSession }
        return pastSessions.first { $0.id == id }
    }
    func fetchRecentSessions(limit: Int) async throws -> [StudySessionDTO] { Array(pastSessions.prefix(limit)) }
    func saveSession(_ session: StudySessionDTO) async throws -> StudySessionDTO {
        if session.state.isOngoing {
            activeSession = session
        } else {
            activeSession = nil
            pastSessions.append(session)
        }
        return session
    }

    func fetchSettings() async throws -> FocusSettingsDTO { settings }
    func updateSettings(_ settings: FocusSettingsDTO) async throws -> FocusSettingsDTO {
        self.settings = settings
        return settings
    }

    func fetchSchedules(includeDisabled: Bool) async throws -> [FocusScheduleDTO] { [] }
    func createSchedule(_ input: CreateFocusScheduleInput) async throws -> FocusScheduleDTO { fatalError() }
    func updateSchedule(_ input: UpdateFocusScheduleInput) async throws -> FocusScheduleDTO { fatalError() }
    func deleteSchedule(id: UUID) async throws {}

    func recordProgressEvent(_ event: ProgressEventDTO) async throws -> ProgressEventDTO {
        events.append(event)
        return event
    }
    func fetchProgressEvents(calendarDayKey: String) async throws -> [ProgressEventDTO] {
        events.filter { $0.calendarDayKey == calendarDayKey }
    }
    func fetchProgressEvents(sinceDayKey: String?) async throws -> [ProgressEventDTO] {
        events.filter { sinceDayKey == nil || $0.calendarDayKey >= sinceDayKey! }
    }
    func fetchSessions(since: Date?) async throws -> [StudySessionDTO] {
        var all = pastSessions
        if let activeSession { all.append(activeSession) }
        return all.filter { since == nil || $0.startedAt >= since! }
    }
    func fetchTotalFocusedSeconds(calendarDayKey: String) async throws -> Int {
        events.filter { $0.calendarDayKey == calendarDayKey && $0.kind == .focusBlockCompleted }
            .reduce(0) { $0 + $1.durationSeconds }
    }
    func fetchTotalBreakSeconds(calendarDayKey: String) async throws -> Int {
        events.filter { $0.calendarDayKey == calendarDayKey && $0.kind == .breakBlockCompleted }
            .reduce(0) { $0 + $1.durationSeconds }
    }
}

private actor DashboardStubWorkspaceRepository: StudyWorkspaceRepository {
    private var tasks: [StudyTaskDTO] = []
    private var items: [StudyItemDTO] = []
    private var boards: [StudyBoardDTO] = []
    private var columns: [BoardColumnDTO] = []
    private let now: Date

    init(now: Date) { self.now = now }
    func seedTasks(_ list: [StudyTaskDTO]) {
        tasks = list
        for task in list {
            let meta = task.metadata
            let boardID = task.linkedBoardID ?? UUID()
            let itemID = task.linkedCardID ?? UUID()
            items.append(
                StudyItemDTO(
                    id: itemID,
                    boardID: boardID,
                    taskID: task.id,
                    title: task.title,
                    priority: task.priority,
                    metadata: meta,
                    task: task
                )
            )
        }
    }

    func fetchSubjectSummaries(includeArchived: Bool) async throws -> [SubjectSummary] { [] }
    func createSubject(_ input: CreateSubjectInput) async throws -> SubjectDTO { fatalError() }
    func updateSubject(_ subject: SubjectDTO) async throws -> SubjectDTO { fatalError() }
    func deleteSubject(id: UUID) async throws {}
    func fetchBoards(subjectID: UUID?, includeArchived: Bool) async throws -> [StudyBoardDTO] { boards }
    func createBoard(title: String, subjectID: UUID?, defaultView: BoardViewMode) async throws -> StudyBoardDTO {
        let meta = RecordMetadata(createdAt: now, updatedAt: now)
        let board = StudyBoardDTO(subjectID: subjectID, title: title, defaultView: defaultView, metadata: meta)
        boards.append(board)
        let col = BoardColumnDTO(boardID: board.id, title: "Planned", kind: .planned, isDoneColumn: false, metadata: meta)
        columns.append(col)
        return board
    }
    func updateBoard(_ board: StudyBoardDTO) async throws -> StudyBoardDTO { board }
    func deleteBoard(id: UUID) async throws {}
    func fetchColumns(boardID: UUID) async throws -> [BoardColumnDTO] {
        columns.filter { $0.boardID == boardID }
    }
    func createColumn(boardID: UUID, title: String, kind: BoardColumnKind, isDoneColumn: Bool) async throws -> BoardColumnDTO { fatalError() }
    func renameColumn(id: UUID, title: String) async throws -> BoardColumnDTO { fatalError() }
    func reorderColumns(boardID: UUID, orderedIDs: [UUID]) async throws {}
    func deleteColumn(id: UUID) async throws {}
    func fetchItems(boardID: UUID) async throws -> [StudyItemDTO] { items.filter { $0.boardID == boardID } }
    func fetchAllItems() async throws -> [StudyItemDTO] { items }
    func fetchTasks(subjectID: UUID?) async throws -> [StudyTaskDTO] { tasks }
    func createCard(_ input: CreateCardInput) async throws -> StudyItemDTO {
        let meta = RecordMetadata(createdAt: now, updatedAt: now)
        let itemID = UUID()
        let task = StudyTaskDTO(
            subjectID: input.subjectID,
            linkedCardID: itemID,
            linkedBoardID: input.boardID,
            title: input.title,
            isCompleted: false,
            dueDate: input.dueDate,
            plannedMinutes: input.plannedMinutes,
            priority: input.priority,
            sortOrder: Double(tasks.count),
            metadata: meta
        )
        tasks.append(task)
        let created = StudyItemDTO(
            id: itemID,
            boardID: input.boardID,
            columnID: input.columnID,
            taskID: task.id,
            title: input.title,
            details: input.details,
            kind: input.kind,
            priority: input.priority,
            tags: input.tags,
            metadata: meta,
            task: task
        )
        items.append(created)
        return created
    }
    func updateCard(_ input: UpdateCardInput) async throws -> StudyItemDTO {
        guard let itemIdx = items.firstIndex(where: { $0.id == input.itemID }) else {
            throw StudyWorkspaceError.notFound(entity: "Card", id: input.itemID)
        }
        items[itemIdx].title = input.title
        items[itemIdx].priority = input.priority
        if let taskID = items[itemIdx].taskID,
           let taskIdx = tasks.firstIndex(where: { $0.id == taskID }) {
            tasks[taskIdx].title = input.title
            tasks[taskIdx].dueDate = input.dueDate
            tasks[taskIdx].plannedMinutes = input.plannedMinutes
            tasks[taskIdx].priority = input.priority
            items[itemIdx].task = tasks[taskIdx]
        }
        return items[itemIdx]
    }
    func moveCard(itemID: UUID, toColumnID: UUID?, targetSortOrder: Double?) async throws -> StudyItemDTO { fatalError() }
    func reorderCards(boardID: UUID, columnID: UUID?, orderedItemIDs: [UUID]) async throws {}
    func setTaskCompleted(taskID: UUID, isCompleted: Bool) async throws -> StudyTaskDTO {
        guard let idx = tasks.firstIndex(where: { $0.id == taskID }) else {
            throw StudyWorkspaceError.notFound(entity: "StudyTask", id: taskID)
        }
        tasks[idx].isCompleted = isCompleted
        tasks[idx].completedAt = isCompleted ? now : nil
        return tasks[idx]
    }
    func addSubtask(parentTaskID: UUID, title: String) async throws -> StudyTaskDTO { fatalError() }
    func deleteSubtask(id: UUID) async throws {}
    func deleteCard(itemID: UUID, deleteUnderlyingTask: Bool) async throws {}
}

private actor DashboardStubLectureRepository: LectureRepository {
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

private actor DashboardStubDSARepository: DSARepository {
    func fetchSheetSummaries(includeArchived: Bool) async throws -> [DSASheetSummary] { [] }
    func fetchSheet(id: UUID) async throws -> DSASheetDTO? { nil }
    func createSheet(_ input: CreateDSASheetInput) async throws -> DSASheetDTO { fatalError() }
    func updateSheet(_ input: UpdateDSASheetInput) async throws -> DSASheetDTO { fatalError() }
    func deleteSheet(id: UUID) async throws {}
    func fetchTopics(sheetID: UUID) async throws -> [DSATopicDTO] { [] }
    func createTopic(sheetID: UUID, name: String) async throws -> DSATopicDTO { fatalError() }
    func deleteTopic(id: UUID) async throws {}
    func fetchProblems(sheetID: UUID?) async throws -> [DSAProblemDTO] { [] }
    func fetchProblem(id: UUID) async throws -> DSAProblemDTO? { nil }
    func createProblem(_ input: CreateDSAProblemInput) async throws -> DSAProblemDTO { fatalError() }
    func updateProblem(_ input: UpdateDSAProblemInput) async throws -> DSAProblemDTO { fatalError() }
    func recordPractice(problemID: UUID, additionalSeconds: Int, incrementAttempt: Bool, newStatus: DSAProblemStatus?) async throws -> DSAProblemDTO { fatalError() }
    func deleteProblem(id: UUID) async throws {}
    func scheduleManualRevision(problemID: UUID, scheduledFor: Date) async throws -> RevisionRecordDTO { fatalError() }
    func completeRevision(revisionID: UUID, outcome: RevisionOutcome, customIntervals: [Int]?) async throws -> DSAProblemDTO { fatalError() }
    func importCSV(_ csvText: String, intoSheetID: UUID, overwriteProgress: Bool) async throws -> DSACSVImportReport { fatalError() }
}
