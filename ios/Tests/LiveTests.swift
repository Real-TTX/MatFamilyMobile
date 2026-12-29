@testable import MatFamily
import XCTest

/// Against a real MatFamily with the sample family (MatFamily `tests/e2e/seed.mjs`): `MATFAMILY_SERVER` and `MATFAMILY_TOKEN` (`scripts/test-token.mjs`); left out without them.
/// `MATFAMILY_HOST=cloud`: the server is a MatCloud, the token the one of a device of the app `family`.
@MainActor
final class LiveTests: XCTestCase {
    private var client: FamilyClient!
    private let host: Host = ProcessInfo.processInfo.environment["MATFAMILY_HOST"] == "cloud" ? .cloud : .own
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    override func setUp() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let server = environment["MATFAMILY_SERVER"].flatMap({ URL(string: $0) }), let token = environment["MATFAMILY_TOKEN"] else { throw XCTSkip("no server") }
        client = FamilyClient(server: server, host: host, secret: token)
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: folder) }

    func testEveryAreaOfARealServer() async throws {
        let store = FamilyStore(connection: Connection(id: "live", name: "Live", server: client.server, host: host, account: "admin@example.com"), client: client, folder: folder)
        await store.refresh()
        XCTAssertEqual(store.status, .reached)
        for problem in [await store.loadMonth(.today), await store.loadLists(), await store.loadRecipes(), await store.loadWeek(Day.today.firstOfWeek), await store.loadPosts()] { XCTAssertNil(problem) }

        // an event of a series: made, moved on one day, deleted
        let day = Day.today.adding(20)
        var made: EventDetail?
        let problem = await store.change { client, root in
            made = try await client.ask(root + "events", method: "POST", ["title": "iOS", "start": .string(day.text), "startTime": "09:00", "end": .string(day.text), "endTime": "10:00",
                                                                          "rule": .string(Rule(.daily).text), "reminder": 30, "members": []])
        }
        XCTAssertNil(problem)
        let event = try XCTUnwrap(made)
        let upcoming = await store.upcoming(days: 22)
        XCTAssertEqual(upcoming?.events.filter { $0.eventId == event.id }.count, 3)
        let gone = await store.change { client, root in _ = try await client.data(root + "events/\(event.id)", method: "DELETE") }
        XCTAssertNil(gone)

        // a list
        let list = try XCTUnwrap(store.lists?.first { $0.kind == .shopping })
        _ = await store.loadList(list.id)
        let added = await store.add("3 l iOS-Saft", to: list.id)
        XCTAssertNil(added)
        let item = try XCTUnwrap(store.list(list.id)?.items.first { $0.text == "iOS-Saft" })
        XCTAssertEqual(item.quantity, "3 l")
        _ = await store.check(item, done: true)
        XCTAssertEqual(store.list(list.id)?.items.first { $0.id == item.id }?.done, true)
        _ = await store.change { client, root in _ = try await client.data(root + "items/\(item.id)", method: "DELETE") }

        // a post with two photos
        let photo = try XCTUnwrap(Pictures.upload(Data(base64Encoded: DemoData.photos["3"]!)!))
        var form = FormBody()
        form.add("text", "Vom iPhone")
        form.add("photos", jpeg: photo)
        form.add("photos", jpeg: photo)
        var post: Post?
        let posted = await store.change { [form] client, root in post = try await client.upload(root + "posts", form) }
        XCTAssertNil(posted)
        XCTAssertEqual(post?.photos.count, 2)
        let bytes = try await client.photo(try XCTUnwrap(post?.photos.first?.id))
        XCTAssertNotNil(UIImage(data: bytes))
        let id = try XCTUnwrap(post?.id)
        let deleted = await store.deletePost(id)
        XCTAssertNil(deleted)
    }

    func testAChangeIsHeardAtOnce() async throws {
        let heard = expectation(description: "changed")
        heard.assertForOverFulfill = false
        let client = client!
        let listening = Task { try await client.listen { heard.fulfill() } }
        try await Task.sleep(for: .seconds(1))
        // the server says it to the others only: another device of the person counts as one
        let me: Me = try await client.ask("me")
        let other = ProcessInfo.processInfo.environment["MATFAMILY_OTHER_TOKEN"].map { FamilyClient(server: client.server, host: host, secret: $0) }
        guard let other else { throw XCTSkip("no second device") }
        let lists: [FamilyList] = try await other.ask("circles/\(me.current!)/lists")
        let detail: ListDetail = try await other.ask("circles/\(me.current!)/lists/\(lists[0].id)/items", method: "POST", ["text": "Hallo"])
        await fulfillment(of: [heard], timeout: 5)
        listening.cancel()
        let item = try XCTUnwrap(detail.items.first { $0.text == "Hallo" })
        _ = try await other.data("circles/\(me.current!)/items/\(item.id)", method: "DELETE")
    }
}
