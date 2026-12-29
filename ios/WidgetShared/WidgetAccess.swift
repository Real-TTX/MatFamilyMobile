import Foundation
import MatKit

/// What the app shares with its widgets.
enum AppGroup {
    static let identifier = "group.info.schmoldt.matfamily"

    static var defaults: UserDefaults { UserDefaults(suiteName: identifier) ?? .standard }

    /// A folder both can read; the app's own where the group is not granted (a build signed to run locally). Not a cache: what was checked off without a network waits in it.
    static var kept: URL {
        (FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier)?.appendingPathComponent("Library/Application Support", isDirectory: true) ?? .applicationSupportDirectory)
            .appendingPathComponent("MatFamily", isDirectory: true)
    }
}

/// The connection the widgets show – the one shown in the app – with a copy of its key. The widgets ask MatFamily themselves: what they say is true also when nobody opened the
/// app for days.
enum WidgetAccess {
    private static let connectionKey = "widget.connection"
    private static let keychain = KeychainStore(service: "info.schmoldt.matfamily.widgets", accessGroup: AppGroup.identifier, accessible: .afterFirstUnlockThisDeviceOnly)

    static var connection: Connection? {
        AppGroup.defaults.data(forKey: connectionKey).flatMap { try? JSONDecoder().decode(Connection.self, from: $0) }
    }

    static func secret(of connection: Connection) -> String? { keychain.read(connection.id) }

    /// Hands a connection over; nil: there is none any more. True: the widgets have something else to show now.
    static func publish(_ new: Connection?, secret: String?) -> Bool {
        let old = connection
        if let old, old.id != new?.id { keychain.delete(old.id) }
        guard let new else {
            AppGroup.defaults.removeObject(forKey: connectionKey)
            return old != nil
        }
        // without a key the phone was perhaps not unlocked yet: the one handed over before stays
        let isNewKey = secret != nil && secret != keychain.read(new.id)
        if isNewKey, let secret { keychain.write(secret, account: new.id) }
        if new != old, let data = try? JSONEncoder().encode(new) { AppGroup.defaults.set(data, forKey: connectionKey) }
        return isNewKey || new != old
    }
}

/// Where a tap on a widget or a reminder leads: matfamily://today, matfamily://list?id=1, matfamily://event?id=5&date=2026-12-29.
enum FamilyLink: Equatable {
    case today, calendar
    case list(Int64)
    case event(Int64, Day)

    static let scheme = "matfamily"

    func url(connection: String?) -> URL {
        var parts = URLComponents()
        parts.scheme = Self.scheme
        var query = connection.map { [URLQueryItem(name: "connection", value: $0)] } ?? []
        switch self {
        case .today: parts.host = "today"
        case .calendar: parts.host = "calendar"
        case .list(let id):
            parts.host = "list"
            query.append(URLQueryItem(name: "id", value: String(id)))
        case .event(let id, let day):
            parts.host = "event"
            query += [URLQueryItem(name: "id", value: String(id)), URLQueryItem(name: "date", value: day.text)]
        }
        parts.queryItems = query.isEmpty ? nil : query
        return parts.url!
    }

    static func read(_ url: URL) -> (link: FamilyLink, connection: String?)? {
        guard url.scheme?.lowercased() == scheme, let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        func value(_ name: String) -> String? { parts.queryItems?.first { $0.name == name }?.value }
        let id = value("id").flatMap { Int64($0) }
        let link: FamilyLink
        switch parts.host {
        case "today": link = .today
        case "calendar": link = .calendar
        case "list":
            guard let id else { return nil }
            link = .list(id)
        case "event":
            guard let id, let day = value("date").flatMap({ Day($0) }) else { return nil }
            link = .event(id, day)
        default: return nil
        }
        return (link, value("connection"))
    }
}
