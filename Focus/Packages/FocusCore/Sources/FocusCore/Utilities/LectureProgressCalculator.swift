import Foundation

/// Pure watched-range interval arithmetic, serialization, and timestamp formatting for lectures.
public enum LectureProgressCalculator {
    private struct EncodedRangesEnvelope: Codable {
        let version: Int
        let ranges: [EncodedRange]
    }

    private struct EncodedRange: Codable {
        let startSeconds: Int
        let endSeconds: Int
    }

    public static func mergeRanges(
        _ ranges: [WatchedRange],
        maxDurationSeconds: Int?
    ) -> [WatchedRange] {
        let maxCap = maxDurationSeconds.flatMap { $0 > 0 ? $0 : nil }
        let normalized: [WatchedRange] = ranges.compactMap { range in
            let start = max(0, range.startSeconds)
            let end = maxCap.map { min($0, range.endSeconds) } ?? range.endSeconds
            return WatchedRange(startSeconds: start, endSeconds: end)
        }
        .sorted { lhs, rhs in
            lhs.startSeconds != rhs.startSeconds
                ? lhs.startSeconds < rhs.startSeconds
                : lhs.endSeconds < rhs.endSeconds
        }

        var merged: [WatchedRange] = []
        for range in normalized {
            guard let last = merged.last else {
                merged.append(range)
                continue
            }
            if range.startSeconds <= last.endSeconds {
                let combinedEnd = max(last.endSeconds, range.endSeconds)
                if let combined = WatchedRange(startSeconds: last.startSeconds, endSeconds: combinedEnd) {
                    merged[merged.count - 1] = combined
                }
            } else {
                merged.append(range)
            }
        }
        return merged
    }

    public static func removeRange(
        _ target: WatchedRange,
        from ranges: [WatchedRange]
    ) -> [WatchedRange] {
        var result: [WatchedRange] = []
        for current in ranges {
            if current.endSeconds <= target.startSeconds || current.startSeconds >= target.endSeconds {
                result.append(current)
                continue
            }
            if current.startSeconds < target.startSeconds,
               let left = WatchedRange(startSeconds: current.startSeconds, endSeconds: target.startSeconds) {
                result.append(left)
            }
            if current.endSeconds > target.endSeconds,
               let right = WatchedRange(startSeconds: target.endSeconds, endSeconds: current.endSeconds) {
                result.append(right)
            }
        }
        return result
    }

    public static func totalWatchedSeconds(from ranges: [WatchedRange]) -> Int {
        ranges.reduce(0) { $0 + $1.durationSeconds }
    }

    public static func remainingSeconds(watchedSeconds: Int, durationSeconds: Int?) -> Int? {
        guard let durationSeconds, durationSeconds > 0 else { return nil }
        return max(0, durationSeconds - max(0, watchedSeconds))
    }

    public static func completionFraction(
        watchedSeconds: Int,
        durationSeconds: Int?,
        isMarkedComplete: Bool
    ) -> Double? {
        guard let durationSeconds, durationSeconds > 0 else { return nil }
        if isMarkedComplete { return 1.0 }
        return min(1.0, max(0.0, Double(max(0, watchedSeconds)) / Double(durationSeconds)))
    }

    public static func encodeRanges(_ ranges: [WatchedRange]) throws -> Data {
        let envelope = EncodedRangesEnvelope(
            version: 1,
            ranges: ranges.map { EncodedRange(startSeconds: $0.startSeconds, endSeconds: $0.endSeconds) }
        )
        return try JSONEncoder().encode(envelope)
    }

    public static func decodeRanges(from data: Data) -> [WatchedRange] {
        guard !data.isEmpty,
              let envelope = try? JSONDecoder().decode(EncodedRangesEnvelope.self, from: data) else {
            return []
        }
        let raw = envelope.ranges.compactMap {
            WatchedRange(startSeconds: $0.startSeconds, endSeconds: $0.endSeconds)
        }
        return mergeRanges(raw, maxDurationSeconds: nil)
    }

    /// Parses `"HH:MM:SS"`, `"MM:SS"`, or plain integer seconds into non-negative seconds.
    public static func parseTimestamp(_ text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if !trimmed.contains(":") {
            guard let seconds = Int(trimmed), seconds >= 0 else { return nil }
            return seconds
        }

        let parts = trimmed.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        switch parts.count {
        case 2:
            guard let minutes = Int(parts[0]), let seconds = Int(parts[1]),
                  minutes >= 0, (0..<60).contains(seconds) else {
                return nil
            }
            return minutes * 60 + seconds
        case 3:
            guard let hours = Int(parts[0]), let minutes = Int(parts[1]), let seconds = Int(parts[2]),
                  hours >= 0, (0..<60).contains(minutes), (0..<60).contains(seconds) else {
                return nil
            }
            return hours * 3600 + minutes * 60 + seconds
        default:
            return nil
        }
    }

    /// Formats seconds as `HH:MM:SS` (when >= 1 hour) or `MM:SS`.
    public static func formatTimestamp(_ seconds: Int) -> String {
        let clamped = max(0, seconds)
        let hours = clamped / 3600
        let minutes = (clamped % 3600) / 60
        let secs = clamped % 60
        if hours > 0 {
            return String(format: "%02d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%02d:%02d", minutes, secs)
    }

    /// Formats duration as e.g. `3h 25m` or `45m`.
    public static func formatDurationSummary(_ seconds: Int) -> String {
        let clamped = max(0, seconds)
        let totalMinutes = clamped / 60
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0 && minutes > 0 {
            return "\(hours)h \(minutes)m"
        } else if hours > 0 {
            return "\(hours)h"
        }
        return "\(minutes)m"
    }
}
