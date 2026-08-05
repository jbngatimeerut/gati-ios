import Foundation
import UserNotifications

// Outlook-style meeting reminders: fires shortly before each upcoming meeting, with Snooze and
// Dismiss actions right on the notification itself, and a distinct sound per meeting category.
//
// Note on sounds: UNNotificationSound needs an actual audio file (.caf/.aiff/.wav) bundled with
// the app to play anything other than the default system sound — no such files exist in this
// project yet. The per-category filenames below are wired up and ready to go; iOS falls back to
// the default sound if a named file isn't found in the bundle, so this degrades gracefully until
// real sound files are added under these exact names (no code change needed at that point).
enum MeetingReminderScheduler {
    static let categoryIdentifier = "MEETING_REMINDER"
    static let snoozeAction = "MEETING_SNOOZE"
    static let dismissAction = "MEETING_DISMISS"
    private static let idPrefix = "meeting-reminder-"

    // How long before a meeting the first reminder fires, and how long a Snooze pushes it back.
    static let leadMinutes = 15
    static let snoozeMinutes = 5

    static func registerCategory() {
        let snooze = UNNotificationAction(identifier: snoozeAction, title: "Snooze \(snoozeMinutes) min", options: [])
        let dismiss = UNNotificationAction(identifier: dismissAction, title: "Dismiss", options: [.destructive])
        let category = UNNotificationCategory(identifier: categoryIdentifier, actions: [snooze, dismiss], intentIdentifiers: [], options: [])
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    private static func sound(for category: MeetingCategory) -> UNNotificationSound {
        let filename: String
        switch category {
        case .referral: filename = "meeting-referral.caf"
        case .northZone: filename = "meeting-north-zone.caf"
        case .interchapter: filename = "meeting-interchapter.caf"
        }
        return UNNotificationSound(named: UNNotificationSoundName(filename))
    }

    // Re-derives all reminders from the current upcoming-meetings list every time it's called —
    // idempotent, so calling this on every Home load never builds up duplicates or leaves stale
    // reminders behind for a meeting that got rescheduled or removed.
    static func scheduleReminders(for meetings: [Meeting]) {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { pending in
            let ours = pending.map { $0.identifier }.filter { $0.hasPrefix(idPrefix) }
            center.removePendingNotificationRequests(withIdentifiers: ours)

            for meeting in meetings {
                guard let startsAtStr = meeting.startsAt, let startsAt = parseISODate(startsAtStr) else { continue }
                let fireDate = startsAt.addingTimeInterval(-Double(leadMinutes) * 60)
                guard fireDate > Date() else { continue }
                scheduleOne(
                    id: "\(idPrefix)\(meeting.id)",
                    title: meeting.title ?? "Meeting",
                    category: meeting.category ?? .referral,
                    fireDate: fireDate,
                    location: meeting.location
                )
            }
        }
    }

    private static func scheduleOne(id: String, title: String, category: MeetingCategory, fireDate: Date, location: String?) {
        let content = UNMutableNotificationContent()
        content.title = "Upcoming: \(title)"
        content.subtitle = category.label
        content.body = "Starts in \(leadMinutes) minutes" + (location.map { $0.isEmpty ? "" : " · \($0)" } ?? "")
        content.sound = sound(for: category)
        content.categoryIdentifier = categoryIdentifier

        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    // Snooze re-fires the same reminder content a few minutes later, under the same identifier
    // (so it naturally replaces itself rather than stacking up snoozed copies).
    static func handleSnooze(originalRequest: UNNotificationRequest) {
        guard let content = originalRequest.content.mutableCopy() as? UNMutableNotificationContent else { return }
        let fireDate = Date().addingTimeInterval(Double(snoozeMinutes) * 60)
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: originalRequest.identifier, content: content, trigger: trigger))
    }
}
