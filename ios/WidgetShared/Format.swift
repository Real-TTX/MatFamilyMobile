import SwiftUI

/// Days, times and words, the same in the app and the widgets.
enum Format {
    static func ago(_ date: Date) -> String { min(date, Date()).formatted(.relative(presentation: .named)) }

    static func time(_ time: ClockTime) -> String { time.on(.today).formatted(date: .omitted, time: .shortened) }

    /// "Heute", "Morgen", "Gestern", in the days after that "Freitag", else "Di., 5. Jan.".
    static func day(_ day: Day) -> String {
        switch Day.today.days(to: day) {
        case 0: String(localized: "Today")
        case 1: String(localized: "Tomorrow")
        case -1: String(localized: "Yesterday")
        case 2...6: day.date.formatted(.dateTime.weekday(.wide))
        default: shortDay(day)
        }
    }

    static func shortDay(_ day: Day) -> String {
        let style = Date.FormatStyle.dateTime.weekday(.abbreviated).day().month(.abbreviated)
        return day.date.formatted(day.year == Day.today.year ? style : style.year())
    }

    static func longDay(_ day: Day) -> String { day.date.formatted(.dateTime.weekday(.wide).day().month(.wide)) }
    static func date(_ day: Day) -> String { day.date.formatted(.dateTime.day().month(.wide).year()) }
    static func month(_ day: Day) -> String { day.date.formatted(.dateTime.month(.wide).year()) }
    static func range(_ first: Day, _ last: Day) -> String { (first.date..<last.date).formatted(.interval.day().month(.abbreviated)) }

    /// The time of an event as it stands beside its title on a day: "14:30–17:30", "ab 18:00" and "bis 9:00" for one that goes over midnight.
    static func time(of event: Occurrence, on day: Day) -> String {
        guard let start = event.startTime else { return String(localized: "all day") }
        if event.start == event.end { return event.endTime.map { $0 == start ? time(start) : "\(time(start))–\(time($0))" } ?? time(start) }
        if event.start == day { return String(localized: "from \(time(start))") }
        if event.end == day, let end = event.endTime { return String(localized: "until \(time(end))") }
        return String(localized: "all day")
    }

    /// Something due: "Heute, 13:00".
    static func due(_ item: ListItem) -> String? {
        item.due.map { due in [day(due), item.dueTime.map { time($0) }].compactMap { $0 }.joined(separator: ", ") }
    }

    static func kind(_ kind: MealKind) -> String {
        switch kind {
        case .breakfast: String(localized: "Breakfast")
        case .lunch: String(localized: "Lunch")
        case .dinner: String(localized: "Dinner")
        case .snack: String(localized: "Snack")
        }
    }
}

extension Color {
    /// The colour the server writes: "#1d6fb8".
    init(hexText text: String) {
        self.init(hex: UInt32(text.dropFirst(), radix: 16) ?? 0xB0506E)
    }
}
