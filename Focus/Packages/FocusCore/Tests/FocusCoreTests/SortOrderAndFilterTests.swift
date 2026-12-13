import FocusCore
import Foundation
import XCTest

final class SortOrderAndFilterTests: XCTestCase {
    private let baseDate = Date(timeIntervalSince1970: 1_700_000_000)

    private func makeMetadata() -> RecordMetadata {
        RecordMetadata(createdAt: baseDate, updatedAt: baseDate, originDeviceID: "device-1")
    }

    private func makeItem(
        id: UUID = UUID(),
        boardID: UUID = UUID(),
        columnID: UUID? = nil,
        subjectID: UUID? = nil,
        title: String,
        details: String = "",
        priority: StudyPriority = .none,
        tags: [String] = [],
        sortOrder: Double,
        isCompleted: Bool = false,
        subtaskTitles: [String] = []
    ) -> StudyItemDTO {
        let meta = makeMetadata()
        let taskID = UUID()
        let task = StudyTaskDTO(
            id: taskID,
            subjectID: subjectID,
            title: title,
            isCompleted: isCompleted,
            completedAt: isCompleted ? baseDate : nil,
            priority: priority,
            sortOrder: sortOrder,
            metadata: meta
        )
        let subtasks = subtaskTitles.enumerated().map { index, subTitle in
            StudyTaskDTO(
                subjectID: subjectID,
                parentTaskID: taskID,
                title: subTitle,
                sortOrder: Double(index + 1) * 100,
                metadata: meta
            )
        }
        return StudyItemDTO(
            id: id,
            boardID: boardID,
            columnID: columnID,
            taskID: taskID,
            title: title,
            details: details,
            priority: priority,
            tags: tags,
            sortOrder: sortOrder,
            metadata: meta,
            task: task,
            subtasks: subtasks
        )
    }

    // MARK: - SortOrderCalculator

    func testNextOrderAndMidpointCalculations() {
        XCTAssertEqual(SortOrderCalculator.nextOrder(after: nil), 100.0)
        XCTAssertEqual(SortOrderCalculator.nextOrder(after: 250.0), 350.0)
        XCTAssertEqual(SortOrderCalculator.midpoint(between: 100.0, and: 200.0), 150.0)
        XCTAssertEqual(SortOrderCalculator.midpoint(between: 100.0, and: nil), 200.0)
        XCTAssertEqual(SortOrderCalculator.midpoint(between: nil, and: 100.0), 0.0)
        XCTAssertEqual(SortOrderCalculator.midpoint(between: nil, and: nil), 100.0)
        XCTAssertEqual(SortOrderCalculator.rebalancedOrders(count: 3), [100.0, 200.0, 300.0])
        XCTAssertEqual(SortOrderCalculator.rebalancedOrders(count: 0), [])
    }

    func testTagParsingDeduplicatesCaseInsensitivelyAndTrims() {
        let parsed = SortOrderCalculator.parseTags("  os , kernel, OS,  , deadlocks , Kernel ")
        XCTAssertEqual(parsed, ["os", "kernel", "deadlocks"])
        XCTAssertEqual(SortOrderCalculator.formatTags(parsed), "os, kernel, deadlocks")
    }

    func testPriorityComparableOrdering() {
        XCTAssertTrue(StudyPriority.none < .low)
        XCTAssertTrue(StudyPriority.low < .medium)
        XCTAssertTrue(StudyPriority.medium < .high)
    }

    // MARK: - StudyWorkspaceFilterEngine

    func testFilterBySubjectColumnPriorityAndCompletion() {
        let osSubject = UUID()
        let dbmsSubject = UUID()
        let plannedColumn = UUID()
        let doneColumn = UUID()

        let items = [
            makeItem(columnID: plannedColumn, subjectID: osSubject, title: "Scheduling", priority: .high, sortOrder: 100),
            makeItem(columnID: plannedColumn, subjectID: dbmsSubject, title: "B+ Trees", priority: .high, sortOrder: 200),
            makeItem(columnID: doneColumn, subjectID: osSubject, title: "Paging", priority: .medium, sortOrder: 300, isCompleted: true),
            makeItem(columnID: plannedColumn, subjectID: osSubject, title: "Mutexes", priority: .low, sortOrder: 400),
        ]

        let onlyActiveOSHigh = StudyWorkspaceFilterEngine.filterAndSort(
            items,
            using: StudyWorkspaceFilter(
                subjectID: osSubject,
                columnID: plannedColumn,
                priority: .high,
                completion: .active
            )
        )
        XCTAssertEqual(onlyActiveOSHigh.map(\.title), ["Scheduling"])

        let completedOnly = StudyWorkspaceFilterEngine.filterAndSort(
            items,
            using: StudyWorkspaceFilter(completion: .completed)
        )
        XCTAssertEqual(completedOnly.map(\.title), ["Paging"])
    }

    func testSearchMatchesTitleDetailsTagsAndSubtasksCaseInsensitively() {
        let items = [
            makeItem(title: "Virtual Memory", sortOrder: 100),
            makeItem(title: "Lecture 4", details: "Covers page replacement", sortOrder: 200),
            makeItem(title: "Disk IO", tags: ["NVMe", "storage"], sortOrder: 300),
            makeItem(title: "CPU Notes", sortOrder: 400, subtaskTitles: ["Revise TLB shootdown"]),
        ]

        XCTAssertEqual(
            StudyWorkspaceFilterEngine.filterAndSort(items, using: StudyWorkspaceFilter(searchQuery: "PAGE")).map(\.title),
            ["Lecture 4"]
        )
        XCTAssertEqual(
            StudyWorkspaceFilterEngine.filterAndSort(items, using: StudyWorkspaceFilter(searchQuery: "nvme")).map(\.title),
            ["Disk IO"]
        )
        XCTAssertEqual(
            StudyWorkspaceFilterEngine.filterAndSort(items, using: StudyWorkspaceFilter(searchQuery: "tlb")).map(\.title),
            ["CPU Notes"]
        )
    }

    func testSortByPriorityBreaksTiesBySortOrderThenUUID() {
        let idA = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        let idB = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!

        let items = [
            makeItem(title: "Low Item", priority: .low, sortOrder: 50),
            makeItem(id: idB, title: "High B", priority: .high, sortOrder: 100),
            makeItem(id: idA, title: "High A", priority: .high, sortOrder: 100),
            makeItem(title: "High Earlier", priority: .high, sortOrder: 25),
            makeItem(title: "Medium", priority: .medium, sortOrder: 10),
        ]

        let sorted = StudyWorkspaceFilterEngine.filterAndSort(
            items,
            using: StudyWorkspaceFilter(sortByPriority: true)
        )
        XCTAssertEqual(
            sorted.map(\.title),
            ["High Earlier", "High A", "High B", "Medium", "Low Item"]
        )
    }

    func testSubjectSummaryCompletionFractionClampsAndHandlesZero() {
        let meta = makeMetadata()
        let subject = SubjectDTO(name: "OS", metadata: meta)
        let empty = SubjectSummary(subject: subject, boardCount: 0, totalTaskCount: 0, completedTaskCount: 0)
        XCTAssertEqual(empty.completionFraction, 0)

        let partial = SubjectSummary(subject: subject, boardCount: 2, totalTaskCount: 4, completedTaskCount: 3)
        XCTAssertEqual(partial.completionFraction, 0.75, accuracy: 0.0001)
    }
}
