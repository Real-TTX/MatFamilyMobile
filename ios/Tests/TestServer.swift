@testable import MatFamily
import Foundation
import XCTest

/// A MatFamily in memory at an address of its own, with a client that has its key.
final class TestServer {
    let fake = FakeFamily()
    let url: URL
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    init() {
        let host = UUID().uuidString.lowercased() + ".matfamily.test"
        url = URL(string: "https://\(host)")!
        FakeServerProtocol.register(fake, host: host)
    }

    var client: FamilyClient { FamilyClient(server: url, secret: fake.token) }
    var connection: Connection { Connection(id: url.host()!, name: "Test", server: url, account: "anna@example.com") }

    @MainActor func store() -> FamilyStore { FamilyStore(connection: connection, client: client, folder: folder) }

    func close() {
        FakeServerProtocol.unregister(host: url.host()!)
        try? FileManager.default.removeItem(at: folder)
    }
}
