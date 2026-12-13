import FocusCore
import SwiftUI

struct DashboardView: View {
    @Bindable var viewModel: DashboardViewModel
    let sessionViewModel: FocusSessionViewModel?
    let appearanceStore: AppAppearanceStore?
    let cloudSyncViewModel: CloudSyncStatusViewModel?
    let watchStatusViewModel: WatchStatusViewModel?
    let blockingViewModel: FocusPoCViewModel?
    let loadDiagnostics: (() async -> SettingsView.LocalDiagnosticsSummary)?
    let onClearLocalData: (() async -> String?)?
    let onOpenFocusTab: () -> Void
    let onOpenWorkspaceTab: () -> Void
    let onOpenLecturesTab: () -> Void
    let onOpenDSATab: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.openURL) private var openURL

    @State private var settingsInitialTab: SettingsView.Tab = .appearance
    @State private var isShowingSettingsSheet = false
    @State private var isShowingQuickActionMenu = false
    @State private var isShowingQuickTaskSheet = false
    @State private var isShowingDayPlan = false
    @State private var isShowingMonthCalendar = false
    @State private var displayedMonth = Date()
    @State private var schedulingTask: StudyTaskDTO?
    @State private var isShowingBlockingSetup = false

    init(
        viewModel: DashboardViewModel,
        sessionViewModel: FocusSessionViewModel? = nil,
        appearanceStore: AppAppearanceStore? = nil,
        cloudSyncViewModel: CloudSyncStatusViewModel? = nil,
        watchStatusViewModel: WatchStatusViewModel? = nil,
        blockingViewModel: FocusPoCViewModel? = nil,
        loadDiagnostics: (() async -> SettingsView.LocalDiagnosticsSummary)? = nil,
        onClearLocalData: (() async -> String?)? = nil,
        onOpenFocusTab: @escaping () -> Void,
        onOpenWorkspaceTab: @escaping () -> Void,
        onOpenLecturesTab: @escaping () -> Void,
        onOpenDSATab: @escaping () -> Void
    ) {
        self.viewModel = viewModel
        self.sessionViewModel = sessionViewModel
        self.appearanceStore = appearanceStore
        self.cloudSyncViewModel = cloudSyncViewModel
        self.watchStatusViewModel = watchStatusViewModel
        self.blockingViewModel = blockingViewModel
        self.loadDiagnostics = loadDiagnostics
        self.onClearLocalData = onClearLocalData
        self.onOpenFocusTab = onOpenFocusTab
        self.onOpenWorkspaceTab = onOpenWorkspaceTab
        self.onOpenLecturesTab = onOpenLecturesTab
        self.onOpenDSATab = onOpenDSATab
    }

    private var palette: FocusThemePalette {
        FocusThemePalette(
            colorScheme: colorScheme,
            accentColor: appearanceStore?.accentColor ?? .orange
        )
    }

    private var liveActiveSession: StudySessionDTO? {
        sessionViewModel?.activeSession ?? viewModel.snapshot.activeSession
    }

    private var isViewingToday: Bool {
        viewModel.isSameDay(viewModel.selectedDate, viewModel.snapshot.generatedAt)
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            palette.canvasBackground
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    greetingHeader
                    weekStripSection

                    if let errorMessage = viewModel.errorMessage {
                        errorBanner(errorMessage)
                    }

                    if viewModel.isPastDay(viewModel.selectedDate) {
                        selectedDayOverviewCard
                        if !viewModel.dayPlanTasks.isEmpty {
                            dailyRoutineSection
                        }
                    } else {
                        if isViewingToday {
                            heroSection
                        }
                        dailyRoutineSection
                    }

                    todayProgressAndStreakCard

                    if !viewModel.snapshot.continueLearningLectures.isEmpty {
                        continueLearningCard
                    }

                    if viewModel.snapshot.dsaAnalytics.totalProblems > 0 || !viewModel.snapshot.upcomingRevisions.isEmpty {
                        dsaOverviewCard
                    }

                    if !viewModel.snapshot.subjectProgress.isEmpty {
                        subjectHealthCard
                    }

                    weeklyOverviewCard

                    Color.clear
                        .frame(height: 92)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
            }
            .refreshable {
                await viewModel.load()
                await viewModel.refreshBoards()
                await viewModel.refreshDayPlan()
                await sessionViewModel?.load()
            }

            floatingAddButton
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(isPresented: $isShowingDayPlan) {
            DayPlanView(
                viewModel: viewModel,
                sessionViewModel: sessionViewModel,
                appearanceStore: appearanceStore,
                onOpenWorkspace: onOpenWorkspaceTab,
                onDidStartSessionFromPlan: { }
            )
        }
        .navigationDestination(isPresented: $isShowingBlockingSetup) {
            if let blockingViewModel {
                FocusPoCView(viewModel: blockingViewModel)
                    .navigationTitle("Blocking")
            }
        }
        .task {
            await viewModel.load()
            await viewModel.refreshBoards()
            await viewModel.refreshDayPlan()
            if !viewModel.isSameDay(viewModel.selectedDate, viewModel.snapshot.generatedAt) {
                viewModel.selectedDate = viewModel.snapshot.generatedAt
            }
            displayedMonth = viewModel.selectedDate
        }
        .sheet(isPresented: $isShowingMonthCalendar) {
            NavigationStack {
                ScrollView {
                    FocusMonthlyCalendarCard(
                        selectedDate: Binding(
                            get: { viewModel.selectedDate },
                            set: { newDate in
                                viewModel.selectedDate = newDate
                                isShowingMonthCalendar = false
                            }
                        ),
                        displayedMonth: $displayedMonth,
                        referenceToday: viewModel.snapshot.generatedAt,
                        streakDays: viewModel.snapshot.streak.currentStudyStreakDays,
                        metricsByDayKey: viewModel.monthMetricsByDayKey,
                        plannedDayKeys: viewModel.plannedDayKeysForCalendar,
                        palette: palette
                    )
                    .padding(20)
                }
                .background(palette.canvasBackground.ignoresSafeArea())
                .navigationTitle("Select Date")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") {
                            isShowingMonthCalendar = false
                        }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $isShowingSettingsSheet) {
            FocusSettingsSheet(
                settings: viewModel.settings,
                initialTab: settingsInitialTab,
                appearanceStore: appearanceStore,
                cloudSyncViewModel: cloudSyncViewModel,
                watchStatusViewModel: watchStatusViewModel,
                blockingViewModel: blockingViewModel,
                loadDiagnostics: loadDiagnostics,
                onClearLocalData: onClearLocalData
            ) { updated in
                Task { await viewModel.updateSettings(updated) }
            }
        }
        .sheet(isPresented: $isShowingQuickTaskSheet) {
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
        .confirmationDialog(
            "Daily Study Goal",
            isPresented: $viewModel.isShowingGoalEditor,
            titleVisibility: .visible
        ) {
            ForEach([2, 4, 6, 8, 10], id: \.self) { hours in
                Button("\(hours) hours per day") {
                    Task { await viewModel.updateDailyGoalSeconds(hours * 3600) }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Choose how many focused study hours per day count toward your goal streak.")
        }
        .confirmationDialog(
            "Quick Actions",
            isPresented: $isShowingQuickActionMenu,
            titleVisibility: .visible
        ) {
            Button("Plan Your Day") {
                isShowingDayPlan = true
            }
            if liveActiveSession == nil {
                Button("Start 25m Pomodoro") {
                    Task {
                        await sessionViewModel?.startQuickPomodoro()
                        await viewModel.load()
                    }
                }
            } else {
                Button("Open Active Focus Dial") {
                    onOpenFocusTab()
                }
            }
            Button("Add Study Task") {
                isShowingQuickTaskSheet = true
            }
            Button("Custom Focus & Blocking") {
                onOpenFocusTab()
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog(
            "Log DSA Practice Outcome",
            isPresented: Binding(
                get: { sessionViewModel?.isShowingDSACompletionDialog ?? false },
                set: { isPresented in
                    if !isPresented { sessionViewModel?.isShowingDSACompletionDialog = false }
                }
            ),
            titleVisibility: .visible
        ) {
            Button("Mark Solved (+Time & Attempt)") {
                Task {
                    await sessionViewModel?.completeSession(dsaOutcome: .solved, incrementDSAAttempt: true)
                    await viewModel.load()
                }
            }
            Button("Needs Revision (+Time & Attempt)") {
                Task {
                    await sessionViewModel?.completeSession(dsaOutcome: .needsRevision, incrementDSAAttempt: true)
                    await viewModel.load()
                }
            }
            Button("Keep Current Status (+Time Only)") {
                Task {
                    await sessionViewModel?.completeSession(dsaOutcome: nil, incrementDSAAttempt: false)
                    await viewModel.load()
                }
            }
            Button("Continue Studying", role: .cancel) {}
        } message: {
            Text("Focused duration is recorded separately from break time.")
        }
    }

    // MARK: - Greeting & Header

    private var greetingHeader: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(greetingText(for: viewModel.snapshot.generatedAt))
                    .font(.system(size: 31, weight: .bold, design: .rounded))
                    .tracking(-0.3)
                    .foregroundStyle(palette.primaryInk)

                Text(formattedHeaderDate(viewModel.selectedDate))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }

            Spacer(minLength: 8)

            HStack(spacing: 10) {
                Button {
                    displayedMonth = viewModel.selectedDate
                    isShowingMonthCalendar = true
                } label: {
                    Image(systemName: "calendar")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.primaryInk)
                        .frame(width: 40, height: 40)
                        .background(palette.cardSurface, in: Circle())
                        .overlay(
                            Circle()
                                .strokeBorder(palette.cardBorder, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open monthly calendar picker")

                Button {
                    settingsInitialTab = .appearance
                    isShowingSettingsSheet = true
                } label: {
                    FocusAppIconBadge(
                        variant: appearanceStore?.themeColor == .saffron ? .obsidian : .saffron,
                        size: 46
                    )
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .strokeBorder(palette.cardBorder, lineWidth: 1)
                    )
                    .shadow(color: Color.black.opacity(palette.isDark ? 0.35 : 0.08), radius: 6, x: 0, y: 3)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open Focus settings and appearance")
            }
        }
        .padding(.top, 2)
    }

    // MARK: - Horizontal Date Strip

    private var weekStripSection: some View {
        FocusWeekCalendarStrip(
            selectedDate: $viewModel.selectedDate,
            referenceToday: viewModel.snapshot.generatedAt,
            dayMetrics: Array(viewModel.monthMetricsByDayKey.values),
            plannedDayKeys: viewModel.plannedDayKeysForCalendar,
            palette: palette
        )
    }

    // MARK: - Hero Banner / Live Home Watch Dial

    @ViewBuilder
    private var heroSection: some View {
        if let active = liveActiveSession {
            FocusHomeWatchCard(
                session: active,
                showSeconds: appearanceStore?.showTimerSeconds ?? true,
                shieldsApplied: sessionViewModel?.hasSessionShields ?? (blockingViewModel?.isBlockingActive ?? false),
                isPerformingAction: sessionViewModel?.isPerformingAction ?? false,
                palette: palette,
                onTakeBreak: {
                    Task {
                        await sessionViewModel?.startBreak()
                        await viewModel.load()
                    }
                },
                onResumeFocus: {
                    Task {
                        await sessionViewModel?.resumeFromBreak()
                        await viewModel.load()
                    }
                },
                onComplete: {
                    Task {
                        await sessionViewModel?.requestCompleteAction()
                        await viewModel.load()
                    }
                },
                onOpenFocus: onOpenFocusTab
            )
        } else {
            idlePomodoroBanner
        }
    }

    private var idlePomodoroBanner: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Start a Pomodoro")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(palette.primaryInk)

                Text("25m work, 5m break. Distractions won't block themselves.")
                    .font(.footnote.weight(.medium))
                    .lineSpacing(2)
                    .foregroundStyle(palette.isDark ? palette.secondaryInk : palette.primaryInk.opacity(0.78))
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 8) {
                    Button {
                        Task {
                            await sessionViewModel?.startQuickPomodoro()
                            await viewModel.load()
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "play.fill")
                                .font(.caption2.weight(.bold))
                            Text("Start")
                                .font(.subheadline.weight(.bold))
                                .lineLimit(1)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 9)
                        .background(palette.espressoSurface, in: Capsule())
                        .foregroundStyle(palette.espressoForeground)
                    }
                    .buttonStyle(.plain)
                    .disabled(sessionViewModel == nil || (sessionViewModel?.isPerformingAction ?? false))

                    Button {
                        onOpenFocusTab()
                    } label: {
                        Text("Focus Dial")
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 9)
                            .background(palette.cardSurface.opacity(palette.isDark ? 0.55 : 0.78), in: Capsule())
                            .foregroundStyle(palette.primaryInk)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 2)

                if let blockingViewModel {
                    let selectedCount = blockingViewModel.selectionSummary.totalSelectedCount
                    let willShield = blockingViewModel.isAuthorized && selectedCount > 0 && (sessionViewModel?.blockDistractions ?? false)
                    Button {
                        isShowingBlockingSetup = true
                    } label: {
                        Label(
                            willShield
                                ? "Shielding \(selectedCount) app\(selectedCount == 1 ? "" : "s") & alerts"
                                : (blockingViewModel.isAuthorized ? "Pick apps to block" : "Screen Time off: Reels stays undefeated"),
                            systemImage: willShield ? "shield.checkered" : "shield.slash"
                        )
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(willShield ? palette.breakMint : .orange)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 2)
                }
            }

            Spacer(minLength: 4)

            FocusPomodoroHeroIllustration(palette: palette)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 17)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(palette.peachBannerSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(
                    palette.isDark ? palette.routineCheckOrange.opacity(0.24) : Color.clear,
                    lineWidth: 1
                )
        )
    }

    // MARK: - Daily Routine & Plan a Day Flow

    private var dailyRoutineSection: some View {
        let items = Array(buildRoutineEntries().prefix(8))
        let backlogCount = isViewingToday ? viewModel.backlogTaskCount : 0

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 8) {
                Text(routineSectionTitle)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                if backlogCount > 0 {
                    FocusStatusPill(
                        text: "\(backlogCount) Backlog",
                        systemImage: "clock.arrow.circlepath",
                        foreground: .orange,
                        background: Color.orange.opacity(0.16)
                    )
                }

                Spacer(minLength: 6)

                if viewModel.isFutureDay(viewModel.selectedDate) {
                    Button {
                        isShowingQuickTaskSheet = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "plus")
                                .font(.caption2.weight(.bold))
                            Text("Task")
                                .font(.caption.weight(.bold))
                        }
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(palette.espressoSurface, in: Capsule())
                        .foregroundStyle(palette.espressoForeground)
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    isShowingDayPlan = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "checklist")
                            .font(.caption2.weight(.bold))
                        Text("Plan Day")
                            .font(.caption.weight(.bold))
                    }
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(palette.elevatedSurface, in: Capsule())
                    .foregroundStyle(palette.primaryInk)
                }
                .buttonStyle(.plain)

                if isViewingToday {
                    Button("Boards") {
                        onOpenWorkspaceTab()
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.espressoSurface)
                }
            }

            if items.isEmpty {
                emptyRoutineCard
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, entry in
                        routineTimelineRow(
                            entry: entry,
                            index: index,
                            isFirst: index == 0,
                            isLast: index == items.count - 1
                        )
                    }
                }
            }
        }
    }

    private func routineTimelineRow(
        entry: RoutineTimelineEntry,
        index: Int,
        isFirst: Bool,
        isLast: Bool
    ) -> some View {
        let tileColors = palette.pastelPair(index: index)

        return HStack(alignment: .center, spacing: 12) {
            ZStack {
                VStack(spacing: 0) {
                    dashedConnectorSegment
                        .opacity(isFirst ? 0 : 1)
                    dashedConnectorSegment
                        .opacity(isLast ? 0 : 1)
                }

                Button {
                    if let task = entry.linkedTask {
                        Task {
                            await viewModel.toggleTaskCompleted(task)
                            await viewModel.refreshDayPlan()
                        }
                    } else {
                        isShowingDayPlan = true
                    }
                } label: {
                    ZStack {
                        Circle()
                            .fill(entry.isCompleted ? palette.routineCheckOrange : palette.canvasBackground)
                            .frame(width: 24, height: 24)
                            .overlay(
                                Circle()
                                    .strokeBorder(
                                        entry.isCompleted ? palette.routineCheckOrange : palette.timelineDash,
                                        lineWidth: 1.5
                                    )
                            )

                        if entry.isCompleted {
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.white)
                        } else if entry.isSchedule {
                            Circle()
                                .fill(palette.routineCheckOrange.opacity(0.65))
                                .frame(width: 8, height: 8)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(entry.isCompleted ? "Mark \(entry.title) pending" : "Complete \(entry.title)")
            }
            .frame(width: 26)
            .frame(maxHeight: .infinity)

            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(tileColors.background)
                    .frame(width: 44, height: 44)
                    .overlay(
                        Image(systemName: entry.symbolName)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(tileColors.foreground)
                    )

                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(entry.isCompleted ? palette.secondaryInk : palette.primaryInk)
                        .strikethrough(entry.isCompleted, color: palette.secondaryInk)
                        .lineLimit(1)

                    Text(entry.subtitle)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)

                    if entry.backlogBadge != nil || entry.reminderBadge != nil {
                        HStack(spacing: 6) {
                            if let backlogBadge = entry.backlogBadge {
                                FocusStatusPill(
                                    text: backlogBadge,
                                    systemImage: "clock.arrow.circlepath",
                                    foreground: .orange,
                                    background: Color.orange.opacity(0.15)
                                )
                            }
                            if let reminderBadge = entry.reminderBadge {
                                FocusStatusPill(
                                    text: reminderBadge,
                                    systemImage: "bell.fill",
                                    foreground: palette.dialAccent,
                                    background: palette.dialAccent.opacity(0.14)
                                )
                            }
                        }
                        .padding(.top, 1)
                    }
                }

                Spacer(minLength: 6)

                VStack(spacing: 3) {
                    Image(systemName: entry.reminderBadge == nil ? "clock.fill" : "bell.badge.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(entry.reminderBadge == nil ? palette.secondaryInk : palette.dialAccent)

                    Text(entry.durationOrTimeLabel)
                        .font(.caption2.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)
                }
                .frame(minWidth: 48)
            }
            .focusWarmCard(palette: palette, cornerRadius: 18, padding: 13)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
            .onTapGesture {
                isShowingDayPlan = true
            }
            .contextMenu {
                if let task = entry.linkedTask {
                    Button(task.isCompleted ? "Mark Pending" : "Mark Completed", systemImage: "checkmark.circle") {
                        Task {
                            await viewModel.toggleTaskCompleted(task)
                            await viewModel.refreshDayPlan()
                        }
                    }
                    Button("Set Time / Reschedule", systemImage: "bell.badge") {
                        schedulingTask = task
                    }
                    if entry.backlogBadge != nil {
                        Button("Clear Backlog to Today", systemImage: "calendar.badge.checkmark") {
                            Task { await viewModel.moveBacklogTaskToToday(task) }
                        }
                    }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var dashedConnectorSegment: some View {
        Rectangle()
            .fill(Color.clear)
            .frame(width: 2)
            .overlay(
                GeometryReader { proxy in
                    Path { path in
                        path.move(to: CGPoint(x: proxy.size.width / 2, y: 0))
                        path.addLine(to: CGPoint(x: proxy.size.width / 2, y: proxy.size.height))
                    }
                    .stroke(
                        palette.timelineDash,
                        style: StrokeStyle(lineWidth: 1.5, dash: [4, 4])
                    )
                }
            )
    }

    private var emptyRoutineCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(viewModel.isFutureDay(viewModel.selectedDate)
                 ? "Wide open schedule."
                 : "Suspiciously quiet.")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(palette.primaryInk)

            Text(viewModel.isFutureDay(viewModel.selectedDate)
                 ? "Nothing booked yet. Bold move assuming future-you will suddenly feel motivated."
                 : "Either you cleared everything or you are pretending this tab doesn't exist.")
                .font(.caption)
                .lineSpacing(2)
                .foregroundStyle(palette.secondaryInk)

            Button {
                isShowingQuickTaskSheet = true
            } label: {
                Label(
                    viewModel.isFutureDay(viewModel.selectedDate) ? "Schedule Something" : "Add First Task",
                    systemImage: "plus"
                )
                .font(.caption.weight(.bold))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(palette.espressoSurface, in: Capsule())
                .foregroundStyle(palette.espressoForeground)
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusWarmCard(palette: palette, cornerRadius: 20, padding: 16)
    }

    // MARK: - Selected Historical Day Card

    private var selectedDayOverviewCard: some View {
        let metric = viewModel.dayMetric(for: viewModel.selectedDate)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Day Summary")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(palette.primaryInk)
                    Text(metric?.metDailyGoal == true ? "Daily goal hit. Respect." : "Recorded focus and breaks.")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                }
                Spacer()
                if metric?.metDailyGoal == true {
                    Label("Goal Met", systemImage: "checkmark.seal.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.routineCheckOrange)
                }
            }

            HStack(spacing: 10) {
                statPill(
                    title: "Focused",
                    value: StudySessionStateMachine.formatDuration(metric?.focusedSeconds ?? 0),
                    tint: palette.routineCheckOrange
                )
                statPill(
                    title: "Break",
                    value: StudySessionStateMachine.formatDuration(metric?.breakSeconds ?? 0),
                    tint: palette.breakMint
                )
                statPill(
                    title: "Sessions",
                    value: "\(metric?.completedSessionCount ?? 0)",
                    tint: palette.primaryInk
                )
            }
        }
        .focusWarmCard(palette: palette, cornerRadius: 22, padding: 16)
    }

    // MARK: - Today Progress & Streaks

    private var todayProgressAndStreakCard: some View {
        TimelineView(.periodic(from: .now, by: 30)) { timeline in
            let focused = viewModel.todayFocusedSeconds(at: timeline.date)
            let breakTime = viewModel.todayBreakSeconds(at: timeline.date)
            let fraction = viewModel.todayGoalFraction(at: timeline.date)
            let goalSeconds = viewModel.settings.dailyFocusGoalSeconds

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Today's Focus")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(palette.primaryInk)
                        Text("\(StudySessionStateMachine.formatDuration(focused)) of \(StudySessionStateMachine.formatDuration(goalSeconds)) goal")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(palette.secondaryInk)
                    }

                    Spacer()

                    Button {
                        viewModel.isShowingGoalEditor = true
                    } label: {
                        Text("\(Int(fraction * 100))%")
                            .font(.title3.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(palette.routineCheckOrange)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Edit daily focus goal")
                }

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(palette.elevatedSurface)
                        Capsule()
                            .fill(palette.routineCheckOrange)
                            .frame(width: max(6, proxy.size.width * fraction))
                    }
                }
                .frame(height: 10)

                HStack(spacing: 10) {
                    statPill(
                        title: "Study Streak",
                        value: "\(viewModel.snapshot.streak.currentStudyStreakDays)d",
                        tint: palette.routineCheckOrange
                    )
                    statPill(
                        title: "Goal Streak",
                        value: "\(viewModel.snapshot.streak.currentGoalStreakDays)d",
                        tint: palette.primaryInk
                    )
                    statPill(
                        title: "Break Time",
                        value: StudySessionStateMachine.formatDuration(breakTime),
                        tint: palette.breakMint
                    )
                }
            }
            .focusWarmCard(palette: palette, cornerRadius: 22, padding: 16)
        }
    }

    // MARK: - Continue Learning Lectures

    private var continueLearningCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Continue Learning")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Button("All") {
                    onOpenLecturesTab()
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.espressoSurface)
            }

            ForEach(Array(viewModel.snapshot.continueLearningLectures.prefix(3).enumerated()), id: \.element.id) { idx, item in
                let pair = palette.pastelPair(index: idx + 1)
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(pair.background)
                        .frame(width: 42, height: 42)
                        .overlay(
                            Image(systemName: "play.rectangle.fill")
                                .foregroundStyle(pair.foreground)
                        )

                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.lecture.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.primaryInk)
                            .lineLimit(1)

                        Text("\(item.subjectName ?? item.lecture.channelName) · At \(StudySessionStateMachine.formatCountdown(item.lastPositionSeconds, showSeconds: false))")
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(1)
                    }

                    Spacer()

                    if let url = item.resumeURL {
                        Button("Resume") {
                            openURL(url)
                        }
                        .font(.caption.weight(.bold))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(palette.elevatedSurface, in: Capsule())
                        .foregroundStyle(palette.primaryInk)
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .focusWarmCard(palette: palette, cornerRadius: 22, padding: 16)
    }

    // MARK: - DSA Overview & Revisions

    private var dsaOverviewCard: some View {
        let dsa = viewModel.snapshot.dsaAnalytics

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("DSA & Revisions")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Button("Open DSA") {
                    onOpenDSATab()
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.espressoSurface)
            }

            HStack(spacing: 10) {
                statPill(
                    title: "Solved",
                    value: "\(dsa.completedProblems)/\(dsa.totalProblems)",
                    tint: palette.routineCheckOrange
                )
                statPill(
                    title: "Due Revision",
                    value: "\(dsa.dueRevisionsCount)",
                    tint: dsa.dueRevisionsCount > 0 ? .red : palette.primaryInk
                )
                statPill(
                    title: "Practice",
                    value: LectureProgressCalculator.formatDurationSummary(dsa.totalPracticeSeconds),
                    tint: palette.breakMint
                )
            }

            ForEach(viewModel.snapshot.upcomingRevisions.prefix(2)) { rev in
                HStack(spacing: 10) {
                    Circle()
                        .fill(rev.isOverdue ? Color.red : palette.routineCheckOrange)
                        .frame(width: 8, height: 8)
                    Text(rev.problem.title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(palette.primaryInk)
                        .lineLimit(1)
                    Spacer()
                    Text(rev.topicName)
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                }
            }
        }
        .focusWarmCard(palette: palette, cornerRadius: 22, padding: 16)
    }

    // MARK: - Subject Health

    private var subjectHealthCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Subjects")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Button("Workspace") {
                    onOpenWorkspaceTab()
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.espressoSurface)
            }

            ForEach(viewModel.snapshot.subjectProgress.prefix(3)) { row in
                HStack(spacing: 10) {
                    Circle()
                        .fill(row.health.isFallingBehind ? Color.orange : palette.routineCheckOrange)
                        .frame(width: 9, height: 9)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.subject.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.primaryInk)
                        Text("\(row.completedTasks)/\(row.totalTasks) tasks · \(StudySessionStateMachine.formatDuration(row.actualFocusedSeconds)) focused")
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                    }

                    Spacer()

                    Text(row.health.label)
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(palette.elevatedSurface, in: Capsule())
                        .foregroundStyle(row.health.isFallingBehind ? .orange : palette.secondaryInk)
                }
            }
        }
        .focusWarmCard(palette: palette, cornerRadius: 22, padding: 16)
    }

    // MARK: - 7-Day Weekly Focus Chart

    private var weeklyOverviewCard: some View {
        let days = viewModel.snapshot.weeklySummary.days
        let maxFocused = max(60, days.map(\.focusedSeconds).max() ?? 60)

        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Weekly Focus")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                Text(
                    viewModel.snapshot.weeklySummary.totalFocusedSeconds > 0
                        ? "\(StudySessionStateMachine.formatDuration(viewModel.snapshot.weeklySummary.totalFocusedSeconds)) across \(viewModel.snapshot.weeklySummary.completedSessionsCount) sessions"
                        : "0m this week. The bar chart awaits."
                )
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
            }

            if !days.isEmpty {
                HStack(alignment: .bottom, spacing: 10) {
                    ForEach(days) { metric in
                        let height = max(8, CGFloat(metric.focusedSeconds) / CGFloat(maxFocused) * 68)
                        VStack(spacing: 6) {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(metric.focusedSeconds > 0 ? palette.routineCheckOrange : palette.elevatedSurface)
                                .frame(height: height)
                                .frame(maxWidth: .infinity)

                            Text(shortWeekdayLabel(metric.date))
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(palette.secondaryInk)
                        }
                    }
                }
                .frame(height: 92, alignment: .bottom)
            }
        }
        .focusWarmCard(palette: palette, cornerRadius: 22, padding: 16)
    }

    // MARK: - Floating Action Button

    private var floatingAddButton: some View {
        Button {
            isShowingQuickActionMenu = true
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 23, weight: .semibold))
                .foregroundStyle(palette.espressoForeground)
                .frame(width: 56, height: 56)
                .background(palette.espressoSurface, in: Circle())
                .shadow(
                    color: Color.black.opacity(palette.isDark ? 0.45 : 0.20),
                    radius: 10,
                    x: 0,
                    y: 5
                )
        }
        .buttonStyle(.plain)
        .padding(.trailing, 20)
        .padding(.bottom, 16)
        .accessibilityLabel("Quick actions, Plan a Day, or Pomodoro")
    }

    // MARK: - Helpers

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
            Text(message)
                .font(.caption.weight(.medium))
                .foregroundStyle(palette.primaryInk)
            Spacer()
        }
        .focusWarmCard(palette: palette, cornerRadius: 16, padding: 12)
    }

    private func statPill(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2.weight(.medium))
                .foregroundStyle(palette.secondaryInk)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Text(value)
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(tint)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .background(palette.elevatedSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var routineSectionTitle: String {
        if isViewingToday {
            return "Daily routine"
        }
        if viewModel.isFutureDay(viewModel.selectedDate) {
            return "Day plan"
        }
        return "Completed"
    }

    private func buildRoutineEntries() -> [RoutineTimelineEntry] {
        var result: [RoutineTimelineEntry] = []

        let activeDaySchedules = viewModel.schedules(for: viewModel.selectedDate)
        for schedule in activeDaySchedules {
            let startLabel = String(format: "%02d:%02d", schedule.startHour, schedule.startMinute)
            result.append(
                RoutineTimelineEntry(
                    id: "schedule-\(schedule.id.uuidString)",
                    title: schedule.title,
                    subtitle: "\(schedule.mode.displayName) · Scheduled",
                    durationOrTimeLabel: startLabel,
                    symbolName: schedule.mode.symbolName,
                    isCompleted: false,
                    isSchedule: true,
                    backlogBadge: nil,
                    reminderBadge: nil,
                    linkedTask: nil
                )
            )
        }

        let planTasks = viewModel.dayPlanTasks
        for task in planTasks where !viewModel.isSkippedToday(task.id) {
            let minutesLabel = task.plannedMinutes > 0 ? "\(task.plannedMinutes) min" : "25 min"
            let startTime = viewModel.scheduledStartTime(for: task)
            let isBacklog = viewModel.isBacklogTask(task)
            let overdueDays = viewModel.backlogDaysOverdue(task)

            let timeLabel = startTime.map { Self.formatShortTime($0) } ?? minutesLabel
            let reminderText = startTime != nil && !task.isCompleted ? "Alert -20m" : nil
            let backlogText = isBacklog ? (overdueDays > 1 ? "Backlog · \(overdueDays)d" : "Backlog") : nil
            let subtitle: String = if task.isCompleted {
                "Done"
            } else if let startTime {
                "\(minutesLabel) · Starts \(Self.formatShortTime(startTime))"
            } else if task.priority == .none {
                minutesLabel
            } else {
                "\(task.priority.displayName) priority"
            }

            result.append(
                RoutineTimelineEntry(
                    id: "task-\(task.id.uuidString)",
                    title: task.title,
                    subtitle: subtitle,
                    durationOrTimeLabel: timeLabel,
                    symbolName: iconName(for: task),
                    isCompleted: task.isCompleted,
                    isSchedule: false,
                    backlogBadge: backlogText,
                    reminderBadge: reminderText,
                    linkedTask: task
                )
            )
        }

        return result
    }

    private static func formatShortTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    private func iconName(for task: StudyTaskDTO) -> String {
        switch task.priority {
        case .high: "flame.fill"
        case .medium: "book.closed.fill"
        case .low: "pencil.and.outline"
        case .none: "checkmark.circle"
        }
    }

    private func greetingText(for date: Date) -> String {
        let hour = Calendar.current.component(.hour, from: date)
        if hour < 12 {
            return "Good Morning"
        } else if hour < 17 {
            return "Good Afternoon"
        } else {
            return "Good Evening"
        }
    }

    private func formattedHeaderDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, d MMMM, yyyy"
        return formatter.string(from: date)
    }

    private func shortWeekdayLabel(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEEE"
        return formatter.string(from: date)
    }
}

private struct RoutineTimelineEntry: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let durationOrTimeLabel: String
    let symbolName: String
    let isCompleted: Bool
    let isSchedule: Bool
    let backlogBadge: String?
    let reminderBadge: String?
    let linkedTask: StudyTaskDTO?
}
