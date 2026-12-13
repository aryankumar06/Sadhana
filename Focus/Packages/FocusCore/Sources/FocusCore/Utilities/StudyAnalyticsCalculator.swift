import Foundation

/// Pure deterministic analytics calculator for Milestone 6.
/// Keeps planned time, focused time, break time, lecture progress, and DSA practice time strictly separate.
public enum StudyAnalyticsCalculator {
    public static let minimumActiveDaySeconds = 60

    public static func computeDashboard(
        asOf now: Date,
        settings: FocusSettingsDTO,
        activeSession: StudySessionDTO?,
        sessions: [StudySessionDTO],
        progressEvents: [ProgressEventDTO],
        schedules: [FocusScheduleDTO],
        subjectSummaries: [SubjectSummary],
        openTasks: [StudyTaskDTO],
        lectures: [LectureDTO],
        dsaSheets: [DSASheetSummary],
        dsaProblems: [DSAProblemDTO],
        dsaTopics: [DSATopicDTO],
        calendar: Calendar = .current
    ) -> StudyDashboardSnapshot {
        let resetHour = settings.calendarDayResetHour
        let todayKey = StudySessionStateMachine.calendarDayKey(
            for: now,
            resetHour: resetHour,
            calendar: calendar
        )

        let liveFocusDelta = Self.liveOpenFocusDelta(activeSession: activeSession, at: now)
        let liveBreakDelta = Self.liveOpenBreakDelta(activeSession: activeSession, at: now)

        let calendarMetrics = computeDayMetrics(
            dayCount: 120,
            asOf: now,
            settings: settings,
            activeSession: activeSession,
            sessions: sessions,
            progressEvents: progressEvents,
            calendar: calendar
        )
        let weeklyDays = Array(calendarMetrics.suffix(7))
        let weeklySummary = WeeklyStudySummary(
            days: weeklyDays,
            totalFocusedSeconds: weeklyDays.reduce(0) { $0 + $1.focusedSeconds },
            totalBreakSeconds: weeklyDays.reduce(0) { $0 + $1.breakSeconds },
            totalPlannedFocusSeconds: weeklyDays.reduce(0) { $0 + $1.plannedFocusSeconds },
            completedSessionsCount: weeklyDays.reduce(0) { $0 + $1.completedSessionCount },
            daysMeetingGoal: weeklyDays.filter(\.metDailyGoal).count
        )

        let todayMetric = weeklySummary.days.last
        let todayFocused = todayMetric?.focusedSeconds ?? liveFocusDelta
        let todayBreak = todayMetric?.breakSeconds ?? liveBreakDelta
        let todayPlanned = todayMetric?.plannedFocusSeconds ?? 0

        let streak = computeStreak(
            asOf: now,
            settings: settings,
            liveTodayFocusDelta: liveFocusDelta,
            progressEvents: progressEvents,
            calendar: calendar
        )

        let todayWeekday = currentStudyWeekday(for: now, resetHour: resetHour, calendar: calendar)
        let todaySchedules = schedules
            .filter { $0.isEnabled && !$0.metadata.isDeleted && FocusScheduleEvaluator.isWeekday(todayWeekday, inMask: $0.weekdaysMask) }
            .sorted { ($0.startHour, $0.startMinute) < ($1.startHour, $1.startMinute) }

        let priorityTasks = rankPriorityTasks(openTasks, asOf: now, limit: 8)
        let subjectsByID = Dictionary(uniqueKeysWithValues: subjectSummaries.map { ($0.subject.id, $0.subject) })

        let continueLearningLectures = buildContinueLearningLectures(
            lectures: lectures,
            subjectsByID: subjectsByID,
            limit: 5
        )
        let completedLecturesCount = lectures.filter(\.isMarkedComplete).count

        let dsaAnalytics = DSAAnalyticsCalculator.computeAnalytics(
            problems: dsaProblems,
            topics: dsaTopics,
            asOf: now,
            calendar: calendar
        )
        let sheetNamesByID = Dictionary(uniqueKeysWithValues: dsaSheets.map { ($0.sheet.id, $0.sheet.name) })
        let upcomingRevisions = buildUpcomingRevisions(
            problems: dsaProblems,
            sheetNamesByID: sheetNamesByID,
            asOf: now,
            horizonDays: 7,
            calendar: calendar
        )
        let topicsNeedingRevision = buildTopicsNeedingRevision(problems: dsaProblems, asOf: now)

        let subjectRows = computeSubjectProgress(
            subjectSummaries: subjectSummaries,
            openTasks: openTasks,
            lectures: lectures,
            progressEvents: progressEvents,
            activeSession: activeSession,
            asOf: now
        )
        let fallingBehind = subjectRows.filter(\.health.isFallingBehind)

        return StudyDashboardSnapshot(
            generatedAt: now,
            todayDayKey: todayKey,
            dailyGoalSeconds: settings.dailyFocusGoalSeconds,
            todayFocusedSeconds: todayFocused,
            todayBreakSeconds: todayBreak,
            todayPlannedFocusSeconds: todayPlanned,
            todaySchedules: todaySchedules,
            activeSession: activeSession,
            streak: streak,
            priorityTasks: priorityTasks,
            continueLearningLectures: continueLearningLectures,
            completedLecturesCount: completedLecturesCount,
            totalLecturesCount: lectures.count,
            dsaAnalytics: dsaAnalytics,
            upcomingRevisions: upcomingRevisions,
            topicsNeedingRevision: topicsNeedingRevision,
            subjectProgress: subjectRows,
            subjectsFallingBehind: fallingBehind,
            weeklySummary: weeklySummary,
            calendarDayMetrics: calendarMetrics
        )
    }

