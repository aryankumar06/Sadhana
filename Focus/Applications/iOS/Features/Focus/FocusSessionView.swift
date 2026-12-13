import FocusCore
import SwiftUI

struct FocusSessionView: View {
    @Bindable var viewModel: FocusSessionViewModel
    let blockingViewModel: FocusPoCViewModel
    let appearanceStore: AppAppearanceStore?
    let cloudSyncViewModel: CloudSyncStatusViewModel?
    let watchStatusViewModel: WatchStatusViewModel?
    let loadDiagnostics: (() async -> SettingsView.LocalDiagnosticsSummary)?
    let onClearLocalData: (() async -> String?)?

    @Environment(\.colorScheme) private var colorScheme
    @State private var showAllHistory = false

    init(
        viewModel: FocusSessionViewModel,
        blockingViewModel: FocusPoCViewModel,
        appearanceStore: AppAppearanceStore? = nil,
        cloudSyncViewModel: CloudSyncStatusViewModel? = nil,
        watchStatusViewModel: WatchStatusViewModel? = nil,
        loadDiagnostics: (() async -> SettingsView.LocalDiagnosticsSummary)? = nil,
        onClearLocalData: (() async -> String?)? = nil
    ) {
        self.viewModel = viewModel
        self.blockingViewModel = blockingViewModel
        self.appearanceStore = appearanceStore
        self.cloudSyncViewModel = cloudSyncViewModel
        self.watchStatusViewModel = watchStatusViewModel
        self.loadDiagnostics = loadDiagnostics
        self.onClearLocalData = onClearLocalData
    }

    private var palette: FocusThemePalette {
        FocusThemePalette(
            colorScheme: colorScheme,
            accentColor: appearanceStore?.accentColor ?? .orange
        )
    }

    private let durationPresets = [15, 25, 45, 60, 90]
    private let breakPresets = [5, 10, 15, 20]

