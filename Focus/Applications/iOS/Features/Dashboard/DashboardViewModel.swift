import FocusCore
import Foundation
import Observation

/// Aggregates persisted workspace, lecture, DSA, and study session records for the Milestone 6 Dashboard.
@MainActor
@Observable
final class DashboardViewModel {
    private(set) var snapshot = StudyDashboardSnapshot()
    private(set) var settings: FocusSettingsDTO
    private(set) var isLoading = false
    var errorMessage: String?
    var isShowingGoalEditor = false
    var selectedDate: Date {
        didSet {
            rebuildDayPlanForSelectedDate()
        }
    }
    private(set) var availableBoards: [StudyBoardDTO] = []
    private(set) var dayPlanTasks: [StudyTaskDTO] = []
    private(set) var allWorkspaceTasks: [StudyTaskDTO] = []
    private(set) var allActiveSchedules: [FocusScheduleDTO] = []
    private(set) var monthMetricsByDayKey: [String: StudyDayMetric] = [:]
    private(set) var taskStartTimes: [UUID: Date] = [:]
    private(set) var skippedTodayIDs: Set<UUID> = []
    var dayPlanTitle: String = UserDefaults.standard.string(forKey: "focus.dayplan.title") ?? "Start of the day"
    var dayPlanDescription: String = UserDefaults.standard.string(forKey: "focus.dayplan.description") ?? "Plan your focused blocks, lectures, and DSA practice in sequence."
    var dayPlanStartMinutes: Int = {
        let saved = UserDefaults.standard.object(forKey: "focus.dayplan.startMinutes") as? Int
        return saved ?? (9 * 60)
    }()

    @ObservationIgnored private let sessionRepository: any StudySessionRepository
    @ObservationIgnored private let workspaceRepository: any StudyWorkspaceRepository
    @ObservationIgnored private let lectureRepository: any LectureRepository
    @ObservationIgnored private let dsaRepository: any DSARepository
    @ObservationIgnored private let clock: any FocusClock
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let appearanceStore: AppAppearanceStore?
    @ObservationIgnored private let notificationScheduler: (any TaskNotificationScheduling)?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let onDidMutateSettings: (@MainActor () async -> Void)?
    @ObservationIgnored private let onDidComputeSnapshot: (@MainActor (StudyDashboardSnapshot, FocusSettingsDTO) async -> Void)?

    @ObservationIgnored private var baseClosedTodayFocusedSeconds = 0
    @ObservationIgnored private var baseClosedTodayBreakSeconds = 0

    init(
        sessionRepository: any StudySessionRepository,
        workspaceRepository: any StudyWorkspaceRepository,
        lectureRepository: any LectureRepository,
        dsaRepository: any DSARepository,
        clock: any FocusClock = SystemFocusClock(),
        calendar: Calendar = .current,
        appearanceStore: AppAppearanceStore? = nil,
        notificationScheduler: (any TaskNotificationScheduling)? = nil,
        defaults: UserDefaults = .standard,
        onDidMutateSettings: (@MainActor () async -> Void)? = nil,
        onDidComputeSnapshot: (@MainActor (StudyDashboardSnapshot, FocusSettingsDTO) async -> Void)? = nil
    ) {
        self.sessionRepository = sessionRepository
        self.workspaceRepository = workspaceRepository
        self.lectureRepository = lectureRepository
        self.dsaRepository = dsaRepository
        self.clock = clock
        self.calendar = calendar
        self.appearanceStore = appearanceStore
        self.notificationScheduler = notificationScheduler
        self.defaults = defaults
        self.onDidMutateSettings = onDidMutateSettings
        self.onDidComputeSnapshot = onDidComputeSnapshot
        self.taskStartTimes = Self.loadTaskStartTimes(from: defaults)
        let now = clock.now
        self.selectedDate = now
        self.settings = FocusSettingsDTO(
            metadata: RecordMetadata(createdAt: now, updatedAt: now)
        )
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }

        do {
            let now = clock.now
            let loadedSettings = try await sessionRepository.fetchSettings()
            settings = loadedSettings
            appearanceStore?.apply(settings: loadedSettings)

            let historyStart = calendar.date(byAdding: .day, value: -120, to: calendar.startOfDay(for: now)) ?? now

            async let activeTask = sessionRepository.fetchActiveSession()
            async let sessionsTask = sessionRepository.fetchSessions(since: historyStart)
            async let eventsTask = sessionRepository.fetchProgressEvents(sinceDayKey: nil)
            async let schedulesTask = sessionRepository.fetchSchedules(includeDisabled: false)
            async let subjectsTask = workspaceRepository.fetchSubjectSummaries(includeArchived: false)
            async let openTasksTask = workspaceRepository.fetchTasks(subjectID: nil)
            async let lecturesTask = lectureRepository.fetchLectures(subjectID: nil)
            async let sheetsTask = dsaRepository.fetchSheetSummaries(includeArchived: false)
            async let problemsTask = dsaRepository.fetchProblems(sheetID: nil)

            let (
                activeSession,
                recentSessions,
                allEvents,
                schedules,
                subjectSummaries,
                tasks,
                lectures,
                dsaSheets,
                dsaProblems
            ) = try await (
                activeTask,
                sessionsTask,
                eventsTask,
                schedulesTask,
                subjectsTask,
                openTasksTask,
                lecturesTask,
                sheetsTask,
                problemsTask
            )

            var allTopics: [DSATopicDTO] = []
            for sheet in dsaSheets {
                let sheetTopics = try await dsaRepository.fetchTopics(sheetID: sheet.sheet.id)
                allTopics.append(contentsOf: sheetTopics)
            }

            let computed = StudyAnalyticsCalculator.computeDashboard(
                asOf: now,
                settings: loadedSettings,
                activeSession: activeSession,
                sessions: recentSessions,
                progressEvents: allEvents,
                schedules: schedules,
                subjectSummaries: subjectSummaries,
                openTasks: tasks,
                lectures: lectures,
                dsaSheets: dsaSheets,
                dsaProblems: dsaProblems,
                dsaTopics: allTopics,
                calendar: calendar
            )

            let openFocusDelta = (activeSession?.state == .active)
                ? max(0, (activeSession?.liveFocusedSeconds(at: now) ?? 0) - (activeSession?.focusedSeconds ?? 0))
                : 0
            let openBreakDelta = (activeSession?.state == .onBreak)
                ? max(0, (activeSession?.liveBreakSeconds(at: now) ?? 0) - (activeSession?.breakSeconds ?? 0))
                : 0

            baseClosedTodayFocusedSeconds = max(0, computed.todayFocusedSeconds - openFocusDelta)
            baseClosedTodayBreakSeconds = max(0, computed.todayBreakSeconds - openBreakDelta)
            snapshot = computed
            allWorkspaceTasks = tasks
            allActiveSchedules = schedules
            monthMetricsByDayKey = Dictionary(
                uniqueKeysWithValues: computed.calendarDayMetrics.map { ($0.calendarDayKey, $0) }
            )
            await refreshDayPlan()
            await reconcileTaskReminders(tasks: tasks, asOf: now, notificationsEnabled: loadedSettings.notificationsEnabled)
            errorMessage = nil
            await onDidComputeSnapshot?(computed, loadedSettings)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func toggleTaskCompleted(_ task: StudyTaskDTO) async {
        do {
            let nextCompleted = !task.isCompleted
            let updated = try await workspaceRepository.setTaskCompleted(taskID: task.id, isCompleted: nextCompleted)
            if nextCompleted {
                await notificationScheduler?.cancelTaskReminder(taskID: task.id)
            } else if settings.notificationsEnabled, let startsAt = scheduledStartTime(for: updated) {
                await notificationScheduler?.scheduleTaskReminder(
                    taskID: updated.id,
                    title: updated.title,
                    startsAt: startsAt,
                    leadMinutes: TaskReminderCalculator.defaultLeadMinutes
                )
            }
            errorMessage = nil
            await load()
            await onDidMutateSettings?()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func updateDailyGoalSeconds(_ seconds: Int) async {
        var updated = settings
        updated.dailyFocusGoalSeconds = max(900, seconds)
        await updateSettings(updated)
    }

    func updateAppearanceMode(_ mode: AppAppearanceMode) async {
        var updated = settings
        updated.appearanceMode = mode
        appearanceStore?.appearanceMode = mode
        await updateSettings(updated)
    }

    func updateSettings(_ updated: FocusSettingsDTO) async {
        do {
            let saved = try await sessionRepository.updateSettings(updated)
            settings = saved
            appearanceStore?.apply(settings: saved)
            errorMessage = nil
            await load()
            await onDidMutateSettings?()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Live Metric Helpers

    func todayFocusedSeconds(at date: Date) -> Int {
        guard let active = snapshot.activeSession, active.state == .active else {
            return baseClosedTodayFocusedSeconds
        }
        let openDelta = max(0, active.liveFocusedSeconds(at: date) - active.focusedSeconds)
        return baseClosedTodayFocusedSeconds + openDelta
    }

    func todayBreakSeconds(at date: Date) -> Int {
        guard let active = snapshot.activeSession, active.state == .onBreak else {
            return baseClosedTodayBreakSeconds
        }
        let openDelta = max(0, active.liveBreakSeconds(at: date) - active.breakSeconds)
        return baseClosedTodayBreakSeconds + openDelta
    }

    func todayGoalFraction(at date: Date) -> Double {
        guard settings.dailyFocusGoalSeconds > 0 else { return 0 }
        return min(1.0, Double(todayFocusedSeconds(at: date)) / Double(settings.dailyFocusGoalSeconds))
    }

    func dayMetric(for date: Date) -> StudyDayMetric? {
        let key = Self.calendarDayKey(for: date, calendar: calendar)
        return monthMetricsByDayKey[key]
            ?? snapshot.calendarDayMetrics.first(where: { $0.calendarDayKey == key })
            ?? snapshot.weeklySummary.days.first(where: { $0.calendarDayKey == key })
    }

    func isSameDay(_ lhs: Date, _ rhs: Date) -> Bool {
        calendar.isDate(lhs, inSameDayAs: rhs)
    }

    func isFutureDay(_ date: Date) -> Bool {
        calendar.startOfDay(for: date) > calendar.startOfDay(for: snapshot.generatedAt)
    }

    func isPastDay(_ date: Date) -> Bool {
        calendar.startOfDay(for: date) < calendar.startOfDay(for: snapshot.generatedAt)
    }

    func isBacklogTask(_ task: StudyTaskDTO) -> Bool {
        TaskBacklogEvaluator.isBacklog(task, asOf: snapshot.generatedAt, calendar: calendar)
    }

    func backlogDaysOverdue(_ task: StudyTaskDTO) -> Int {
        TaskBacklogEvaluator.backlogDaysOverdue(task, asOf: snapshot.generatedAt, calendar: calendar)
    }

    var backlogTaskCount: Int {
        allWorkspaceTasks.filter { isBacklogTask($0) }.count
    }

    func scheduledStartTime(for task: StudyTaskDTO) -> Date? {
        taskStartTimes[task.id]
    }

    var plannedDayKeysForCalendar: Set<String> {
        var keys = Set<String>()
        for task in allWorkspaceTasks where !task.isCompleted && !task.metadata.isDeleted {
            if let dueDate = task.dueDate {
                keys.insert(Self.calendarDayKey(for: dueDate, calendar: calendar))
            }
        }
        return keys
    }

    func schedules(for date: Date) -> [FocusScheduleDTO] {
        let weekday = calendar.component(.weekday, from: date)
        return allActiveSchedules
            .filter { $0.isEnabled && !$0.metadata.isDeleted && FocusScheduleEvaluator.isWeekday(weekday, inMask: $0.weekdaysMask) }
            .sorted { ($0.startHour, $0.startMinute) < ($1.startHour, $1.startMinute) }
    }

    func refreshBoards() async {
        availableBoards = (try? await workspaceRepository.fetchBoards(subjectID: nil, includeArchived: false)) ?? []
    }

    func refreshDayPlan() async {
        let fetchedTasks = (try? await workspaceRepository.fetchTasks(subjectID: nil)) ?? []
        allWorkspaceTasks = fetchedTasks
        rebuildDayPlanForSelectedDate()
    }

    private func rebuildDayPlanForSelectedDate() {
        let now = snapshot.generatedAt
        let activeDayKey = Self.calendarDayKey(for: selectedDate, calendar: calendar)
        skippedTodayIDs = Self.loadSkippedTaskIDs(dayKey: activeDayKey, defaults: defaults)

        let filtered = TaskBacklogEvaluator.tasks(
            for: selectedDate,
            in: allWorkspaceTasks,
            asOf: now,
            calendar: calendar
        )
        dayPlanTasks = filtered.sorted { lhs, rhs in
            let lStateRank = stepSortRank(lhs)
            let rStateRank = stepSortRank(rhs)
            if lStateRank != rStateRank { return lStateRank < rStateRank }
            let lBacklog = isBacklogTask(lhs) ? 0 : 1
            let rBacklog = isBacklogTask(rhs) ? 0 : 1
            if lBacklog != rBacklog { return lBacklog < rBacklog }
            if let lStart = scheduledStartTime(for: lhs), let rStart = scheduledStartTime(for: rhs), lStart != rStart {
                return lStart < rStart
            }
            if lhs.priority != rhs.priority { return lhs.priority > rhs.priority }
            return lhs.sortOrder < rhs.sortOrder
        }
    }

    func isSkippedToday(_ taskID: UUID) -> Bool {
        skippedTodayIDs.contains(taskID)
    }

    func toggleSkippedForToday(_ taskID: UUID) {
        let dayKey = Self.calendarDayKey(for: selectedDate, calendar: calendar)
        var next = skippedTodayIDs
        if next.contains(taskID) {
            next.remove(taskID)
        } else {
            next.insert(taskID)
        }
        skippedTodayIDs = next
        Self.saveSkippedTaskIDs(next, dayKey: dayKey, defaults: defaults)
        rebuildDayPlanForSelectedDate()
    }

    func resetSkippedToday() {
        let dayKey = Self.calendarDayKey(for: selectedDate, calendar: calendar)
        skippedTodayIDs = []
        Self.saveSkippedTaskIDs([], dayKey: dayKey, defaults: defaults)
        rebuildDayPlanForSelectedDate()
    }

    func updateDayPlanPreferences(title: String, description: String, startMinutes: Int) {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedTitle = trimmedTitle.isEmpty ? "Start of the day" : trimmedTitle
        let trimmedDesc = description.trimmingCharacters(in: .whitespacesAndNewlines)
        let clampedStart = max(0, min(23 * 60 + 55, startMinutes))

        dayPlanTitle = resolvedTitle
        dayPlanDescription = trimmedDesc
        dayPlanStartMinutes = clampedStart

        UserDefaults.standard.set(resolvedTitle, forKey: "focus.dayplan.title")
        UserDefaults.standard.set(trimmedDesc, forKey: "focus.dayplan.description")
        UserDefaults.standard.set(clampedStart, forKey: "focus.dayplan.startMinutes")
    }

    func firstPendingDayPlanTask() -> StudyTaskDTO? {
        dayPlanTasks.first(where: { !$0.isCompleted && !skippedTodayIDs.contains($0.id) })
            ?? snapshot.priorityTasks.first(where: { !$0.isCompleted && !skippedTodayIDs.contains($0.id) })
    }

    func dayPlanTimeWindowText() -> String {
        let totalMinutes = max(
            15,
            dayPlanTasks
                .filter { !skippedTodayIDs.contains($0.id) }
                .reduce(0) { $0 + ($1.plannedMinutes > 0 ? $1.plannedMinutes : 25) }
        )
        let endMinutes = (dayPlanStartMinutes + totalMinutes) % (24 * 60)
        return "\(Self.formatClockMinutes(dayPlanStartMinutes)) – \(Self.formatClockMinutes(endMinutes))"
    }

    @discardableResult
    func quickAddTask(
        title: String,
        boardID: UUID?,
        plannedMinutes: Int,
        priority: StudyPriority,
        plannedDate: Date? = nil,
        startTime: Date? = nil
    ) async -> Bool {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = "Enter a task title first."
            return false
        }

        let targetDay = plannedDate ?? selectedDate
        let resolvedDueDate = Self.combineDate(day: targetDay, time: startTime, calendar: calendar)

        do {
            let resolvedBoardID: UUID
            if let boardID {
                resolvedBoardID = boardID
            } else {
                let existing = try await workspaceRepository.fetchBoards(subjectID: nil, includeArchived: false)
                if let first = existing.first {
                    resolvedBoardID = first.id
                } else {
                    let created = try await workspaceRepository.createBoard(
                        title: "Daily Study Plan",
                        subjectID: nil,
                        defaultView: .list
                    )
                    resolvedBoardID = created.id
                }
            }

            let columns = try await workspaceRepository.fetchColumns(boardID: resolvedBoardID)
            let plannedColumn = columns.first(where: { $0.kind == .planned }) ?? columns.first(where: { !$0.isDoneColumn })
            let createdItem = try await workspaceRepository.createCard(
                CreateCardInput(
                    boardID: resolvedBoardID,
                    columnID: plannedColumn?.id,
                    title: trimmed,
                    priority: priority,
                    dueDate: resolvedDueDate,
                    plannedMinutes: max(0, plannedMinutes)
                )
            )
            if let taskID = createdItem.taskID, startTime != nil {
                setScheduledStartTime(resolvedDueDate, for: taskID)
                if settings.notificationsEnabled {
                    await notificationScheduler?.scheduleTaskReminder(
                        taskID: taskID,
                        title: trimmed,
                        startsAt: resolvedDueDate,
                        leadMinutes: TaskReminderCalculator.defaultLeadMinutes
                    )
                }
            }
            await load()
            await refreshBoards()
            await refreshDayPlan()
            await onDidMutateSettings?()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    @discardableResult
    func rescheduleTask(
        _ task: StudyTaskDTO,
        to plannedDate: Date,
        startTime: Date?
    ) async -> Bool {
        let resolvedDueDate = Self.combineDate(day: plannedDate, time: startTime, calendar: calendar)
        do {
            if let card = try await workspaceRepository.fetchAllItems().first(where: { $0.taskID == task.id }) {
                _ = try await workspaceRepository.updateCard(
                    UpdateCardInput(
                        itemID: card.id,
                        title: card.title,
                        details: card.details,
                        subjectID: card.subjectID,
                        columnID: card.columnID,
                        kind: card.kind,
                        priority: card.priority,
                        dueDate: resolvedDueDate,
                        plannedMinutes: card.plannedMinutes,
                        tags: card.tags
                    )
                )
            }
            if startTime != nil {
                setScheduledStartTime(resolvedDueDate, for: task.id)
                if settings.notificationsEnabled && !task.isCompleted {
                    await notificationScheduler?.scheduleTaskReminder(
                        taskID: task.id,
                        title: task.title,
                        startsAt: resolvedDueDate,
                        leadMinutes: TaskReminderCalculator.defaultLeadMinutes
                    )
                }
            } else {
                setScheduledStartTime(nil, for: task.id)
                await notificationScheduler?.cancelTaskReminder(taskID: task.id)
            }
            await load()
            await refreshDayPlan()
            await onDidMutateSettings?()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func moveBacklogTaskToToday(_ task: StudyTaskDTO) async {
        _ = await rescheduleTask(task, to: snapshot.generatedAt, startTime: nil)
    }

    private func setScheduledStartTime(_ date: Date?, for taskID: UUID) {
        if let date {
            taskStartTimes[taskID] = date
        } else {
            taskStartTimes.removeValue(forKey: taskID)
        }
        Self.saveTaskStartTimes(taskStartTimes, to: defaults)
    }

    private func reconcileTaskReminders(
        tasks: [StudyTaskDTO],
        asOf now: Date,
        notificationsEnabled: Bool
    ) async {
        let activeIDs = Set(tasks.filter { !$0.isCompleted && !$0.metadata.isDeleted }.map(\.id))
        var pruned = false
        for existingID in Array(taskStartTimes.keys) where !activeIDs.contains(existingID) {
            taskStartTimes.removeValue(forKey: existingID)
            await notificationScheduler?.cancelTaskReminder(taskID: existingID)
            pruned = true
        }
        if pruned {
            Self.saveTaskStartTimes(taskStartTimes, to: defaults)
        }
        guard notificationsEnabled else { return }
        for (taskID, startsAt) in taskStartTimes where startsAt > now {
            if let task = tasks.first(where: { $0.id == taskID }), !task.isCompleted {
                await notificationScheduler?.scheduleTaskReminder(
                    taskID: taskID,
                    title: task.title,
                    startsAt: startsAt,
                    leadMinutes: TaskReminderCalculator.defaultLeadMinutes
                )
            }
        }
    }

    private func stepSortRank(_ task: StudyTaskDTO) -> Int {
        if task.isCompleted { return 0 }
        if skippedTodayIDs.contains(task.id) { return 1 }
        return 2
    }

    private static func combineDate(day: Date, time: Date?, calendar: Calendar) -> Date {
        let dayComponents = calendar.dateComponents([.year, .month, .day], from: day)
        guard let time else {
            return calendar.date(from: dayComponents) ?? calendar.startOfDay(for: day)
        }
        let timeComponents = calendar.dateComponents([.hour, .minute], from: time)
        var merged = DateComponents()
        merged.year = dayComponents.year
        merged.month = dayComponents.month
        merged.day = dayComponents.day
        merged.hour = timeComponents.hour
        merged.minute = timeComponents.minute
        merged.second = 0
        return calendar.date(from: merged) ?? day
    }

    private static func calendarDayKey(for date: Date, calendar: Calendar) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return String(
            format: "%04d-%02d-%02d",
            components.year ?? 0,
            components.month ?? 0,
            components.day ?? 0
        )
    }

    private static func loadSkippedTaskIDs(dayKey: String, defaults: UserDefaults) -> Set<UUID> {
        let raw = defaults.stringArray(forKey: "focus.dayplan.skipped.\(dayKey)") ?? []
        return Set(raw.compactMap { UUID(uuidString: $0) })
    }

    private static func saveSkippedTaskIDs(_ ids: Set<UUID>, dayKey: String, defaults: UserDefaults) {
        defaults.set(ids.map(\.uuidString), forKey: "focus.dayplan.skipped.\(dayKey)")
    }

    private static func loadTaskStartTimes(from defaults: UserDefaults) -> [UUID: Date] {
        guard let raw = defaults.dictionary(forKey: "focus.taskStartTimes.v1") as? [String: Double] else {
            return [:]
        }
        var mapped: [UUID: Date] = [:]
        for (key, timestamp) in raw {
            if let uuid = UUID(uuidString: key) {
                mapped[uuid] = Date(timeIntervalSince1970: timestamp)
            }
        }
        return mapped
    }

    private static func saveTaskStartTimes(_ map: [UUID: Date], to defaults: UserDefaults) {
        let raw = Dictionary(uniqueKeysWithValues: map.map { ($0.key.uuidString, $0.value.timeIntervalSince1970) })
        defaults.set(raw, forKey: "focus.taskStartTimes.v1")
    }

    private static func formatClockMinutes(_ totalMinutes: Int) -> String {
        let clamped = max(0, totalMinutes % (24 * 60))
        let hour24 = clamped / 60
        let minute = clamped % 60
        let period = hour24 >= 12 ? "pm" : "am"
        let hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12
        return String(format: "%d:%02d %@", hour12, minute, period)
    }
}