    public static func computeWeeklySummary(
        asOf now: Date,
        settings: FocusSettingsDTO,
        activeSession: StudySessionDTO?,
        sessions: [StudySessionDTO],
        progressEvents: [ProgressEventDTO],
        calendar: Calendar = .current
    ) -> WeeklyStudySummary {
        let days = computeDayMetrics(
            dayCount: 7,
            asOf: now,
            settings: settings,
            activeSession: activeSession,
            sessions: sessions,
            progressEvents: progressEvents,
            calendar: calendar
        )

        return WeeklyStudySummary(
            days: days,
            totalFocusedSeconds: days.reduce(0) { $0 + $1.focusedSeconds },
            totalBreakSeconds: days.reduce(0) { $0 + $1.breakSeconds },
            totalPlannedFocusSeconds: days.reduce(0) { $0 + $1.plannedFocusSeconds },
            completedSessionsCount: days.reduce(0) { $0 + $1.completedSessionCount },
            daysMeetingGoal: days.filter(\.metDailyGoal).count
        )
    }

    public static func computeDayMetrics(
        dayCount: Int,
        asOf now: Date,
        settings: FocusSettingsDTO,
        activeSession: StudySessionDTO?,
        sessions: [StudySessionDTO],
        progressEvents: [ProgressEventDTO],
        calendar: Calendar = .current
    ) -> [StudyDayMetric] {
        let safeDayCount = max(1, dayCount)
        let resetHour = settings.calendarDayResetHour
        let todayKey = StudySessionStateMachine.calendarDayKey(for: now, resetHour: resetHour, calendar: calendar)
        let liveFocusDelta = liveOpenFocusDelta(activeSession: activeSession, at: now)
        let liveBreakDelta = liveOpenBreakDelta(activeSession: activeSession, at: now)

        var focusedByDay: [String: Int] = [:]
        var breakByDay: [String: Int] = [:]
        var completedSessionsByDay: [String: Int] = [:]

        for event in deduplicatedEvents(progressEvents) where !event.metadata.isDeleted {
            switch event.kind {
            case .focusBlockCompleted:
                focusedByDay[event.calendarDayKey, default: 0] += event.durationSeconds
            case .breakBlockCompleted:
                breakByDay[event.calendarDayKey, default: 0] += event.durationSeconds
            case .sessionCompleted:
                completedSessionsByDay[event.calendarDayKey, default: 0] += 1
            case .sessionCancelled, .sessionInterrupted:
                break
            }
        }

        var plannedByDay: [String: Int] = [:]
        for session in deduplicatedSessions(sessions) where !session.metadata.isDeleted {
            let key = StudySessionStateMachine.calendarDayKey(
                for: session.startedAt,
                resetHour: resetHour,
                calendar: calendar
            )
            plannedByDay[key, default: 0] += session.plannedFocusSeconds
        }

        let effectiveTodayStart = studyDayStart(for: now, resetHour: resetHour, calendar: calendar)
        var days: [StudyDayMetric] = []
        days.reserveCapacity(safeDayCount)

        for offset in (-(safeDayCount - 1))...0 {
            guard let dayDate = calendar.date(byAdding: .day, value: offset, to: effectiveTodayStart) else { continue }
            let dayKey = StudySessionStateMachine.calendarDayKey(
                for: dayDate,
                resetHour: 0,
                calendar: calendar
            )
            var focused = focusedByDay[dayKey, default: 0]
            var breakSecs = breakByDay[dayKey, default: 0]
            if dayKey == todayKey {
                focused += liveFocusDelta
                breakSecs += liveBreakDelta
            }
            let planned = plannedByDay[dayKey, default: 0]
            let completed = completedSessionsByDay[dayKey, default: 0]
            let metGoal = focused >= settings.dailyFocusGoalSeconds
            days.append(
                StudyDayMetric(
                    calendarDayKey: dayKey,
                    date: dayDate,
                    focusedSeconds: focused,
                    breakSeconds: breakSecs,
                    plannedFocusSeconds: planned,
                    completedSessionCount: completed,
                    metDailyGoal: metGoal
                )
            )
        }

        return days
    }

