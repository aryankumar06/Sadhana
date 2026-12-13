import Foundation

/// Pure state transitions, interval accounting, JSON coding, and calendar day calculations for StudySession.
public enum StudySessionStateMachine {
    public static let presetFocusMinutes: [Int] = [25, 45, 60, 90]

    private struct EncodedIntervalsEnvelope: Codable {
        let version: Int
        let intervals: [SessionInterval]
    }

    /// Validates whether `from -> to` is permitted by the documented Focus state machine.
    public static func canTransition(from: StudySessionState, to: StudySessionState) -> Bool {
        switch (from, to) {
        case (.starting, .active),
             (.starting, .failed),
             (.starting, .interrupted):
            true
        case (.active, .onBreak),
             (.active, .completed),
             (.active, .cancelled),
             (.active, .interrupted),
             (.active, .failed):
            true
        case (.onBreak, .active),
             (.onBreak, .completed),
             (.onBreak, .cancelled),
             (.onBreak, .interrupted),
             (.onBreak, .failed):
            true
        default:
            false
        }
    }

    /// Transitions `starting -> active`, opening the first `.focus` interval.
    public static func activate(
        _ session: StudySessionDTO,
        at now: Date,
        updatedMetadata: RecordMetadata
    ) throws -> StudySessionDTO {
        guard canTransition(from: session.state, to: .active) else {
            throw StudySessionError.invalidTransition(from: session.state, to: .active)
        }
        let interval = SessionInterval(
            kind: .focus,
            startedAt: now,
            endedAt: nil,
            plannedDurationSeconds: session.plannedBlockSeconds
        )
        var updated = session
        updated.state = .active
        updated.currentIntervalStartedAt = now
        updated.currentIntervalEndsAt = now.addingTimeInterval(TimeInterval(session.plannedBlockSeconds))
        updated.intervals.append(interval)
        updated.metadata = updatedMetadata
        return updated
    }

    /// Transitions `active -> onBreak`, closing the active `.focus` interval and opening `.breakTime`.
    public static func beginBreak(
        _ session: StudySessionDTO,
        at now: Date,
        breakSecondsOverride: Int? = nil,
        updatedMetadata: RecordMetadata
    ) throws -> (session: StudySessionDTO, closedFocusSeconds: Int) {
        guard canTransition(from: session.state, to: .onBreak) else {
            throw StudySessionError.invalidTransition(from: session.state, to: .onBreak)
        }
        let breakDuration = max(60, breakSecondsOverride ?? (session.plannedBreakSeconds > 0 ? session.plannedBreakSeconds : 900))
        let (closedIntervals, closedFocus, closedBreak) = closeOpenInterval(
            in: session.intervals,
            at: now,
            capAtDate: session.currentIntervalEndsAt
        )

        let breakInterval = SessionInterval(
            kind: .breakTime,
            startedAt: now,
            endedAt: nil,
            plannedDurationSeconds: breakDuration
        )
        var updated = session
        updated.state = .onBreak
        updated.plannedBreakSeconds = breakDuration
        updated.completedCycles += 1
        updated.focusedSeconds = session.focusedSeconds + closedFocus
        updated.breakSeconds = session.breakSeconds + closedBreak
        updated.currentIntervalStartedAt = now
        updated.currentIntervalEndsAt = now.addingTimeInterval(TimeInterval(breakDuration))
        updated.intervals = closedIntervals + [breakInterval]
        updated.metadata = updatedMetadata
        return (updated, closedFocus)
    }

