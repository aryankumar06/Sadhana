import FocusCore
import SwiftUI

struct MacDashboardView: View {
    @Bindable var viewModel: DashboardViewModel
    let sessionViewModel: FocusSessionViewModel
    let appearanceStore: AppAppearanceStore
    let isCloudKitEntitled: Bool
    let onOpenSettings: () -> Void
    let onOpenFocus: () -> Void
    let onOpenLecture: (UUID) -> Void
    let onOpenDSA: () -> Void
    let onOpenBoards: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.openURL) private var openURL

    @State private var isShowingQuickTaskSheet = false
    @State private var isShowingMonthPopover = false
    @State private var displayedMonth = Date()
    @State private var schedulingTask: StudyTaskDTO?

    private var palette: FocusThemePalette {
        FocusThemePalette(colorScheme: colorScheme, accentColor: appearanceStore.accentColor)
    }

    private var liveActiveSession: StudySessionDTO? {
        sessionViewModel.activeSession ?? viewModel.snapshot.activeSession
    }

    private var isViewingToday: Bool {
        viewModel.isSameDay(viewModel.selectedDate, viewModel.snapshot.generatedAt)
    }

    var body: some View {
        GeometryReader { proxy in
            let isWideLayout = proxy.size.width >= 780

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    headerRow(compact: proxy.size.width < 600)

                    if !isCloudKitEntitled {
                        syncProvisioningNotice
                    }

                    FocusWeekCalendarStrip(
                        selectedDate: $viewModel.selectedDate,
                        referenceToday: viewModel.snapshot.generatedAt,
                        dayMetrics: Array(viewModel.monthMetricsByDayKey.values),
                        plannedDayKeys: viewModel.plannedDayKeysForCalendar,
                        palette: palette
                    )

                    if let errorMessage = viewModel.errorMessage {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.red)
                            Text(errorMessage)
                                .font(.footnote)
                                .foregroundStyle(.red)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .focusWarmCard(palette: palette, cornerRadius: 14, padding: 12)
                    }

                    heroSection(compact: proxy.size.width < 560)

                    if isWideLayout {
                        HStack(alignment: .top, spacing: 18) {
                            VStack(alignment: .leading, spacing: 18) {
                                dailyRoutineCard
                                continueLearningCard
                            }
                            .frame(maxWidth: .infinity)

                            VStack(alignment: .leading, spacing: 18) {
                                todayMetricsCard
                                dsaAndSubjectsCard
                            }
                            .frame(width: min(340, proxy.size.width * 0.36))
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 18) {
                            todayMetricsCard
                            dailyRoutineCard
                            continueLearningCard
                            dsaAndSubjectsCard
                        }
                    }
                }
                .padding(24)
                .frame(maxWidth: 1120, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .task {
            await viewModel.load()
            await viewModel.refreshBoards()
            await viewModel.refreshDayPlan()
            displayedMonth = viewModel.selectedDate
        }
        .sheet(isPresented: $isShowingQuickTaskSheet) {
            MacQuickTaskSheet(
                boards: viewModel.availableBoards,
                initialDate: viewModel.selectedDate
            ) { title, boardID, minutes, priority, date, startTime in
                await viewModel.quickAddTask(
                    title: title,
                    boardID: boardID,
                    plannedMinutes: minutes,
                    priority: priority,
                    plannedDate: date,
                    startTime: startTime
                )
            }
        }
        .sheet(item: $schedulingTask) { task in
            MacTaskRescheduleSheet(
                task: task,
                initialDate: task.dueDate ?? viewModel.selectedDate,
                initialStartTime: viewModel.scheduledStartTime(for: task)
            ) { newDate, newTime in
                await viewModel.rescheduleTask(task, to: newDate, startTime: newTime)
            }
        }
    }

    private var syncProvisioningNotice: some View {
        HStack(spacing: 10) {
            Image(systemName: "icloud.slash")
                .foregroundStyle(.orange)
            Text("Local-only Mac build: register this Mac under Focus-Mac in Xcode Signing to sync iCloud with your iPhone.")
                .font(.caption)
                .foregroundStyle(palette.primaryInk)
            Spacer()
            Button("Details", action: onOpenSettings)
                .buttonStyle(.bordered)
                .controlSize(.small)
        }
        .focusWarmCard(palette: palette, cornerRadius: 12, padding: 10)
    }

    // MARK: - Header

    private func headerRow(compact: Bool) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 12) {
                headerTitleStack
                Spacer()
                headerActions
            }
            VStack(alignment: .leading, spacing: 10) {
                headerTitleStack
                headerActions
            }
        }
    }

    private var headerTitleStack: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(greetingText)
                .font(.title.weight(.bold))
                .foregroundStyle(palette.primaryInk)
            Text(viewModel.selectedDate.formatted(date: .complete, time: .omitted))
                .font(.subheadline)
                .foregroundStyle(palette.secondaryInk)
        }
    }

    private var headerActions: some View {
        HStack(spacing: 10) {
            Button {
                displayedMonth = viewModel.selectedDate
                isShowingMonthPopover.toggle()
            } label: {
                Label("Month", systemImage: "calendar")
            }
            .buttonStyle(FocusMacSecondaryButtonStyle(palette: palette))
            .popover(isPresented: $isShowingMonthPopover, arrowEdge: .bottom) {
                FocusMonthlyCalendarCard(
                    selectedDate: Binding(
                        get: { viewModel.selectedDate },
                        set: { newDate in
                            viewModel.selectedDate = newDate
                            isShowingMonthPopover = false
                        }
                    ),
                    displayedMonth: $displayedMonth,
                    referenceToday: viewModel.snapshot.generatedAt,
                    streakDays: viewModel.snapshot.streak.currentStudyStreakDays,
                    metricsByDayKey: viewModel.monthMetricsByDayKey,
                    plannedDayKeys: viewModel.plannedDayKeysForCalendar,
                    palette: palette
                )
                .frame(width: 340)
                .padding(14)
            }

            Button {
                isShowingQuickTaskSheet = true
            } label: {
                Label("Add Task", systemImage: "plus")
            }
            .buttonStyle(FocusMacPrimaryButtonStyle(palette: palette))
        }
    }

    private var greetingText: String {
        let hour = Calendar.current.component(.hour, from: Date())
        if hour < 12 { return "Good Morning" }
        if hour < 17 { return "Good Afternoon" }
        return "Good Evening"
    }

    // MARK: - Hero Banner

    @ViewBuilder
    private func heroSection(compact: Bool) -> some View {
        if let active = liveActiveSession, active.state.isOngoing {
            FocusHomeWatchCard(
                session: active,
                showSeconds: appearanceStore.showTimerSeconds,
                shieldsApplied: false,
                isPerformingAction: sessionViewModel.isPerformingAction,
                palette: palette,
                onTakeBreak: {
                    Task {
                        await sessionViewModel.startBreak()
                        await viewModel.load()
                    }
                },
                onResumeFocus: {
                    Task {
                        await sessionViewModel.resumeFromBreak()
                        await viewModel.load()
                    }
                },
                onComplete: {
                    Task {
                        await sessionViewModel.requestCompleteAction()
                        await viewModel.load()
                    }
                },
                onOpenFocus: onOpenFocus
            )
        } else {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Start a Pomodoro")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(palette.primaryInk)

                    Text("25m deep study & 5m break. App blocking stays on iPhone.")
                        .font(.subheadline)
                        .foregroundStyle(palette.isDark ? palette.secondaryInk : palette.primaryInk.opacity(0.8))

                    HStack(spacing: 10) {
                        Button {
                            Task {
                                sessionViewModel.blockDistractions = false
                                await sessionViewModel.startQuickPomodoro()
                                await viewModel.load()
                            }
                        } label: {
                            Label("Start 25m Pomodoro", systemImage: "play.fill")
                        }
                        .buttonStyle(FocusMacPrimaryButtonStyle(palette: palette))

                        Button("Open Focus Dial", action: onOpenFocus)
                            .buttonStyle(FocusMacSecondaryButtonStyle(palette: palette))
                    }
                }

                Spacer()

                if !compact {
                    FocusPomodoroHeroIllustration(palette: palette)
                }
            }
            .padding(18)
            .background(palette.peachBannerSurface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }

    // MARK: - Daily Routine & Future Plan

    private var dailyRoutineCard: some View {
        let backlogCount = isViewingToday ? viewModel.backlogTaskCount : 0
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(isViewingToday ? "Today's Plan" : "Planned Tasks")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)

                if backlogCount > 0 {
                    FocusStatusPill(
                        text: "\(backlogCount) Backlog",
                        systemImage: "clock.arrow.circlepath",
                        foreground: .orange,
                        background: Color.orange.opacity(0.16)
                    )
                }

                Spacer()

                Button("Boards", action: onOpenBoards)
                    .buttonStyle(.link)
            }

            if viewModel.dayPlanTasks.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(isViewingToday ? "Nothing scheduled today. Brave strategy." : "Nothing planned for this date yet.")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(palette.primaryInk)
                    Text("Add a task above with an optional start time for a 20-minute reminder.")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                }
                .padding(.vertical, 8)
            } else {
                VStack(spacing: 8) {
                    ForEach(viewModel.dayPlanTasks.prefix(12)) { task in
                        routineRow(task)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusWarmCard(palette: palette, cornerRadius: 18, padding: 16)
    }

    private func routineRow(_ task: StudyTaskDTO) -> some View {
        let isBacklog = viewModel.isBacklogTask(task)
        let startTime = viewModel.scheduledStartTime(for: task)

        return HStack(spacing: 10) {
            Button {
                Task { await viewModel.toggleTaskCompleted(task) }
            } label: {
                Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(task.isCompleted ? palette.dialAccent : palette.secondaryInk)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(task.title)
                        .font(.subheadline.weight(.semibold))
                        .strikethrough(task.isCompleted)
                        .foregroundStyle(task.isCompleted ? palette.secondaryInk : palette.primaryInk)

                    if isBacklog {
                        FocusStatusPill(
                            text: "Backlog",
                            systemImage: "arrow.uturn.forward",
                            foreground: .orange,
                            background: Color.orange.opacity(0.15)
                        )
                    }

                    if let startTime {
                        FocusStatusPill(
                            text: startTime.formatted(date: .omitted, time: .shortened),
                            systemImage: "bell.fill",
                            foreground: palette.dialAccent,
                            background: palette.dialAccent.opacity(0.14)
                        )
                    }
                }

                Text(task.plannedMinutes > 0 ? "\(task.plannedMinutes)m planned" : "Flexible duration")
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
            }

            Spacer()

            Button {
                schedulingTask = task
            } label: {
                Image(systemName: "clock")
            }
            .buttonStyle(.borderless)
            .help("Schedule date & 20m notification")

            if !task.isCompleted && liveActiveSession == nil {
                Button {
                    Task {
                        sessionViewModel.blockDistractions = false
                        sessionViewModel.customTitle = task.title
                        sessionViewModel.selectedTaskID = task.id
                        sessionViewModel.selectedDurationMinutes = task.plannedMinutes > 0 ? task.plannedMinutes : 25
                        await sessionViewModel.startSession()
                        await viewModel.load()
                    }
                } label: {
                    Image(systemName: "play.fill")
                }
                .buttonStyle(.bordered)
                .help("Start focus session for this task")
            }
        }
        .padding(10)
        .background(palette.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Continue Learning Lectures

    private var continueLearningCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Continue Learning")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                if viewModel.snapshot.totalLecturesCount > 0 {
                    Text("\(viewModel.snapshot.completedLecturesCount)/\(viewModel.snapshot.totalLecturesCount) done")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                }
            }

            if viewModel.snapshot.continueLearningLectures.isEmpty {
                Text("No YouTube lectures queued yet. Paste a link in Lectures before more tabs multiply.")
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
            } else {
                ForEach(viewModel.snapshot.continueLearningLectures) { item in
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 12) {
                            lectureContinuationMeta(item)
                            Spacer()
                            lectureContinuationButtons(item)
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            lectureContinuationMeta(item)
                            lectureContinuationButtons(item)
                        }
                    }
                    .padding(10)
                    .background(palette.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusWarmCard(palette: palette, cornerRadius: 18, padding: 16)
    }

    private func lectureContinuationMeta(_ item: LectureContinuationItem) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(item.lecture.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.primaryInk)
                .lineLimit(1)
            Text("Last saved at \(LectureProgressCalculator.formatTimestamp(item.lastPositionSeconds)) · Watched \(LectureProgressCalculator.formatDurationSummary(item.watchedSeconds))")
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)
            if let fraction = item.completionFraction {
                ProgressView(value: fraction)
                    .tint(palette.dialAccent)
            }
        }
    }

    private func lectureContinuationButtons(_ item: LectureContinuationItem) -> some View {
        HStack(spacing: 8) {
            if let url = item.resumeURL {
                Button("Resume on YouTube") {
                    openURL(url)
                }
                .buttonStyle(FocusMacPrimaryButtonStyle(palette: palette, isCompact: true))
            }

            Button("Notes & Progress") {
                onOpenLecture(item.lecture.id)
            }
            .buttonStyle(FocusMacSecondaryButtonStyle(palette: palette, isCompact: true))
        }
    }

    // MARK: - Right Rail Analytics (Zero idle 1Hz timer!)

    @ViewBuilder
    private var todayMetricsCard: some View {
        if let active = liveActiveSession, active.state.isOngoing {
            TimelineView(.periodic(from: .now, by: appearanceStore.showTimerSeconds ? 1 : 15)) { timeline in
                metricsCardBody(at: timeline.date)
            }
        } else {
            metricsCardBody(at: viewModel.snapshot.generatedAt)
        }
    }

    private func metricsCardBody(at date: Date) -> some View {
        let focused = viewModel.todayFocusedSeconds(at: date)
        let breaks = viewModel.todayBreakSeconds(at: date)
        let fraction = viewModel.todayGoalFraction(at: date)
        let goalText = LectureProgressCalculator.formatDurationSummary(viewModel.settings.dailyFocusGoalSeconds)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Today's Focus")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Text("\(Int((fraction * 100).rounded()))%")
                    .font(.headline.weight(.bold).monospacedDigit())
                    .foregroundStyle(palette.dialAccent)
            }

            ProgressView(value: fraction)
                .tint(palette.dialAccent)

            Text("\(LectureProgressCalculator.formatDurationSummary(focused)) of \(goalText) goal")
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)

            Divider()

            HStack {
                metricPill(title: "Study Streak", value: "\(viewModel.snapshot.streak.currentStudyStreakDays)d", tint: palette.dialAccent)
                Spacer()
                metricPill(title: "Break Time", value: LectureProgressCalculator.formatDurationSummary(breaks), tint: palette.breakMint)
            }
        }
        .focusWarmCard(palette: palette, cornerRadius: 18, padding: 16)
    }

    private func metricPill(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.title3.weight(.bold).monospacedDigit())
                .foregroundStyle(tint)
            Text(title)
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)
        }
    }

    private var dsaAndSubjectsCard: some View {
        let analytics = viewModel.snapshot.dsaAnalytics
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("DSA Overview")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Button("Open DSA", action: onOpenDSA)
                    .buttonStyle(.link)
            }

            HStack(spacing: 14) {
                DSAProgressRing(
                    completed: analytics.completedProblems,
                    total: analytics.totalProblems,
                    size: 62,
                    lineWidth: 6.5,
                    palette: palette
                )

                VStack(alignment: .leading, spacing: 4) {
                    Text("\(analytics.completedProblems)/\(analytics.totalProblems) solved")
                        .font(.subheadline.weight(.semibold))
                    Text("\(analytics.dueRevisionsCount) revisions due")
                        .font(.caption)
                        .foregroundStyle(analytics.dueRevisionsCount > 0 ? .orange : palette.secondaryInk)
                }
            }

            if !viewModel.snapshot.upcomingRevisions.isEmpty {
                Divider()
                Text("Revisions Due")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.secondaryInk)
                ForEach(viewModel.snapshot.upcomingRevisions.prefix(3)) { rev in
                    HStack {
                        Text(rev.problem.title)
                            .font(.caption)
                            .lineLimit(1)
                        Spacer()
                        Text(rev.isOverdue ? "Overdue" : rev.dueDate.formatted(date: .abbreviated, time: .omitted))
                            .font(.caption2)
                            .foregroundStyle(rev.isOverdue ? .orange : palette.secondaryInk)
                    }
                }
            }
        }
        .focusWarmCard(palette: palette, cornerRadius: 18, padding: 16)
    }
}

