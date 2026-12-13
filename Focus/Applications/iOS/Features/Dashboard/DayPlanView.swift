import FocusCore
import SwiftUI

/// Dedicated "Plan a Day" screen modeled faithfully after the clean daily flow checklist UI:
/// circular outline top controls, title + time range + `Play` capsule, stacked lavender/pink/white step cards,
/// and a right-hand vertical connected completion & skip timeline.
struct DayPlanView: View {
    @Bindable var viewModel: DashboardViewModel
    let sessionViewModel: FocusSessionViewModel?
    let appearanceStore: AppAppearanceStore?
    let onOpenWorkspace: () -> Void
    let onDidStartSessionFromPlan: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var isShowingAddStepSheet = false
    @State private var isShowingEditPlanSheet = false
    @State private var schedulingTask: StudyTaskDTO?

    private var palette: FocusThemePalette {
        FocusThemePalette(
            colorScheme: colorScheme,
            accentColor: appearanceStore?.accentColor ?? .orange
        )
    }

    var body: some View {
        ZStack {
            palette.canvasBackground
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    topActionBar
                    planHeaderSection
                    stepsListSection
                    addStepFooterButton
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 32)
            }
            .refreshable {
                await viewModel.load()
                await viewModel.refreshDayPlan()
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            await viewModel.load()
            await viewModel.refreshBoards()
            await viewModel.refreshDayPlan()
        }
        .sheet(isPresented: $isShowingAddStepSheet) {
            DashboardQuickTaskSheet(
                boards: viewModel.availableBoards,
                initialDate: viewModel.selectedDate,
                palette: palette
            ) { title, boardID, minutes, priority, plannedDate, startTime in
                await viewModel.quickAddTask(
                    title: title,
                    boardID: boardID,
                    plannedMinutes: minutes,
                    priority: priority,
                    plannedDate: plannedDate,
                    startTime: startTime
                )
            }
        }
        .sheet(item: $schedulingTask) { task in
            TaskScheduleEditorSheet(
                task: task,
                initialDate: task.dueDate ?? viewModel.selectedDate,
                initialStartTime: viewModel.scheduledStartTime(for: task),
                palette: palette
            ) { newDate, newTime in
                await viewModel.rescheduleTask(task, to: newDate, startTime: newTime)
            }
        }
        .sheet(isPresented: $isShowingEditPlanSheet) {
            DayPlanPreferencesSheet(
                title: viewModel.dayPlanTitle,
                description: viewModel.dayPlanDescription,
                startMinutes: viewModel.dayPlanStartMinutes
            ) { newTitle, newDesc, newStart in
                viewModel.updateDayPlanPreferences(
                    title: newTitle,
                    description: newDesc,
                    startMinutes: newStart
                )
            }
        }
    }

    // MARK: - Top Circular Navigation & Edit Bar

    private var topActionBar: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "arrow.left")
                    .font(.body.weight(.medium))
                    .foregroundStyle(palette.primaryInk)
                    .frame(width: 44, height: 44)
                    .background(palette.cardSurface, in: Circle())
                    .overlay(
                        Circle()
                            .strokeBorder(palette.primaryInk.opacity(0.24), lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back to Today")

            Spacer()

            HStack(spacing: 12) {
                Button {
                    isShowingEditPlanSheet = true
                } label: {
                    Image(systemName: "pencil")
                        .font(.body.weight(.medium))
                        .foregroundStyle(palette.primaryInk)
                        .frame(width: 44, height: 44)
                        .background(palette.cardSurface, in: Circle())
                        .overlay(
                            Circle()
                                .strokeBorder(palette.primaryInk.opacity(0.24), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Edit day plan details")

                Menu {
                    Button {
                        isShowingAddStepSheet = true
                    } label: {
                        Label("Add Study Step", systemImage: "plus")
                    }

                    if !viewModel.skippedTodayIDs.isEmpty {
                        Button {
                            viewModel.resetSkippedToday()
                        } label: {
                            Label("Restore Skipped Steps", systemImage: "arrow.counterclockwise")
                        }
                    }

                    Button {
                        dismiss()
                        onOpenWorkspace()
                    } label: {
                        Label("Open Workspace Boards", systemImage: "rectangle.3.group")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.medium))
                        .foregroundStyle(palette.primaryInk)
                        .frame(width: 44, height: 44)
                        .background(palette.cardSurface, in: Circle())
                        .overlay(
                            Circle()
                                .strokeBorder(palette.primaryInk.opacity(0.24), lineWidth: 1)
                        )
                }
                .accessibilityLabel("More day plan options")
            }
        }
    }

    // MARK: - Header & Play Flow Trigger

    private var planHeaderSection: some View {
        let playableTask = viewModel.firstPendingDayPlanTask()

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(
                        viewModel.isSameDay(viewModel.selectedDate, viewModel.snapshot.generatedAt)
                            ? viewModel.dayPlanTitle
                            : "Plan · \(viewModel.selectedDate.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))"
                    )
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(palette.primaryInk)
                    .lineLimit(2)

                    Text(viewModel.dayPlanTimeWindowText())
                        .font(.subheadline.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(palette.primaryInk.opacity(0.82))
                }

                Spacer(minLength: 8)

                Button {
                    Task {
                        if let task = playableTask, let sessionVM = sessionViewModel {
                            let mins = task.plannedMinutes > 0 ? task.plannedMinutes : 25
                            await sessionVM.startQuickPomodoro(
                                blockMinutes: mins,
                                breakMinutes: 5,
                                cycles: 4,
                                title: task.title
                            )
                            await viewModel.load()
                            onDidStartSessionFromPlan()
                            dismiss()
                        } else if let sessionVM = sessionViewModel {
                            await sessionVM.startQuickPomodoro(title: viewModel.dayPlanTitle)
                            await viewModel.load()
                            onDidStartSessionFromPlan()
                            dismiss()
                        }
                    }
                } label: {
                    Text(sessionViewModel?.activeSession != nil ? "Active" : "Play")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 26)
                        .padding(.vertical, 12)
                        .background(palette.editorialBlackSurface, in: Capsule())
                        .foregroundStyle(palette.editorialBlackForeground)
                }
                .buttonStyle(.plain)
                .disabled(sessionViewModel == nil || (sessionViewModel?.isPerformingAction ?? false))
            }

            if !viewModel.dayPlanDescription.isEmpty {
                Text(viewModel.dayPlanDescription)
                    .font(.subheadline)
                    .foregroundStyle(palette.secondaryInk)
                    .lineSpacing(3)
                    .padding(.top, 4)
            }
        }
    }

    // MARK: - Stacked Routine Cards + Right Connected Timeline

    @ViewBuilder
    private var stepsListSection: some View {
        let tasks = viewModel.dayPlanTasks
        let schedules = viewModel.schedules(for: viewModel.selectedDate)

        if tasks.isEmpty && schedules.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Wide open schedule.")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                Text("Stack a few study blocks below. Try finishing at least two of them.")
                    .font(.subheadline)
                    .foregroundStyle(palette.secondaryInk)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .focusWarmCard(palette: palette, cornerRadius: 20, padding: 18)
        } else {
            VStack(spacing: 0) {
                ForEach(Array(tasks.enumerated()), id: \.element.id) { index, task in
                    let isSkipped = viewModel.isSkippedToday(task.id)
                    let prevState = index > 0 ? stepVisualState(for: tasks[index - 1]) : nil
                    let currentState = stepVisualState(for: task)
                    let nextState = index + 1 < tasks.count
                        ? stepVisualState(for: tasks[index + 1])
                        : (schedules.isEmpty ? nil : .pending)
                    let isBacklog = viewModel.isBacklogTask(task)
                    let daysOverdue = viewModel.backlogDaysOverdue(task)
                    let startTime = viewModel.scheduledStartTime(for: task)

                    dayStepRow(
                        title: task.title,
                        detailText: stepSubtitle(for: task, isSkipped: isSkipped, startTime: startTime),
                        durationLabel: startTime.map { Self.formatShortTime($0) }
                            ?? "\(task.plannedMinutes > 0 ? task.plannedMinutes : 25) min",
                        symbolName: stepSymbol(for: task),
                        backlogBadge: isBacklog ? (daysOverdue > 1 ? "Backlog · \(daysOverdue)d" : "Backlog") : nil,
                        reminderBadge: startTime != nil && !task.isCompleted ? "20m Alert" : nil,
                        visualState: currentState,
                        previousState: prevState,
                        nextState: nextState,
                        index: index,
                        onToggleComplete: {
                            Task {
                                if isSkipped {
                                    viewModel.toggleSkippedForToday(task.id)
                                }
                                await viewModel.toggleTaskCompleted(task)
                                await viewModel.refreshDayPlan()
                            }
                        },
                        onStartFocus: {
                            Task {
                                let mins = task.plannedMinutes > 0 ? task.plannedMinutes : 25
                                await sessionViewModel?.startQuickPomodoro(
                                    blockMinutes: mins,
                                    breakMinutes: 5,
                                    cycles: 4,
                                    title: task.title
                                )
                                await viewModel.load()
                                onDidStartSessionFromPlan()
                                dismiss()
                            }
                        },
                        onScheduleTime: {
                            schedulingTask = task
                        },
                        onMoveToToday: isBacklog ? {
                            Task { await viewModel.moveBacklogTaskToToday(task) }
                        } : nil,
                        onToggleSkip: {
                            viewModel.toggleSkippedForToday(task.id)
                        }
                    )
                }

                ForEach(Array(schedules.enumerated()), id: \.element.id) { idx, schedule in
                    let prev: StepVisualState? = (idx == 0)
                        ? (tasks.last.map { stepVisualState(for: $0) })
                        : .pending
                    let next: StepVisualState? = (idx + 1 < schedules.count) ? .pending : nil
                    let startLabel = FocusScheduleEvaluator.formatTime(hour: schedule.startHour, minute: schedule.startMinute)
                    let endLabel = FocusScheduleEvaluator.formatTime(hour: schedule.endHour, minute: schedule.endMinute)

                    dayStepRow(
                        title: schedule.title,
                        detailText: "\(schedule.mode.displayName) · \(startLabel) – \(endLabel)",
                        durationLabel: "Blocked",
                        symbolName: schedule.mode.symbolName,
                        backlogBadge: nil,
                        reminderBadge: nil,
                        visualState: .pending,
                        previousState: prev,
                        nextState: next,
                        index: tasks.count + idx,
                        onToggleComplete: {
                            onDidStartSessionFromPlan()
                            dismiss()
                        },
                        onStartFocus: {
                            Task {
                                await sessionViewModel?.startQuickPomodoro(title: schedule.title)
                                await viewModel.load()
                                onDidStartSessionFromPlan()
                                dismiss()
                            }
                        },
                        onScheduleTime: nil,
                        onMoveToToday: nil,
                        onToggleSkip: nil
                    )
                }
            }
            .padding(.top, 4)
        }
    }

    private enum StepVisualState {
        case completed
        case skipped
        case pending
    }

    private func stepVisualState(for task: StudyTaskDTO) -> StepVisualState {
        if task.isCompleted { return .completed }
        if viewModel.isSkippedToday(task.id) { return .skipped }
        return .pending
    }

    private func dayStepRow(
        title: String,
        detailText: String?,
        durationLabel: String,
        symbolName: String,
        backlogBadge: String?,
        reminderBadge: String?,
        visualState: StepVisualState,
        previousState: StepVisualState?,
        nextState: StepVisualState?,
        index: Int,
        onToggleComplete: @escaping () -> Void,
        onStartFocus: @escaping () -> Void,
        onScheduleTime: (() -> Void)?,
        onMoveToToday: (() -> Void)?,
        onToggleSkip: (() -> Void)?
    ) -> some View {
        let pastel = palette.pastelPair(index: index)
        let cardFill: Color = switch visualState {
        case .completed: palette.completedStepSurface
        case .skipped: palette.skippedStepSurface
        case .pending: palette.cardSurface
        }

        return HStack(alignment: .center, spacing: 14) {
            // Left: Step Card (exact Image 3 proportions)
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Circle()
                        .fill(visualState == .pending ? pastel.background : Color.white.opacity(palette.isDark ? 0.14 : 0.72))
                        .frame(width: 36, height: 36)
                        .overlay(
                            Image(systemName: symbolName)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(visualState == .skipped ? palette.planSkipRed : pastel.foreground)
                        )

                    Text(title)
                        .font(.body.weight(.medium))
                        .foregroundStyle(
                            visualState == .pending
                                ? palette.primaryInk
                                : palette.primaryInk.opacity(0.68)
                        )
                        .strikethrough(visualState != .pending, color: palette.primaryInk.opacity(0.55))
                        .lineLimit(2)

                    Spacer(minLength: 8)

                    Text(durationLabel)
                        .font(.subheadline.weight(.regular))
                        .monospacedDigit()
                        .foregroundStyle(palette.secondaryInk)
                }

                if backlogBadge != nil || reminderBadge != nil {
                    HStack(spacing: 6) {
                        if let backlogBadge {
                            FocusStatusPill(
                                text: backlogBadge,
                                systemImage: "clock.arrow.circlepath",
                                foreground: .orange,
                                background: Color.orange.opacity(0.15)
                            )
                        }
                        if let reminderBadge {
                            FocusStatusPill(
                                text: reminderBadge,
                                systemImage: "bell.fill",
                                foreground: palette.dialAccent,
                                background: palette.dialAccent.opacity(0.14)
                            )
                        }
                    }
                }

                if let detailText, !detailText.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "info.circle")
                            .font(.caption)
                        Text(detailText)
                            .font(.caption)
                            .lineLimit(2)
                    }
                    .foregroundStyle(palette.secondaryInk)
                    .padding(.leading, 2)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(cardFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(
                        visualState == .pending ? palette.cardBorder : Color.clear,
                        lineWidth: 0.75
                    )
            )
            .padding(.vertical, 6)
            .contentShape(Rectangle())
            .onTapGesture {
                onStartFocus()
            }
            .contextMenu {
                Button("Focus on This Step", systemImage: "play.fill", action: onStartFocus)
                Button(
                    visualState == .completed ? "Mark Pending" : "Mark Completed",
                    systemImage: "checkmark.circle",
                    action: onToggleComplete
                )
                if let onScheduleTime {
                    Button("Set Start Time / Reschedule", systemImage: "bell.badge", action: onScheduleTime)
                }
                if let onMoveToToday {
                    Button("Clear Backlog to Today", systemImage: "calendar.badge.checkmark", action: onMoveToToday)
                }
                if let onToggleSkip {
                    Button(
                        visualState == .skipped ? "Restore to Plan" : "Skip for Now",
                        systemImage: visualState == .skipped ? "arrow.uturn.backward" : "xmark.circle",
                        action: onToggleSkip
                    )
                }
            }

            // Right: Vertical Connected Timeline Rail + Status Circle
            ZStack {
                VStack(spacing: 0) {
                    timelineLine(topState: previousState, bottomState: visualState)
                        .opacity(previousState == nil ? 0 : 1)
                    timelineLine(topState: visualState, bottomState: nextState)
                        .opacity(nextState == nil ? 0 : 1)
                }

                Button(action: onToggleComplete) {
                    ZStack {
                        switch visualState {
                        case .completed:
                            Circle()
                                .fill(palette.planAccentBlue)
                                .frame(width: 26, height: 26)
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.white)
                        case .skipped:
                            Circle()
                                .fill(palette.planSkipRed)
                                .frame(width: 26, height: 26)
                            Image(systemName: "xmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.white)
                        case .pending:
                            Circle()
                                .fill(palette.canvasBackground)
                                .frame(width: 26, height: 26)
                                .overlay(
                                    Circle()
                                        .strokeBorder(palette.primaryInk.opacity(0.65), lineWidth: 1.4)
                                )
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Toggle \(title)")
            }
            .frame(width: 28)
            .frame(maxHeight: .infinity)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func timelineLine(topState: StepVisualState?, bottomState: StepVisualState?) -> some View {
        let topColor = connectorColor(for: topState)
        let bottomColor = connectorColor(for: bottomState)

        return Rectangle()
            .fill(
                LinearGradient(
                    colors: [topColor, bottomColor],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .frame(width: 1.6)
    }

    private func connectorColor(for state: StepVisualState?) -> Color {
        switch state {
        case .completed: palette.planAccentBlue.opacity(0.7)
        case .skipped: palette.planSkipRed.opacity(0.7)
        case .pending, .none: palette.timelineDash
        }
    }

    private var addStepFooterButton: some View {
        Button {
            isShowingAddStepSheet = true
        } label: {
            Label("Add study step", systemImage: "plus.circle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.primaryInk)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(palette.elevatedSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func stepSubtitle(for task: StudyTaskDTO, isSkipped: Bool, startTime: Date?) -> String? {
        if isSkipped { return "Skipped for now · Long-press to restore" }
        if task.isCompleted { return "Completed" }
        let minsText = "\(task.plannedMinutes > 0 ? task.plannedMinutes : 25)m"
        let priorityLabel = task.priority == .none ? "Study step" : "\(task.priority.displayName) priority"
        if let startTime {
            let alertTime = startTime.addingTimeInterval(-Double(TaskReminderCalculator.defaultLeadMinutes * 60))
            return "\(minsText) · Starts \(Self.formatShortTime(startTime)) (alert \(Self.formatShortTime(alertTime)))"
        }
        return "\(priorityLabel) · \(minsText) · Tap to focus"
    }

    private static func formatShortTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    private func stepSymbol(for task: StudyTaskDTO) -> String {
        switch task.priority {
        case .high: "flame.fill"
        case .medium: "book.closed.fill"
        case .low: "pencil.and.outline"
        case .none: "sparkles"
        }
    }
}

/// Shared sheet used from both Today (`DashboardView`) and Plan a Day (`DayPlanView`) to create real tasks
/// on any planned date with optional scheduled start time and 20-minute pre-start notification.
struct DashboardQuickTaskSheet: View {
    let boards: [StudyBoardDTO]
    let initialDate: Date
    let palette: FocusThemePalette
    let onSave: @Sendable (String, UUID?, Int, StudyPriority, Date, Date?) async -> Bool

    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var selectedBoardID: UUID?
    @State private var plannedMinutes = 25
    @State private var priority: StudyPriority = .medium
    @State private var plannedDate: Date
    @State private var hasStartTime = false
    @State private var startTime: Date
    @State private var isSaving = false

    init(
        boards: [StudyBoardDTO],
        initialDate: Date = Date(),
        palette: FocusThemePalette,
        onSave: @escaping @Sendable (String, UUID?, Int, StudyPriority, Date, Date?) async -> Bool
    ) {
        self.boards = boards
        self.initialDate = initialDate
        self.palette = palette
        self.onSave = onSave
        _plannedDate = State(initialValue: initialDate)
        let defaultTime = Calendar.current.date(bySettingHour: 16, minute: 0, second: 0, of: initialDate) ?? initialDate
        _startTime = State(initialValue: defaultTime)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Study Task") {
                    TextField("e.g., Revise Process Scheduling or Solve 3 Trees", text: $title)
                }

                Section {
                    DatePicker("Planned Date", selection: $plannedDate, displayedComponents: .date)
                    Toggle("Set Start Time (20m Alert)", isOn: $hasStartTime)
                    if hasStartTime {
                        DatePicker("Starts At", selection: $startTime, displayedComponents: .hourAndMinute)
                    }
                } header: {
                    Text("Schedule & Reminder")
                } footer: {
                    Text(
                        hasStartTime
                            ? "You will be notified 20 minutes before this start time. Incomplete tasks roll into tomorrow's Backlog automatically."
                            : "Incomplete planned tasks automatically roll over to the next day with a Backlog badge."
                    )
                }

                Section("Estimate & Priority") {
                    Picker("Duration", selection: $plannedMinutes) {
                        ForEach([15, 25, 45, 60, 90], id: \.self) { mins in
                            Text("\(mins) min").tag(mins)
                        }
                    }

                    Picker("Priority", selection: $priority) {
                        ForEach(StudyPriority.allCases, id: \.self) { level in
                            Text(level.displayName).tag(level)
                        }
                    }
                }

                if !boards.isEmpty {
                    Section("Board") {
                        Picker("Board", selection: $selectedBoardID) {
                            Text("Default Board").tag(UUID?.none)
                            ForEach(boards) { board in
                                Text(board.title).tag(UUID?.some(board.id))
                            }
                        }
                    }
                }
            }
            .focusWarmListCanvas()
            .navigationTitle("New Routine Task")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSaving ? "Saving..." : "Add") {
                        isSaving = true
                        Task {
                            let ok = await onSave(
                                title,
                                selectedBoardID,
                                plannedMinutes,
                                priority,
                                plannedDate,
                                hasStartTime ? startTime : nil
                            )
                            isSaving = false
                            if ok { dismiss() }
                        }
                    }
                    .disabled(isSaving || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .presentationDetents([.large])
    }
}

/// Reschedules an existing or carried-over Backlog study task and configures its 20-minute pre-start reminder.
struct TaskScheduleEditorSheet: View {
    let task: StudyTaskDTO
    let palette: FocusThemePalette
    let onSave: @Sendable (Date, Date?) async -> Bool

    @Environment(\.dismiss) private var dismiss
    @State private var plannedDate: Date
    @State private var hasStartTime: Bool
    @State private var startTime: Date
    @State private var isSaving = false

    init(
        task: StudyTaskDTO,
        initialDate: Date,
        initialStartTime: Date?,
        palette: FocusThemePalette,
        onSave: @escaping @Sendable (Date, Date?) async -> Bool
    ) {
        self.task = task
        self.palette = palette
        self.onSave = onSave
        _plannedDate = State(initialValue: initialDate)
        _hasStartTime = State(initialValue: initialStartTime != nil)
        let defaultTime = initialStartTime
            ?? Calendar.current.date(bySettingHour: 16, minute: 0, second: 0, of: initialDate)
            ?? initialDate
        _startTime = State(initialValue: defaultTime)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Task") {
                    Text(task.title)
                        .font(.headline)
                }

                Section {
                    DatePicker("Planned Date", selection: $plannedDate, displayedComponents: .date)
                    Toggle("Set Start Time (20m Alert)", isOn: $hasStartTime)
                    if hasStartTime {
                        DatePicker("Starts At", selection: $startTime, displayedComponents: .hourAndMinute)
                    }
                } header: {
                    Text("Reschedule & 20-Min Alert")
                } footer: {
                    Text("When Start Time is set, Focus schedules a local alert 20 minutes beforehand.")
                }
            }
            .focusWarmListCanvas()
            .navigationTitle("Schedule Task")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSaving ? "Saving…" : "Save") {
                        isSaving = true
                        Task {
                            let ok = await onSave(plannedDate, hasStartTime ? startTime : nil)
                            isSaving = false
                            if ok { dismiss() }
                        }
                    }
                    .disabled(isSaving)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

private struct DayPlanPreferencesSheet: View {
    @Environment(\.dismiss) private var dismiss

    @State private var title: String
    @State private var description: String
    @State private var startDate: Date

    let onSave: (String, String, Int) -> Void

    init(
        title: String,
        description: String,
        startMinutes: Int,
        onSave: @escaping (String, String, Int) -> Void
    ) {
        _title = State(initialValue: title)
        _description = State(initialValue: description)
        let cal = Calendar.current
        let base = cal.startOfDay(for: Date())
        let resolved = cal.date(byAdding: .minute, value: startMinutes, to: base) ?? base
        _startDate = State(initialValue: resolved)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Day Plan Header") {
                    TextField("Title (e.g., Start of the day)", text: $title)
                    TextField("Short intention or reminder", text: $description, axis: .vertical)
                        .lineLimit(2...4)
                }

                Section("Routine Start Time") {
                    DatePicker("Starts At", selection: $startDate, displayedComponents: .hourAndMinute)
                }
            }
            .navigationTitle("Edit Day Plan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let comps = Calendar.current.dateComponents([.hour, .minute], from: startDate)
                        let mins = (comps.hour ?? 9) * 60 + (comps.minute ?? 0)
                        onSave(title, description, mins)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
