import FocusCore
import SwiftUI

struct MacFocusTimerView: View {
    @Bindable var viewModel: FocusSessionViewModel
    let appearanceStore: AppAppearanceStore

    @Environment(\.colorScheme) private var colorScheme

    private let durationPresets = [15, 25, 45, 60, 90]
    private let breakPresets = [5, 10, 15, 20]

    private var palette: FocusThemePalette {
        FocusThemePalette(colorScheme: colorScheme, accentColor: appearanceStore.accentColor)
    }

    var body: some View {
        GeometryReader { proxy in
            let isWideLayout = proxy.size.width >= 780

            ScrollView {
                if isWideLayout {
                    HStack(alignment: .top, spacing: 24) {
                        dialColumn(dialSize: 230)
                            .frame(width: min(350, proxy.size.width * 0.39))

                        composerAndHistoryColumn
                            .frame(maxWidth: .infinity)
                    }
                    .padding(24)
                    .frame(maxWidth: 1120, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .center)
                } else {
                    VStack(alignment: .leading, spacing: 20) {
                        dialColumn(dialSize: 210)
                        composerAndHistoryColumn
                    }
                    .padding(22)
                }
            }
        }
        .task {
            await viewModel.onSceneBecameActive()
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
        }
    }

    // MARK: - Dial Column

