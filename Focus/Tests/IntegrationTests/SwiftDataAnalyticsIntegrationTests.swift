import FocusCore
import Foundation
import SwiftData
import XCTest
@testable import FocusiOS

final class SwiftDataAnalyticsIntegrationTests: XCTestCase {
    private var tempDirectory: URL!
    private var storeURL: URL!

    override func setUpWithError() throws {
        tempDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("FocusAnalyticsTests-\(UUID().uuidString)", isDirectory: true)
        storeURL = tempDirectory.appendingPathComponent("StudyWorkspace.sqlite")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDirectory)
    }

    private func makeStack(clock: any FocusClock) throws -> (
        session: SwiftDataSessionRepository,
        workspace: SwiftDataStudyWorkspaceRepository,
        lecture: SwiftDataLectureRepository,
        dsa: SwiftDataDSARepository
    ) {
        let container = try FocusModelContainerFactory.atURL(storeURL)
        return (
            SwiftDataSessionRepository(modelContainer: container, clock: clock, originDeviceID: "analytics-test"),
            SwiftDataStudyWorkspaceRepository(modelContainer: container, clock: clock, originDeviceID: "analytics-test"),
            SwiftDataLectureRepository(modelContainer: container, clock: clock, originDeviceID: "analytics-test"),
            SwiftDataDSARepository(modelContainer: container, clock: clock, originDeviceID: "analytics-test")
        )
    }

    @MainActor
    func testAnalyticsSeparatesTenHourLectureFocusBreakAndFlagsBehindSubject() async throws {
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let start = try XCTUnwrap(DateComponents(calendar: utcCal, year: 2026, month: 5, day: 15, hour: 10, minute: 0).date)
        let clock = MutableAnalyticsClock(now: start)

        do {
            let stack = try makeStack(clock: clock)
            let subject = try await stack.workspace.createSubject(
                CreateSubjectInput(
                    name: "Operating Systems",
                    priority: .high,
                    targetCompletionDate: start.addingTimeInterval(-86_400),
                    targetStudyHours: 10
                )
            )
            let board = try await stack.workspace.createBoard(title: "OS Board", subjectID: subject.id, defaultView: .kanban)
            let cols = try await stack.workspace.fetchColumns(boardID: board.id)
            _ = try await stack.workspace.createCard(
                CreateCardInput(
                    boardID: board.id,
                    columnID: cols.first?.id,
                    subjectID: subject.id,
                    title: "Read Virtual Memory"
                )
            )

            let lecture = try await stack.lecture.createLecture(
                CreateLectureInput(
                    subjectID: subject.id,
                    originalURL: "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
                    canonicalURL: "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
                    videoID: "dQw4w9WgXcQ",
                    title: "OS 10h Complete Course",
                    durationSeconds: 10 * 3600
                )
            )
            _ = try await stack.lecture.addWatchedRange(
                lectureID: lecture.id,
                range: WatchedRange(startSeconds: 0, endSeconds: 7200)!,
                updateLastPosition: true
            )

            let coordinator = SessionEngineCoordinator(
                repository: stack.session,
                authorizer: AnalyticsAuthorizer(),
                selectionStore: AnalyticsSelectionStore(),
                shieldEnforcer: AnalyticsScopedEnforcer(),
                scheduleMonitor: AnalyticsScheduleMonitor(),
                notificationScheduler: AnalyticsNotificationScheduler(),
                clock: clock,
                calendar: utcCal
            )

            _ = try await coordinator.startSession(
                StartStudySessionInput(
                    title: "OS Block 1",
                    mode: .lecture,
                    blockMinutes: 90,
                    breakMinutes: 15,
                    blockDistractions: false,
                    subjectID: subject.id,
                    lectureID: lecture.id
                )
            )
            clock.now = start.addingTimeInterval(90 * 60)
            _ = try await coordinator.startBreak()
            clock.now = start.addingTimeInterval(105 * 60)
            _ = try await coordinator.finishSession(kind: .completed)
        }

        // Reopen container against disk SQLite and evaluate DashboardViewModel
        let checkTime = start.addingTimeInterval(110 * 60)
        let stack2 = try makeStack(clock: MutableAnalyticsClock(now: checkTime))
        let vm = DashboardViewModel(
            sessionRepository: stack2.session,
            workspaceRepository: stack2.workspace,
            lectureRepository: stack2.lecture,
            dsaRepository: stack2.dsa,
            clock: MutableAnalyticsClock(now: checkTime),
            calendar: utcCal
        )
        await vm.load()

        XCTAssertEqual(vm.todayFocusedSeconds(at: checkTime), 5400)
        XCTAssertEqual(vm.todayBreakSeconds(at: checkTime), 900)
        XCTAssertEqual(vm.snapshot.todayPlannedFocusSeconds, 5400)
        XCTAssertEqual(vm.snapshot.subjectsFallingBehind.count, 1)
        XCTAssertEqual(vm.snapshot.subjectsFallingBehind.first?.actualFocusedSeconds, 5400)
        XCTAssertEqual(vm.snapshot.continueLearningLectures.first?.watchedSeconds, 7200)
        XCTAssertEqual(vm.snapshot.continueLearningLectures.first?.remainingSeconds, 28800)
    }

    @MainActor
    func testMultiDayStreaksWeeklySummaryAndUpcomingDSARevisionsFromSQLite() async throws {
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let day3 = try XCTUnwrap(DateComponents(calendar: utcCal, year: 2026, month: 5, day: 15, hour: 15).date)
        let day2 = try XCTUnwrap(utcCal.date(byAdding: .day, value: -1, to: day3))
        let day1 = try XCTUnwrap(utcCal.date(byAdding: .day, value: -2, to: day3))

        let clock = MutableAnalyticsClock(now: day3)
        do {
            let stack = try makeStack(clock: clock)
            var settings = try await stack.session.fetchSettings()
            settings.dailyFocusGoalSeconds = 3600
            _ = try await stack.session.updateSettings(settings)

            let meta = RecordMetadata(createdAt: day3, updatedAt: day3)
            for (index, date) in [day1, day2, day3].enumerated() {
                let dayKey = StudySessionStateMachine.calendarDayKey(for: date, calendar: utcCal)
                _ = try await stack.session.recordProgressEvent(
                    ProgressEventDTO(
                        id: DeterministicUUID.v5(namespace: DeterministicUUID.focusNamespace, name: "streak-\(index)"),
                        kind: .focusBlockCompleted,
                        occurredAt: date,
                        calendarDayKey: dayKey,
                        durationSeconds: 3600,
                        mode: .dsaPractice,
                        metadata: meta
                    )
                )
            }

            let sheet = try await stack.dsa.createSheet(CreateDSASheetInput(name: "Blind 75", sourceLabel: "Blind"))
            let topic = try await stack.dsa.createTopic(sheetID: sheet.id, name: "Dynamic Programming")
            let problem = try await stack.dsa.createProblem(
                CreateDSAProblemInput(
                    sheetID: sheet.id,
                    topicID: topic.id,
                    title: "House Robber",
                    difficulty: .medium,
                    status: .needsRevision
                )
            )
            _ = try await stack.dsa.scheduleManualRevision(
                problemID: problem.id,
                scheduledFor: day3.addingTimeInterval(2 * 86_400)
            )
        }

        let stack2 = try makeStack(clock: MutableAnalyticsClock(now: day3))
        let vm = DashboardViewModel(
            sessionRepository: stack2.session,
            workspaceRepository: stack2.workspace,
            lectureRepository: stack2.lecture,
            dsaRepository: stack2.dsa,
            clock: MutableAnalyticsClock(now: day3),
            calendar: utcCal
        )
        await vm.load()

        XCTAssertEqual(vm.snapshot.streak.currentStudyStreakDays, 3)
        XCTAssertEqual(vm.snapshot.streak.currentGoalStreakDays, 3)
        XCTAssertEqual(vm.snapshot.weeklySummary.days.count, 7)
        XCTAssertEqual(vm.snapshot.weeklySummary.totalFocusedSeconds, 3 * 3600)
        XCTAssertEqual(vm.snapshot.weeklySummary.daysMeetingGoal, 3)
        XCTAssertEqual(vm.snapshot.upcomingRevisions.count, 1)
        XCTAssertEqual(vm.snapshot.topicsNeedingRevision.map(\.topicName), ["Dynamic Programming"])
    }
}

