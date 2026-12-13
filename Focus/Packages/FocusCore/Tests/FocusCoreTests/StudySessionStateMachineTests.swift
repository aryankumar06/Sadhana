import FocusCore
import Foundation
import XCTest

final class StudySessionStateMachineTests: XCTestCase {
    func testTransitionsAndMetricSeparationAcrossFocusAndBreak() throws {
        let start = Date(timeIntervalSince1970: 1_750_000_000)
        let meta = RecordMetadata(createdAt: start, updatedAt: start)
        let starting = StudySessionDTO(
            title: "OS Lecture Block",
            mode: .lecture,
            state: .starting,
            startedAt: start,
            plannedBlockSeconds: 90 * 60,
            plannedBreakSeconds: 15 * 60,
            plannedFocusSeconds: 180 * 60,
            targetCycles: 2,
            blockDistractions: true,
            breakShieldPolicy: .liftSessionShields,
            metadata: meta
        )

        let active = try StudySessionStateMachine.activate(starting, at: start, updatedMetadata: meta)
        XCTAssertEqual(active.state, .active)
        XCTAssertEqual(active.intervals.count, 1)
        XCTAssertEqual(active.currentIntervalEndsAt, start.addingTimeInterval(5400))

        // Transition to break after 50 minutes of actual focus (while planned was 90m)
        let breakStart = start.addingTimeInterval(3000)
        let breakTransition = try StudySessionStateMachine.beginBreak(
            active,
            at: breakStart,
            updatedMetadata: meta
        )
        XCTAssertEqual(breakTransition.closedFocusSeconds, 3000)
        XCTAssertEqual(breakTransition.session.state, .onBreak)
        XCTAssertEqual(breakTransition.session.focusedSeconds, 3000)
        XCTAssertEqual(breakTransition.session.breakSeconds, 0)
        XCTAssertEqual(breakTransition.session.plannedFocusSeconds, 10800)
        XCTAssertEqual(breakTransition.session.completedCycles, 1)

        // Resume next focus block after 15 minutes break
        let resumeAt = breakStart.addingTimeInterval(900)
        let resumeTransition = try StudySessionStateMachine.resumeFocus(
            breakTransition.session,
            at: resumeAt,
            updatedMetadata: meta
        )
        XCTAssertEqual(resumeTransition.closedBreakSeconds, 900)
        XCTAssertEqual(resumeTransition.session.state, .active)
        XCTAssertEqual(resumeTransition.session.focusedSeconds, 3000)
        XCTAssertEqual(resumeTransition.session.breakSeconds, 900)

        // Complete after another 30 minutes
        let completeAt = resumeAt.addingTimeInterval(1800)
        let finished = try StudySessionStateMachine.finalize(
            resumeTransition.session,
            targetState: .completed,
            at: completeAt,
            updatedMetadata: meta
        )
        XCTAssertEqual(finished.closedFocusSeconds, 1800)
        XCTAssertEqual(finished.session.state, .completed)
        XCTAssertEqual(finished.session.focusedSeconds, 4800)
        XCTAssertEqual(finished.session.breakSeconds, 900)
        XCTAssertEqual(finished.session.plannedFocusSeconds, 10800)
        XCTAssertEqual(finished.session.completedCycles, 2)
    }

    func testInvalidTerminalTransitionThrows() throws {
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let completed = StudySessionDTO(
            mode: .custom,
            state: .completed,
            startedAt: now,
            endedAt: now.addingTimeInterval(600),
            plannedBlockSeconds: 1500,
            plannedBreakSeconds: 300,
            plannedFocusSeconds: 1500,
            metadata: RecordMetadata(createdAt: now, updatedAt: now)
        )

        XCTAssertThrowsError(
            try StudySessionStateMachine.beginBreak(
                completed,
                at: now.addingTimeInterval(700),
                updatedMetadata: completed.metadata
            )
        ) { error in
            XCTAssertEqual(error as? StudySessionError, .invalidTransition(from: .completed, to: .onBreak))
        }
    }

    func testIntervalJSONRoundTripAndCalendarDayKey() throws {
        let start = Date(timeIntervalSince1970: 1_750_000_000)
        let intervals = [
            SessionInterval(kind: .focus, startedAt: start, endedAt: start.addingTimeInterval(1500), plannedDurationSeconds: 1500),
            SessionInterval(kind: .breakTime, startedAt: start.addingTimeInterval(1500), endedAt: start.addingTimeInterval(1800), plannedDurationSeconds: 300),
        ]
        let encoded = try StudySessionStateMachine.encodeIntervals(intervals)
        let decoded = StudySessionStateMachine.decodeIntervals(from: encoded)
        XCTAssertEqual(decoded, intervals)

        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let components = DateComponents(calendar: utcCal, timeZone: utcCal.timeZone, year: 2026, month: 5, day: 10, hour: 2, minute: 30)
        let twoThirtyAM = try XCTUnwrap(components.date)
        XCTAssertEqual(
            StudySessionStateMachine.calendarDayKey(for: twoThirtyAM, resetHour: 4, calendar: utcCal),
            "2026-05-09"
        )
        XCTAssertEqual(
            StudySessionStateMachine.calendarDayKey(for: twoThirtyAM, resetHour: 0, calendar: utcCal),
            "2026-05-10"
        )
    }

    func testOvernightScheduleEvaluationCrossingMidnight() throws {
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        // Schedule active Monday (weekday 2 -> mask bit 1 = 0b0000010) from 22:00 to 02:00
        let mondayMask = 1 << (2 - 1)
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let schedule = FocusScheduleDTO(
            title: "Late Study",
            mode: .deepStudy,
            startHour: 22,
            startMinute: 0,
            endHour: 2,
            endMinute: 0,
            weekdaysMask: mondayMask,
            isEnabled: true,
            metadata: RecordMetadata(createdAt: now, updatedAt: now)
        )

        // Monday 2026-05-11 23:15 UTC
        let mondayNight = try XCTUnwrap(DateComponents(calendar: utcCal, year: 2026, month: 5, day: 11, hour: 23, minute: 15).date)
        // Tuesday 2026-05-12 01:30 UTC (still part of Monday's overnight window)
        let tuesdayEarly = try XCTUnwrap(DateComponents(calendar: utcCal, year: 2026, month: 5, day: 12, hour: 1, minute: 30).date)
        // Tuesday 2026-05-12 02:00 UTC (end boundary excluded)
        let tuesdayEnded = try XCTUnwrap(DateComponents(calendar: utcCal, year: 2026, month: 5, day: 12, hour: 2, minute: 0).date)

        XCTAssertTrue(FocusScheduleEvaluator.isScheduleActive(schedule, at: mondayNight, calendar: utcCal))
        XCTAssertTrue(FocusScheduleEvaluator.isScheduleActive(schedule, at: tuesdayEarly, calendar: utcCal))
        XCTAssertFalse(FocusScheduleEvaluator.isScheduleActive(schedule, at: tuesdayEnded, calendar: utcCal))
    }
}
