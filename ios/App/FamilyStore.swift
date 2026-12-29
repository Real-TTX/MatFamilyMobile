import Foundation
import MatKit
import Observation

/// Whether a MatFamily answers.
enum FamilyStatus: Equatable, Sendable {
    case idle, loading, reached, offline, signedOut
    case failed(String)

    var text: String? {
        switch self {
        case .idle: nil
        case .loading: String(localized: "Connecting …")
        case .reached: String(localized: "Connected")
        case .offline: String(localized: "Not reachable")
        case .signedOut: String(localized: "Signed out")
        case .failed(let message): message
        }
    }

    init(_ error: Error) {
        switch MatProblem(error) {
        case .signedOut: self = .signedOut
        case .unreachable, .noEncryption: self = .offline
        default: self = .failed(ErrorText.of(error) ?? "")
        }
    }
}

/// One MatFamily with what it said last about the circle shown. Every page shows at once what was kept, then what the server says.
@MainActor
@Observable
final class FamilyStore: Identifiable {
    private(set) var connection: Connection
    let client: FamilyClient?
    let photos: PhotoStore
    let kept: Kept
    private(set) var status = FamilyStatus.idle
    /// When what is shown came from the server.
    private(set) var refreshed: Date?

    private(set) var me: Me?
    private(set) var circleID: Int64?
    private(set) var circle: CircleDetail?
    private(set) var home: Home?
    private(set) var months: [Day: [Occurrence]] = [:]
    private var listsOnServer: [FamilyList]?
    private var detailsOnServer: [Int64: ListDetail] = [:]
    private(set) var recipes: [Recipe]?
    private(set) var recipeDetails: [Int64: RecipeDetail] = [:]
    private(set) var weeks: [Day: [Meal]] = [:]
    private(set) var posts: [Post]?
    private(set) var hasMorePosts = false
    private(set) var pending: [PendingChange] = []
    /// Rises when something may have changed: the pages ask again.
    private(set) var tick = 0

    @ObservationIgnored private var refreshing: Task<Void, Never>?
    @ObservationIgnored private var sending: Task<String?, Never>?
    @ObservationIgnored private var isForgotten = false

    init(connection: Connection, client: FamilyClient? = nil, folder: URL = AppGroup.kept) {
        self.connection = connection
        self.client = client ?? connection.serverURL.flatMap { server in Connections.secret(of: connection.id).map { FamilyClient(server: server, host: connection.host, secret: $0) } }
        kept = Kept(connection: connection.id, in: folder)
        photos = PhotoStore(folder: kept.folder.appendingPathComponent("photos", isDirectory: true))
        me = kept.value("me")
        refreshed = kept.date("me")
        pending = kept.value("outbox") ?? []
        show(circle: kept.circleID ?? me?.current)
    }

    var canEdit: Bool { circle?.canEdit ?? false }
    var colors: [String] { me?.colors ?? ["#b0506e"] }
    var myID: Int64? { circle?.memberId }
    /// "circles/3/"
    private var root: String? { circleID.map { "circles/\($0)/" } }

    func renamed(to connection: Connection) { self.connection = connection }

    /// Everything the device kept of it.
    func forget() {
        // an answer still on its way must not write it again
        isForgotten = true
        refreshing?.cancel()
        sending?.cancel()
        kept.forget()
    }

    // MARK: - asking

    /// What was kept for a circle, nothing of the one before.
    private func show(circle id: Int64?) {
        circleID = id
        (circle, home, listsOnServer, recipes, posts) = (nil, nil, nil, nil, nil)
        (months, detailsOnServer, recipeDetails, weeks) = ([:], [:], [:], [:])
        hasMorePosts = false
        guard let root else { return }
        circle = kept.value(String(root.dropLast()))
        home = kept.value(root + "home")
        listsOnServer = kept.value(root + "lists")
    }

    /// The person, the circle and the start page; two that ask at the same time wait for one answer.
    func refresh() async {
        if let refreshing { return await refreshing.value }
        let task = Task { await loadAll() }
        refreshing = task
        await task.value
        refreshing = nil
    }