    public static func computeStreak(
        asOf now: Date,
        settings: FocusSettingsDTO,
        liveTodayFocusDelta: Int,
        progressEvents: [ProgressEventDTO],
        calendar: Calendar = .current
    ) -> StudyStreakSummary {
        let resetHour = settings.calendarDayResetHour
        let todayKey = StudySessionStateMachine.calendarDayKey(for: now, resetHour: resetHour, calendar: calendar)
        let effectiveToday = studyDayStart(for: now, resetHour: resetHour, calendar: calendar)
        guard let yesterdayDate = calendar.date(byAdding: .day, value: -1, to: effectiveToday) else {
            return StudyStreakSummary(minimumActiveDaySeconds: minimumActiveDaySeconds)
        }
        let yesterdayKey = StudySessionStateMachine.calendarDayKey(for: yesterdayDate, resetHour: 0, calendar: calendar)

        var focusedByDay: [String: Int] = [:]
        for event in deduplicatedEvents(progressEvents) where !event.metadata.isDeleted && event.kind == .focusBlockCompleted {
            focusedByDay[event.calendarDayKey, default: 0] += event.durationSeconds
        }
        if liveTodayFocusDelta > 0 {
            focusedByDay[todayKey, default: 0] += liveTodayFocusDelta
        }

        let activeDays = Set(
            focusedByDay.compactMap { key, seconds in
                seconds >= minimumActiveDaySeconds ? key : nil
            }
        )
        let goalDays = Set(
            focusedByDay.compactMap { key, seconds in
                seconds >= settings.dailyFocusGoalSeconds ? key : nil
            }
        )

        let studiedToday = activeDays.contains(todayKey)
        let metGoalToday = goalDays.contains(todayKey)

        let currentStudyStreak = countConsecutiveDaysEndingAt(
            anchorDate: studiedToday ? effectiveToday : (activeDays.contains(yesterdayKey) ? yesterdayDate : nil),
            qualifiedDayKeys: activeDays,
            calendar: calendar
        )
        let currentGoalStreak = countConsecutiveDaysEndingAt(
            anchorDate: metGoalToday ? effectiveToday : (goalDays.contains(yesterdayKey) ? yesterdayDate : nil),
            qualifiedDayKeys: goalDays,
            calendar: calendar
        )
        let longestStudyStreak = computeLongestConsecutiveRun(
            dayKeys: activeDays,
            calendar: calendar
        )

        return StudyStreakSummary(
            minimumActiveDaySeconds: minimumActiveDaySeconds,
            currentStudyStreakDays: currentStudyStreak,
            longestStudyStreakDays: max(longestStudyStreak, currentStudyStreak),
            currentGoalStreakDays: currentGoalStreak,
            studiedToday: studiedToday,
            metDailyGoalToday: metGoalToday
        )
    }