    var body: some View {
        ZStack {
            palette.canvasBackground
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 22) {
                    topPillBar

                    if let error = viewModel.errorMessage {
                        statusBanner(message: error, tint: .red, icon: "exclamationmark.triangle.fill")
                    }

                    if let warning = viewModel.warningMessage {
                        statusBanner(message: warning, tint: .orange, icon: "exclamationmark.circle.fill")
                    }

                    if let active = viewModel.activeSession {
                        activeDialHero(active)
                    } else {
                        idleDialHero
                    }

                    dailyProgressCard

                    if viewModel.activeSession == nil {
                        composerOptionsSection
                    }

                    schedulesSection
                    historySection
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
            .refreshable {
                await viewModel.load()
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            await viewModel.onSceneBecameActive()
        }
        .sheet(isPresented: $viewModel.isShowingSettingsSheet) {
            FocusSettingsSheet(
                settings: viewModel.settings,
                initialTab: .focus,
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
        .sheet(isPresented: $viewModel.isShowingAddScheduleSheet) {
            AddScheduleSheet(
                existingSchedule: nil,
                subjects: viewModel.subjects
            ) { created in
                Task { await viewModel.createSchedule(created) }
            }
        }
        .sheet(item: $viewModel.editingSchedule) { schedule in
            AddScheduleSheet(
                existingSchedule: schedule,
                subjects: viewModel.subjects
            ) { edited in
                Task {
                    await viewModel.updateSchedule(
                        UpdateFocusScheduleInput(
                            id: schedule.id,
                            title: edited.title,
                            mode: edited.mode,
                            startHour: edited.startHour,
                            startMinute: edited.startMinute,
                            endHour: edited.endHour,
                            endMinute: edited.endMinute,
                            weekdaysMask: edited.weekdaysMask,
                            isEnabled: edited.isEnabled,
                            subjectID: edited.subjectID
                        )
                    )
                }
            }
        }
        .confirmationDialog(
            "Log DSA Practice Outcome",
            isPresented: $viewModel.isShowingDSACompletionDialog,
            titleVisibility: .visible
        ) {
            Button("Mark Solved (+Time & Attempt)") {
                Task { await viewModel.completeSession(dsaOutcome: .solved, incrementDSAAttempt: true) }
            }
            Button("Needs Revision (+Time & Attempt)") {
                Task { await viewModel.completeSession(dsaOutcome: .needsRevision, incrementDSAAttempt: true) }
            }
            Button("Keep Current Status (+Time Only)") {
                Task { await viewModel.completeSession(dsaOutcome: nil, incrementDSAAttempt: false) }
            }
            Button("Continue Studying", role: .cancel) {}
        } message: {
            Text("Focused duration is recorded separately from break time.")
        }
        .confirmationDialog(
            "Cancel Strict Focus Session?",
            isPresented: $viewModel.isShowingStrictCancelConfirmation,
            titleVisibility: .visible
        ) {
            Button("Cancel Session", role: .destructive) {
                Task { await viewModel.cancelSession() }
            }
            Button("Keep Focusing", role: .cancel) {}
        } message: {
            Text("Strict mode is enabled. Cancelling will end the session and record it as cancelled.")
        }
    }

    // MARK: - Image 4 Top Pill Controls

    private var topPillBar: some View {
        HStack {
            NavigationLink {
                FocusPoCView(viewModel: blockingViewModel)
                    .navigationTitle("Blocking")
            } label: {
                Label(
                    viewModel.authorizationState.isAuthorized ? "Apps Shielded" : "Blocking",
                    systemImage: viewModel.authorizationState.isAuthorized ? "shield.checkered" : "shield"
                )
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(palette.cardSurface, in: Capsule())
                .overlay(Capsule().strokeBorder(palette.cardBorder, lineWidth: 0.7))
                .foregroundStyle(palette.primaryInk)
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                viewModel.isShowingSettingsSheet = true
            } label: {
                Label(
                    viewModel.selectedMode.displayName,
                    systemImage: viewModel.selectedMode.symbolName
                )
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(palette.cardSurface, in: Capsule())
                .overlay(Capsule().strokeBorder(palette.cardBorder, lineWidth: 0.7))
                .foregroundStyle(palette.primaryInk)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Focus mode and settings")
        }
    }

    // MARK: - Editorial Serif Dial Hero (Idle & Active — Image 4 Fidelity)

    private var idleDialHero: some View {
        VStack(spacing: 20) {
            Text("Focus")
                .font(.system(size: 34, weight: .regular, design: .serif))
                .foregroundStyle(palette.primaryInk)
                .padding(.top, 4)

            FocusWatchDialView(
                mode: viewModel.selectedMode,
                sessionState: nil,
                remainingSeconds: viewModel.selectedDurationMinutes * 60,
                totalPlannedSeconds: max(60, viewModel.selectedDurationMinutes * 60),
                idleMinutes: viewModel.selectedDurationMinutes,
                completedCycles: 0,
                targetCycles: viewModel.selectedTargetCycles,
                showSeconds: appearanceStore?.showTimerSeconds ?? true,
                palette: palette,
                size: 236,
                onSelectMinutes: { stepped in
                    viewModel.selectedDurationMinutes = stepped
                }
            )

            Button {
                Task { await viewModel.startSession() }
            } label: {
                HStack(spacing: 8) {
                    Text("Start")
                        .font(.subheadline.weight(.semibold))
                    Image(systemName: "play.fill")
                        .font(.caption.weight(.bold))
                }
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 34)
                .padding(.vertical, 13)
                .background(palette.elevatedSurface, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(palette.cardBorder, lineWidth: 0.9)
                )
                .foregroundStyle(palette.primaryInk)
            }
            .buttonStyle(.plain)
            .disabled(viewModel.isPerformingAction)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }

    private func activeDialHero(_ session: StudySessionDTO) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            let date = timeline.date
            let remaining = session.remainingIntervalSeconds(at: date)
            let liveFocus = session.liveFocusedSeconds(at: date)
            let liveBreak = session.liveBreakSeconds(at: date)
            let isBreak = session.state == .onBreak
            let plannedSegmentSeconds = isBreak
                ? max(60, session.plannedBreakSeconds)
                : max(60, session.plannedBlockSeconds)

            VStack(spacing: 18) {
                VStack(spacing: 6) {
                    if isBreak {
                        FocusStatusPill(
                            text: "Break · \(max(1, session.plannedBreakSeconds / 60))m",
                            systemImage: "cup.and.saucer.fill",
                            foreground: palette.breakMint,
                            background: palette.breakMint.opacity(0.16)
                        )
                    } else {
                        FocusStatusPill(
                            text: session.mode.displayName,
                            systemImage: session.mode.symbolName,
                            foreground: palette.dialAccent,
                            background: palette.dialAccent.opacity(0.14)
                        )
                    }

                    Text(
                        isBreak
                            ? "Mindful Break"
                            : (session.title.isEmpty ? session.mode.displayName : session.title)
                    )
                    .font(.system(size: 30, weight: .regular, design: .serif))
                    .foregroundStyle(palette.primaryInk)
                    .multilineTextAlignment(.center)

                    if let linked = viewModel.resolvedLinkLabel(for: session) {
                        Text(linked)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(palette.secondaryInk)
                    } else {
                        Text(
                            isBreak
                                ? breakShieldDescription(for: session)
                                : "Stay focused · Cycle \(min(session.targetCycles, session.completedCycles + 1)) of \(max(1, session.targetCycles))"
                        )
                        .font(.caption.weight(.medium))
                        .foregroundStyle(palette.secondaryInk)
                        .multilineTextAlignment(.center)
                    }
                }

                FocusWatchDialView(
                    mode: session.mode,
                    sessionState: session.state,
                    remainingSeconds: remaining,
                    totalPlannedSeconds: plannedSegmentSeconds,
                    idleMinutes: max(5, plannedSegmentSeconds / 60),
                    completedCycles: session.completedCycles,
                    targetCycles: session.targetCycles,
                    showSeconds: appearanceStore?.showTimerSeconds ?? true,
                    palette: palette,
                    size: 232
                )

                HStack(spacing: 10) {
                    miniStat(
                        label: "Focused",
                        value: StudySessionStateMachine.formatCountdown(liveFocus, showSeconds: appearanceStore?.showTimerSeconds ?? true),
                        tint: palette.dialAccent
                    )
                    miniStat(
                        label: "Break",
                        value: StudySessionStateMachine.formatCountdown(liveBreak, showSeconds: appearanceStore?.showTimerSeconds ?? true),
                        tint: palette.breakMint
                    )
                }

                HStack(spacing: 10) {
                    if session.state == .active {
                        Button {
                            Task { await viewModel.startBreak() }
                        } label: {
                            Label("Break", systemImage: "pause.fill")
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(palette.elevatedSurface, in: Capsule())
                                .foregroundStyle(palette.primaryInk)
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.isPerformingAction)
                    } else if session.state == .onBreak {
                        Button {
                            Task { await viewModel.resumeFromBreak() }
                        } label: {
                            Label("Resume", systemImage: "play.fill")
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(palette.editorialBlackSurface, in: Capsule())
                                .foregroundStyle(palette.editorialBlackForeground)
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.isPerformingAction)
                    }

                    Button {
                        Task { await viewModel.requestCompleteAction() }
                    } label: {
                        Label("Complete", systemImage: "checkmark")
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(palette.editorialBlackSurface, in: Capsule())
                            .foregroundStyle(palette.editorialBlackForeground)
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.isPerformingAction)

                    Button {
                        if viewModel.settings.strictMode {
                            viewModel.isShowingStrictCancelConfirmation = true
                        } else {
                            Task { await viewModel.cancelSession() }
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.subheadline.weight(.bold))
                            .frame(width: 44, height: 44)
                            .background(Color.red.opacity(0.12), in: Circle())
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.isPerformingAction)
                    .accessibilityLabel("Cancel session")
                }
            }
            .focusWarmCard(palette: palette, cornerRadius: 26, padding: 18)
        }
    }

    // MARK: - Daily Goal Progress

    private var dailyProgressCard: some View {
        TimelineView(.periodic(from: .now, by: 30)) { timeline in
            let date = timeline.date
            let focused = viewModel.todayFocusedSeconds(at: date)
            let breakSecs = viewModel.todayBreakSeconds(at: date)
            let goalSecs = viewModel.settings.dailyFocusGoalSeconds
            let fraction = viewModel.todayGoalFraction(at: date)

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Today's Focus")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(palette.primaryInk)
                        Text("\(StudySessionStateMachine.formatDuration(focused)) of \(StudySessionStateMachine.formatDuration(goalSecs))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(palette.secondaryInk)
                    }
                    Spacer()
                    Text("\(Int(fraction * 100))%")
                        .font(.headline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(palette.dialAccent)
                }

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(palette.elevatedSurface)
                        Capsule()
                            .fill(palette.dialAccent)
                            .frame(width: max(6, proxy.size.width * fraction))
                    }
                }
                .frame(height: 8)

                HStack {
                    Text("Break: \(StudySessionStateMachine.formatDuration(breakSecs))")
                    Spacer()
                    Text(viewModel.hasSessionShields ? "Shields active" : "Ready")
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(palette.secondaryInk)
            }
            .focusWarmCard(palette: palette, cornerRadius: 20, padding: 15)
        }
    }

