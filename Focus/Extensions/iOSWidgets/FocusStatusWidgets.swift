import FocusCore
import SwiftUI
import WidgetKit

@main
struct FocusWidgetsBundle: WidgetBundle {
    var body: some Widget {
        FocusStatusWidget()
    }
}

struct FocusStatusWidget: Widget {
    static let kind = "FocusStatusWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: FocusWidgetTimelineProvider()) { entry in
            FocusWidgetEntryView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Focus Study Status")
        .description("Live session countdown, daily focused progress, and priority tasks.")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline,
        ])
    }
}

private struct FocusWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: FocusWidgetTimelineEntry

    private var effectiveState: WidgetEffectiveState {
        entry.snapshot.effectiveState(at: entry.date)
    }

    private var deepLinkURL: URL? {
        effectiveState.isOngoing ? URL(string: "focus://focus") : URL(string: "focus://today")
    }

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                smallHomeView
            case .systemMedium:
                mediumHomeView
            case .accessoryCircular:
                lockCircularView
            case .accessoryRectangular:
                lockRectangularView
            case .accessoryInline:
                lockInlineView
            default:
                smallHomeView
            }
        }
        .tint(entry.snapshot.themeColor.swiftUIColor)
        .widgetURL(deepLinkURL)
    }

    // MARK: - Home Screen (Small)

    private var smallHomeView: some View {
        let focused = entry.snapshot.todayFocusedSeconds(at: entry.date)
        let goal = entry.snapshot.dailyGoalSeconds

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                FocusAppIconBadge(variant: .obsidian, size: 22)
                Text(effectiveState.statusBadgeTitle)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(statusColor)
                Spacer(minLength: 0)
            }

            Spacer(minLength: 2)

            switch effectiveState {
            case let .ongoing(isBreak, endsAt):
                if let mode = entry.snapshot.sessionMode {
                    Text(mode.displayName)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                countdownText(endsAt: endsAt)
                    .font(.title2.weight(.bold).monospacedDigit())
                    .foregroundStyle(isBreak ? .orange : .primary)
            case let .intervalElapsed(isBreak):
                Text(isBreak ? "Break complete" : "Study block complete")
                    .font(.subheadline.weight(.semibold))
                Text("Open Focus to continue")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            case .stale:
                Text("Needs Refresh")
                    .font(.subheadline.weight(.semibold))
                Text("Open Focus to sync state")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            case .idle:
                Text(entry.snapshot.upcomingTasks.first?.title ?? "Ready to Study")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
            }

            Spacer(minLength: 2)

            VStack(alignment: .leading, spacing: 3) {
                ProgressView(value: entry.snapshot.todayGoalFraction(at: entry.date))
                Text("\(StudySessionStateMachine.formatDuration(focused)) / \(StudySessionStateMachine.formatDuration(goal))")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    // MARK: - Home Screen (Medium)

    private var mediumHomeView: some View {
        let focused = entry.snapshot.todayFocusedSeconds(at: entry.date)
        let goal = entry.snapshot.dailyGoalSeconds
        let breakSecs = entry.snapshot.baseClosedTodayBreakSeconds

        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    FocusAppIconBadge(variant: .obsidian, size: 22)
                    Text(effectiveState.statusBadgeTitle)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(statusColor)
                }

                switch effectiveState {
                case let .ongoing(isBreak, endsAt):
                    Text(entry.snapshot.sessionTitle ?? entry.snapshot.sessionMode?.displayName ?? "Focus")
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                    countdownText(endsAt: endsAt)
                        .font(.title2.weight(.bold).monospacedDigit())
                        .foregroundStyle(isBreak ? .orange : .primary)
                    if let subject = entry.snapshot.currentSubjectName {
                        Text(subject)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                case let .intervalElapsed(isBreak):
                    Text(isBreak ? "Break Ended" : "Block Ended")
                        .font(.headline)
                    Text("Open Focus to log or extend")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                case .stale:
                    Text("State Stale")
                        .font(.headline)
                    Text("Synced \(entry.snapshot.generatedAt.formatted(date: .omitted, time: .shortened))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                case .idle:
                    Text(StudySessionStateMachine.formatDuration(focused))
                        .font(.title2.weight(.bold).monospacedDigit())
                    Text("Focused today · \(entry.snapshot.currentStreakDays)d streak")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)

                VStack(alignment: .leading, spacing: 3) {
                    ProgressView(value: entry.snapshot.todayGoalFraction(at: entry.date))
                    HStack {
                        Text("Goal \(StudySessionStateMachine.formatDuration(goal))")
                        Spacer()
                        if breakSecs > 0 {
                            Text("Break \(StudySessionStateMachine.formatDuration(breakSecs))")
                        }
                    }
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text("UP NEXT")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)

                if entry.snapshot.upcomingTasks.isEmpty {
                    Text("No open priority tasks")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                } else {
                    ForEach(entry.snapshot.upcomingTasks) { task in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(task.title)
                                .font(.caption.weight(.medium))
                                .lineLimit(1)
                            if let subject = task.subjectName {
                                Text(subject)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Lock Screen Accessories

    private var lockCircularView: some View {
        Gauge(value: entry.snapshot.todayGoalFraction(at: entry.date)) {
            Text("Focus")
        } currentValueLabel: {
            FocusLogoMark(color: .primary)
                .frame(width: 18, height: 18)
        }
        .gaugeStyle(.accessoryCircular)
    }

    private var lockRectangularView: some View {
        let focused = entry.snapshot.todayFocusedSeconds(at: entry.date)
        let goal = entry.snapshot.dailyGoalSeconds

        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                FocusLogoMark(color: .primary)
                    .frame(width: 12, height: 12)
                Text(entry.snapshot.sessionMode?.displayName ?? "Focus · \(effectiveState.statusBadgeTitle)")
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
            }

            switch effectiveState {
            case let .ongoing(_, endsAt):
                countdownText(endsAt: endsAt)
                    .font(.headline.monospacedDigit())
            case .intervalElapsed:
                Text(effectiveState.statusBadgeTitle)
                    .font(.headline)
            case .stale:
                Text("Open Focus to sync")
                    .font(.caption)
            case .idle:
                if let topTask = entry.snapshot.upcomingTasks.first {
                    Text(topTask.title)
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                } else {
                    Text("Ready to study")
                        .font(.caption)
                }
            }

            Text("\(StudySessionStateMachine.formatDuration(focused)) / \(StudySessionStateMachine.formatDuration(goal))")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var lockInlineView: some View {
        let focused = entry.snapshot.todayFocusedSeconds(at: entry.date)
        let goal = entry.snapshot.dailyGoalSeconds
        return Group {
            switch effectiveState {
            case let .ongoing(_, endsAt):
                if let endsAt, endsAt > entry.date {
                    Text("Focus · ") + Text(timerInterval: entry.date...endsAt, countsDown: true)
                } else {
                    Text("Focus · \(effectiveState.statusBadgeTitle)")
                }
            case .intervalElapsed:
                Text("Focus · \(effectiveState.statusBadgeTitle)")
            case .stale:
                Text("Focus · Sync needed")
            case .idle:
                Text("Focus \(StudySessionStateMachine.formatDuration(focused))/\(StudySessionStateMachine.formatDuration(goal))")
            }
        }
    }

    // MARK: - Helpers

    @ViewBuilder
    private func countdownText(endsAt: Date?) -> some View {
        if let endsAt, endsAt > entry.date {
            Text(
                timerInterval: entry.date...endsAt,
                pauseTime: nil,
                countsDown: true,
                showsHours: true
            )
        } else {
            Text(StudySessionStateMachine.formatCountdown(entry.snapshot.remainingSeconds(at: entry.date)))
        }
    }

    private var statusColor: Color {
        switch effectiveState {
        case let .ongoing(isBreak, _):
            isBreak
                ? Color(red: 31 / 255, green: 152 / 255, blue: 109 / 255)
                : entry.snapshot.themeColor.swiftUIColor
        case .intervalElapsed, .stale:
            .orange
        case .idle:
            entry.snapshot.themeColor.swiftUIColor
        }
    }
}