    public static func computeSubjectProgress(
        subjectSummaries: [SubjectSummary],
        openTasks: [StudyTaskDTO],
        lectures: [LectureDTO],
        progressEvents: [ProgressEventDTO],
        activeSession: StudySessionDTO?,
        asOf now: Date
    ) -> [SubjectAnalyticsRow] {
        var focusedBySubject: [UUID: Int] = [:]
        for event in deduplicatedEvents(progressEvents) where !event.metadata.isDeleted && event.kind == .focusBlockCompleted {
            if let subjectID = event.subjectID {
                focusedBySubject[subjectID, default: 0] += event.durationSeconds
            }
        }
        if let active = activeSession,
           active.state == .active,
           let subjectID = active.subjectID {
            focusedBySubject[subjectID, default: 0] += liveOpenFocusDelta(activeSession: active, at: now)
        }

        var overdueTasksBySubject: [UUID: Int] = [:]
        for task in openTasks where !task.isCompleted {
            if let subjectID = task.subjectID,
               let dueDate = task.dueDate,
               dueDate < now {
                overdueTasksBySubject[subjectID, default: 0] += 1
            }
        }

        return subjectSummaries.map { summary in
            let subject = summary.subject
            let subjectLectures = lectures.filter { $0.subjectID == subject.id }
            let completedLectures = subjectLectures.filter(\.isMarkedComplete).count
            let watchedSeconds = subjectLectures.reduce(0) { $0 + $1.watchedSeconds }
            let knownDurationSeconds = subjectLectures.compactMap(\.durationSeconds).reduce(0, +)
            let actualFocusedSeconds = focusedBySubject[subject.id, default: 0]
            let targetStudySeconds = subject.targetStudyHours.flatMap { $0 > 0 ? Int(($0 * 3600.0).rounded()) : nil }
            let overdueTasks = overdueTasksBySubject[subject.id, default: 0]

            let health = evaluateSubjectHealth(
                subject: subject,
                completedTasks: summary.completedTaskCount,
                totalTasks: summary.totalTaskCount,
                overdueTasks: overdueTasks,
                actualFocusedSeconds: actualFocusedSeconds,
                targetStudySeconds: targetStudySeconds,
                asOf: now
            )

            return SubjectAnalyticsRow(
                subject: subject,
                completedTasks: summary.completedTaskCount,
                totalTasks: summary.totalTaskCount,
                completedLectures: completedLectures,
                totalLectures: subjectLectures.count,
                totalLectureWatchedSeconds: watchedSeconds,
                totalLectureKnownDurationSeconds: knownDurationSeconds,
                actualFocusedSeconds: actualFocusedSeconds,
                targetStudySeconds: targetStudySeconds,
                health: health
            )
        }
    }

    // MARK: - Helpers

    private static func evaluateSubjectHealth(
        subject: SubjectDTO,
        completedTasks: Int,
        totalTasks: Int,
        overdueTasks: Int,
        actualFocusedSeconds: Int,
        targetStudySeconds: Int?,
        asOf now: Date
    ) -> SubjectProgressHealth {
        if overdueTasks > 0 {
            return .fallingBehind(reason: "\(overdueTasks) overdue task\(overdueTasks == 1 ? "" : "s")")
        }

        if let targetDate = subject.targetCompletionDate {
            let hasIncompleteWork = (totalTasks > 0 && completedTasks < totalTasks)
                || (targetStudySeconds.map { actualFocusedSeconds < $0 } ?? false)

            if targetDate < now && hasIncompleteWork {
                return .fallingBehind(reason: "Past target date")
            }

            let sevenDaysOut = now.addingTimeInterval(7 * 86_400)
            if targetDate >= now && targetDate <= sevenDaysOut && hasIncompleteWork {
                let taskFraction = totalTasks > 0 ? Double(completedTasks) / Double(totalTasks) : 1.0
                let hoursFraction = targetStudySeconds.map { $0 > 0 ? Double(actualFocusedSeconds) / Double($0) : 1.0 } ?? 1.0
                if min(taskFraction, hoursFraction) < 0.5 {
                    return .fallingBehind(reason: "Due soon with <50% progress")
                }
            }
            return .onTrack
        }

        if targetStudySeconds != nil || totalTasks > 0 {
            return .onTrack
        }
        return .noTarget
    }

