#if DEBUG
import Foundation

/// What a server in memory answers: a status with a body – `seconds` long on its way –, or a failure of the network.
enum FakeReply {
    case answer(Int, Data, type: String = "application/json; charset=utf-8", seconds: Double = 0, headers: [String: String] = [:])
    case fail(URLError.Code)

    static func json(_ status: Int, _ value: [String: Any?]) -> FakeReply {
        .answer(status, (try? JSONSerialization.data(withJSONObject: value.compactMapValues { $0 })) ?? Data())
    }

    static func error(_ status: Int, _ message: String, field: String? = nil, current: [String: Any?]? = nil) -> FakeReply {
        json(status, ["message": message, "field": field, "current": current.map { $0.compactMapValues { $0 } }])
    }
}

/// A server in memory (the tests, the demo of the screenshots): it answers the requests to its host.
protocol FakeServer: AnyObject, Sendable {
    func handle(_ request: URLRequest, body: Data) -> FakeReply
}

/// The URLProtocol that sends the requests of `FamilySession` to the servers in memory, by host. Any other host goes over the network as always.
final class FakeServerProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var servers: [String: FakeServer] = [:]
    private static let queue = DispatchQueue(label: "FakeServer", attributes: .concurrent)

    static func register(_ server: FakeServer, host: String) { lock.withLock { servers[host] = server } }
    static func unregister(host: String) { _ = lock.withLock { servers.removeValue(forKey: host) } }
    private static func server(for host: String?) -> FakeServer? { lock.withLock { servers[host ?? ""] } }

    override class func canInit(with request: URLRequest) -> Bool { server(for: request.url?.host()) != nil }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    private let stopLock = NSLock()
    private var isStopped = false

    override func startLoading() {
        guard let server = Self.server(for: request.url?.host()) else {
            client?.urlProtocol(self, didFailWithError: URLError(.cannotFindHost))
            return
        }

        let (request, body) = (request, Self.body(of: request))
        Self.queue.async { [self] in
            switch server.handle(request, body: body) {
            case .fail(let code):
                tell { $0.urlProtocol(self, didFailWithError: URLError(code)) }
            case .answer(let status, let data, let type, let seconds, let headers):
                let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1",
                                               headerFields: headers.merging(["Content-Type": type, "Content-Length": String(data.count)]) { $1 })!
                tell { $0.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed) }
                let pieces = seconds > 0 ? 50 : 1
                for piece in 0..<pieces {
                    if seconds > 0 { Thread.sleep(forTimeInterval: seconds / Double(pieces)) }
                    tell { $0.urlProtocol(self, didLoad: data[data.count * piece / pieces..<data.count * (piece + 1) / pieces]) }
                }
                tell { $0.urlProtocolDidFinishLoading(self) }
            }
        }
    }

    private func tell(_ what: (URLProtocolClient) -> Void) {
        guard !stopLock.withLock({ isStopped }), let client else { return }
        what(client)
    }

    override func stopLoading() { stopLock.withLock { isStopped = true } }

    /// The body of an upload comes as a stream.
    private static func body(of request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var (data, buffer) = (Data(), [UInt8](repeating: 0, count: 65_536))
        while case let read = stream.read(&buffer, maxLength: buffer.count), read > 0 { data.append(buffer, count: read) }
        return data
    }
}
#endif
