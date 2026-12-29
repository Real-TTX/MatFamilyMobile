import MatKit
import SwiftUI

/// Not connected: the welcome; else the pages of the MatFamily shown – tabs on the phone, a sidebar on a wide screen.
struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        #if DEBUG
        if ProcessInfo.processInfo.environment["MATFAMILY_WIDGET_GALLERY"] == "1" {
            WidgetGallery(store: model.current)
        } else if ProcessInfo.processInfo.environment["MATFAMILY_NARROW"] == "1" {
            // the screenshots of a narrow window on the iPad (Slide Over, a third of the screen): XCUITest cannot make one
            content.environment(\.horizontalSizeClass, .compact)
        } else {
            content
        }
        #else
        content
        #endif
    }

    @ViewBuilder
    private var content: some View {
        @Bindable var model = model
        if let store = model.current {
            // a new sign-in makes a new store: a page would go on with the old one, for which nobody is signed in
            MainView(store: store)
                .id(ObjectIdentifier(store))
                .sheet(item: $model.reconnecting) { connection in
                    SignInView(host: connection.host, address: connection.serverURL) { model.reconnecting = nil }
                }
        } else {
            WelcomeView()
        }
    }
}

struct MainView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @WideLayout private var wide
    let store: FamilyStore

    var body: some View {
        Group {
            if store.me?.circles.isEmpty == true {
                FirstCirclePage(store: store)
            } else if wide {
                split
            } else {
                tabs
            }
        }
        .every(120) { await store.refresh() }
        // the server says when somebody of the family changed something
        .task(id: phase) {
            guard phase != .background, let client = store.client else { return }
            while !Task.isCancelled {
                try? await client.listen { await store.refresh() }
                try? await Task.sleep(for: .seconds(15))
            }
        }
    }

    private var tabs: some View {
        @Bindable var model = model
        return TabView(selection: Binding(get: { MainTab.onPhone.contains(model.tab) ? model.tab : .today }, set: { model.tab = $0 })) {
            ForEach(MainTab.onPhone) { tab in
                TabPage(tab: tab, store: store)
                    .tabItem { Label(tab.title, systemImage: tab.symbol) }
                    .tag(tab)
            }
        }
    }

    private var split: some View {
        NavigationSplitView {
            Sidebar(store: store)
        } detail: {
            TabPage(tab: model.tab, store: store)
                .id(model.tab)
        }
    }
}

/// One area with the pages opened from it.
private struct TabPage: View {
    @Environment(AppModel.self) private var model
    @WideLayout private var wide
    let tab: MainTab
    let store: FamilyStore

    var body: some View {
        // beside the sidebar a page that is left empties its path on the way out: the pages opened stay for the next time
        NavigationStack(path: Binding(get: { model.paths[tab] ?? [] }, set: { if model.tab == tab || !wide { model.paths[tab] = $0 } })) {
            Group {
                switch tab {
                case .today: TodayPage(store: store)
                case .calendar: CalendarPage(store: store)
                case .lists: ListsPage(store: store)
                case .meals: MealsPage(store: store)
                case .recipes: RecipesPage(store: store)
                case .board: BoardPage(store: store)
                case .family: FamilyPage(store: store)
                case .settings: SettingsView()
                }
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .list(let id): ListPage(store: store, id: id).matPushedPage()
                case .event(let id, let day): EventPage(store: store, id: id, day: day).matPushedPage()
                case .recipe(let id): RecipePage(store: store, id: id).matPushedPage()
                case .post(let id): PostPageView(store: store, id: id).matPushedPage()
                case .recipes: RecipesPage(store: store).matPushedPage()
                case .family: FamilyPage(store: store).matPushedPage()
                case .settings: SettingsView().matPushedPage()
                }
            }
        }
    }
}

private struct Sidebar: View {
    @Environment(AppModel.self) private var model
    let store: FamilyStore

    var body: some View {
        List(selection: Binding<MainTab?>(get: { model.tab }, set: { if let tab = $0 { model.tab = tab } })) {
            Section { ForEach([MainTab.today, .calendar, .lists, .meals, .recipes, .board]) { row($0) } }
            Section { ForEach([MainTab.family, .settings]) { row($0) } }
        }
        .matSidebar(fill: FamilyTheme.fill, symbols: FamilyTheme.text)
        .navigationTitle(Text(verbatim: "MatFamily"))
    }

    private func row(_ tab: MainTab) -> some View {
        Label(tab.title, systemImage: tab.symbol)
            .tag(tab)
            .accessibilityIdentifier("sidebar.\(tab.rawValue)")
    }
}

/// Which circle is shown, for who is in several.
struct CircleSwitcher: ToolbarContent {
    @Environment(AppModel.self) private var model
    let store: FamilyStore

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            if let circles = store.me?.circles, circles.count > 1 {
                Menu {
                    Picker("Circle", selection: Binding(get: { store.circleID ?? 0 }, set: { model.selectCircle($0) })) {
                        ForEach(circles) { Text(verbatim: $0.name).tag($0.id) }
                    }
                } label: {
                    Label("Circle", systemImage: "arrow.left.arrow.right")
                }
                .accessibilityIdentifier("switcher")
            }
        }
    }
}
