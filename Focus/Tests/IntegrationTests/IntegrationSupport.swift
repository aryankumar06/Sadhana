import FocusCore
import Foundation

struct FixedClock: FocusClock {
    let now: Date
    init(_ date: Date = Date(timeIntervalSince1970: 1_700_000_000)) { now = date }
}

func makeSummary(apps: Int = 0, categories: Int = 0, domains: Int = 0) -> LocalSelectionSummary {
    LocalSelectionSummary(
        applicationCount: apps,
        categoryCount: categories,
        webDomainCount: domains,
        updatedAt: Date(timeIntervalSince1970: 1_700_000_000)
    )
}