// MARK: - Integration Test Doubles

private final class MutableAnalyticsClock: FocusClock, @unchecked Sendable {
    var now: Date
    init(now: Date) { self.now = now }
}

private actor AnalyticsAuthorizer: FamilyControlsAuthorizing {
    func currentAuthorizationState() async -> AuthorizationState { .notDetermined }
    func requestIndividualAuthorization() async throws -> AuthorizationState { .notDetermined }
    nonisolated func authorizationStateStream() -> AsyncStream<AuthorizationState> {
        AsyncStream { $0.finish() }
    }
}

private actor AnalyticsSelectionStore: AppSelectionPersisting {
    func loadSelectionSummary() async throws -> (summary: LocalSelectionSummary, storage: StorageLocation) {
        (.empty(), .appGroup(identifier: "group.dev.sadhana.focus"))
    }
    func clearSelection() async throws {}
}

private actor AnalyticsScopedEnforcer: ScopedShieldEnforcing {
    func applyShields(scope: EnforcementScope) async throws {}
    func clearShields(scope: EnforcementScope) async throws {}
    func hasActiveShields(scope: EnforcementScope) async -> Bool { false }
}

private actor AnalyticsScheduleMonitor: DeviceActivityScheduleMonitoring {
    func syncSchedules(_ schedules: [FocusScheduleDTO]) async throws {}
}

private actor AnalyticsNotificationScheduler: StudyNotificationScheduling {
    func scheduleIntervalEndNotification(sessionID: UUID, mode: StudySessionMode, isBreak: Bool, endsAt: Date) async {}
    func cancelNotifications(sessionID: UUID) async {}
}
