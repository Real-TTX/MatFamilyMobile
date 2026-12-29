import Foundation

/// How something repeats: the small part of iCalendar's RRULE the server reads (MatFamily `Domain/Calendar/Repeat.cs`): every so many days, weeks, months or years, in weeks
/// on certain days, until a last day or for ever.
struct Rule: Hashable, Sendable {
    enum Unit: String, CaseIterable, Sendable, Identifiable {
        case daily = "DAILY", weekly = "WEEKLY", monthly = "MONTHLY", yearly = "YEARLY"
        var id: String { rawValue }
    }

    /// Monday first, as the server writes them.
    static let codes = ["MO", "TU", "WE", "TH", "FR", "SA", "SU"]

    var unit: Unit
    var every = 1
    var weekdays: Set<String> = []
    var until: Day?
    /// Monthly: the same weekday of the same week instead of the same day of the month.
    var byWeekday = false

    init(_ unit: Unit) { self.unit = unit }

    init?(_ text: String?) {
        guard let text, !text.isEmpty else { return nil }
        var unit: Unit?
        var rest = Rule(.daily)
        for part in text.split(separator: ";") {
            let pair = part.split(separator: "=", maxSplits: 1).map(String.init)
            guard pair.count == 2 else { return nil }
            switch pair[0] {
            case "FREQ": unit = Unit(rawValue: pair[1])
            case "INTERVAL": rest.every = min(max(Int(pair[1]) ?? 1, 1), 99)
            case "BYDAY": rest.weekdays = Set(pair[1].split(separator: ",").map(String.init)).intersection(Self.codes)
            case "X-BYWEEKDAY": rest.byWeekday = pair[1] == "1"
            case "UNTIL":
                guard pair[1].count >= 8 else { return nil }
                let digits = Array(pair[1])
                rest.until = Day("\(String(digits[0..<4]))-\(String(digits[4..<6]))-\(String(digits[6..<8]))")
            default: return nil
            }
        }
        guard let unit else { return nil }
        rest.unit = unit
        self = rest
    }

    var text: String {
        var parts = ["FREQ=" + unit.rawValue]
        if every > 1 { parts.append("INTERVAL=\(every)") }
        if unit == .weekly, !weekdays.isEmpty { parts.append("BYDAY=" + Self.codes.filter(weekdays.contains).joined(separator: ",")) }
        if unit == .monthly, byWeekday { parts.append("X-BYWEEKDAY=1") }
        if let until { parts.append("UNTIL=" + until.text.replacingOccurrences(of: "-", with: "")) }
        return parts.joined(separator: ";")
    }

    /// The code of the weekday of a day.
    static func code(_ day: Day) -> String { codes[(day.weekday + 5) % 7] }
}
