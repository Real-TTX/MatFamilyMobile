import MatKit
import SwiftUI

extension View {
    /// The bar of a form, a sheet or a page with a small title on the ground of the page. Since iOS 26 its buttons are glass that floats over the rows: scrolled, the
    /// address of a server lay right under "Abbrechen" (user 26.12.2026: "buttons … übereinander").
    func solidBar(_ ground: Color = Color(.systemGroupedBackground)) -> some View {
        toolbarBackground(ground, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
    }

    /// The bar of one of the areas (Today, Calendar, Lists …). On the iPhone with a large title, unless `isInline`: a ground that is always there would cover that title,
    /// so it is iOS's own edge there, a hard one – what scrolls ends at the bar. Beside the sidebar of the iPad always a small title: it saves height, and a bar that was
    /// high for one area stays so for the next and covers its beginning.
    func areaBar(isInline: Bool = false) -> some View { modifier(AreaBar(isInline: isInline)) }
}

private struct AreaBar: ViewModifier {
    @WideLayout private var wide
    let isInline: Bool

    func body(content: Content) -> some View {
        if wide || isInline {
            content.navigationBarTitleDisplayMode(.inline).solidBar()
        } else if #available(iOS 26.0, *) {
            content.modifier(EdgeWhenScrolled())
        } else {
            content
        }
    }
}

/// The hard edge under the bar, only while something lies under it: at rest it is a line across the page for nothing.
@available(iOS 26.0, *)
private struct EdgeWhenScrolled: ViewModifier {
    @State private var isScrolled = false

    func body(content: Content) -> some View {
        content
            .scrollEdgeEffectStyle(.hard, for: .top)
            .scrollEdgeEffectHidden(!isScrolled, for: .top)
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 1 } action: { _, now in isScrolled = now }
    }
}

/// Offline, signed out or a failure of the server: a line above the page, which shows the last state.
struct StatusBanner: View {
    @Environment(AppModel.self) private var model
    let store: FamilyStore

    var body: some View {
        switch store.status {
        case .offline:
            MatBanner(offlineText, symbol: "wifi.slash", kind: .note)
                .accessibilityIdentifier("offline")
        case .signedOut:
            MatBanner(String(localized: "Signed out."), symbol: "person.crop.circle.badge.exclamationmark", button: String(localized: "Connect again")) {
                model.reconnecting = store.connection
            }
            .accessibilityIdentifier("signedOut")
        case .failed(let message):
            MatBanner(message, symbol: "exclamationmark.triangle", kind: .problem)
                .accessibilityIdentifier("failed")
        case .idle, .loading, .reached:
            EmptyView()
        }
    }

    private var offlineText: String {
        guard let refreshed = store.refreshed else { return String(localized: "Offline") }
        return String(localized: "Offline – as of \(Format.ago(refreshed))")
    }

    static func isShown(_ status: FamilyStatus) -> Bool {
        switch status {
        case .offline, .signedOut, .failed: true
        case .idle, .loading, .reached: false
        }
    }
}

/// The banner as a row of a list.
struct StatusSection: View {
    let store: FamilyStore

    var body: some View {
        if StatusBanner.isShown(store.status) {
            Section { StatusBanner(store: store) }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
        }
    }
}

/// Why the page shows an older state: the last answer was an error.
struct FailureSection: View {
    let text: String?

    var body: some View {
        if let text {
            Section { MatBanner(text, symbol: "exclamationmark.triangle", kind: .problem).accessibilityIdentifier("failure") }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
        }
    }
}

/// What stands in the middle of a page without content: it loads, or it could not be loaded and can be tried again.
struct Placeholder: View {
    @Environment(AppModel.self) private var model
    let store: FamilyStore
    let retry: () async -> Void

    var body: some View {
        switch store.status {
        case .signedOut:
            ContentUnavailableView {
                Label("Signed out", systemImage: "person.crop.circle.badge.exclamationmark")
            } description: {
                Text("Sign in again to see your family.")
            } actions: {
                Button("Connect again") { model.reconnecting = store.connection }
                    .accessibilityIdentifier("connectAgain")
                    .modifier(MainButton())
            }
        case .offline, .failed:
            ContentUnavailableView {
                Label("MatFamily could not be loaded", systemImage: "wifi.exclamationmark")
            } description: {
                Text(verbatim: message)
            } actions: {
                Button("Try again") { Task { await retry() } }
                    .accessibilityIdentifier("tryAgain")
                    .modifier(MainButton())
            }
        case .idle, .loading, .reached:
            ProgressView()
        }
    }

    private var message: String {
        if case .failed(let message) = store.status { return message }
        return String(localized: "The server cannot be reached.")
    }
}

/// The one button in the middle of a page.
struct MainButton: ViewModifier {
    func body(content: Content) -> some View {
        content
            .buttonStyle(.borderedProminent)
            .tint(FamilyTheme.fill)
            .controlSize(.large)
    }
}

/// Asks again and again while the page is there and the app is in front.
struct Repeating: ViewModifier {
    @Environment(\.scenePhase) private var phase
    let seconds: Double
    let work: () async -> Void

    func body(content: Content) -> some View {
        content.task(id: phase) {
            guard phase != .background else { return }
            while !Task.isCancelled {
                await work()
                try? await Task.sleep(for: .seconds(seconds))
            }
        }
    }
}

extension View {
    func every(_ seconds: Double, _ work: @escaping () async -> Void) -> some View { modifier(Repeating(seconds: seconds, work: work)) }

    /// A sentence about something that did not work.
    func problem(_ text: Binding<String?>) -> some View {
        alert(Text("That did not work"), isPresented: Binding(get: { text.wrappedValue != nil }, set: { if !$0 { text.wrappedValue = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(verbatim: text.wrappedValue ?? "")
        }
    }
}
