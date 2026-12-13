import Foundation

/// Privacy-preserving summary of the owner's locally selected apps, categories, and web domains.
/// Never stores, serializes, or logs raw selection tokens.
public struct LocalSelectionSummary: Sendable, Equatable, Codable {
    public let applicationCount: Int
    public let categoryCount: Int
    public let webDomainCount: Int
    public let updatedAt: Date

    public init(
        applicationCount: Int,
        categoryCount: Int,
        webDomainCount: Int,
        updatedAt: Date
    ) {
        self.applicationCount = max(0, applicationCount)
        self.categoryCount = max(0, categoryCount)
        self.webDomainCount = max(0, webDomainCount)
        self.updatedAt = updatedAt
    }

    public var totalSelectedCount: Int {
        applicationCount + categoryCount + webDomainCount
    }

    public var isEmpty: Bool {
        totalSelectedCount == 0
    }

    public static func empty(at date: Date = .distantPast) -> LocalSelectionSummary {
        LocalSelectionSummary(
            applicationCount: 0,
            categoryCount: 0,
            webDomainCount: 0,
            updatedAt: date
        )
    }
}