private struct MacQuickTaskSheet: View {
    @Environment(\.dismiss) private var dismiss

    let boards: [StudyBoardDTO]
    let onSave: (String, UUID?, Int, StudyPriority, Date, Date?) async -> Bool

    @State private var title = ""
    @State private var selectedBoardID: UUID?
    @State private var plannedMinutes = 45
    @State private var priority: StudyPriority = .medium
    @State private var plannedDate: Date
    @State private var includeReminder = false
    @State private var startTime = Date()
    @State private var isSaving = false

    init(
        boards: [StudyBoardDTO],
        initialDate: Date,
        onSave: @escaping (String, UUID?, Int, StudyPriority, Date, Date?) async -> Bool
    ) {
        self.boards = boards
        self.onSave = onSave
        _plannedDate = State(initialValue: initialDate)
        _selectedBoardID = State(initialValue: boards.first?.id)
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Task title", text: $title)
                if !boards.isEmpty {
                    Picker("Board", selection: $selectedBoardID) {
                        ForEach(boards) { board in
                            Text(board.title).tag(Optional(board.id))
                        }
                    }
                }
                Stepper("Planned: \(plannedMinutes) min", value: $plannedMinutes, in: 10...240, step: 5)
                Picker("Priority", selection: $priority) {
                    ForEach(StudyPriority.allCases, id: \.self) { level in
                        Text(level.displayName).tag(level)
                    }
                }
                DatePicker("Date", selection: $plannedDate, displayedComponents: .date)
                Toggle("Set Start Time (20m Reminder)", isOn: $includeReminder)
                if includeReminder {
                    DatePicker("Start Time", selection: $startTime, displayedComponents: .hourAndMinute)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Add Study Task")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSaving ? "Saving…" : "Save") {
                        Task {
                            isSaving = true
                            let saved = await onSave(
                                title,
                                selectedBoardID,
                                plannedMinutes,
                                priority,
                                plannedDate,
                                includeReminder ? startTime : nil
                            )
                            isSaving = false
                            if saved { dismiss() }
                        }
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSaving)
                }
            }
        }
        .frame(width: 440, height: 400)
    }
}

