import Foundation
import MatKit

/// Everything the app asks a MatFamily for (docs/APP-API.md of MatFamily): the same calls at a MatFamily of its own and in MatCloud, only their address and the sign-in differ.
struct FamilyClient: Sendable {
    /// The app as MatFamily knows it.
    static let clientID = "matfamily-ios"
    /// MatFamily as MatCloud knows it.
    static let cloudApp = "family"
    static let userAgent = "MatFamily/\(version) (ios)"
    private static let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"

    static func root(at host: Host) -> String { host == .cloud ? "api/v1/family" : "api/apps/v1" }

    let server: URL
    var host = Host.own
    let secret: String
    var session: URLSession = FamilySession.shared

    private var client: MatClient { MatClient(baseURL: server.appendingPathComponent(Self.root(at: host)), token: secret, session: session) }

    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        // .NET writes up to seven digits of a second, and none when they are zero
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            guard let date = ISODate.parse(text) else { throw DecodingError.dataCorruptedError(in: container, debugDescription: "no date: \(text)") }
            return date
        }
        return decoder
    }()

    /// The answer as it came: what is shown is also kept for the next start and for the way without a network.
    func data(_ path: String, _ query: [URLQueryItem] = [], method: String = "GET", _ body: JSONValue? = nil) async throws -> Data {
        try await client.send(client.request(path, method: method, query: query, json: body?.encoded())).0
    }

    func ask<T: Decodable>(_ path: String, _ query: [URLQueryItem] = [], method: String = "GET", _ body: JSONValue? = nil, as type: T.Type = T.self) async throws -> T {
        try Self.decoder.decode(T.self, from: await data(path, query, method: method, body))
    }

    /// A form with pictures.
    func upload<T: Decodable>(_ path: String, method: String = "POST", _ form: FormBody, as type: T.Type = T.self) async throws -> T {
        var request = client.request(path, method: method)
        request.setValue(form.contentType, forHTTPHeaderField: "Content-Type")
        request.httpBody = form.data
        request.timeoutInterval = 120
        return try Self.decoder.decode(T.self, from: await client.send(request).0)
    }

    func photo(_ id: Int64) async throws -> Data { try await data("photos/\(id)") }

    func signOut() async throws {
        if host == .cloud { return try await MatCloudClient(server: server, token: secret, userAgent: Self.userAgent, session: session).logout() }
        _ = try await data("device/logout", method: "POST")
    }

    /// Hears every change somebody makes in a circle of the person, until the connection ends.
    func listen(_ changed: @Sendable () async -> Void) async throws {
        var request = client.request("live")
        // a word comes at least every 25 seconds
        request.timeoutInterval = 60
        let (bytes, response) = try await session.bytes(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        for try await line in bytes.lines where line == "event: changed" { await changed() }
    }

    // MARK: - signing in

    /// Begins the sign-in of this device: the server gives a code, the person allows it in the browser.
    static func signIn(at server: URL, host: Host, deviceName: String, session: URLSession = FamilySession.shared) async throws -> BrowserSignIn {
        if host == .cloud { return try await signInAtCloud(server, deviceName: deviceName, session: session) }
        let client = MatClient(baseURL: server.appendingPathComponent(root(at: .own)), token: nil, session: session)
        let start = try await DeviceSignIn.start(client, app: clientID, deviceName: deviceName)
        return BrowserSignIn(server: server, code: start.userCode, page: start.page) {
            let pass = try await DeviceSignIn.waitForToken(client, start: start)
            // the name people see can change and be there twice, the address they sign in with is theirs
            let me: Me? = try? await FamilyClient(server: server, secret: pass.token, session: session).ask("me")
            return SignInPass(server: server, host: .own, account: me?.person.email ?? pass.accountName ?? "", accountName: pass.accountName, secret: pass.token)
        }
    }

    private static func signInAtCloud(_ server: URL, deviceName: String, session: URLSession) async throws -> BrowserSignIn {
        let client = MatCloudClient(server: server, token: nil, userAgent: userAgent, session: session)
        let start: CloudLinkStart
        do {
            start = try await client.startLink(app: cloudApp, deviceName: deviceName, appVersion: version)
        } catch let error as MatAPIError where error.field == "app" {
            throw CloudWithoutMatFamily()
        }
        return BrowserSignIn(server: server, code: start.code, page: start.page) {
            let login = try await client.waitForLink(start)
            let name = login.account.displayName
            return SignInPass(server: server, host: .cloud, account: login.account.userName, accountName: name.isEmpty ? nil : name, secret: login.token)
        }
    }
}

/// A MatCloud from before MatFamily.
struct CloudWithoutMatFamily: Error {}

/// A sign-in that waits for the person in the browser.
struct BrowserSignIn: Sendable {
    let server: URL
    let code: String
    /// Nil: the server named no address a browser can open.
    let page: URL?
    /// Waits until the person allowed this device.
    let wait: @Sendable () async throws -> SignInPass
}

/// What a sign-in gave: whose it is and the key of this device.
struct SignInPass: Sendable {
    let server: URL
    let host: Host
    let account: String
    let accountName: String?
    let secret: String
}

/// A form with fields and pictures (multipart/form-data): a post has several pictures, which MatKit's body for one file cannot carry.
struct FormBody: Sendable {
    private let boundary = "MatFamily-" + UUID().uuidString
    private var parts = Data()

    var contentType: String { "multipart/form-data; boundary=\(boundary)" }
    var data: Data { parts + Data("--\(boundary)--\r\n".utf8) }

    mutating func add(_ name: String, _ value: String) {
        parts.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8))
    }

    mutating func add(_ name: String, jpeg: Data) {
        parts.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"; filename=\"photo.jpg\"\r\nContent-Type: image/jpeg\r\n\r\n".utf8))
        parts.append(jpeg)
        parts.append(Data("\r\n".utf8))
    }
}

/// The session of every request to a server.
enum FamilySession {
    static let shared: URLSession = {
        let configuration = URLSessionConfiguration.default
        // the family changes things behind the app's back; the app keeps the last state itself
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpCookieStorage = nil
        configuration.timeoutIntervalForRequest = 30
        #if DEBUG
        configuration.protocolClasses = [FakeServerProtocol.self] + (configuration.protocolClasses ?? [])
        #endif
        return URLSession(configuration: configuration)
    }()
}
