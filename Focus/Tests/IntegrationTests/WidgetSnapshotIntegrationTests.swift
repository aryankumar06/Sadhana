import FocusCore
import Foundation
import SwiftData
import XCTest
@testable import FocusiOS

final class WidgetSnapshotIntegrationTests: XCTestCase {
    private var tempDirectory: URL!

    override func setUpWithError() throws {
        tempDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("FocusWidgetTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDirectory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDirectory)
    }

    func testWidgetSnapshotStorePersistsAtomicallyAndHandlesCorruptFileGracefully() throws {
        let container = AppGroupContainer(
            injectedDirectory: tempDirectory,
            storageLocation: .localFallback(reason: "Test sandbox")
        )
        let store = WidgetSnapshotStore(container: container)
        let now = Date(timeIntervalSince1970: 1_751_500_000)

        // Missing file -> truthful empty state without crash
        let initial = store.loadSnapshot(now: now)
        XCTAssertNil(initial.sessionID)
        XCTAssertEqual(initial.effectiveState(at: now), .idle)

        let payload = WidgetDisplaySnapshot(
            generatedAt: now,
            sessionID: UUID(),
            sessionTitle: "System Design",
            sessionState: .active,
            sessionMode: .deepStudy,
            intervalStartedAt: now,
            intervalEndsAt: now.addingTimeInterval(60 * 60),
            plannedBlockSeconds: 60 * 60,
            baseClosedTodayFocusedSeconds: 1800,
            baseClosedTodayBreakSeconds: 300,
            dailyGoalSeconds: 6 * 3600,
            currentStreakDays: 3,
            currentSubjectName: "System Design",
            upcomingTasks: [
                WidgetDisplayTaskSummary(id: UUID(), title: "Consistent Hashing notes", subjectName: "System Design", priority: .high)
            ],
            shieldsActive: true,
            showTimerSeconds: true
        )
        _ = try store.saveSnapshot(payload, reloadTimelines: false)

        let loaded = store.loadSnapshot(now: now)
        XCTAssertEqual(loaded, payload)
        XCTAssertEqual(loaded.effectiveState(at: now.addingTimeInterval(10)), .ongoing(isBreak: false, endsAt: now.addingTimeInterval(60 * 60)))

        // Simulate corrupt widget JSON file -> extension falls back safely to .empty rather than crashing
        try Data("not-valid-json".utf8).write(to: container.fileURL(named: WidgetSnapshotStore.fileName))
        let recovered = store.loadSnapshot(now: now)
        XCTAssertNil(recovered.sessionID)
        XCTAssertEqual(recovered.effectiveState(at: now), .idle)
    }

    @MainActor
    func testDashboardComputeProducesValidWidgetSnapshotFromPersistedSwiftDataRecords() async throws {
        let storeURL = tempDirectory.appendingPathComponent("widget_dashboard.sqlite")
        let clockNow = Date(timeIntervalSince1970: 1_751_600_000)
        let clock = WidgetIntegrationClock(now: clockNow)
        let container = try FocusModelContainerFactory.atURL(storeURL)

        let workspaceRepo = SwiftDataStudyWorkspaceRepository(modelContainer: container, clock: clock, originDeviceID: "iphone")
        let lectureRepo = SwiftDataLectureRepository(modelContainer: container, clock: clock, originDeviceID: "iphone")
        let dsaRepo = SwiftDataDSARepository(modelContainer: container, clock: clock, originDeviceID: "iphone")
        let sessionRepo = SwiftDataSessionRepository(modelContainer: container, clock: clock, originDeviceID: "iphone")

        let subject = try await workspaceRepo.createSubject(CreateSubjectInput(name: "Operating Systems"))
        let board = try await workspaceRepo.createBoard(title: "OS Prep", subjectID: subject.id, defaultView: .kanban)
        let columns = try await workspaceRepo.fetchColumns(boardID: board.id)
        let columnID = try XCTUnwrap(columns.first?.id)
        _ = try await workspaceRepo.createCard(
            CreateCardInput(
                boardID: board.id,
                columnID: columnID,
                subjectID: subject.id,
                title: "Read Deadlock Prevention",
                priority: .high
            )
        )

        let groupContainer = AppGroupContainer(injectedDirectory: tempDirectory)
        let widgetStore = WidgetSnapshotStore(container: groupContainer)

        let vm = DashboardViewModel(
            sessionRepository: sessionRepo,
            workspaceRepository: workspaceRepo,
            lectureRepository: lectureRepo,
            dsaRepository: dsaRepo,
            clock: clock,
            onDidComputeSnapshot: { snapshot, settings in
                let widgetSnap = WidgetDisplaySnapshot.fromDashboardSnapshot(
                    snapshot,
                    settings: settings,
                    shieldsActive: false,
                    at: clock.now
                )
                _ = try? widgetStore.saveSnapshot(widgetSnap, reloadTimelines: false)
            }
        )

        await vm.load()
        let saved = widgetStore.loadSnapshot(now: clockNow)
        XCTAssertEqual(saved.upcomingTasks.first?.title, "Read Deadlock Prevention")
        XCTAssertEqual(saved.upcomingTasks.first?.subjectName, "Operating Systems")
        XCTAssertEqual(saved.effectiveState(at: clockNow), .idle)
        XCTAssertEqual(saved.baseClosedTodayBreakSeconds, 0)
    }
}

private struct WidgetIntegrationClock: FocusClock {
    let now: Date
}
