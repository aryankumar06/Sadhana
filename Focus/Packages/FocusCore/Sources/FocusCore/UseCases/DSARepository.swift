import Foundation

/// Persistence boundary for Milestone 4 DSA Sheets, Topics, Problems, Revisions, and CSV imports.
public protocol DSARepository: Sendable {
    // MARK: - Sheets

    func fetchSheetSummaries(includeArchived: Bool) async throws -> [DSASheetSummary]
    func fetchSheet(id: UUID) async throws -> DSASheetDTO?
    func createSheet(_ input: CreateDSASheetInput) async throws -> DSASheetDTO
    func updateSheet(_ input: UpdateDSASheetInput) async throws -> DSASheetDTO
    func deleteSheet(id: UUID) async throws

    // MARK: - Topics

    func fetchTopics(sheetID: UUID) async throws -> [DSATopicDTO]
    func createTopic(sheetID: UUID, name: String) async throws -> DSATopicDTO
    func deleteTopic(id: UUID) async throws

    // MARK: - Problems

    func fetchProblems(sheetID: UUID?) async throws -> [DSAProblemDTO]
    func fetchProblem(id: UUID) async throws -> DSAProblemDTO?
    func createProblem(_ input: CreateDSAProblemInput) async throws -> DSAProblemDTO
    func updateProblem(_ input: UpdateDSAProblemInput) async throws -> DSAProblemDTO
    func recordPractice(
        problemID: UUID,
        additionalSeconds: Int,
        incrementAttempt: Bool,
        newStatus: DSAProblemStatus?
    ) async throws -> DSAProblemDTO
    func deleteProblem(id: UUID) async throws

    // MARK: - Revisions

    func scheduleManualRevision(problemID: UUID, scheduledFor: Date) async throws -> RevisionRecordDTO
    func completeRevision(
        revisionID: UUID,
        outcome: RevisionOutcome,
        customIntervals: [Int]?
    ) async throws -> DSAProblemDTO

    // MARK: - CSV Import

    func importCSV(
        _ csvText: String,
        intoSheetID: UUID,
        overwriteProgress: Bool
    ) async throws -> DSACSVImportReport
}
