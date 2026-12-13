import Foundation

/// Pure spaced-revision interval calculation with deterministic UUIDv5 revision IDs (`DATA_MODEL.md` §4.13).
public enum DSARevisionScheduler {
    public static let defaultIntervals: [Int] = [1, 3, 7, 14, 30]

    public static func deterministicRevisionID(problemID: UUID, sequenceNumber: Int) -> UUID {
        DeterministicUUID.v5(
            namespace: DeterministicUUID.dsaRevisionNamespace,
            name: "\(problemID.uuidString.lowercased())|\(max(1, sequenceNumber))"
        )
    }

    public static func nextSchedule(
        after currentIntervalDays: Int?,
        currentSequence: Int,
        outcome: RevisionOutcome,
        completedAt: Date,
        intervals: [Int] = defaultIntervals,
        calendar: Calendar = .current
    ) -> (sequenceNumber: Int, intervalDays: Int, scheduledFor: Date) {
        let normalizedIntervals = intervals.filter { $0 > 0 }.isEmpty ? defaultIntervals : intervals.filter { $0 > 0 }
        let nextSequence = max(1, currentSequence) + 1

        let chosenInterval: Int
        switch outcome {
        case .forgot, .pending:
            chosenInterval = normalizedIntervals[0]
        case .hard:
            if let current = currentIntervalDays, current > 0 {
                chosenInterval = current
            } else {
                chosenInterval = normalizedIntervals[0]
            }
        case .easy:
            if let current = currentIntervalDays,
               let index = normalizedIntervals.firstIndex(where: { $0 >= current }) {
                if current > normalizedIntervals[index] {
                    chosenInterval = normalizedIntervals[index]
                } else if index + 1 < normalizedIntervals.count {
                    chosenInterval = normalizedIntervals[index + 1]
                } else {
                    chosenInterval = normalizedIntervals[normalizedIntervals.count - 1]
                }
            } else if let current = currentIntervalDays, current > normalizedIntervals[normalizedIntervals.count - 1] {
                chosenInterval = current
            } else {
                chosenInterval = normalizedIntervals.count > 1 ? normalizedIntervals[1] : normalizedIntervals[0]
            }
        }

        let baseDay = calendar.startOfDay(for: completedAt)
        let scheduled = calendar.date(byAdding: .day, value: chosenInterval, to: baseDay)
            ?? baseDay.addingTimeInterval(TimeInterval(chosenInterval * 86_400))

        return (nextSequence, chosenInterval, scheduled)
    }
}