    // MARK: - Mode Cards & Configuration

    private var composerOptionsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Choose Mode")
                .font(.headline.weight(.bold))
                .foregroundStyle(palette.primaryInk)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(StudySessionMode.allCases.enumerated()), id: \.element.id) { index, mode in
                        let selected = viewModel.selectedMode == mode
                        let pair = palette.pastelPair(index: index)
                        Button {
                            viewModel.selectMode(mode)
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(selected ? Color.white.opacity(0.20) : pair.background)
                                    .frame(width: 34, height: 34)
                                    .overlay(
                                        Image(systemName: mode.symbolName)
                                            .font(.subheadline.weight(.bold))
                                            .foregroundStyle(selected ? palette.espressoForeground : pair.foreground)
                                    )

                                Text(mode.displayName)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(selected ? palette.espressoForeground : palette.primaryInk)
                                    .lineLimit(1)

                                Text("\(mode.defaultBlockMinutes)m · \(mode.defaultBreakMinutes)m")
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(selected ? palette.espressoForeground.opacity(0.85) : palette.secondaryInk)
                            }
                            .frame(width: 118, alignment: .leading)
                            .padding(12)
                            .background(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .fill(selected ? palette.espressoSurface : palette.cardSurface)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .strokeBorder(selected ? Color.clear : palette.cardBorder, lineWidth: 0.8)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 14) {
                TextField("Session label (optional)", text: $viewModel.customTitle)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(palette.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 6) {
                    Text("Focus Block")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.secondaryInk)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(durationPresets, id: \.self) { mins in
                                chipButton(title: "\(mins)m", isSelected: viewModel.selectedDurationMinutes == mins) {
                                    viewModel.selectedDurationMinutes = mins
                                }
                            }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Break & Cycles")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.secondaryInk)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(breakPresets, id: \.self) { mins in
                                chipButton(title: "\(mins)m", isSelected: viewModel.selectedBreakMinutes == mins) {
                                    viewModel.selectedBreakMinutes = mins
                                }
                            }
                        }
                    }
                    Stepper("Cycles: \(viewModel.selectedTargetCycles)", value: $viewModel.selectedTargetCycles, in: 1...8)
                        .font(.subheadline.weight(.medium))
                        .padding(.top, 4)
                }

                studyLinkPickers

                Divider()

                Toggle("Block Distractions", isOn: $viewModel.blockDistractions)
                    .tint(palette.dialAccent)
                    .font(.subheadline.weight(.semibold))

                if viewModel.blockDistractions {
                    Picker("Break Policy", selection: $viewModel.breakShieldPolicy) {
                        ForEach(BreakShieldPolicy.allCases) { policy in
                            Text(policy.displayName).tag(policy)
                        }
                    }
                    .pickerStyle(.segmented)
                }
            }
            .focusWarmCard(palette: palette, cornerRadius: 22, padding: 16)
        }
    }

    @ViewBuilder
    private var studyLinkPickers: some View {
        if !viewModel.subjects.isEmpty || !viewModel.lectures.isEmpty || !viewModel.dsaProblems.isEmpty || !viewModel.tasks.isEmpty {
            Divider()
            VStack(spacing: 8) {
                if !viewModel.subjects.isEmpty {
                    Picker("Subject", selection: $viewModel.selectedSubjectID) {
                        Text("None").tag(UUID?.none)
                        ForEach(viewModel.subjects) { subject in
                            Text(subject.name).tag(UUID?.some(subject.id))
                        }
                    }
                }

                if viewModel.selectedMode == .lecture && !viewModel.lectures.isEmpty {
                    Picker("Lecture", selection: $viewModel.selectedLectureID) {
                        Text("None").tag(UUID?.none)
                        ForEach(viewModel.lectures) { lecture in
                            Text(lecture.title).tag(UUID?.some(lecture.id))
                        }
                    }
                }

                if viewModel.selectedMode == .dsaPractice && !viewModel.dsaProblems.isEmpty {
                    Picker("DSA Problem", selection: $viewModel.selectedDSAProblemID) {
                        Text("None").tag(UUID?.none)
                        ForEach(viewModel.dsaProblems) { problem in
                            Text(problem.title).tag(UUID?.some(problem.id))
                        }
                    }
                }

                if !viewModel.tasks.isEmpty {
                    Picker("Task", selection: $viewModel.selectedTaskID) {
                        Text("None").tag(UUID?.none)
                        ForEach(viewModel.tasks) { task in
                            Text(task.title).tag(UUID?.some(task.id))
                        }
                    }
                }
            }
            .font(.subheadline)
        }
    }

    // MARK: - Schedules

    private var schedulesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Blocking Schedules")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Text("\(viewModel.schedules.filter(\.isEnabled).count)/\(FocusScheduleEvaluator.maxMonitoredSchedules)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(palette.secondaryInk)
                Button {
                    viewModel.isShowingAddScheduleSheet = true
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(palette.espressoSurface)
                }
                .buttonStyle(.plain)
                .disabled(viewModel.schedules.filter(\.isEnabled).count >= FocusScheduleEvaluator.maxMonitoredSchedules)
            }

            VStack(spacing: 10) {
                if viewModel.schedules.isEmpty {
                    Text("No schedules yet. Your willpower works alone for now.")
                        .font(.subheadline)
                        .foregroundStyle(palette.secondaryInk)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ForEach(viewModel.schedules) { schedule in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(schedule.title)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(palette.primaryInk)
                                    if viewModel.activeScheduleIDs.contains(schedule.id) {
                                        Text("Active")
                                            .font(.caption2.weight(.bold))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(palette.breakMint.opacity(0.18), in: Capsule())
                                            .foregroundStyle(palette.breakMint)
                                    }
                                }
                                Text("\(FocusScheduleEvaluator.formatTime(hour: schedule.startHour, minute: schedule.startMinute)) – \(FocusScheduleEvaluator.formatTime(hour: schedule.endHour, minute: schedule.endMinute)) · \(Self.formatWeekdays(schedule.weekdaysMask))")
                                    .font(.caption)
                                    .foregroundStyle(palette.secondaryInk)
                            }
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { schedule.isEnabled },
                                set: { _ in Task { await viewModel.toggleScheduleEnabled(schedule) } }
                            ))
                            .labelsHidden()
                            .tint(palette.dialAccent)
                        }
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            viewModel.editingSchedule = schedule
                        }
                        .contextMenu {
                            Button("Edit") {
                                viewModel.editingSchedule = schedule
                            }
                            Button("Delete", role: .destructive) {
                                Task { await viewModel.deleteSchedule(id: schedule.id) }
                            }
                        }

                        if schedule.id != viewModel.schedules.last?.id {
                            Divider()
                        }
                    }
                }
            }
            .focusWarmCard(palette: palette, cornerRadius: 20, padding: 15)
        }
    }

    // MARK: - Recent Sessions & History Analytics

    private var historySection: some View {
        let totalFocused = viewModel.recentSessions.reduce(0) { $0 + $1.focusedSeconds }
        let totalBreak = viewModel.recentSessions.reduce(0) { $0 + $1.breakSeconds }
        let completedCount = viewModel.recentSessions.filter { $0.state == .completed }.count
        let visibleSessions = showAllHistory
            ? viewModel.recentSessions
            : Array(viewModel.recentSessions.prefix(8))

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Session History")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                if viewModel.recentSessions.count > 8 {
                    Button(showAllHistory ? "Show Recent" : "Show All (\(viewModel.recentSessions.count))") {
                        showAllHistory.toggle()
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.dialAccent)
                }
            }

            if !viewModel.recentSessions.isEmpty {
                HStack(spacing: 10) {
                    miniStat(
                        label: "Focused",
                        value: StudySessionStateMachine.formatDuration(totalFocused),
                        tint: palette.dialAccent
                    )
                    miniStat(
                        label: "Break",
                        value: StudySessionStateMachine.formatDuration(totalBreak),
                        tint: palette.breakMint
                    )
                    miniStat(
                        label: "Completed",
                        value: "\(completedCount)/\(viewModel.recentSessions.count)",
                        tint: palette.primaryInk
                    )
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                if visibleSessions.isEmpty {
                    Text("Nothing finished yet. Pick a timer and prove productivity isn't a myth.")
                        .font(.subheadline)
                        .foregroundStyle(palette.secondaryInk)
                } else {
                    ForEach(visibleSessions) { session in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                Image(systemName: session.mode.symbolName)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(palette.dialAccent)
                                Text(session.title.isEmpty ? session.mode.displayName : session.title)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(palette.primaryInk)
                                    .lineLimit(1)
                                Spacer()
                                Text(session.state.displayName)
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(session.state == .completed ? palette.breakMint : palette.secondaryInk)
                            }
                            if let linked = viewModel.resolvedLinkLabel(for: session) {
                                Text(linked)
                                    .font(.caption)
                                    .foregroundStyle(palette.secondaryInk)
                            }
                            HStack(spacing: 6) {
                                Text(session.startedAt, format: .dateTime.month(.abbreviated).day().hour().minute())
                                Text("·")
                                Text("Focused: \(StudySessionStateMachine.formatDuration(session.focusedSeconds))")
                                Text("·")
                                Text("Break: \(StudySessionStateMachine.formatDuration(session.breakSeconds))")
                            }
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(palette.secondaryInk)
                        }

                        if session.id != visibleSessions.last?.id {
                            Divider()
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .focusWarmCard(palette: palette, cornerRadius: 20, padding: 15)
        }
    }

    private func breakShieldDescription(for session: StudySessionDTO) -> String {
        guard session.blockDistractions else {
            return "Session blocking off · Resume when ready"
        }
        switch session.breakShieldPolicy {
        case .keepSessionShields:
            return "Distractions remain shielded during break"
        case .liftSessionShields:
            return viewModel.activeScheduleIDs.isEmpty
                ? "Session shields paused for this break"
                : "Session shields paused · Scheduled shields remain active"
        }
    }

    // MARK: - Helpers

    private func statusBanner(message: String, tint: Color, icon: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(tint)
            Text(message)
                .font(.caption.weight(.medium))
                .foregroundStyle(palette.primaryInk)
            Spacer()
        }
        .focusWarmCard(palette: palette, cornerRadius: 16, padding: 12)
    }

    private func miniStat(label: String, value: String, tint: Color) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(palette.secondaryInk)
            Text(value)
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(palette.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func chipButton(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.bold))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 13)
                .padding(.vertical, 8)
                .background(isSelected ? palette.espressoSurface : palette.elevatedSurface, in: Capsule())
                .foregroundStyle(isSelected ? palette.espressoForeground : palette.primaryInk)
        }
        .buttonStyle(.plain)
    }

    private static func formatWeekdays(_ mask: Int) -> String {
        if mask == FocusScheduleDTO.allWeekdaysMask {
            return "Every day"
        }
        let labels = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        let selected = (0..<7).compactMap { index -> String? in
            ((mask & (1 << index)) != 0) ? labels[index] : nil
        }
        return selected.isEmpty ? "No days" : selected.joined(separator: ", ")
    }
}