    @ViewBuilder
    private func dialColumn(dialSize: CGFloat) -> some View {
        VStack(spacing: 16) {
            if let error = viewModel.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .focusWarmCard(palette: palette, cornerRadius: 14, padding: 12)
            }

            if let active = viewModel.activeSession, active.state.isOngoing {
                activeDialCard(active, dialSize: dialSize)
            } else {
                idleDialCard(dialSize: dialSize)
            }

            todayMetricsSummary
        }
    }

    private func idleDialCard(dialSize: CGFloat) -> some View {
        VStack(spacing: 16) {
            Text(viewModel.selectedMode.displayName)
                .font(.system(size: 26, weight: .regular, design: .serif))
                .foregroundStyle(palette.primaryInk)

            FocusWatchDialView(
                mode: viewModel.selectedMode,
                sessionState: nil,
                remainingSeconds: viewModel.selectedDurationMinutes * 60,
                totalPlannedSeconds: max(60, viewModel.selectedDurationMinutes * 60),
                idleMinutes: viewModel.selectedDurationMinutes,
                completedCycles: 0,
                targetCycles: viewModel.selectedTargetCycles,
                showSeconds: appearanceStore.showTimerSeconds,
                palette: palette,
                size: dialSize,
                onSelectMinutes: { stepped in
                    viewModel.selectedDurationMinutes = stepped
                }
            )

            Button {
                Task {
                    viewModel.blockDistractions = false
                    await viewModel.startSession()
                }
            } label: {
                Label("Start Focus", systemImage: "play.fill")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(FocusMacPrimaryButtonStyle(palette: palette))
            .disabled(viewModel.isPerformingAction)

            Label("App blocking stays on iPhone. Mac syncs progress via iCloud.", systemImage: "iphone")
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)
                .multilineTextAlignment(.center)
        }
        .focusWarmCard(palette: palette, cornerRadius: 22, padding: 18)
    }

    private func activeDialCard(_ session: StudySessionDTO, dialSize: CGFloat) -> some View {
        TimelineView(.periodic(from: .now, by: appearanceStore.showTimerSeconds ? 1 : 15)) { timeline in
            let now = timeline.date
            let remaining = session.remainingIntervalSeconds(at: now)
            let isBreak = session.state == .onBreak
            let plannedSegment = isBreak ? max(60, session.plannedBreakSeconds) : max(60, session.plannedBlockSeconds)

            VStack(spacing: 16) {
                FocusStatusPill(
                    text: isBreak ? "Break · \(max(1, session.plannedBreakSeconds / 60))m" : session.mode.displayName,
                    systemImage: isBreak ? "cup.and.saucer.fill" : session.mode.symbolName,
                    foreground: isBreak ? palette.breakMint : palette.dialAccent,
                    background: (isBreak ? palette.breakMint : palette.dialAccent).opacity(0.15)
                )

                Text(isBreak ? "Mindful Break" : (session.title.isEmpty ? session.mode.displayName : session.title))
                    .font(.system(size: 24, weight: .regular, design: .serif))
                    .foregroundStyle(palette.primaryInk)
                    .multilineTextAlignment(.center)

                FocusWatchDialView(
                    mode: session.mode,
                    sessionState: session.state,
                    remainingSeconds: remaining,
                    totalPlannedSeconds: plannedSegment,
                    idleMinutes: max(5, plannedSegment / 60),
                    completedCycles: session.completedCycles,
                    targetCycles: session.targetCycles,
                    showSeconds: appearanceStore.showTimerSeconds,
                    palette: palette,
                    size: dialSize
                )

                HStack(spacing: 8) {
                    if session.state == .active && session.plannedBreakSeconds > 0 {
                        Button("Take Break") {
                            Task { await viewModel.startBreak() }
                        }
                        .buttonStyle(FocusMacSecondaryButtonStyle(palette: palette))
                    } else if session.state == .onBreak {
                        Button("Resume") {
                            Task { await viewModel.resumeFromBreak() }
                        }
                        .buttonStyle(FocusMacPrimaryButtonStyle(palette: palette))
                    }

                    Button("Complete") {
                        Task { await viewModel.requestCompleteAction() }
                    }
                    .buttonStyle(FocusMacPrimaryButtonStyle(palette: palette, overrideBackground: palette.dialAccent, overrideForeground: .white))

                    Button("Cancel", role: .destructive) {
                        if viewModel.settings.strictMode {
                            viewModel.isShowingStrictCancelConfirmation = true
                        } else {
                            Task { await viewModel.cancelSession() }
                        }
                    }
                    .buttonStyle(.bordered)
                }
                .disabled(viewModel.isPerformingAction)
            }
            .focusWarmCard(palette: palette, cornerRadius: 22, padding: 18)
        }
    }

    @ViewBuilder
    private var todayMetricsSummary: some View {
        if let active = viewModel.activeSession, active.state.isOngoing {
            TimelineView(.periodic(from: .now, by: appearanceStore.showTimerSeconds ? 1 : 15)) { timeline in
                todayMetricsSummaryBody(at: timeline.date)
            }
        } else {
            todayMetricsSummaryBody(at: Date())
        }
    }

    private func todayMetricsSummaryBody(at date: Date) -> some View {
        let focused = viewModel.todayFocusedSeconds(at: date)
        let breaks = viewModel.todayBreakSeconds(at: date)
        let fraction = viewModel.todayGoalFraction(at: date)

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Today's Recorded Study")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(Int((fraction * 100).rounded()))% of goal")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(palette.dialAccent)
            }
            ProgressView(value: fraction)
                .tint(palette.dialAccent)
            HStack {
                Label("Focused: \(LectureProgressCalculator.formatDurationSummary(focused))", systemImage: "flame.fill")
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Label("Break: \(LectureProgressCalculator.formatDurationSummary(breaks))", systemImage: "cup.and.saucer")
                    .foregroundStyle(palette.secondaryInk)
            }
            .font(.caption.monospacedDigit())
        }
        .focusWarmCard(palette: palette, cornerRadius: 16, padding: 16)
    }

    // MARK: - Composer & History Column

    private var composerAndHistoryColumn: some View {
        VStack(alignment: .leading, spacing: 18) {
            if viewModel.activeSession == nil {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Session Setup")
                        .font(.headline.weight(.bold))

                    TextField("Optional label (e.g. OS Scheduling Lecture)", text: $viewModel.customTitle)
                        .textFieldStyle(.roundedBorder)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Study Mode")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.secondaryInk)

                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 8)], spacing: 8) {
                            ForEach(StudySessionMode.allCases) { mode in
                                let selected = viewModel.selectedMode == mode
                                Button {
                                    viewModel.selectMode(mode)
                                } label: {
                                    Label(mode.displayName, systemImage: mode.symbolName)
                                        .font(.caption.weight(.semibold))
                                        .lineLimit(1)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 7)
                                        .padding(.horizontal, 8)
                                        .background(
                                            selected ? palette.espressoSurface : palette.elevatedSurface,
                                            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        )
                                        .foregroundStyle(selected ? palette.espressoForeground : palette.primaryInk)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Focus Block Duration")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.secondaryInk)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 56), spacing: 8)], alignment: .leading, spacing: 8) {
                            ForEach(durationPresets, id: \.self) { mins in
                                let selected = viewModel.selectedDurationMinutes == mins
                                Button {
                                    viewModel.selectedDurationMinutes = mins
                                } label: {
                                    Text("\(mins)m")
                                        .font(.caption.weight(.semibold).monospacedDigit())
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 6)
                                        .foregroundStyle(selected ? palette.espressoForeground : palette.primaryInk)
                                        .background(
                                            selected ? palette.espressoSurface : palette.elevatedSurface,
                                            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .strokeBorder(palette.cardBorder, lineWidth: selected ? 0 : 0.7)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        Stepper("Custom: \(viewModel.selectedDurationMinutes) min", value: $viewModel.selectedDurationMinutes, in: 5...180, step: 5)
                            .font(.caption)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Break Duration & Cycles")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.secondaryInk)
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 8) {
                                breakPresetButtons
                                Spacer()
                                Stepper("Cycles: \(viewModel.selectedTargetCycles)", value: $viewModel.selectedTargetCycles, in: 1...8)
                                    .fixedSize()
                            }
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 6) {
                                    breakPresetButtons
                                }
                                Stepper("Cycles: \(viewModel.selectedTargetCycles)", value: $viewModel.selectedTargetCycles, in: 1...8)
                            }
                        }
                    }

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 12)], alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Subject")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.secondaryInk)
                            Picker("Subject", selection: $viewModel.selectedSubjectID) {
                                Text("None").tag(Optional<UUID>.none)
                                ForEach(viewModel.subjects) { subject in
                                    Text(subject.name).tag(Optional(subject.id))
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        if viewModel.selectedMode == .lecture || !viewModel.lectures.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Lecture")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(palette.secondaryInk)
                                Picker("Lecture", selection: $viewModel.selectedLectureID) {
                                    Text("None").tag(Optional<UUID>.none)
                                    ForEach(viewModel.lectures) { lecture in
                                        Text(lecture.title).tag(Optional(lecture.id))
                                    }
                                }
                                .labelsHidden()
                                .pickerStyle(.menu)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }

                        if viewModel.selectedMode == .dsaPractice || !viewModel.dsaProblems.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("DSA Problem")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(palette.secondaryInk)
                                Picker("DSA Problem", selection: $viewModel.selectedDSAProblemID) {
                                    Text("None").tag(Optional<UUID>.none)
                                    ForEach(viewModel.dsaProblems.prefix(80)) { problem in
                                        Text(problem.title).tag(Optional(problem.id))
                                    }
                                }
                                .labelsHidden()
                                .pickerStyle(.menu)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                }
                .focusWarmCard(palette: palette, cornerRadius: 18, padding: 18)
            }

            VStack(alignment: .leading, spacing: 12) {
                Text("Recent Sessions")
                    .font(.headline.weight(.bold))

                if viewModel.recentSessions.isEmpty {
                    Text("No completed sessions yet. Start one when you're actually ready to study.")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                } else {
                    ForEach(viewModel.recentSessions.prefix(12)) { session in
                        HStack(spacing: 10) {
                            Image(systemName: session.mode.symbolName)
                                .foregroundStyle(palette.dialAccent)
                                .frame(width: 24)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(session.title.isEmpty ? session.mode.displayName : session.title)
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(1)
                                HStack(spacing: 6) {
                                    Text(session.state.displayName)
                                    Text("· Focus \(LectureProgressCalculator.formatDurationSummary(session.focusedSeconds))")
                                    if session.breakSeconds > 0 {
                                        Text("· Break \(LectureProgressCalculator.formatDurationSummary(session.breakSeconds))")
                                    }
                                }
                                .font(.caption)
                                .foregroundStyle(palette.secondaryInk)
                            }
                            Spacer()
                            Text(session.startedAt.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption2)
                                .foregroundStyle(palette.secondaryInk)
                        }
                        .padding(10)
                        .background(palette.elevatedSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }
            .focusWarmCard(palette: palette, cornerRadius: 18, padding: 18)
        }
    }

    @ViewBuilder
    private var breakPresetButtons: some View {
        ForEach(breakPresets, id: \.self) { mins in
            let selected = viewModel.selectedBreakMinutes == mins
            Button {
                viewModel.selectedBreakMinutes = mins
            } label: {
                Text("\(mins)m break")
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .foregroundStyle(selected ? .white : palette.primaryInk)
                    .background(
                        selected ? palette.breakMint : palette.elevatedSurface,
                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(palette.cardBorder, lineWidth: selected ? 0 : 0.7)
                    )
            }
            .buttonStyle(.plain)
        }
    }
}