    /// Transitions `onBreak -> active`, closing the active `.breakTime` interval and starting the next `.focus` interval.
    public static func resumeFocus(
        _ session: StudySessionDTO,
        at now: Date,
        updatedMetadata: RecordMetadata
    ) throws -> (session: StudySessionDTO, closedBreakSeconds: Int) {
        guard canTransition(from: session.state, to: .active) else {
            throw StudySessionError.invalidTransition(from: session.state, to: .active)
        }
        let (closedIntervals, closedFocus, closedBreak) = closeOpenInterval(
            in: session.intervals,
            at: now,
            capAtDate: session.currentIntervalEndsAt
        )

        let focusInterval = SessionInterval(
            kind: .focus,
            startedAt: now,
            endedAt: nil,
            plannedDurationSeconds: session.plannedBlockSeconds
        )
        var updated = session
        updated.state = .active
        updated.focusedSeconds = session.focusedSeconds + closedFocus
        updated.breakSeconds = session.breakSeconds + closedBreak
        updated.currentIntervalStartedAt = now
        updated.currentIntervalEndsAt = now.addingTimeInterval(TimeInterval(session.plannedBlockSeconds))
        updated.intervals = closedIntervals + [focusInterval]
        updated.metadata = updatedMetadata
        return (updated, closedBreak)
    }

    /// Terminates an ongoing session (`completed`, `cancelled`, `interrupted`, or `failed`),
    /// closing any open interval without inflating elapsed time beyond `capOpenIntervalAt`.
    public static func finalize(
        _ session: StudySessionDTO,
        targetState: StudySessionState,
        at now: Date,
        capOpenIntervalAt: Date? = nil,
        failureReason: String? = nil,
        updatedMetadata: RecordMetadata
    ) throws -> (session: StudySessionDTO, closedFocusSeconds: Int, closedBreakSeconds: Int) {
        guard targetState.isTerminal else {
            throw StudySessionError.invalidTransition(from: session.state, to: targetState)
        }
        guard canTransition(from: session.state, to: targetState) else {
            throw StudySessionError.invalidTransition(from: session.state, to: targetState)
        }

        let effectiveEnd = capOpenIntervalAt.map { min(now, $0) } ?? now
        let (closedIntervals, closedFocus, closedBreak) = closeOpenInterval(
            in: session.intervals,
            at: effectiveEnd,
            capAtDate: capOpenIntervalAt
        )

        var updated = session
        updated.state = targetState
        if targetState == .completed && closedFocus > 0 {
            updated.completedCycles += 1
        }
        updated.focusedSeconds = session.focusedSeconds + closedFocus
        updated.breakSeconds = session.breakSeconds + closedBreak
        updated.endedAt = max(session.startedAt, effectiveEnd)
        updated.currentIntervalStartedAt = nil
        updated.currentIntervalEndsAt = nil
        updated.intervals = closedIntervals
        updated.failureReason = failureReason ?? session.failureReason
        updated.metadata = updatedMetadata
        return (updated, closedFocus, closedBreak)
    }

    /// Computes canonical local day string `"yyyy-MM-dd"` taking optional reset hour into account.
    public static func calendarDayKey(
        for date: Date,
        resetHour: Int = 0,
        calendar: Calendar = .current
    ) -> String {
        let clampedReset = min(23, max(0, resetHour))
        let adjustedDate = calendar.date(byAdding: .hour, value: -clampedReset, to: date) ?? date
        let components = calendar.dateComponents([.year, .month, .day], from: adjustedDate)
        let year = components.year ?? 1970
        let month = components.month ?? 1
        let day = components.day ?? 1
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    public static func encodeIntervals(_ intervals: [SessionInterval]) throws -> Data {
        let envelope = EncodedIntervalsEnvelope(version: 1, intervals: intervals)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(envelope)
    }

    public static func decodeIntervals(from data: Data) -> [SessionInterval] {
        guard !data.isEmpty else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let envelope = try? decoder.decode(EncodedIntervalsEnvelope.self, from: data) {
            return envelope.intervals
        }
        return (try? decoder.decode([SessionInterval].self, from: data)) ?? []
    }

    private static func closeOpenInterval(
        in intervals: [SessionInterval],
        at endDate: Date,
        capAtDate: Date?
    ) -> (intervals: [SessionInterval], closedFocus: Int, closedBreak: Int) {
        var closedFocus = 0
        var closedBreak = 0
        let updated = intervals.map { interval -> SessionInterval in
            guard interval.endedAt == nil else { return interval }
            let clampedEnd = capAtDate.map { min(endDate, $0) } ?? endDate
            let closed = interval.closed(at: clampedEnd)
            switch closed.kind {
            case .focus:
                closedFocus += closed.durationSeconds
            case .breakTime:
                closedBreak += closed.durationSeconds
            }
            return closed
        }
        return (updated, closedFocus, closedBreak)
    }

    public static func formatCountdown(_ totalSeconds: Int, showSeconds: Bool = true) -> String {
        let clamped = max(0, totalSeconds)
        if !showSeconds {
            let roundedMinutes = (clamped + 59) / 60
            if roundedMinutes <= 0 {
                return "0m"
            }
            let hours = roundedMinutes / 60
            let mins = roundedMinutes % 60
            if hours > 0 {
                return mins > 0 ? "\(hours)h \(mins)m" : "\(hours)h"
            }
            return "\(mins)m"
        }
        let hours = clamped / 3600
        let minutes = (clamped % 3600) / 60
        let seconds = clamped % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }

    public static func formatDuration(_ totalSeconds: Int) -> String {
        if totalSeconds < 60 {
            return "\(max(0, totalSeconds))s"
        }
        return LectureProgressCalculator.formatDurationSummary(totalSeconds)
    }
}

/// Pure evaluation helpers for recurring schedules and DeviceActivity slot bounds.
public enum FocusScheduleEvaluator {
    /// Apple limits DeviceActivityCenter to 20 concurrent activities; keep 18 for schedules and 2 headroom.
    public static let maxMonitoredSchedules = 18

