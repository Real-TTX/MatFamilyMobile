import Foundation
import MatKit

/// What the app and its widgets keep of one MatFamily on the device: the answers of the server as they came, each under the path it was asked with. They are there at once at the
/// next start and without a network.
struct Kept: Sendable {
    let folder: URL

    init(connection id: String, in root: URL = AppGroup.kept) { folder = root.appendingPathComponent(id, isDirectory: true) }

    private func file(_ path: String) -> URL {
        folder.appendingPathComponent(String(path.map { $0.isLetter || $0.isNumber || $0 == "-" ? $0 : "_" }) + ".json")
    }

    func value<T: Decodable>(_ path: String, as type: T.Type = T.self) -> T? {
        (try? Data(contentsOf: file(path))).flatMap { try? FamilyClient.decoder.decode(T.self, from: $0) }
    }

    func write(_ data: Data, _ path: String) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // not readable while the iPhone was never unlocked since its start; the widgets read it on the locked screen
        try? data.write(to: file(path), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func date(_ path: String) -> Date? { (try? FileManager.default.attributesOfItem(atPath: file(path).path))?[.modificationDate] as? Date }
    func remove(_ path: String) { try? FileManager.default.removeItem(at: file(path)) }
    func forget() { try? FileManager.default.removeItem(at: folder) }

    /// The circle shown last on this device.
    var circleID: Int64? {
        get { value("circle-shown") }
        nonmutating set {
            guard let newValue, let data = try? JSONEncoder().encode(newValue) else { return remove("circle-shown") }
            write(data, "circle-shown")
        }
    }
}
