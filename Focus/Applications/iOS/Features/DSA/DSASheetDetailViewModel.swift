import FocusCore
import Foundation
import Observation

@MainActor
@Observable
final class DSASheetDetailViewModel {
    struct TopicSectionGroup: Identifiable, Equatable {
        let id: String
        let topicName: String
        let solvedCount: Int
        let totalCount: Int
        let problems: [DSAProblemDTO]

        var completionFraction: Double {
            guard totalCount > 0 else { return 0 }
            return Double(solvedCount) / Double(totalCount)
        }
    }

    private(set) var sheet: DSASheetDTO
    private(set) var topics: [DSATopicDTO] = []
    private(set) var problems: [DSAProblemDTO] = []
    private(set) var analytics = DSAAnalyticsSnapshot()
    private(set) var lastImportReport: DSACSVImportReport?
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    var filter = DSAProblemFilter()
    var groupByTopic = true

    @ObservationIgnored private let dsaRepository: any DSARepository
    @ObservationIgnored private let sessionRepository: (any StudySessionRepository)?
    @ObservationIgnored private let clock: any FocusClock

    init(
        sheet: DSASheetDTO,
        dsaRepository: any DSARepository,
        sessionRepository: (any StudySessionRepository)? = nil,
        clock: any FocusClock = SystemFocusClock()
    ) {
        self.sheet = sheet
        self.dsaRepository = dsaRepository
        self.sessionRepository = sessionRepository
        self.clock = clock
    }

    var filteredProblems: [DSAProblemDTO] {
        DSAAnalyticsCalculator.filterProblems(problems, using: filter, asOf: clock.now)
    }

    var groupedSections: [TopicSectionGroup] {
        let items = filteredProblems
        guard !items.isEmpty else { return [] }

        let topicOrderByName = Dictionary(
            topics.enumerated().map { idx, topic in
                (topic.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), idx)
            },
            uniquingKeysWith: { first, _ in first }
        )

        var buckets: [String: [DSAProblemDTO]] = [:]
        for item in items {
            let label = item.topicName.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolved = label.isEmpty ? "Uncategorized" : label
            buckets[resolved, default: []].append(item)
        }

        return buckets.keys.sorted { lhs, rhs in
            let lOrder = topicOrderByName[lhs.lowercased()] ?? Int.max
            let rOrder = topicOrderByName[rhs.lowercased()] ?? Int.max
            if lOrder != rOrder { return lOrder < rOrder }
            return lhs.localizedCaseInsensitiveCompare(rhs) == .orderedAscending
        }.map { key in
            let groupProblems = buckets[key] ?? []
            let solved = groupProblems.filter(\.status.isSolvedOrMastered).count
            return TopicSectionGroup(
                id: key.lowercased(),
                topicName: key,
                solvedCount: solved,
                totalCount: groupProblems.count,
                problems: groupProblems
            )
        }
    }

    var canPopulateCuratedQuestions: Bool {
        DSACuratedSheetsCatalog.csv(forTemplateNamed: sheet.name) != nil
    }

    var availableStandardTopics: [String] {
        let existing = Set(topics.map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
        return DSATopicDTO.standardTopicNames.filter { !existing.contains($0.lowercased()) }
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            async let refreshedSheet = dsaRepository.fetchSheet(id: sheet.id)
            async let loadedTopics = dsaRepository.fetchTopics(sheetID: sheet.id)
            async let loadedProblems = dsaRepository.fetchProblems(sheetID: sheet.id)

            let (fetchedSheet, fetchedTopics, fetchedProblems) = try await (refreshedSheet, loadedTopics, loadedProblems)
            if let fetchedSheet {
                sheet = fetchedSheet
            }
            topics = fetchedTopics
            problems = fetchedProblems
            analytics = DSAAnalyticsCalculator.computeAnalytics(
                problems: fetchedProblems,
                topics: fetchedTopics,
                asOf: clock.now
            )
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @discardableResult
    func addTopic(name: String) async -> DSATopicDTO? {
        do {
            let topic = try await dsaRepository.createTopic(sheetID: sheet.id, name: name)
            errorMessage = nil
            await load()
            return topic
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func deleteTopic(id: UUID) async {
        do {
            try await dsaRepository.deleteTopic(id: id)
            if filter.topicID == id {
                filter.topicID = nil
            }
            errorMessage = nil
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @discardableResult
    func addProblem(_ input: CreateDSAProblemInput) async -> DSAProblemDTO? {
        do {
            let problem = try await dsaRepository.createProblem(input)
            errorMessage = nil
            await load()
            return problem
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func setProblemStatus(_ problem: DSAProblemDTO, to newStatus: DSAProblemStatus) async {
        do {
            let shouldIncrementAttempt = newStatus.isSolvedOrMastered && !problem.status.isSolvedOrMastered
            _ = try await dsaRepository.recordPractice(
                problemID: problem.id,
                additionalSeconds: 0,
                incrementAttempt: shouldIncrementAttempt,
                newStatus: newStatus
            )
            errorMessage = nil
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func toggleQuickSolve(_ problem: DSAProblemDTO) async {
        let nextStatus: DSAProblemStatus = problem.status.isSolvedOrMastered ? .notStarted : .solved
        await setProblemStatus(problem, to: nextStatus)
    }

    @discardableResult
    func populateCuratedQuestions() async -> DSACSVImportReport? {
        guard let csv = DSACuratedSheetsCatalog.csv(forTemplateNamed: sheet.name) else {
            return nil
        }
        return await importCSV(text: csv, overwriteProgress: false)
    }

    func deleteProblem(id: UUID) async {
        do {
            try await dsaRepository.deleteProblem(id: id)
            errorMessage = nil
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @discardableResult
    func importCSV(text: String, overwriteProgress: Bool) async -> DSACSVImportReport? {
        do {
            let report = try await dsaRepository.importCSV(
                text,
                intoSheetID: sheet.id,
                overwriteProgress: overwriteProgress
            )
            lastImportReport = report
            errorMessage = nil
            await load()
            return report
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func clearFilters() {
        filter = DSAProblemFilter()
    }

    func makeProblemDetailViewModel(for problem: DSAProblemDTO) -> DSAProblemDetailViewModel {
        DSAProblemDetailViewModel(
            problem: problem,
            topics: topics,
            dsaRepository: dsaRepository,
            sessionRepository: sessionRepository,
            clock: clock
        )
    }
}
