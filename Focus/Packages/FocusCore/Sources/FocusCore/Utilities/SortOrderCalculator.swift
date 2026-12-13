import Foundation

/// Pure fractional-indexing and tag serialization utilities.
public enum SortOrderCalculator {
    public static let defaultStep: Double = 100.0

    /// Returns a sort order strictly greater than `existingMax`, starting at `100.0`.
    public static func nextOrder(after existingMax: Double?) -> Double {
        guard let existingMax else { return defaultStep }
        return existingMax + defaultStep
    }

    /// Computes a deterministic sort order between optional predecessor and successor values.
    public static func midpoint(between previous: Double?, and next: Double?) -> Double {
        switch (previous, next) {
        case let (.some(lhs), .some(rhs)):
            return (lhs + rhs) / 2.0
        case let (.some(lhs), .none):
            return lhs + defaultStep
        case let (.none, .some(rhs)):
            return rhs - defaultStep
        case (.none, .none):
            return defaultStep
        }
    }

    /// Generates evenly spaced sort orders for explicit drag/priority reindexing.
    public static func rebalancedOrders(count: Int) -> [Double] {
        guard count > 0 else { return [] }
        return (1...count).map { Double($0) * defaultStep }
    }

    /// Parses comma-separated tag text into unique trimmed tags preserving order.
    public static func parseTags(_ rawText: String) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for piece in rawText.split(separator: ",") {
            let trimmed = piece.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let key = trimmed.lowercased()
            guard seen.insert(key).inserted else { continue }
            result.append(trimmed)
        }
        return result
    }

    /// Formats tags back into comma-separated storage text.
    public static func formatTags(_ tags: [String]) -> String {
        parseTags(tags.joined(separator: ",")).joined(separator: ", ")
    }
}

/// Deterministic filtering and sorting over `StudyItemDTO` lists.
public enum StudyWorkspaceFilterEngine {
    public static func filterAndSort(
        _ items: [StudyItemDTO],
        using filter: StudyWorkspaceFilter
    ) -> [StudyItemDTO] {
        let query = filter.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)

        let filtered = items.filter { item in
            if let subjectID = filter.subjectID, item.subjectID != subjectID {
                return false
            }
            if let columnID = filter.columnID, item.columnID != columnID {
                return false
            }
            if let priority = filter.priority, item.priority != priority {
                return false
            }
            switch filter.completion {
            case .all:
                break
            case .active:
                if item.isCompleted { return false }
            case .completed:
                if !item.isCompleted { return false }
            }
            if !query.isEmpty {
                let matchesTitle = item.title.localizedCaseInsensitiveContains(query)
                let matchesDetails = item.details.localizedCaseInsensitiveContains(query)
                let matchesTags = item.tags.contains { $0.localizedCaseInsensitiveContains(query) }
                let matchesSubtasks = item.subtasks.contains { $0.title.localizedCaseInsensitiveContains(query) }
                if !(matchesTitle || matchesDetails || matchesTags || matchesSubtasks) {
                    return false
                }
            }
            return true
        }

        return filtered.sorted { lhs, rhs in
            if filter.sortByPriority, lhs.priority != rhs.priority {
                return lhs.priority > rhs.priority
            }
            if lhs.sortOrder != rhs.sortOrder {
                return lhs.sortOrder < rhs.sortOrder
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }
}