    private func loadAll() async {
        if status == .idle { status = .loading }
        let problem = await attempt { client in
            let data = try await client.data("me")
            let new = try FamilyClient.decoder.decode(Me.self, from: data)
            guard !isForgotten else { return }
            keep(data, "me")
            if me != new { me = new }
            if circleID == nil || !new.circles.contains(where: { $0.id == circleID }) {
                show(circle: new.current ?? new.circles.first?.id)
                kept.circleID = circleID
            }
            refreshed = Date()
        }
        // without an answer about the person a no is a failure of the connection
        if let problem, status == .loading || status == .reached { status = .failed(problem) }
        guard problem == nil else { return }
        _ = await flush()
        async let family = loadCircle()
        async let start = loadHome()
        _ = await (family, start)
        tick += 1
    }

    /// Nil: nothing is to be said, the app or the person stopped it.
    @discardableResult
    private func note(_ error: Error) -> String? {
        guard let text = ErrorText.of(error) else { return nil }
        // a no to one thing is no failure of the connection
        if case .refused = MatProblem(error), ((error as? MatAPIError)?.status ?? 0) < 500 { return text }
        if (error as? MatAPIError)?.status == 404 { return String(localized: "This does not exist any more.") }
        status = FamilyStatus(error)
        return text
    }

    /// Runs something against the server; what went wrong comes back as a sentence.
    private func attempt(_ work: (FamilyClient) async throws -> Void) async -> String? {
        guard let client else {
            status = .signedOut
            return ErrorText.of(MatProblem.signedOut)
        }
        do {
            try await work(client)
            status = .reached
            return nil
        } catch {
            return note(error)
        }
    }

    private func keep(_ data: Data, _ path: String) { if !isForgotten { kept.write(data, path) } }

    /// Asks for something of the circle: `show` gets what was kept, if nothing is there yet, and then the answer. An answer about a circle that is not shown any more is dropped.
    private func load<T: Decodable & Equatable>(_ path: String, _ query: [URLQueryItem] = [], isThere: Bool, show: (T) -> Void) async -> String? {
        guard let root, let asked = circleID else { return nil }
        let full = (root + path).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let key = ([full] + query.map { "\($0.name)-\($0.value ?? "")" }).joined(separator: "_")
        if !isThere, let old: T = kept.value(key) { show(old) }
        return await attempt { client in
            let data = try await client.data(full, query)
            let new = try FamilyClient.decoder.decode(T.self, from: data)
            guard circleID == asked, !isForgotten else { return }
            keep(data, key)
            show(new)
        }
    }

    private func loadCircle() async { _ = await load("", isThere: circle != nil) { (new: CircleDetail) in if circle != new { circle = new } } }
    private func loadHome() async { _ = await load("home", isThere: home != nil) { (new: Home) in if home != new { home = new } } }

    /// Changes something in the circle and asks again what is shown.
    func change(_ work: (FamilyClient, String) async throws -> Void) async -> String? {
        guard let root else { return nil }
        let problem = await attempt { try await work($0, root) }
        if problem == nil {
            tick += 1
            Task { await refresh() }
        }
        return problem
    }

    // MARK: - circles

    func select(_ id: Int64) async {
        guard id != circleID else { return }
        show(circle: id)
        kept.circleID = id
        _ = await attempt { _ = try await $0.data("circles/\(id)/select", method: "POST") }
        await refresh()
    }

    /// A new circle, or one the person was invited to; it is shown then.
    func enter(_ work: (FamilyClient) async throws -> CircleDetail) async -> String? {
        var made: CircleDetail?
        let problem = await attempt { made = try await work($0) }
        guard problem == nil, let made else { return problem }
        await select(made.id)
        return nil
    }

    func leave(_ work: (FamilyClient, String) async throws -> Void) async -> String? {
        guard let root else { return nil }
        let problem = await attempt { try await work($0, root) }
        guard problem == nil else { return problem }
        show(circle: nil)
        kept.circleID = nil
        await refresh()
        return nil
    }

    // MARK: - calendar

    /// What takes place in the weeks a month touches.
    func loadMonth(_ month: Day) async -> String? {
        let first = month.firstOfMonth
        let weeks = first.weeksOfMonth
        guard let from = weeks.first?.first, let to = weeks.last?.last else { return nil }
        return await load("events", [.init(name: "from", value: from.text), .init(name: "to", value: to.text)], isThere: months[first] != nil) { (new: [Occurrence]) in
            if months[first] != new { months[first] = new }
        }
    }

