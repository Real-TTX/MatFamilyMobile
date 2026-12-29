@testable import MatFamily
import MatKit
import XCTest

@MainActor
final class StoreTests: XCTestCase {
    private var server: TestServer!

    override func setUp() async throws { server = TestServer() }
    override func tearDown() async throws { server.close() }

    func testTheFamilyIsThereAndKeptForTheNextStart() async {
        let store = server.store()
        await store.refresh()
        XCTAssertEqual(store.status, .reached)
        XCTAssertEqual(store.circle?.name, "Familie Berg")
        XCTAssertEqual(store.home?.today, .today)
        XCTAssertFalse(store.home?.now.isEmpty ?? true)
        XCTAssertEqual(store.circle?.members.count, 5)

        // the next start without a network
        server.fake.isOffline = true
        let next = server.store()
        XCTAssertEqual(next.circle?.name, "Familie Berg")
        XCTAssertNotNil(next.home)
        XCTAssertNotNil(next.refreshed)
        await next.refresh()
        XCTAssertEqual(next.status, .offline)
        XCTAssertNotNil(next.home, "what was there stays")
    }

    func testEveryAreaIsReadFromTheAnswersOfTheServer() async {
        let store = server.store()
        await store.refresh()
        for problem in [await store.loadMonth(.today), await store.loadLists(), await store.loadList(1), await store.loadRecipes(), await store.loadRecipe(1),
                        await store.loadWeek(Day.today.firstOfWeek), await store.loadPosts()] { XCTAssertNil(problem) }
        XCTAssertFalse(store.occurrences(on: .today, in: .today).isEmpty)
        XCTAssertEqual(store.lists?.map(\.kind), [.shopping, .tasks, .other])
        XCTAssertEqual(store.list(1)?.items.count, 10)
        XCTAssertEqual(store.recipes?.count, 4)
        XCTAssertEqual(store.recipeDetails[1]?.stepLines.count, 3)
        XCTAssertFalse(store.weeks[Day.today.firstOfWeek]?.isEmpty ?? true)
        XCTAssertEqual(store.posts?.count, 3)
        let lines = await store.lines(of: 1, servings: 8)
        XCTAssertEqual(lines?.first, "500 g Mehl")
        let (event, _) = await store.event(1)
        XCTAssertEqual(event?.rule, "FREQ=WEEKLY;BYDAY=TU,TH")
    }

    func testAnEntryIsCheckedOffWithoutANetworkAndSentLater() async throws {
        let store = server.store()
        await store.refresh()
        _ = await store.loadLists()
        _ = await store.loadList(1)
        let item = try XCTUnwrap(store.list(1)?.items.first { !$0.done })
        let open = try XCTUnwrap(store.lists?.first).open

        server.fake.isOffline = true
        let problem = await store.check(item, done: true)
        XCTAssertNil(problem, "no message: it waits")
        XCTAssertEqual(store.status, .offline)
        XCTAssertTrue(store.isDone(item))
        XCTAssertTrue(store.isWaiting(item))
        XCTAssertEqual(store.lists?.first?.open, open - 1)
        _ = await store.add("Butter", to: 1)
        let butter = try XCTUnwrap(store.list(1)?.items.first { $0.text == "Butter" })
        XCTAssertLessThan(butter.id, 0)
        // bought before the server heard that it is wanted
        _ = await store.check(butter, done: true)
        XCTAssertEqual(store.pending.count, 2)

        // the app was closed in the supermarket
        let next = server.store()
        XCTAssertEqual(next.pending.count, 2)
        server.fake.isOffline = false
        await next.refresh()
        XCTAssertTrue(next.pending.isEmpty)
        _ = await next.loadList(1)
        XCTAssertEqual(next.list(1)?.items.first { $0.id == item.id }?.done, true)
        XCTAssertEqual(next.list(1)?.items.first { $0.text == "Butter" }?.done, true)
        XCTAssertEqual(server.fake.requests.filter { $0.hasSuffix("/check") }.count, 2)
    }

    func testCheckingTwiceSendsNothingTwice() {
        var pending: [PendingChange] = []
        let item = ListItem(id: 5, listId: 1, text: "Milch", quantity: nil, aisle: 0, aisleName: nil, notes: nil, assignee: nil, due: nil, dueTime: nil, rule: nil, ruleText: nil, done: false, doneAt: nil)
        pending.check(item, done: true, circle: 1)
        pending.check(item, done: false, circle: 1)
        XCTAssertEqual(pending.count, 1)
        XCTAssertEqual(pending.done(5), false)
    }

    func testWhatTheServerRefusesIsDroppedAndSaid() async {
        let store = server.store()
        await store.refresh()
        let gone = ListItem(id: 999, listId: 1, text: "x", quantity: nil, aisle: 0, aisleName: nil, notes: nil, assignee: nil, due: nil, dueTime: nil, rule: nil, ruleText: nil, done: false, doneAt: nil)
        let problem = await store.check(gone, done: true)
        XCTAssertNotNil(problem)
        XCTAssertTrue(store.pending.isEmpty)
        XCTAssertEqual(store.status, .reached)
    }

