import MatKit
import SwiftUI
import UserNotifications
import WidgetKit

@main
struct FamilyApp: App {
    @Environment(\.scenePhase) private var phase
    @State private var model = AppModel.shared

    init() { UNUserNotificationCenter.current().delegate = ReminderTaps.shared }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .tint(FamilyTheme.text)
                .modifier(DebugAppearance())
                .onOpenURL { model.follow($0) }
        }
        .onChange(of: phase) { _, phase in
            if phase == .active { model.becameActive() }
            // what the person did here
            if phase == .background { WidgetCenter.shared.reloadAllTimelines() }
        }
    }
}

/// The areas of the app: five are the tabs of the phone, all of them the rows of the sidebar on the iPad.
enum MainTab: String, CaseIterable, Identifiable {
    case today, calendar, lists, meals, recipes, board, family, settings

    static let onPhone: [MainTab] = [.today, .calendar, .lists, .meals, .board]

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: String(localized: "Today")
        case .calendar: String(localized: "Calendar")
        case .lists: String(localized: "Lists")
        case .meals: String(localized: "Meals")
        case .recipes: String(localized: "Recipes")
        case .board: String(localized: "Board")
        case .family: String(localized: "Family")
        case .settings: String(localized: "Settings")
        }
    }

    var symbol: String {
        switch self {
        case .today: "sun.max"
        case .calendar: "calendar"
        case .lists: "checklist"
        case .meals: "fork.knife"
        case .recipes: "book"
        case .board: "photo.on.rectangle.angled"
        case .family: "person.2"
        case .settings: "gearshape"
        }
    }
}

/// A page opened on a stack.
enum Route: Hashable {
    case list(Int64)
    case event(Int64, Day)
    case recipe(Int64)
    case post(Int64)
    /// On the phone these are pages; the iPad has rows for them.
    case recipes, family, settings
}

/// The connections, the one shown with its store and where the person is.
@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    private(set) var connections: [Connection] = []
    private(set) var currentID: String?
    private(set) var stores: [String: FamilyStore] = [:]
    var tab = MainTab.today
    /// The pages opened on each tab.
    var paths: [MainTab: [Route]] = [:]
    /// The connection the person connects again: its sheet lies over everything.
    var reconnecting: Connection?
    @ObservationIgnored private let makeStore: @MainActor (Connection) -> FamilyStore

    var current: FamilyStore? { currentID.flatMap { stores[$0] } }

    init(makeStore: @escaping @MainActor (Connection) -> FamilyStore = { FamilyStore(connection: $0) }) {
        #if DEBUG
        Demo.startIfAsked()
        #endif
        self.makeStore = makeStore
        reload()
    }

    /// The connections as they are stored, a store for each.
    func reload() {
        connections = Connections.all().filter { $0.serverURL != nil }
        for connection in connections {
            if let store = stores[connection.id] { store.renamed(to: connection) } else { stores[connection.id] = makeStore(connection) }
        }
        stores = stores.filter { id, _ in connections.contains { $0.id == id } }
        if currentID == nil { currentID = Connections.currentID }
        if !connections.contains(where: { $0.id == currentID }) {
            currentID = connections.first?.id
            Connections.currentID = currentID
        }
        shareWithWidgets()
    }

    /// The widgets show the MatFamily shown here.
    private func shareWithWidgets() {
        #if DEBUG
        // the connections of a test are nobody's
        if Connections.memory != nil { return }
        #endif
        let connection = connections.first { $0.id == currentID }
        if WidgetAccess.publish(connection, secret: connection.flatMap { Connections.secret(of: $0.id) }) { WidgetCenter.shared.reloadAllTimelines() }
    }

    /// A tap on a widget or on a reminder.
    func follow(_ url: URL) {
        guard let (link, connection) = FamilyLink.read(url) else { return }
        // a widget can be older than the connections: one that is gone leads nowhere
        if let connection {
            guard connections.contains(where: { $0.id == connection }) else { return }
            select(connection)
        }
        switch link {
        case .today: show(.today)
        case .calendar: show(.calendar)
        case .list(let id): show(.lists, .list(id))
        case .event(let id, let day): show(.calendar, .event(id, day))
        }
    }

    func show(_ tab: MainTab, _ route: Route? = nil) {
        self.tab = tab
        paths[tab] = route.map { [$0] } ?? []
    }

    func select(_ id: String) {
        guard id != currentID, connections.contains(where: { $0.id == id }) else { return }
        currentID = id
        Connections.currentID = id
        shareWithWidgets()
        paths = [:]
        refresh()
    }

    /// Another circle: the pages opened belong to the one before.
    func selectCircle(_ id: Int64) {
        paths = [:]
        Task {
            await current?.select(id)
            await Reminders.plan(for: current)
        }
    }

    /// A sign-in: a new connection, or the one to that server and account gets the new key.
    func connected(_ pass: SignInPass) {
        let existing = connections.first { connection in
            connection.host == pass.host && connection.account.caseInsensitiveCompare(pass.account) == .orderedSame && connection.serverURL.map { MatServer.same($0, pass.server) } == true
        }
        var connection = existing ?? Connection(name: Connection.suggestedName(server: pass.server, host: pass.host), server: pass.server, host: pass.host, account: pass.account)
        // the key belongs to the address that gave it
        connection.server = pass.server.absoluteString
        connection.accountName = pass.accountName
        let old = stores[connection.id]?.client
        Connections.setSecret(pass.secret, for: connection.id)
        Connections.put(connection)
        stores[connection.id] = nil
        reload()
        // the key before it is of no use to anybody
        if let old, old.secret != pass.secret { Task { try? await old.signOut() } }
        if currentID == connection.id { refresh() } else { select(connection.id) }
        if existing == nil { show(.today) }
    }

    func rename(_ id: String, to name: String) {
        guard var connection = connections.first(where: { $0.id == id }), let server = connection.serverURL else { return }
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        connection.name = name.isEmpty ? Connection.suggestedName(server: server, host: connection.host) : name
        Connections.put(connection)
        reload()
    }

    /// Forgets a connection, with everything the device kept of it; its key ends on the server, if that can be reached.
    func disconnect(_ id: String) {
        if let client = stores[id]?.client { Task { try? await client.signOut() } }
        stores[id]?.forget()
        Connections.remove(id)
        if id == currentID {
            currentID = nil
            paths = [:]
            tab = .today
        }
        reload()
        refresh()
    }

    func becameActive() {
        reload()
        refresh()
    }

    private func refresh() {
        Task {
            await current?.refresh()
            await Reminders.plan(for: current)
        }
    }

    /// Goes to a page of the app on the tab the person is on.
    func go(_ route: Route) { paths[tab, default: []].append(route) }
}

/// What the person chose for this device.
enum Preferences {
    static let remindsKey = "reminds"
    static var reminds: Bool { UserDefaults.standard.object(forKey: remindsKey) as? Bool ?? true }
}

/// `MATFAMILY_APPEARANCE=dark|light` (DEBUG, the screenshots): the appearance whatever the simulator is set to.
struct DebugAppearance: ViewModifier {
    func body(content: Content) -> some View {
        #if DEBUG
        switch ProcessInfo.processInfo.environment["MATFAMILY_APPEARANCE"] {
        case "dark": content.preferredColorScheme(.dark)
        case "light": content.preferredColorScheme(.light)
        default: content
        }
        #else
        content
        #endif
    }
}
