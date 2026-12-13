import FocusCore
import Foundation
import XCTest

final class LectureProgressCalculatorTests: XCTestCase {
    func testMergeRangesSortsMergesAdjacentAndClampsToDuration() throws {
        let r1 = try XCTUnwrap(WatchedRange(startSeconds: 5400, endSeconds: 10800)) // 01:30 - 03:00
        let r2 = try XCTUnwrap(WatchedRange(startSeconds: 0, endSeconds: 5400))     // 00:00 - 01:30
        let r3 = try XCTUnwrap(WatchedRange(startSeconds: 10800, endSeconds: 13500)) // 03:00 - 03:45
        let r4 = try XCTUnwrap(WatchedRange(startSeconds: 18000, endSeconds: 40000)) // beyond 10h cap

        let tenHours = 36_000
        let merged = LectureProgressCalculator.mergeRanges([r1, r2, r3, r4], maxDurationSeconds: tenHours)

        XCTAssertEqual(merged.count, 2)
        XCTAssertEqual(merged[0], WatchedRange(startSeconds: 0, endSeconds: 13500))
        XCTAssertEqual(merged[1], WatchedRange(startSeconds: 18000, endSeconds: 36000))
        XCTAssertEqual(LectureProgressCalculator.totalWatchedSeconds(from: merged), 13500 + 18000)
    }

    func testRemoveRangeSplitsOrDropsCleanly() throws {
        let full = try XCTUnwrap(WatchedRange(startSeconds: 0, endSeconds: 3600))
        let middle = try XCTUnwrap(WatchedRange(startSeconds: 900, endSeconds: 1800))
        let after = LectureProgressCalculator.removeRange(middle, from: [full])
        XCTAssertEqual(after, [
            WatchedRange(startSeconds: 0, endSeconds: 900),
            WatchedRange(startSeconds: 1800, endSeconds: 3600),
        ].compactMap { $0 })
    }

    func testCompletionFractionReturnsNilWhenDurationUnknown() {
        XCTAssertNil(
            LectureProgressCalculator.completionFraction(
                watchedSeconds: 3600,
                durationSeconds: nil,
                isMarkedComplete: false
            )
        )
        XCTAssertNil(LectureProgressCalculator.remainingSeconds(watchedSeconds: 3600, durationSeconds: nil))

        let pct = LectureProgressCalculator.completionFraction(
            watchedSeconds: 13500,
            durationSeconds: 36000,
            isMarkedComplete: false
        )
        XCTAssertEqual(pct ?? -1, 0.375, accuracy: 0.0001)
        XCTAssertEqual(
            LectureProgressCalculator.remainingSeconds(watchedSeconds: 13500, durationSeconds: 36000),
            22500
        )
    }

    func testRangeEncodingRoundTripsAndHandlesEmptyData() throws {
        XCTAssertEqual(LectureProgressCalculator.decodeRanges(from: Data()), [])
        let ranges = [
            try XCTUnwrap(WatchedRange(startSeconds: 0, endSeconds: 5400)),
            try XCTUnwrap(WatchedRange(startSeconds: 5400, endSeconds: 10800)),
        ]
        let merged = LectureProgressCalculator.mergeRanges(ranges, maxDurationSeconds: nil)
        let data = try LectureProgressCalculator.encodeRanges(merged)
        XCTAssertEqual(LectureProgressCalculator.decodeRanges(from: data), merged)
    }

    func testTimestampParsingAndFormatting() {
        XCTAssertEqual(LectureProgressCalculator.parseTimestamp("01:24:30"), 5070)
        XCTAssertEqual(LectureProgressCalculator.parseTimestamp("03:45"), 225)
        XCTAssertEqual(LectureProgressCalculator.parseTimestamp("90"), 90)
        XCTAssertNil(LectureProgressCalculator.parseTimestamp("01:65"))
        XCTAssertNil(LectureProgressCalculator.parseTimestamp("-5"))
        XCTAssertNil(LectureProgressCalculator.parseTimestamp("abc"))

        XCTAssertEqual(LectureProgressCalculator.formatTimestamp(5070), "01:24:30")
        XCTAssertEqual(LectureProgressCalculator.formatTimestamp(225), "03:45")
        XCTAssertEqual(LectureProgressCalculator.formatDurationSummary(12300), "3h 25m")
        XCTAssertEqual(LectureProgressCalculator.formatDurationSummary(36000), "10h")
        XCTAssertEqual(LectureProgressCalculator.formatDurationSummary(2700), "45m")
    }
}