    func testAWrongFieldIsSaidWithTheWordsOfTheServer() async {
        let store = server.store()
        await store.refresh()
        let problem = await store.change { client, root in _ = try await client.data(root + "events", method: "POST", ["title": "", "start": "2027-01-04"]) }
        XCTAssertEqual(problem, "Bitte dieses Feld ausfüllen.")
        XCTAssertEqual(store.status, .reached)
    }

    func testSignedOutIsSaid() async {
        server.fake.isSignedOut = true
        let store = server.store()
        await store.refresh()
        XCTAssertEqual(store.status, .signedOut)
    }

    func testAPersonWithoutACircleMakesOne() async {
        server.fake.noCircle()
        let store = server.store()
        await store.refresh()
        XCTAssertEqual(store.me?.circles.isEmpty, true)
        XCTAssertNil(store.circleID)
        let problem = await store.enter { try await $0.ask("circles", method: "POST", ["name": "Neu", "color": "#b0506e"]) }
        XCTAssertNil(problem)
        XCTAssertEqual(store.circle?.name, "Neu")
    }

    func testTheDeviceSignsInAndIsForgotten() async throws {
        let signIn = try await FamilyClient.signIn(at: server.url, host: .own, deviceName: "iPhone")
        XCTAssertEqual(signIn.code, "KRTM-4821")
        XCTAssertEqual(signIn.page?.host(), "family.example.com")
        let pass = try await signIn.wait()
        XCTAssertEqual(pass.secret, server.fake.token)
        XCTAssertEqual(pass.account, "anna@example.com")

        let store = server.store()
        await store.refresh()
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.kept.folder.path))
        store.forget()
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.kept.folder.path))
    }

    func testTheSameFamilyInMatCloud() async throws {
        let signIn = try await FamilyClient.signIn(at: server.url, host: .cloud, deviceName: "iPhone")
        XCTAssertEqual(signIn.page?.host(), "matcloud.info")
        let pass = try await signIn.wait()
        XCTAssertEqual([pass.account, pass.accountName, pass.secret], ["anna@example.com", "Anna", server.fake.token])

        let connection = Connection(name: Connection.suggestedName(server: Host.cloudAddress, host: pass.host), server: server.url, host: pass.host, account: pass.account)
        XCTAssertEqual(connection.name, "MatCloud")
        let client = FamilyClient(server: server.url, host: connection.host, secret: pass.secret)
        let store = FamilyStore(connection: connection, client: client, folder: server.folder)
        await store.refresh()
        XCTAssertEqual(store.status, .reached)
        try await client.signOut()
        XCTAssertEqual(server.fake.requests.last, "POST /api/v1/devices/logout")
        XCTAssertFalse(server.fake.requests.contains { $0.contains("device/") }, "MatCloud has its own sign-in")
    }

    func testAMatCloudWithoutMatFamilyIsSaid() async {
        server.fake.knowsMatFamily = false
        do {
            _ = try await FamilyClient.signIn(at: server.url, host: .cloud, deviceName: "iPhone")
            XCTFail("signed in")
        } catch {
            XCTAssertTrue(error is CloudWithoutMatFamily)
            XCTAssertNotNil(ErrorText.connecting(error, to: server.url, service: "MatCloud"))
        }
    }

    func testAConnectionFromBeforeMatCloudIsOneToAnOwnMatFamily() throws {
        let old = #"{"id":"1","name":"family.example.com","server":"https://family.example.com","account":"anna@example.com"}"#
        XCTAssertEqual(try JSONDecoder().decode(Connection.self, from: Data(old.utf8)).host, .own)
        let cloud = Connection(name: "MatCloud", server: Host.cloudAddress, host: .cloud, account: "anna@example.com")
        XCTAssertEqual(try JSONDecoder().decode(Connection.self, from: JSONEncoder().encode(cloud)).host, .cloud)
    }

    func testPhotosAreMadeSmallerAndKept() async throws {
        let store = server.store()
        await store.refresh()
        await store.photos.load(3, side: 300, with: store.client)
        let image = try XCTUnwrap(store.photos.picture(3, side: 300))
        XCTAssertLessThanOrEqual(max(image.size.width * image.scale, image.size.height * image.scale), 300)
        server.fake.isOffline = true
        let next = server.store()
        await next.photos.load(3, side: 300, with: next.client)
        XCTAssertNotNil(next.photos.picture(3, side: 300))
    }

    func testTheWidgetsShowTheSameAndKnowWhatWaits() async throws {
        let store = server.store()
        await store.refresh()
        _ = await store.loadLists()
        _ = await store.loadList(1)
        var board = await FamilyBoard.load(server.connection, client: server.client, folder: server.folder)
        XCTAssertEqual(board.reach, .reached)
        XCTAssertEqual(board.shopping?.list.kind, .shopping)
        let open = board.open.count
        XCTAssertEqual(board.events(at: ClockTime(minutes: 0).on(.today)).count, store.home?.now.count)
        XCTAssertTrue(board.events(at: ClockTime(minutes: 23 * 60 + 59).on(.today)).allSatisfy { $0.startTime == nil || $0.end > .today })

        server.fake.isOffline = true
        _ = await store.check(try XCTUnwrap(board.open.first), done: true)
        board = await FamilyBoard.load(server.connection, client: server.client, folder: server.folder)
        XCTAssertEqual(board.reach, .offline)
        XCTAssertEqual(board.open.count, open - 1)
    }
}
