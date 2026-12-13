import FocusCore
import SwiftUI
import WidgetKit

@main
struct FocusWatchComplicationBundle: WidgetBundle {
    var body: some Widget {
        FocusWatchComplicationWidget()
    }
}

struct FocusWatchComplicationWidget: Widget {
    static let kind = "FocusWatchComplication"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: FocusWidgetTimelineProvider()) { entry in
            FocusWatchComplicationView(entry: entry)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Focus Study")
        .description("Study session timer, mode, and today's focused goal progress.")
        .supportedFamilies([
            .accessoryCorner,
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline,
        ])
    }
}

private struct FocusWatchComplicationView: View {
    @Environment(\.widgetFamily) private var family
    let entry: FocusWidgetTimelineEntry

    private var effectiveState: WidgetEffectiveState {
        entry.snapshot.effectiveState(at: entry.date)
    }

    var body: some View {
        Group {
            switch family {
            case .accessoryCorner:
                cornerView
            case .accessoryCircular:
                circularView
            case .accessoryRectangular:
                rectangularView
            case .accessoryInline:
                inlineView
            default:
                circularView
            }
        }
        .tint(entry.snapshot.themeColor.swiftUIColor)
    }

    // MARK: - Complication Families

    private var cornerView: some View {
        FocusLogoMark(color: FocusLogoVariant.obsidian.markColor)
            .frame(width: 20, height: 20)
            .widgetLabel {
                switch effectiveState {
                case let .ongoing(_, endsAt):
                    if let endsAt, endsAt > entry.date {
                        Text(timerInterval: entry.date...endsAt, countsDown: true)
                    } else {
                        Text(effectiveState.statusBadgeTitle)
                    }
                case .intervalElapsed:
                    Text(effectiveState.statusBadgeTitle)
                case .stale:
                    Text("Sync")
                case .idle:
                    Text("\(Int((entry.snapshot.todayGoalFraction(at: entry.date) * 100).rounded()))% Goal")
                }
            }
    }

    private var circularView: some View {
        Gauge(value: entry.snapshot.todayGoalFraction(at: entry.date)) {
            Text("Focus")
        } currentValueLabel: {
            if case let .ongoing(_, endsAt) = effectiveState,
               let endsAt, endsAt > entry.date {
                Text("\((Int(ceil(endsAt.timeIntervalSince(entry.date))) + 59) / 60)m")
                    .font(.caption2.monospacedDigit())
            } else {
                FocusLogoMark(color: FocusLogoVariant.obsidian.markColor)
                    .frame(width: 16, height: 16)
            }
        }
        .gaugeStyle(.accessoryCircular)
    }

    private var rectangularView: some View {
        let focused = entry.snapshot.todayFocusedSeconds(at: entry.date)
        let goal = entry.snapshot.dailyGoalSeconds

        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                FocusLogoMark(color: FocusLogoVariant.obsidian.markColor)
                    .frame(width: 11, height: 11)
                Text(entry.snapshot.sessionMode?.displayName ?? "Focus")
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text(effectiveState.statusBadgeTitle)
                    .font(.caption2)
                    .foregroundStyle(effectiveState.isOngoing ? .green : .secondary)
            }

            switch effectiveState {
            case let .ongoing(_, endsAt):
                if let endsAt, endsAt > entry.date {
                    Text(
                        timerInterval: entry.date...endsAt,
                        pauseTime: nil,
                        countsDown: true,
                        showsHours: true
                    )
                    .font(.headline.monospacedDigit())
                } else {
                    Text(effectiveState.statusBadgeTitle)
                        .font(.headline)
                }
            case .intervalElapsed:
                Text(effectiveState.statusBadgeTitle)
                    .font(.subheadline.weight(.semibold))
            case .stale:
                Text("Open Focus on Watch")
                    .font(.caption2)
            case .idle:
                Text("\(StudySessionStateMachine.formatDuration(focused)) / \(StudySessionStateMachine.formatDuration(goal))")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
            }

            ProgressView(value: entry.snapshot.todayGoalFraction(at: entry.date))
        }
    }

    private var inlineView: some View {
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
                Text("Focus · Needs Sync")
            case .idle:
                Text("Focus \(StudySessionStateMachine.formatDuration(focused))/\(StudySessionStateMachine.formatDuration(goal))")
            }
        }
    }
}