    func occurrences(on day: Day, in month: Day, of member: Int64? = nil) -> [Occurrence] {
        (months[month.firstOfMonth] ?? []).filter { $0.isOn(day) && (member == nil || $0.members.isEmpty || $0.members.contains(member!)) }
            .sorted { ($0.startTime != nil ? 1 : 0, $0.startTime?.minutes ?? 0, $0.title) < ($1.startTime != nil ? 1 : 0, $1.startTime?.minutes ?? 0, $1.title) }
    }

    func event(_ id: Int64) async -> (EventDetail?, String?) {
        var found: EventDetail?
        let problem = await load("events/\(id)", isThere: false) { (new: EventDetail) in found = new }
        return (found, problem)
    }

    /// What comes in the next weeks, for the reminders of this iPhone.
    func upcoming(days: Int) async -> (events: [Occurrence], tasks: [ListItem])? {
        guard let client, let root else { return nil }
        let to = URLQueryItem(name: "to", value: Day.today.adding(days).text)
        guard let events: [Occurrence] = try? await client.ask(root + "events", [.init(name: "from", value: Day.today.text), to]),
              let tasks: [ListItem] = try? await client.ask(root + "tasks", [to]) else { return nil }
        return (events, tasks)
    }

    // MARK: - lists

    /// The lists with the numbers of what waits.
    var lists: [FamilyList]? {
        listsOnServer.map { all in all.map { list in detailsOnServer[list.id].map { pending.on($0).list } ?? list } }
    }

    func list(_ id: Int64) -> ListDetail? { detailsOnServer[id].map { pending.on($0) } }
    func isDone(_ item: ListItem) -> Bool { pending.done(item.id) ?? item.done }
    func isWaiting(_ item: ListItem) -> Bool { pending.contains { $0.placeholder == item.id } || pending.done(item.id) != nil }

    func loadLists() async -> String? {
        await load("lists", isThere: listsOnServer != nil) { (new: [FamilyList]) in
            if listsOnServer != new { listsOnServer = new }
            // the numbers of a list that was opened before are those of its entries
            detailsOnServer = detailsOnServer.filter { id, detail in new.contains { $0.id == id && $0.open == detail.list.open && $0.done == detail.list.done } }
        }
    }

    func loadList(_ id: Int64) async -> String? {
        await load("lists/\(id)", isThere: detailsOnServer[id] != nil) { (new: ListDetail) in take(new) }
    }

    private func take(_ detail: ListDetail) {
        if detailsOnServer[detail.list.id] != detail { detailsOnServer[detail.list.id] = detail }
        if let index = listsOnServer?.firstIndex(where: { $0.id == detail.list.id }) { listsOnServer?[index] = detail.list }
    }

    /// Checks an entry off or puts it back: it shows at once, the server hears it as soon as it can be reached.
    func check(_ item: ListItem, done: Bool) async -> String? {
        guard let circleID else { return nil }
        pending.check(item, done: done, circle: circleID)
        return await flush()
    }

    func add(_ text: String, to list: Int64) async -> String? {
        guard let circleID, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        pending.append(PendingChange(circle: circleID, list: list, .add(text: text, done: false)))
        return await flush()
    }

    /// A change of a list the server answers with the whole list.
    func changeList(_ work: @escaping (FamilyClient, String) async throws -> ListDetail) async -> String? {
        await change { client, root in take(try await work(client, root)) }
    }

    /// Sends what waits, in order. Without a network it stays; what the server refuses is dropped and said.
    func flush() async -> String? {
        saveOutbox()
        if let sending { return await sending.value }
        guard !pending.isEmpty else { return nil }
        let task = Task { await send() }
        sending = task
        let problem = await task.value
        sending = nil
        return problem
    }

    private func send() async -> String? {
        var refused: String?
        var isSent = false
        while let next = pending.first {
            guard let client else { return ErrorText.of(MatProblem.signedOut) }
            do {
                try await send(next, client)
                status = .reached
                isSent = true
            } catch {
                if error.isMatCancelled { return refused }
                switch MatProblem(error) {
                case .unreachable, .noEncryption, .busy, .signedOut, .certificate, .plainHTTPRefused:
                    // it waits; the page says that there is no network
                    status = FamilyStatus(error)
                    return refused
                default: refused = refused ?? note(error)
                }
            }
            pending.removeAll { $0.id == next.id }
            saveOutbox()
        }
        if isSent { Task { await refresh() } }
        return refused
    }

