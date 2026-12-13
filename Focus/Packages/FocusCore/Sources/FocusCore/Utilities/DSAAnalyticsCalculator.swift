import Foundation

/// Pure filtering and analytics derived solely from persisted DSA records.
public enum DSAAnalyticsCalculator {
    public static func filterProblems(
        _ problems: [DSAProblemDTO],
        using filter: DSAProblemFilter,
        asOf now: Date
    ) -> [DSAProblemDTO] {
        let query = filter.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)

        return problems.filter { problem in
            if let topicID = filter.topicID, problem.topicID != topicID {
                return false
            }
            if let difficulty = filter.difficulty, problem.difficulty != difficulty {
                return false
            }
            if let status = filter.status, problem.status != status {
                return false
            }
            if filter.onlyDueRevisions, !problem.isRevisionDue(asOf: now) {
                return false
            }
            if !query.isEmpty {
                let matches = problem.title.localizedCaseInsensitiveContains(query)
                    || problem.topicName.localizedCaseInsensitiveContains(query)
                    || problem.notesText.localizedCaseInsensitiveContains(query)
                    || problem.solutionApproach.localizedCaseInsensitiveContains(query)
                    || problem.tags.contains { $0.localizedCaseInsensitiveContains(query) }
                if !matches {
                    return false
                }
            }
            return true
        }
    }

    public static func computeAnalytics(
        problems: [DSAProblemDTO],
        topics: [DSATopicDTO],
        asOf now: Date,
        calendar: Calendar = .current
    ) -> DSAAnalyticsSnapshot {
        var solved = 0
        var mastered = 0
        var inProgress = 0
        var needsRevision = 0
        var notStarted = 0
        var dueRevisions = 0
        var totalPracticeSeconds = 0

        var easyTotal = 0, easyCompleted = 0
        var mediumTotal = 0, mediumCompleted = 0
        var hardTotal = 0, hardCompleted = 0
        var unratedTotal = 0, unratedCompleted = 0

        var topicCounts: [UUID?: (total: Int, completed: Int)] = [:]

        for problem in problems {
            totalPracticeSeconds += problem.timeSpentSeconds
            if problem.isRevisionDue(asOf: now) {
                dueRevisions += 1
            }

            switch problem.status {
            case .notStarted: notStarted += 1
            case .inProgress: inProgress += 1
            case .solved: solved += 1
            case .needsRevision: needsRevision += 1
            case .mastered: mastered += 1
            }

            let isDone = problem.status.isSolvedOrMastered
            switch problem.difficulty {
            case .easy:
                easyTotal += 1
                if isDone { easyCompleted += 1 }
            case .medium:
                mediumTotal += 1
                if isDone { mediumCompleted += 1 }
            case .hard:
                hardTotal += 1
                if isDone { hardCompleted += 1 }
            case .unrated:
                unratedTotal += 1
                if isDone { unratedCompleted += 1 }
            }

            var currentTopic = topicCounts[problem.topicID] ?? (0, 0)
            currentTopic.total += 1
            if isDone { currentTopic.completed += 1 }
            topicCounts[problem.topicID] = currentTopic
        }

        var topicProgress: [DSATopicProgress] = topics.map { topic in
            let counts = topicCounts[topic.id] ?? (0, 0)
            return DSATopicProgress(
                topicID: topic.id,
                topicName: topic.name,
                totalProblems: counts.total,
                completedProblems: counts.completed
            )
        }
        if let unassigned = topicCounts[nil], unassigned.total > 0 {
            topicProgress.append(
                DSATopicProgress(
                    topicID: nil,
                    topicName: "Uncategorized",
                    totalProblems: unassigned.total,
                    completedProblems: unassigned.completed
                )
            )
        }

        let weeklyActivity = buildWeeklyActivity(problems: problems, asOf: now, calendar: calendar)

        return DSAAnalyticsSnapshot(
            totalProblems: problems.count,
            solvedProblems: solved,
            masteredProblems: mastered,
            inProgressProblems: inProgress,
            needsRevisionProblems: needsRevision,
            notStartedProblems: notStarted,
            dueRevisionsCount: dueRevisions,
            totalPracticeSeconds: totalPracticeSeconds,
            topicProgress: topicProgress,
            difficultyBreakdown: DSADifficultyBreakdown(
                easyTotal: easyTotal,
                easyCompleted: easyCompleted,
                mediumTotal: mediumTotal,
                mediumCompleted: mediumCompleted,
                hardTotal: hardTotal,
                hardCompleted: hardCompleted,
                unratedTotal: unratedTotal,
                unratedCompleted: unratedCompleted
            ),
            weeklyActivity: weeklyActivity
        )
    }

    private static func buildWeeklyActivity(
        problems: [DSAProblemDTO],
        asOf now: Date,
        calendar: Calendar
    ) -> [DSADailyPracticePoint] {
        let todayStart = calendar.startOfDay(for: now)
        let dayStarts: [Date] = (-6...0).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: todayStart)
        }

        var problemsPerDay: [Date: Set<UUID>] = [:]
        for problem in problems {
            var timestamps: [Date] = []
            if let lastAttemptedAt = problem.lastAttemptedAt {
                timestamps.append(lastAttemptedAt)
            }
            if let solvedAt = problem.solvedAt {
                timestamps.append(solvedAt)
            }
            for revision in problem.revisions {
                if let completedAt = revision.completedAt {
                    timestamps.append(completedAt)
                }
            }
            for ts in timestamps {
                let day = calendar.startOfDay(for: ts)
                problemsPerDay[day, default: []].insert(problem.id)
            }
        }

        return dayStarts.map { day in
            DSADailyPracticePoint(dayStart: day, activeProblemCount: problemsPerDay[day]?.count ?? 0)
        }
    }
}