private struct MacTaskRescheduleSheet: View {
    @Environment(\.dismiss) private var dismiss

    let task: StudyTaskDTO
    let onSave: (Date, Date?) async -> Bool

    @State private var plannedDate: Date
    @State private var hasStartTime: Bool
    @State private var startTime: Date

    init(
        task: StudyTaskDTO,
        initialDate: Date,
        initialStartTime: Date?,
        onSave: @escaping (Date, Date?) async -> Bool
    ) {
        self.task = task
        self.onSave = onSave
        _plannedDate = State(initialValue: initialDate)
        _hasStartTime = State(initialValue: initialStartTime != nil)
        _startTime = State(initialValue: initialStartTime ?? Date())
    }

    var body: some View {
        NavigationStack {
            Form {
                Text(task.title)
                    .font(.headline)
                DatePicker("Scheduled Date", selection: $plannedDate, displayedComponents: .date)
                Toggle("Notify 20m before Start Time", isOn: $hasStartTime)
                if hasStartTime {
                    DatePicker("Start Time", selection: $startTime, displayedComponents: .hourAndMinute)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Schedule Task")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Update") {
                        Task {
                            if await onSave(plannedDate, hasStartTime ? startTime : nil) {
                                dismiss()
                            }
                        }
                    }
                }
            }
        }
        .frame(width: 420, height: 300)
    }
}