    private func send(_ change: PendingChange, _ client: FamilyClient) async throws {
        let root = "circles/\(change.circle)/"
        switch change.kind {
        case .check(let id, let done):
            let item: ListItem = try await client.ask(root + "items/\(id)/check", method: "POST", ["done": .bool(done)])
            guard change.circle == circleID, var detail = detailsOnServer[item.listId], let index = detail.items.firstIndex(where: { $0.id == id }) else { return }
            detail.items[index] = item
            detail.list.open = detail.items.count { !$0.done }
            detail.list.done = detail.items.count - detail.list.open
            take(detail)
        case .add(let text, _):
            var detail: ListDetail = try await client.ask(root + "lists/\(change.list)/items", method: "POST", ["text": .string(text)])
            // only what the server made of it: somebody else may have added things meanwhile
            let added = detail.added ?? []
            detail.added = nil
            // it was checked off while it waited: also in the moment it was on its way
            if case .add(_, true)? = pending.first(where: { $0.id == change.id })?.kind {
                for item in detail.items where added.contains(item.id) && !item.done {
                    pending.append(PendingChange(circle: change.circle, list: change.list, .check(item: item.id, done: true)))
                }
            }
            if change.circle == circleID { take(detail) }
        }
    }

    private func saveOutbox() {
        if pending.isEmpty { kept.remove("outbox") } else if let data = try? JSONEncoder().encode(pending) { keep(data, "outbox") }
    }

    // MARK: - kitchen

    func loadRecipes() async -> String? { await load("recipes", isThere: recipes != nil) { (new: [Recipe]) in if recipes != new { recipes = new } } }

    func loadRecipe(_ id: Int64) async -> String? {
        await load("recipes/\(id)", isThere: recipeDetails[id] != nil) { (new: RecipeDetail) in recipeDetails[id] = new }
    }

    /// The ingredients for another number of servings.
    func lines(of id: Int64, servings: Int) async -> [String]? {
        guard let client, let root else { return nil }
        let detail: RecipeDetail? = try? await client.ask(root + "recipes/\(id)", [.init(name: "servings", value: String(servings))])
        return detail?.lines
    }

    func loadWeek(_ first: Day) async -> String? {
        await load("meals", [.init(name: "from", value: first.text), .init(name: "to", value: first.adding(6).text)], isThere: weeks[first] != nil) { (new: [Meal]) in
            if weeks[first] != new { weeks[first] = new }
        }
    }

    func needs(from: Day, to: Day) async -> ([String]?, String?) {
        var found: [String]?
        let problem = await load("meals/needs", [.init(name: "from", value: from.text), .init(name: "to", value: to.text)], isThere: true) { (new: [String]) in found = new }
        return (found, problem)
    }

    // MARK: - pin board

    func loadPosts() async -> String? {
        await load("posts", isThere: posts != nil) { (new: PostPage) in
            // older posts that were loaded stay
            let older = (posts ?? []).filter { old in new.posts.last.map { old.id < $0.id } ?? false }
            if older.isEmpty { hasMorePosts = new.more }
            let all = new.posts + older
            if posts != all { posts = all }
        }
    }

    func loadOlderPosts() async -> String? {
        guard let last = posts?.last else { return nil }
        var page: PostPage?
        let problem = await load("posts", [.init(name: "before", value: String(last.id))], isThere: true) { (new: PostPage) in page = new }
        if let page {
            posts = (posts ?? []) + page.posts.filter { new in !(posts ?? []).contains { $0.id == new.id } }
            hasMorePosts = page.more
        }
        return problem
    }

    func post(_ id: Int64) -> Post? { posts?.first { $0.id == id } ?? home?.posts.first { $0.id == id } }

    func loadPost(_ id: Int64) async -> String? { await load("posts/\(id)", isThere: true) { (new: Post) in take(new) } }

    /// Likes and comments: the server answers the post.
    func changePost(_ work: @escaping (FamilyClient, String) async throws -> Post) async -> String? {
        guard let root else { return nil }
        return await attempt { take(try await work($0, root)) }
    }

    private func take(_ post: Post) {
        if let index = posts?.firstIndex(where: { $0.id == post.id }) { posts?[index] = post } else { posts = ([post] + (posts ?? [])).sorted { $0.id > $1.id } }
    }

    func deletePost(_ id: Int64) async -> String? {
        let problem = await change { client, root in _ = try await client.data(root + "posts/\(id)", method: "DELETE") }
        if problem == nil { posts?.removeAll { $0.id == id } }
        return problem
    }
}