    private static func rankPriorityTasks(
        _ tasks: [StudyTaskDTO],
        asOf now: Date,
        limit: Int
    ) -> [StudyTaskDTO] {
        let openTopLevel = tasks.filter { !$0.isCompleted && $0.parentTaskID == nil }
        let sorted = openTopLevel.sorted { lhs, rhs in
            let lhsOverdue = lhs.dueDate.map { $0 < now } ?? false
            let rhsOverdue = rhs.dueDate.map { $0 < now } ?? false
            if lhsOverdue != rhsOverdue { return lhsOverdue && !rhsOverdue }
            if lhs.priority != rhs.priority { return lhs.priority > rhs.priority }
            switch (lhs.dueDate, rhs.dueDate) {
            case let (l?, r?) where l != r:
                return l < r
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            default:
                break
            }
            if lhs.sortOrder != rhs.sortOrder { return lhs.sortOrder < rhs.sortOrder }
            return lhs.id.uuidString < rhs.id.uuidString
        }
        return Array(sorted.prefix(limit))
    }

    private static func buildContinueLearningLectures(
        lectures: [LectureDTO],
        subjectsByID: [UUID: SubjectDTO],
        limit: Int
    ) -> [LectureContinuationItem] {
        let incomplete = lectures.filter { !$0.isMarkedComplete }
        let sorted = incomplete.sorted { lhs, rhs in
            let lhsHasActivity = lhs.watchedSeconds > 0 || lhs.lastPositionSeconds > 0
            let rhsHasActivity = rhs.watchedSeconds > 0 || rhs.lastPositionSeconds > 0
            if lhsHasActivity != rhsHasActivity { return lhsHasActivity && !rhsHasActivity }

            let lhsTimestamp = lhs.progress?.lastWatchedAt ?? lhs.metadata.updatedAt
            let rhsTimestamp = rhs.progress?.lastWatchedAt ?? rhs.metadata.updatedAt
            if lhsTimestamp != rhsTimestamp { return lhsTimestamp > rhsTimestamp }

            if lhs.priority != rhs.priority { return lhs.priority > rhs.priority }
            return lhs.title < rhs.title
        }

        return sorted.prefix(limit).map { lecture in
            LectureContinuationItem(
                lecture: lecture,
                subjectName: lecture.subjectID.flatMap { subjectsByID[$0]?.name },
                watchedSeconds: lecture.watchedSeconds,
                remainingSeconds: lecture.remainingSeconds,
                completionFraction: lecture.completionFraction,
                lastPositionSeconds: lecture.lastPositionSeconds,
                resumeURL: lecture.resumeURL
            )
        }
    }

    private static func buildUpcomingRevisions(
        problems: [DSAProblemDTO],
        sheetNamesByID: [UUID: String],
        asOf now: Date,
        horizonDays: Int,
        calendar: Calendar
    ) -> [DSAUpcomingRevisionItem] {
        let endOfHorizon = calendar.date(byAdding: .day, value: horizonDays, to: calendar.startOfDay(for: now))
            ?? now.addingTimeInterval(TimeInterval(horizonDays * 86_400))

        var items: [DSAUpcomingRevisionItem] = []
        for problem in problems where problem.status != .mastered {
            guard let dueDate = problem.revisions.first(where: \.isPending)?.scheduledFor ?? problem.nextRevisionDate else {
                continue
            }
            if dueDate <= endOfHorizon || problem.isRevisionDue(asOf: now) {
                items.append(
                    DSAUpcomingRevisionItem(
                        problem: problem,
                        sheetName: sheetNamesByID[problem.sheetID],
                        topicName: problem.topicName.isEmpty ? "Uncategorized" : problem.topicName,
                        dueDate: dueDate,
                        isOverdue: dueDate <= now
                    )
                )
            }
        }

        return items.sorted { lhs, rhs in
            if lhs.dueDate != rhs.dueDate { return lhs.dueDate < rhs.dueDate }
            return lhs.problem.title < rhs.problem.title
        }
    }

