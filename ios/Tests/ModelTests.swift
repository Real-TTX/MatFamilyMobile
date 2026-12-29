@testable import MatFamily
import XCTest

final class ModelTests: XCTestCase {
    func testADayIsReadWrittenAndCounted() throws {
        let day = try XCTUnwrap(Day("2026-12-31"))
        XCTAssertEqual(day.adding(1).text, "2027-01-01")
        XCTAssertEqual(day.addingMonths(2).text, "2027-02-28")
        XCTAssertEqual(day.days(to: Day(year: 2027, month: 1, day: 10)), 10)
        XCTAssertNil(Day("31.12.2026"))
        XCTAssertNil(Day("2026-13-01"))
        // over both changes of the clock
        for start in ["2026-03-28", "2026-10-24"] {
            let day = Day(start)!
            XCTAssertEqual((0..<4).map { day.adding($0).day }, [day.day, day.day + 1, day.day + 2, day.day + 3])
        }
        XCTAssertEqual(try JSONDecoder().decode([Day].self, from: JSONEncoder().encode([day])), [day])
    }

    func testTheWeeksOfAMonthHoldAllItsDays() {
        for month in 1...12 {
            let first = Day(year: 2027, month: month, day: 1)
            let days = first.weeksOfMonth.flatMap { $0 }
            XCTAssertEqual(days.count % 7, 0)
            XCTAssertEqual(days.first?.weekday, Day.calendar.firstWeekday)
            XCTAssertEqual(days.filter { $0.month == month }.count, Day.calendar.range(of: .day, in: .month, for: first.date)?.count)
            XCTAssertTrue(first.weeksOfMonth.allSatisfy { week in week.contains { $0.month == month } }, "no week without a day of the month")
        }
    }

    func testATimeIsReadAndWritten() {
        XCTAssertEqual(ClockTime("17:05")?.minutes, 1025)
        XCTAssertEqual(ClockTime("17:05:00")?.text, "17:05")
        XCTAssertNil(ClockTime("24:00"))
        XCTAssertNil(ClockTime("noon"))
    }

    func testARuleStaysWhatTheServerWrote() {
        for text in ["FREQ=DAILY", "FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,TH;UNTIL=20270131", "FREQ=MONTHLY;X-BYWEEKDAY=1", "FREQ=YEARLY;INTERVAL=4"] {
            XCTAssertEqual(Rule(text)?.text, text)
        }
        XCTAssertNil(Rule(""))
        XCTAssertNil(Rule("FREQ=HOURLY"))
        XCTAssertNil(Rule("FREQ=DAILY;COUNT=3"), "an unknown part is no rule of this app")
        XCTAssertEqual(Rule.code(Day(year: 2027, month: 1, day: 4)), "MO")
        XCTAssertEqual(Rule.code(Day(year: 2027, month: 1, day: 3)), "SU")
    }

    func testThePlaceOfALink() {
        XCTAssertEqual(FamilyLink.read(FamilyLink.event(5, Day(year: 2027, month: 1, day: 4)).url(connection: "a"))?.link, .event(5, Day(year: 2027, month: 1, day: 4)))
        XCTAssertEqual(FamilyLink.read(FamilyLink.list(3).url(connection: "a"))?.connection, "a")
        XCTAssertNil(FamilyLink.read(URL(string: "matfamily://list")!))
        XCTAssertNil(FamilyLink.read(URL(string: "https://today")!))
    }

    func testTheTokenOfAnInvitation() {
        let token = UUID()
        XCTAssertEqual(JoinForm.token("  https://family.example.com/base/Join/\(token.uuidString.lowercased())?x=1 "), token)
        XCTAssertEqual(JoinForm.token(token.uuidString), token)
        XCTAssertNil(JoinForm.token("https://family.example.com/Join/"))
    }

    func testAFormWithSeveralPictures() throws {
        var form = FormBody()
        form.add("text", "Hallo Ü")
        form.add("photos", jpeg: Data([1, 2, 3]))
        form.add("photos", jpeg: Data([4]))
        let text = String(decoding: form.data, as: UTF8.self)
        XCTAssertEqual(text.components(separatedBy: "name=\"photos\"; filename=").count, 3)
        XCTAssertTrue(text.contains("\r\n\r\nHallo Ü\r\n"))
        XCTAssertTrue(text.hasSuffix("--\r\n"))
        let boundary = try XCTUnwrap(form.contentType.components(separatedBy: "boundary=").last)
        XCTAssertEqual(text.components(separatedBy: "--\(boundary)").count, 5)
    }
}

final class ReminderTests: XCTestCase {
    private let day = Day(year: 2027, month: 3, day: 10)

    private func event(_ id: Int64, _ time: String?, _ reminder: Int?, members: [Int64] = []) -> Occurrence {
        Occurrence(eventId: id, date: day, title: "E\(id)", start: day, startTime: time.flatMap { ClockTime($0) }, end: day, endTime: nil, location: "Musikschule", repeats: true, isPrivate: false,
                   members: members, reminder: reminder)
    }

    private func task(_ id: Int64, _ time: String?, _ assignee: Int64?, done: Bool = false) -> ListItem {
        ListItem(id: id, listId: 7, text: "T\(id)", quantity: nil, aisle: 0, aisleName: nil, notes: nil, assignee: assignee, due: day, dueTime: time.flatMap { ClockTime($0) }, rule: nil,
                 ruleText: nil, done: done, doneAt: nil)
    }

    func testWhoIsRemindedAndWhen() {
        let now = ClockTime(minutes: 0).on(day.adding(-1))
        let entries = Reminders.entries([event(1, "17:00", 60, members: [1]), event(2, "10:00", 0), event(3, "11:00", 10, members: [2]), event(4, nil, 1440), event(5, "12:00", nil)],
                                        [task(1, "13:00", nil), task(2, "14:00", 2), task(3, nil, 1), task(4, "15:00", 1, done: true)], me: 1, after: now)
        XCTAssertEqual(entries.map(\.id), ["event-4@2027-03-10", "event-2@2027-03-10", "task-1", "event-1@2027-03-10"])
        XCTAssertEqual(entries[0].date, Reminders.morning.on(day.adding(-1)))
        XCTAssertEqual(entries[3].date, ClockTime("16:00")!.on(day))
        XCTAssertEqual(entries[3].link, .event(1, day))
        XCTAssertEqual(entries[2].link, .list(7))
        XCTAssertTrue(entries[3].text.hasSuffix("Musikschule"))
    }

    func testWhatIsPastIsNotRemindedOfAndIOSTakesOnlySoMany() {
        XCTAssertTrue(Reminders.entries([event(1, "17:00", 60)], [], me: 1, after: ClockTime("16:30")!.on(day)).isEmpty)
        let many = (1...100).map { event(Int64($0), "17:00", $0) }
        let entries = Reminders.entries(many, [], me: 1, after: ClockTime(minutes: 0).on(day))
        XCTAssertEqual(entries.count, Reminders.most)
        XCTAssertEqual(entries.first?.id, "event-100@2027-03-10", "the next ones first")
    }
}
