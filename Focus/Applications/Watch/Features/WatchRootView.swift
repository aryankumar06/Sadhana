import FocusCore
import SwiftUI

struct WatchRootView: View {
    @Bindable var viewModel: WatchFocusViewModel

    private let quickDurations = [25, 45, 60, 90]

    var body: some View {
        NavigationStack {
            TabView {
                sessionTab
                todayProgressTab
            }
            .tabViewStyle(.verticalPage)
            .navigationTitle("Focus")
            .tint(viewModel.presentationState.context.themeColor.swiftUIColor)
            .task {
                await viewModel.activate()
            }
        }
    }

    // MARK: - Page 1: Session & Companion Controls

    private var sessionTab: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    statusHeader(at: timeline.date)

                    if let banner = viewModel.presentationState.statusBannerMessage, !banner.isEmpty {
                        Text(banner)
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    }

                    if viewModel.presentationState.isConfirmedOngoing {
                        confirmedSessionControls(at: timeline.date)
                    } else if viewModel.presentationState.isAwaitingPhoneConfirmation {
                        awaitingConfirmationCard
                    } else {
                        idleStartControls
                    }
                }
                .padding(.horizontal, 4)
            }
        }
    }

    private func statusHeader(at now: Date) -> some View {
        let context = viewModel.presentationState.context
        return HStack(spacing: 5) {
            if let sessionState = context.sessionState, context.isOngoing {
                Label(sessionState.displayName, systemImage: sessionState == .onBreak ? "cup.and.saucer.fill" : "timer")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(sessionState == .onBreak ? .orange : .green)
            } else {
                FocusLogoMark(color: FocusLogoVariant.obsidian.markColor)
                    .frame(width: 14, height: 14)
                Text(viewModel.reachability.isReachable ? "iPhone Ready" : "Offline Cache")
                    .font(.caption2)
                    .foregroundStyle(viewModel.reachability.isReachable ? Color.secondary : Color.orange)
            }
            Spacer()
            if context.isStale(at: now) {
                Text("Stale")
                    .font(.caption2)
                    .foregroundStyle(.orange)
            }
        }
    }

    private func confirmedSessionControls(at now: Date) -> some View {
        let context = viewModel.presentationState.context
        let remaining = context.remainingSeconds(at: now)

        return VStack(alignment: .leading, spacing: 8) {
            if let mode = context.sessionMode {
                Text(context.sessionTitle?.isEmpty == false ? (context.sessionTitle ?? mode.displayName) : mode.displayName)
                    .font(.footnote.weight(.medium))
                    .lineLimit(2)
            }

            Text(StudySessionStateMachine.formatCountdown(remaining))
                .font(.system(.title2, design: .rounded).weight(.bold).monospacedDigit())

            Text(context.shieldsActive ? "Shields active on iPhone" : "Timer active on iPhone")
                .font(.caption2)
                .foregroundStyle(.secondary)

            if context.isActiveFocus {
                Button("Take Break") {
                    Task { await viewModel.takeBreak() }
                }
                .buttonStyle(.bordered)
                .disabled(viewModel.isSendingCommand)
            } else if context.isOnBreak {
                Button("Resume Focus") {
                    Task { await viewModel.resumeFocus() }
                }
                .buttonStyle(.borderedProminent)
                .disabled(viewModel.isSendingCommand)
            }

            Button("Complete") {
                Task { await viewModel.completeSession() }
            }
            .buttonStyle(.borderedProminent)
            .tint(.green)
            .disabled(viewModel.isSendingCommand)

            Button("Cancel", role: .destructive) {
                Task { await viewModel.cancelSession() }
            }
            .buttonStyle(.bordered)
            .disabled(viewModel.isSendingCommand)
        }
    }

    private var awaitingConfirmationCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                ProgressView()
                Text(viewModel.presentationState.isQueuedOfflineCommand ? "Queued for iPhone" : "Confirming on iPhone…")
                    .font(.footnote.weight(.medium))
            }
            Text("Focus sessions activate only after iPhone acknowledgement.")
                .font(.caption2)
                .foregroundStyle(.secondary)

            Button("Refresh Sync") {
                Task { await viewModel.requestSync() }
            }
            .buttonStyle(.bordered)
            .disabled(viewModel.isSendingCommand)
        }
    }

    private var idleStartControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                viewModel.selectedMode = .pomodoro
                viewModel.selectedDurationMinutes = 25
                Task { await viewModel.startFocus() }
            } label: {
                Label("Pomodoro (25/5)", systemImage: "timer")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(viewModel.presentationState.context.themeColor.swiftUIColor)
            .disabled(viewModel.isSendingCommand)

            Picker("Mode", selection: $viewModel.selectedMode) {
                ForEach(StudySessionMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(quickDurations, id: \.self) { mins in
                        Button("\(mins)m") {
                            viewModel.selectedDurationMinutes = mins
                        }
                        .buttonStyle(.bordered)
                        .tint(viewModel.selectedDurationMinutes == mins ? .blue : .secondary)
                    }
                }
            }

            Button {
                Task { await viewModel.startFocus() }
            } label: {
                Text("Start Focus (\(viewModel.selectedDurationMinutes)m)")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(viewModel.isSendingCommand)
        }
    }

    // MARK: - Page 2: Today Study Progress

    private var todayProgressTab: some View {
        let context = viewModel.presentationState.context
        return ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("Today's Progress")
                    .font(.headline)

                ProgressView(value: context.todayGoalFraction) {
                    Text("\(StudySessionStateMachine.formatDuration(context.todayFocusedSeconds)) focused")
                        .font(.footnote.monospacedDigit())
                }
                Text("Goal: \(StudySessionStateMachine.formatDuration(context.dailyGoalSeconds))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                HStack {
                    Text("Break")
                    Spacer()
                    Text(StudySessionStateMachine.formatDuration(context.todayBreakSeconds))
                        .monospacedDigit()
                }
                .font(.caption2)
                .foregroundStyle(.secondary)

                HStack {
                    Text("Streak")
                    Spacer()
                    Text("\(context.currentStreakDays)d")
                        .monospacedDigit()
                }
                .font(.caption2)

                Button("Sync Now") {
                    Task { await viewModel.requestSync() }
                }
                .buttonStyle(.bordered)
                .disabled(viewModel.isSendingCommand)
            }
            .padding(.horizontal, 4)
        }
    }
}