    private static func buildTopicsNeedingRevision(
        problems: [DSAProblemDTO],
        asOf now: Date
    ) -> [DSATopicAttentionItem] {
        var grouped: [String: (display: String, total: Int, solvedOrMastered: Int, needsRevision: Int, dueRevisions: Int)] = [:]
        for problem in problems {
            let topicDisplay = problem.topicName.trimmingCharacters(in: .whitespacesAndNewlines)
            let normalizedName = topicDisplay.isEmpty ? "Uncategorized" : topicDisplay
            let key = normalizedName.lowercased()

            var entry = grouped[key] ?? (normalizedName, 0, 0, 0, 0)
            entry.total += 1
            if problem.status.isSolvedOrMastered {
                entry.solvedOrMastered += 1
            }
            if problem.status == .needsRevision {
                entry.needsRevision += 1
            }
            if problem.isRevisionDue(asOf: now) {
                entry.dueRevisions += 1
            }
            grouped[key] = entry
        }

        return grouped.values
            .filter { $0.needsRevision > 0 || $0.dueRevisions > 0 }
            .sorted { lhs, rhs in
                if lhs.dueRevisions != rhs.dueRevisions { return lhs.dueRevisions > rhs.dueRevisions }
                if lhs.needsRevision != rhs.needsRevision { return lhs.needsRevision > rhs.needsRevision }
                return lhs.display < rhs.display
            }
            .map {
                DSATopicAttentionItem(
                    topicName: $0.display,
                    totalProblems: $0.total,
                    solvedOrMastered: $0.solvedOrMastered,
                    needsRevisionCount: $0.needsRevision,
                    dueRevisionsCount: $0.dueRevisions
                )
            }
    }

    public static func liveOpenFocusDelta(activeSession: StudySessionDTO?, at now: Date) -> Int {
        guard let activeSession, activeSession.state == .active else { return 0 }
        return max(0, activeSession.liveFocusedSeconds(at: now) - activeSession.focusedSeconds)
    }

    public static func liveOpenBreakDelta(activeSession: StudySessionDTO?, at now: Date) -> Int {
        guard let activeSession, activeSession.state == .onBreak else { return 0 }
        return max(0, activeSession.liveBreakSeconds(at: now) - activeSession.breakSeconds)
    }

    private static func studyDayStart(for date: Date, resetHour: Int, calendar: Calendar) -> Date {
        let clamped = min(23, max(0, resetHour))
        let shifted = calendar.date(byAdding: .hour, value: -clamped, to: date) ?? date
        return calendar.startOfDay(for: shifted)
    }

    private static func currentStudyWeekday(for date: Date, resetHour: Int, calendar: Calendar) -> Int {
        let dayStart = studyDayStart(for: date, resetHour: resetHour, calendar: calendar)
        return calendar.component(.weekday, from: dayStart)
    }

    private static func countConsecutiveDaysEndingAt(
        anchorDate: Date?,
        qualifiedDayKeys: Set<String>,
        calendar: Calendar
    ) -> Int {
        guard let anchorDate else { return 0 }
        var count = 0
        var cursor = anchorDate
        while true {
            let key = StudySessionStateMachine.calendarDayKey(for: cursor, resetHour: 0, calendar: calendar)
            guard qualifiedDayKeys.contains(key) else { break }
            count += 1
            guard let prev = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = prev
        }
        return count
    }

    private static func computeLongestConsecutiveRun(dayKeys: Set<String>, calendar: Calendar) -> Int {
        let dates = dayKeys.compactMap { parseDayKey($0, calendar: calendar) }.sorted()
        guard !dates.isEmpty else { return 0 }
        var longest = 1
        var current = 1
        for index in 1..<dates.count {
            let diff = calendar.dateComponents([.day], from: dates[index - 1], to: dates[index]).day ?? 0
            if diff == 1 {
                current += 1
                longest = max(longest, current)
            } else if diff > 1 {
                current = 1
            }
        }
        return longest
    }

    private static func parseDayKey(_ dayKey: String, calendar: Calendar) -> Date? {
        let parts = dayKey.split(separator: "-")
        guard parts.count == 3,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2]) else {
            return nil
        }
        return calendar.date(from: DateComponents(year: year, month: month, day: day))
    }

    private static func deduplicatedEvents(_ events: [ProgressEventDTO]) -> [ProgressEventDTO] {
        var seen = Set<UUID>()
        var result: [ProgressEventDTO] = []
        result.reserveCapacity(events.count)
        for event in events where seen.insert(event.id).inserted {
            result.append(event)
        }
        return result
    }

    private static func deduplicatedSessions(_ sessions: [StudySessionDTO]) -> [StudySessionDTO] {
        var seen = Set<UUID>()
        var result: [StudySessionDTO] = []
        result.reserveCapacity(sessions.count)
        for session in sessions where seen.insert(session.id).inserted {
            result.append(session)
        }
        return result
    }
}
