import Foundation
import MatKit
import os

/// Where a family is kept: a MatFamily of its own, or MatCloud, whose app MatFamily is.
enum Host: Hashable, Sendable {
    case own, cloud

    /// The address of MatCloud.
    static let cloudAddress = URL(string: "https://matcloud.info")!

    /// What answers at the address, for the person.
    var title: String { self == .cloud ? "MatCloud" : "MatFamily" }
}

/// A MatFamily the app works with: its address and whose it is. The key of this device is in the keychain, never in this record.
struct Connection: Codable, Identifiable, Hashable, Sendable {
    let id: String
    /// What the person calls it; the host by default.
    var name: String
    var server: String
    var account: String
    var accountName: String?
    /// Nil in the connections of before the app knew MatCloud.
    private var isCloud: Bool?

    var host: Host { isCloud == true ? .cloud : .own }

    init(id: String = UUID().uuidString.lowercased(), name: String, server: URL, host: Host = .own, account: String, accountName: String? = nil) {
        self.id = id
        self.name = name
        self.server = server.absoluteString
        self.account = account
        self.accountName = accountName
        isCloud = host == .cloud ? true : nil
    }

    var serverURL: URL? { URL(string: server) }
    /// The address as it is shown.
    var address: String { serverURL.map(MatServer.display) ?? server }

    static func suggestedName(server: URL, host: Host) -> String {
        host == .cloud && MatServer.same(server, Host.cloudAddress) ? host.title : server.host() ?? MatServer.display(server)
    }
}

/// The connections (UserDefaults) and their keys (keychain).
enum Connections {
    private static let key = "connections"
    private static let currentKey = "connections.current"
    /// Lists this version could not read when it had to write a new one, each as it was.
    private static let unreadableKey = "connections.unreadable"
    private static let keychain = KeychainStore(service: "info.schmoldt.matfamily")

    static func all(in defaults: UserDefaults = .standard) -> [Connection] {
        #if DEBUG
        if let memory { return memory }
        #endif
        return defaults.data(forKey: key).flatMap { try? JSONDecoder().decode([Connection].self, from: $0) } ?? []
    }

    static func save(_ list: [Connection], in defaults: UserDefaults = .standard) {
        #if DEBUG
        if memory != nil {
            memory = list
            return
        }
        #endif
        if let old = defaults.data(forKey: key), (try? JSONDecoder().decode([Connection].self, from: old)) == nil {
            defaults.set((defaults.array(forKey: unreadableKey) as? [Data] ?? []) + [old], forKey: unreadableKey)
        }
        if let data = try? JSONEncoder().encode(list) { defaults.set(data, forKey: key) }
    }

    /// Adds a connection or replaces the one with its id.
    static func put(_ connection: Connection) {
        var list = all()
        if let index = list.firstIndex(where: { $0.id == connection.id }) { list[index] = connection } else { list.append(connection) }
        save(list)
    }

    /// Removes a connection and its key.
    static func remove(_ id: String) {
        save(all().filter { $0.id != id })
        #if DEBUG
        if memory != nil {
            secrets.withLock { $0[id] = nil }
            return
        }
        #endif
        keychain.delete(account(id))
    }

    /// The connection shown.
    static var currentID: String? {
        get { UserDefaults.standard.string(forKey: currentKey) }
        set { UserDefaults.standard.set(newValue, forKey: currentKey) }
    }

    // MARK: - the key of this device

    private static func account(_ id: String) -> String { "secret.\(id)" }

    static func setSecret(_ secret: String, for id: String) {
        #if DEBUG
        if memory != nil {
            secrets.withLock { $0[id] = secret }
            return
        }
        #endif
        keychain.write(secret, account: account(id))
    }

    /// Nil: there is none, or the iPhone was not unlocked since its start and nothing can be read yet.
    static func secret(of id: String) -> String? {
        #if DEBUG
        if memory != nil { return secrets.withLock { $0[id] } }
        #endif
        return keychain.read(account(id))
    }

    // MARK: - tests

    #if DEBUG
    /// The connections of a test, which nobody writes down: the tours and the unit tests neither use nor change what the simulator has.
    static var memory: [Connection]? {
        get { inMemory.withLock { $0 } }
        set { inMemory.withLock { $0 = newValue } }
    }

    private static let secrets = OSAllocatedUnfairLock<[String: String]>(initialState: [:])
    private static let inMemory = OSAllocatedUnfairLock<[Connection]?>(initialState: {
        let environment = ProcessInfo.processInfo.environment
        let isTest = environment["XCTestConfigurationFilePath"] != nil || ["MATFAMILY_RESET", "MATFAMILY_DEMO", "MATFAMILY_SERVER"].contains { environment[$0] != nil }
        return isTest ? [] : nil
    }())
    #endif
}
