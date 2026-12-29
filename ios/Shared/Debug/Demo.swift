#if DEBUG
import Foundation

/// `MATFAMILY_DEMO=1|none|two|guest|nocircle|empty|offline|signedout`: the app against a MatFamily in memory, for the pictures and for trying it without a server.
/// `MATFAMILY_SERVER` with `MATFAMILY_TOKEN`: against a real test server.
enum Demo {
    static let host = "family.matfamily.test"

    static func startIfAsked() {
        let environment = ProcessInfo.processInfo.environment
        if let server = environment["MATFAMILY_SERVER"].flatMap({ URL(string: $0) }), let token = environment["MATFAMILY_TOKEN"] {
            return connect(Connection(id: "live", name: "Test", server: server, host: environment["MATFAMILY_HOST"] == "cloud" ? .cloud : .own, account: "admin@example.com", accountName: "Anna"), token)
        }
        guard let demo = environment["MATFAMILY_DEMO"] else {
            if environment["MATFAMILY_RESET"] != nil { Connections.save([]) }
            return
        }
        Connections.save([])
        Connections.currentID = nil
        try? FileManager.default.removeItem(at: AppGroup.kept)
        let server = FakeFamily()
        FakeServerProtocol.register(server, host: host)
        // a server whose code nobody allows
        let waits = FakeFamily()
        waits.pollsUntilAllowed = nil
        FakeServerProtocol.register(waits, host: "waits.matfamily.test")
        guard demo != "none" else { return }
        switch demo {
        case "two": server.change("me") { me in
            me["circles"] = (me["circles"] as! [FakeFamily.Object]) + [["id": 2, "name": "Oma und Opa", "color": "#7a4fc0", "role": "adult", "members": 4]]
        }
        case "guest": server.change("circles/1") { $0["role"] = "guest" }
        case "nocircle": server.noCircle()
        case "empty": server.empty()
        case "offline": server.isOffline = true
        case "signedout": server.isSignedOut = true
        default: break
        }
        connect(Connection(id: host, name: environment["MATFAMILY_DEMO_NAME"] ?? "family.example.com", server: URL(string: "https://\(host)")!, account: "anna@example.com", accountName: "Anna"),
                server.token)
    }

    private static func connect(_ connection: Connection, _ token: String) {
        Connections.setSecret(token, for: connection.id)
        Connections.put(connection)
    }
}
#endif
