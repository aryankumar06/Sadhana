import FocusCore
import Foundation
import UserNotifications

/// Non-blocking UserNotifications scheduler for study block, break end, and pre-task reminders.
/// Denying notifications never blocks or alters focus enforcement.
actor LocalStudyNotificationService: StudyNotificationScheduling, TaskNotificationScheduling {
    private let centerProvider: @Sendable () -> UNUserNotificationCenter

    init(centerProvider: @escaping @Sendable () -> UNUserNotificationCenter = { .current() }) {
        self.centerProvider = centerProvider
    }

    func requestAuthorizationIfNeeded() async -> Bool {
        let center = centerProvider()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        case .denied:
            return false
        @unknown default:
            return false
        }
    }

    func scheduleIntervalEndNotification(
        sessionID: UUID,
        mode: StudySessionMode,
        isBreak: Bool,
        endsAt: Date
    ) async {
        let interval = endsAt.timeIntervalSinceNow
        guard interval >= 1 else { return }

        let center = centerProvider()
        guard await ensureAuthorized(using: center) else { return }

        let identifier = Self.identifier(for: sessionID)
        center.removePendingNotificationRequests(withIdentifiers: [identifier])

        let content = UNMutableNotificationContent()
        content.title = isBreak ? "Break Complete" : "\(mode.displayName) Block Complete"
        content.body = isBreak
            ? "Ready to resume your next study block."
            : "Take a break or review your progress."
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        try? await center.add(request)
    }

    func cancelNotifications(sessionID: UUID) async {
        let identifier = Self.identifier(for: sessionID)
        centerProvider().removePendingNotificationRequests(withIdentifiers: [identifier])
    }

    func scheduleTaskReminder(
        taskID: UUID,
        title: String,
        startsAt: Date,
        leadMinutes: Int = TaskReminderCalculator.defaultLeadMinutes
    ) async {
        let center = centerProvider()
        let identifier = Self.taskReminderIdentifier(for: taskID)
        center.removePendingNotificationRequests(withIdentifiers: [identifier])

        let now = Date()
        guard let plan = TaskReminderCalculator.computeReminder(
            startsAt: startsAt,
            leadMinutes: leadMinutes,
            now: now
        ) else {
            return
        }

        guard await ensureAuthorized(using: center) else { return }

        let timeText = Self.formatTime(startsAt)
        let content = UNMutableNotificationContent()
        content.title = plan.isImmediateSoonAlert
            ? "Study Starting Soon"
            : "Study Starts in \(max(1, leadMinutes)) min"
        content.body = "\(title) starts at \(timeText)."
        content.sound = .default

        let interval = max(1, plan.fireDate.timeIntervalSinceNow)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        try? await center.add(request)
    }

    func cancelTaskReminder(taskID: UUID) async {
        let identifier = Self.taskReminderIdentifier(for: taskID)
        centerProvider().removePendingNotificationRequests(withIdentifiers: [identifier])
    }

    func cancelAllNotifications() async {
        let center = centerProvider()
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
    }

    private func ensureAuthorized(using center: UNUserNotificationCenter) async -> Bool {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        case .denied:
            return false
        @unknown default:
            return false
        }
    }

    private static func identifier(for sessionID: UUID) -> String {
        "focus.session.\(sessionID.uuidString.lowercased()).end"
    }

    private static func taskReminderIdentifier(for taskID: UUID) -> String {
        "focus.task.reminder.\(taskID.uuidString.lowercased())"
    }

    private static func formatTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}