    public static func formatTime(hour: Int, minute: Int) -> String {
        String(format: "%02d:%02d", hour, minute)
    }

    public static func validate(
        title: String,
        startHour: Int,
        startMinute: Int,
        endHour: Int,
        endMinute: Int,
        weekdaysMask: Int
    ) throws {
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw StudySessionError.invalidScheduleTitle
        }
        let validMask = weekdaysMask & FocusScheduleDTO.allWeekdaysMask
        guard validMask != 0 else {
            throw StudySessionError.invalidScheduleWeekdays
        }
        let startTotal = startHour * 60 + startMinute
        let endTotal = endHour * 60 + endMinute
        guard startTotal != endTotal else {
            throw StudySessionError.invalidScheduleTimeWindow
        }
    }

    /// Returns whether `schedule` is active at `date`, supporting windows that cross midnight.
    public static func isScheduleActive(
        _ schedule: FocusScheduleDTO,
        at date: Date,
        calendar: Calendar = .current
    ) -> Bool {
        guard schedule.isEnabled, !schedule.metadata.isDeleted else { return false }
        let components = calendar.dateComponents([.weekday, .hour, .minute], from: date)
        guard let weekday = components.weekday,
              let hour = components.hour,
              let minute = components.minute else {
            return false
        }

        let currentMinutes = hour * 60 + minute
        let startTotal = schedule.startHour * 60 + schedule.startMinute
        let endTotal = schedule.endHour * 60 + schedule.endMinute
        guard startTotal != endTotal else { return false }

        if startTotal < endTotal {
            // Same-day window [startTotal, endTotal)
            return isWeekday(weekday, inMask: schedule.weekdaysMask)
                && currentMinutes >= startTotal
                && currentMinutes < endTotal
        } else {
            // Overnight window: [startTotal, 24:00) on scheduled day, OR [00:00, endTotal) on day after scheduled day.
            if currentMinutes >= startTotal {
                return isWeekday(weekday, inMask: schedule.weekdaysMask)
            }
            if currentMinutes < endTotal {
                let previousWeekday = weekday == 1 ? 7 : weekday - 1
                return isWeekday(previousWeekday, inMask: schedule.weekdaysMask)
            }
            return false
        }
    }

    /// Evaluates which enabled schedules should have active shields right now.
    public static func activeScheduleIDs(
        in schedules: [FocusScheduleDTO],
        at date: Date,
        calendar: Calendar = .current
    ) -> [UUID] {
        schedules
            .filter { isScheduleActive($0, at: date, calendar: calendar) }
            .map(\.id)
    }

    public static func isWeekday(_ calendarWeekday: Int, inMask mask: Int) -> Bool {
        guard (1...7).contains(calendarWeekday) else { return false }
        let bit = 1 << (calendarWeekday - 1)
        return (mask & bit) != 0
    }
}
