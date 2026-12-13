import Foundation
import SwiftData

/// Builds local-first `ModelContainer` instances for production and deterministic tests.
/// CloudKit synchronization is intentionally disabled (`.none`) in Milestone 2; personal sync is added in Milestone 7.
enum FocusModelContainerFactory {
    static let storeFileName = "FocusStudyStore.sqlite"

    static func live(fileManager: FileManager = .default) throws -> ModelContainer {
        let supportDir = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let focusDir = supportDir.appendingPathComponent("Focus", isDirectory: true)
        try createProtectedDirectory(at: focusDir, fileManager: fileManager)
        let storeURL = focusDir.appendingPathComponent(storeFileName)
        return try atURL(storeURL)
    }

    static func atURL(_ url: URL) throws -> ModelContainer {
        let directory = url.deletingLastPathComponent()
        try createProtectedDirectory(at: directory, fileManager: .default)
        let schema = Schema(versionedSchema: FocusSchemaV1.self)
        let config = ModelConfiguration(
            "FocusStudyWorkspace",
            schema: schema,
            url: url,
            allowsSave: true,
            cloudKitDatabase: .none
        )
        return try ModelContainer(
            for: schema,
            migrationPlan: FocusMigrationPlan.self,
            configurations: [config]
        )
    }

    private static func createProtectedDirectory(at url: URL, fileManager: FileManager) throws {
        try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        #if os(iOS)
        try? fileManager.setAttributes(
            [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
            ofItemAtPath: url.path
        )
        #endif
    }

    static func inMemory() throws -> ModelContainer {
        let schema = Schema(versionedSchema: FocusSchemaV1.self)
        let config = ModelConfiguration(
            "FocusStudyWorkspaceInMemory",
            schema: schema,
            isStoredInMemoryOnly: true,
            allowsSave: true,
            cloudKitDatabase: .none
        )
        return try ModelContainer(
            for: schema,
            migrationPlan: FocusMigrationPlan.self,
            configurations: [config]
        )
    }
}
