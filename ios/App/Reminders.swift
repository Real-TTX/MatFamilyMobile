import Foundation
import UserNotifications

/// The reminders of the next weeks as notifications of this iPhone: they come without a network and without a service of Apple between the server and the family. They are planned
/// anew whenever the app was in front.
enum Reminders {
    /// iOS keeps 64 at most.
    static let most = 60
    static let days = 30
    /// An event of a whole day has no beginning: its reminder counts from this time, as on the server.
    static let morning = ClockTime(minutes: 9 * 60)

    struct Entry: Equatable {
        let id: String
        let title: String
        let text: String
        let date: Date
        let link: FamilyLink
    }

    /// Which reminders come after `now`: those of the events the person takes part in (or everybody, if nobody is chosen) and of the tasks with a time that are theirs or nobody's.
    static func entries(_ events: [Occurrence], _ tasks: [ListItem], me: Int64?, after now: Date) -> [Entry] {
        let ofEvents = events.compactMap { event -> Entry? in
            guard let minutes = event.reminder, let id = event.eventId, event.members.isEmpty || event.members.contains(where: { $0 == me }) else { return nil }
            let begins = (event.startTime ?? morning).on(event.start)
            let when = event.startTime.map { "\(Format.day(event.start)), \(Format.time($0))" } ?? Format.day(event.start)
            return Entry(id: "event-\(event.id)", title: event.title, text: [when, event.location].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "),
                         date: begins.addingTimeInterval(-Double(minutes) * 60), link: .event(id, event.date))
        }
        let ofTasks = tasks.compactMap { task -> Entry? in
            guard !task.done, let due = task.due, let time = task.dueTime, task.assignee == nil || task.assignee == me else { return nil }
            return Entry(id: "task-\(task.id)", title: task.text, text: "\(Format.day(due)), \(Format.time(time))", date: time.on(due), link: .list(task.listId))
        }
        return Array((ofEvents + ofTasks).filter { $0.date > now }.sorted { ($0.date, $0.id) < ($1.date, $1.id) }.prefix(most))
    }

    /// iOS asks the person once, when there is something to remind them of.
    static func ask() async {
        #if DEBUG
        if ProcessInfo.processInfo.environment["MATFAMILY_DEMO"] != nil { return }
        #endif
        guard Preferences.reminds else { return }
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    @MainActor
    static func plan(for store: FamilyStore?) async {
        #if DEBUG
        if Connections.memory != nil { return }
        #endif
        let center = UNUserNotificationCenter.current()
        guard Preferences.reminds, let store else { return center.removeAllPendingNotificationRequests() }
        guard [.authorized, .provisional].contains(await center.notificationSettings().authorizationStatus) else { return }
        // without an answer the ones planned before stay
        guard let (events, tasks) = await store.upcoming(days: days) else { return }
        let entries = entries(events, tasks, me: store.myID, after: Date())
        center.removeAllPendingNotificationRequests()
        for entry in entries {
            let content = UNMutableNotificationContent()
            (content.title, content.body, content.sound) = (entry.title, entry.text, .default)
            content.userInfo = ["link": entry.link.url(connection: store.connection.id).absoluteString]
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: entry.date)
            try? await center.add(UNNotificationRequest(identifier: entry.id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
        }
    }
}

/// A reminder while the app is in front shows as always; a tap opens what it is about.
final class ReminderTaps: NSObject, UNUserNotificationCenterDelegate {
    static let shared = ReminderTaps()

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .sound] }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let link = (response.notification.request.content.userInfo["link"] as? String).flatMap({ URL(string: $0) }) else { return }
        await MainActor.run { AppModel.shared.follow(link) }
    }
}
