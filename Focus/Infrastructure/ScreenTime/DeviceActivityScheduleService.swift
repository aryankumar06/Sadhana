@preconcurrency import DeviceActivity
import FocusCore
import Foundation

/// Synchronizes owner-configured study schedules to local App Group metadata and system DeviceActivityCenter.
actor DeviceActivityScheduleService: DeviceActivityScheduleMonitoring {
    static let schedulesFileName = "active_schedules_snapshot.json"
    private static let activityPrefix = "focus.schedule."

    private struct ActiveSchedulesSnapshot: Codable, Sendable {
        let schemaVersion: Int
        let updatedAt: Date
        let schedules: [FocusScheduleDTO]
    }

    private let appGroupContainer: AppGroupContainer
    private let clock: any FocusClock

    init(
        appGroupContainer: AppGroupContainer = .resolve(),
        clock: any FocusClock = SystemFocusClock()
    ) {
        self.appGroupContainer = appGroupContainer
        self.clock = clock
    }

    func syncSchedules(_ schedules: [FocusScheduleDTO]) async throws {
        let activeSchedules = Array(
            schedules
                .filter { $0.isEnabled && !$0.metadata.isDeleted }
                .prefix(FocusScheduleEvaluator.maxMonitoredSchedules)
        )

        let snapshot = ActiveSchedulesSnapshot(
            schemaVersion: 1,
            updatedAt: clock.now,
            schedules: activeSchedules
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(snapshot)
        try appGroupContainer.write(data, named: Self.schedulesFileName)

        #if targetEnvironment(simulator)
        // DeviceActivityCenter daemon callbacks are unavailable on iOS Simulator;
        // persisting the App Group snapshot lets launch/foreground reconciliation remain testable.
        _ = DeviceActivityName.self
        #else
        let center = DeviceActivityCenter()
        let desiredMap = Dictionary(
            uniqueKeysWithValues: activeSchedules.map { schedule in
                (DeviceActivityName(Self.activityName(for: schedule.id)), schedule)
            }
        )

        let existingOwned = center.activities.filter { $0.rawValue.hasPrefix(Self.activityPrefix) }
        let stale = existingOwned.filter { desiredMap[$0] == nil }
        if !stale.isEmpty {
            center.stopMonitoring(stale)
        }

        for (activityName, schedule) in desiredMap {
            let start = DateComponents(hour: schedule.startHour, minute: schedule.startMinute)
            let end = DateComponents(hour: schedule.endHour, minute: schedule.endMinute)
            let deviceSchedule = DeviceActivitySchedule(
                intervalStart: start,
                intervalEnd: end,
                repeats: true
            )
            try center.startMonitoring(activityName, during: deviceSchedule)
        }
        #endif
    }

    static func activityName(for scheduleID: UUID) -> String {
        "\(activityPrefix)\(scheduleID.uuidString.lowercased())"
    }
}
