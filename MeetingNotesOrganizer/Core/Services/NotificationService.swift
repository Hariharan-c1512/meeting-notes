import Foundation
import UserNotifications

// MARK: - Notification Scheduling Protocol

/// Abstraction for scheduling and canceling local reminders for action item due dates.
protocol NotificationScheduling {
    /// Schedules or updates reminders for action items belonging to a meeting.
    func syncReminders(for meeting: Meeting)

    /// Cancels all pending reminders associated with a meeting's action items.
    func cancelReminders(for meeting: Meeting)

    /// Cancels pending reminders for specific action item identifiers.
    func cancelReminders(for actionItemIDs: [UUID])
}

// MARK: - Notification Service

/// Schedules local user notifications for action items with upcoming due dates.
struct NotificationService: NotificationScheduling {
    // MARK: - Scheduling

    func syncReminders(for meeting: Meeting) {
        guard !isRunningTests else { return }

        let cancelIDs = meeting.actionItems
            .filter { $0.status == .done || $0.dueDate == nil }
            .map { identifier(for: $0.id) }
        let center = UNUserNotificationCenter.current()
        if !cancelIDs.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: cancelIDs)
        }

        let upcomingItems = meeting.actionItems.filter { $0.status != .done && $0.dueDate != nil }
        guard !upcomingItems.isEmpty else { return }

        Task {
            let authorized = await ensureAuthorization(using: center)
            guard authorized else { return }

            for item in upcomingItems {
                guard let dueDate = item.dueDate,
                      let triggerDate = reminderDate(for: dueDate),
                      triggerDate > Date() else {
                    continue
                }

                let content = UNMutableNotificationContent()
                content.title = "Action Item Due: \(meeting.title)"
                content.body = "\(item.description) — \(item.owner)"
                content.sound = .default

                let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: triggerDate)
                let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                let request = UNNotificationRequest(
                    identifier: identifier(for: item.id),
                    content: content,
                    trigger: trigger
                )
                try? await center.add(request)
            }
        }
    }

    func cancelReminders(for meeting: Meeting) {
        cancelReminders(for: meeting.actionItems.map(\.id))
    }

    func cancelReminders(for actionItemIDs: [UUID]) {
        guard !isRunningTests, !actionItemIDs.isEmpty else { return }
        let identifiers = actionItemIDs.map(identifier(for:))
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: identifiers)
    }

    // MARK: - Helpers

    private var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    private func identifier(for itemID: UUID) -> String {
        "action-item-\(itemID.uuidString)"
    }

    private func reminderDate(for dueDate: Date) -> Date? {
        let calendar = Calendar.current
        let dayStart = calendar.startOfDay(for: dueDate)
        return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: dayStart)
    }

    private func ensureAuthorization(using center: UNUserNotificationCenter) async -> Bool {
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
}
