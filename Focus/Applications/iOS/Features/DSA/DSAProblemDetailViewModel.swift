import FocusCore
import Foundation
import Observation

@MainActor
@Observable
final class DSAProblemDetailViewModel {
    private(set) var problem: DSAProblemDTO
    private(set) var topics: [DSATopicDTO]
    private(set) var isSaving = false
    private(set) var errorMessage: String?

    @ObservationIgnored private let dsaRepository: any DSARepository
    @ObservationIgnored private let sessionRepository: (any StudySessionRepository)?
    @ObservationIgnored private let clock: any FocusClock

    init(
        problem: DSAProblemDTO,
        topics: [DSATopicDTO],
        dsaRepository: any DSARepository,
        sessionRepository: (any StudySessionRepository)? = nil,
        clock: any FocusClock = SystemFocusClock()
    ) {
        self.problem = problem
        self.topics = topics
        self.dsaRepository = dsaRepository
        self.sessionRepository = sessionRepository
        self.clock = clock
    }

    var pendingRevision: RevisionRecordDTO? {
        problem.revisions.first(where: \.isPending)
    }

    var completedRevisions: [RevisionRecordDTO] {
        problem.revisions.filter { !$0.isPending }
    }

    var isRevisionDue: Bool {
        problem.isRevisionDue(asOf: clock.now)
    }

    func load() async {
        do {
            async let refreshedProblem = dsaRepository.fetchProblem(id: problem.id)
            async let loadedTopics = dsaRepository.fetchTopics(sheetID: problem.sheetID)
            let (fetchedProblem, fetchedTopics) = try await (refreshedProblem, loadedTopics)
            if let fetchedProblem {
                problem = fetchedProblem
            }
            topics = fetchedTopics
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @discardableResult
    func updateProblem(_ input: UpdateDSAProblemInput) async -> Bool {
        isSaving = true
        defer { isSaving = false }
        do {
            problem = try await dsaRepository.updateProblem(input)
            errorMessage = nil
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func recordPractice(
        additionalMinutes: Int,
        incrementAttempt: Bool,
        newStatus: DSAProblemStatus?
    ) async {
        do {
            problem = try await dsaRepository.recordPractice(
                problemID: problem.id,
                additionalSeconds: max(0, additionalMinutes) * 60,
                incrementAttempt: incrementAttempt,
                newStatus: newStatus
            )
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func scheduleManualRevision(date: Date) async {
        do {
            _ = try await dsaRepository.scheduleManualRevision(problemID: problem.id, scheduledFor: date)
            if let refreshed = try await dsaRepository.fetchProblem(id: problem.id) {
                problem = refreshed
            }
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func completeRevision(outcome: RevisionOutcome) async {
        do {
            let revision: RevisionRecordDTO
            if let existing = pendingRevision {
                revision = existing
            } else {
                revision = try await dsaRepository.scheduleManualRevision(
                    problemID: problem.id,
                    scheduledFor: clock.now
                )
            }
            let customIntervals: [Int]?
            if let sessionRepository {
                let settings = try await sessionRepository.fetchSettings()
                customIntervals = settings.revisionPreset.intervals
            } else {
                customIntervals = nil
            }
            problem = try await dsaRepository.completeRevision(
                revisionID: revision.id,
                outcome: outcome,
                customIntervals: customIntervals
            )
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
