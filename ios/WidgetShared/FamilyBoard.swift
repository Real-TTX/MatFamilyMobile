import AppIntents
import Foundation
import MatKit
import WidgetKit

/// One circle as the widgets show it: today and the shopping list.
struct FamilyBoard {
    enum Reach { case reached, offline, signedOut, notConnected }

    var connectionID: String?
    var reach = Reach.notConnected
    var circle: CircleDetail?
    var home: Home?
    var shopping: ListDetail?

    /// What is still to come today; a widget looks at it again when an event is over.
    func events(at now: Date) -> [Occurrence] {
        guard let home else { return [] }
        let day = Day(now)
        // the board of yesterday knows the first days after it too
        let all = home.today == day ? home.now : home.soon.filter { $0.isOn(day) }
        return all.filter { event in
            guard event.end == day, let end = event.endTime ?? event.startTime else { return true }
            return end.on(day) > now
        }
    }

    func next(after now: Date) -> Occurrence? { home?.soon.first { $0.start > Day(now) } }
    func color(_ event: Occurrence) -> String { event.members.first.flatMap { circle?.member($0)?.color } ?? circle?.color ?? "#b0506e" }
    var open: [ListItem] { shopping?.items.filter { !$0.done } ?? [] }

    /// Asks the MatFamily shown in the app.
    static func load() async -> FamilyBoard {
        guard let connection = WidgetAccess.connection, let server = connection.serverURL else { return FamilyBoard() }
        return await load(connection, client: WidgetAccess.secret(of: connection).map { FamilyClient(server: server, host: connection.host, secret: $0, session: session) })
    }

    static func load(_ connection: Connection, client: FamilyClient?, folder: URL = AppGroup.kept) async -> FamilyBoard {
        let kept = Kept(connection: connection.id, in: folder)
        var board = FamilyBoard(connectionID: connection.id, reach: .signedOut)
        let me: Me? = kept.value("me")
        guard let circle = kept.circleID ?? me?.current else { return board }
        let root = "circles/\(circle)"
        // without an answer: what was there the last time
        board.circle = kept.value(root)
        board.home = kept.value(root + "/home")
        let lists: [FamilyList] = kept.value(root + "/lists") ?? board.home?.lists ?? []
        let list = lists.first { $0.kind == .shopping }?.id
        board.shopping = list.flatMap { kept.value(root + "/lists/\($0)") }
        guard let client else { return board }
        do {
            let data = try await client.data(root + "/home")
            let home = try FamilyClient.decoder.decode(Home.self, from: data)
            kept.write(data, root + "/home")
            board.home = home
            board.reach = .reached
            if let id = home.lists.first(where: { $0.kind == .shopping })?.id {
                let data = try await client.data(root + "/lists/\(id)")
                board.shopping = try FamilyClient.decoder.decode(ListDetail.self, from: data)
                kept.write(data, root + "/lists/\(id)")
            }
        } catch {
            board.reach = MatProblem(error) == .signedOut ? .signedOut : .offline
        }
        // what was checked off without a network and was not sent yet
        if let pending: [PendingChange] = kept.value("outbox"), let shopping = board.shopping { board.shopping = pending.filter { $0.circle == circle }.on(shopping) }
        return board
    }

    /// A widget has some seconds, not half a minute.
    static let session: URLSession = {
        let configuration = FamilySession.shared.configuration
        configuration.timeoutIntervalForRequest = 10
        return URLSession(configuration: configuration)
    }()

    /// What the gallery of iOS shows.
    static let sample: FamilyBoard = {
        let today = Day.today
        func event(_ id: Int64, _ title: String, _ start: Int, _ end: Int, _ member: Int64) -> Occurrence {
            Occurrence(eventId: id, date: today, title: title, start: today, startTime: ClockTime(minutes: start * 60), end: today, endTime: ClockTime(minutes: end * 60), location: nil,
                       repeats: false, isPrivate: false, members: [member], reminder: nil)
        }
        func member(_ id: Int64, _ name: String, _ color: String) -> Member {
            Member(id: id, name: name, initials: String(name.prefix(1)), color: color, role: .adult, birthday: nil, hasAccount: false, isMe: id == 1)
        }
        let list = FamilyList(id: 1, name: String(localized: "Shopping"), kind: .shopping, color: "#2e7d4f", open: 4, done: 0)
        let items = [String(localized: "Milk"), String(localized: "Bread"), String(localized: "Apples"), String(localized: "Cheese")].enumerated().map { index, text in
            ListItem(id: Int64(index + 1), listId: 1, text: text, quantity: nil, aisle: 0, aisleName: nil, notes: nil, assignee: nil, due: nil, dueTime: nil, rule: nil, ruleText: nil,
                     done: false, doneAt: nil)
        }
        let circle = CircleDetail(id: 1, name: "MatFamily", color: "#b0506e", role: .admin, memberId: 1, members: [member(1, "Anna", "#b0506e"), member(2, "Leo", "#0f7a80")])
        let events = [event(1, String(localized: "Football"), 22, 23, 2), event(2, String(localized: "Dinner with Grandma"), 23, 23, 1)]
        return FamilyBoard(reach: .reached, circle: circle, home: Home(today: today, now: events, soon: [], tasks: [], lists: [list], meals: [], posts: []),
                           shopping: ListDetail(list: list, items: items))
    }()
}

/// Checks an entry off right in the widget.
struct CheckItemIntent: AppIntent {
    static let title: LocalizedStringResource = "Check off an entry"
    static let isDiscoverable = false

    @Parameter(title: "Entry") var item: Int
    @Parameter(title: "List") var list: Int

    init() {}
    init(item: Int64, list: Int64) { (self.item, self.list) = (Int(item), Int(list)) }

    func perform() async throws -> some IntentResult {
        guard let connection = WidgetAccess.connection, let server = connection.serverURL, let secret = WidgetAccess.secret(of: connection),
              let circle = Kept(connection: connection.id).circleID else { return .result() }
        let client = FamilyClient(server: server, host: connection.host, secret: secret, session: FamilyBoard.session)
        _ = try await client.data("circles/\(circle)/items/\(item)/check", method: "POST", ["done": .bool(true)])
        return .result()
    }
}
