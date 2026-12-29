import Foundation

/// A day without a time, as the server writes it: "2026-12-29". It is the same day wherever the iPhone is.
struct Day: Hashable, Comparable, Codable, Sendable, Identifiable {
    let year: Int
    let month: Int
    let day: Int

    init(year: Int, month: Int, day: Int) { (self.year, self.month, self.day) = (year, month, day) }

    init?(_ text: String) {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...12).contains(parts[1]), (1...31).contains(parts[2]) else { return nil }
        self.init(year: parts[0], month: parts[1], day: parts[2])
    }

    init(_ date: Date, in calendar: Calendar = Day.calendar) {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 1, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        guard let day = Day(text) else { throw DecodingError.dataCorruptedError(in: container, debugDescription: "no day: \(text)") }
        self = day
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(text)
    }

    /// The days of the server are Gregorian ones, whatever calendar the iPhone is set to; the week begins as the person has it.
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = .current
        calendar.firstWeekday = Calendar.current.firstWeekday
        return calendar
    }

    static var today: Day {
        #if DEBUG
        if let fixed { return fixed }
        #endif
        return Day(Date())
    }

    #if DEBUG
    /// The day of a test.
    nonisolated(unsafe) static var fixed: Day?
    #endif

    var id: String { text }
    var text: String { String(format: "%04d-%02d-%02d", year, month, day) }
    /// Noon: no change of the clock moves it to another day.
    var date: Date { Self.calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? .distantPast }

    func adding(_ days: Int) -> Day { Day(Self.calendar.date(byAdding: .day, value: days, to: date) ?? date) }
    func addingMonths(_ months: Int) -> Day { Day(Self.calendar.date(byAdding: .month, value: months, to: date) ?? date) }
    func days(to other: Day) -> Int { Self.calendar.dateComponents([.day], from: date, to: other.date).day ?? 0 }

    var firstOfMonth: Day { Day(year: year, month: month, day: 1) }
    /// 1 = Sunday … 7 = Saturday.
    var weekday: Int { Self.calendar.component(.weekday, from: date) }
    var isWeekend: Bool { weekday == 1 || weekday == 7 }
    var firstOfWeek: Day { adding(-((weekday - Self.calendar.firstWeekday + 7) % 7)) }

    /// The weeks a month touches, each with its seven days.
    var weeksOfMonth: [[Day]] {
        var weeks: [[Day]] = []
        var first = firstOfMonth.firstOfWeek
        while first <= firstOfMonth || first.month == month && first.year == year {
            weeks.append((0..<7).map(first.adding))
            first = first.adding(7)
        }
        return weeks
    }

    static func < (one: Day, other: Day) -> Bool { (one.year, one.month, one.day) < (other.year, other.month, other.day) }
}

/// A time on the clock of the family: "17:00".
struct ClockTime: Hashable, Comparable, Codable, Sendable {
    let minutes: Int

    init(minutes: Int) { self.minutes = min(max(minutes, 0), 24 * 60 - 1) }

    init?(_ text: String) {
        let parts = text.split(separator: ":").compactMap { Int($0) }
        guard parts.count >= 2, (0..<24).contains(parts[0]), (0..<60).contains(parts[1]) else { return nil }
        self.init(minutes: parts[0] * 60 + parts[1])
    }

    init(_ date: Date) {
        let parts = Day.calendar.dateComponents([.hour, .minute], from: date)
        self.init(minutes: (parts.hour ?? 0) * 60 + (parts.minute ?? 0))
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        guard let time = ClockTime(text) else { throw DecodingError.dataCorruptedError(in: container, debugDescription: "no time: \(text)") }
        self = time
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(text)
    }

    var text: String { String(format: "%02d:%02d", minutes / 60, minutes % 60) }

    func on(_ day: Day) -> Date {
        Day.calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: minutes / 60, minute: minutes % 60)) ?? day.date
    }

    static func < (one: ClockTime, other: ClockTime) -> Bool { one.minutes < other.minutes }
}
