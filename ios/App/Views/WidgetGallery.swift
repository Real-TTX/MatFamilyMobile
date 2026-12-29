#if DEBUG
import SwiftUI
import WidgetKit

/// `MATFAMILY_WIDGET_GALLERY=1` (DEBUG): the widgets in their sizes with what the server answers – no script can place a widget in the simulator.
struct WidgetGallery: View {
    let store: FamilyStore?
    @State private var board: FamilyBoard?

    var body: some View {
        ScrollView {
            if let board {
                let now = ClockTime(minutes: 8 * 60).on(.today)
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 16) {
                        tile(TodayWidgetView(board: board, date: now, forcedFamily: .systemSmall), 170, 170)
                        tile(ShoppingWidgetView(board: board, forcedFamily: .systemSmall), 170, 170)
                    }
                    tile(TodayWidgetView(board: board, date: now, forcedFamily: .systemMedium), 356, 170)
                    tile(ShoppingWidgetView(board: board, forcedFamily: .systemMedium), 356, 170)
                    tile(TodayWidgetView(board: board, date: now, forcedFamily: .systemLarge), 356, 370)
                    tile(ShoppingWidgetView(board: board, forcedFamily: .systemLarge), 356, 370)
                    HStack(spacing: 16) {
                        tile(TodayWidgetView(board: FamilyBoard(), date: now, forcedFamily: .systemSmall), 170, 170)
                        tile(ShoppingWidgetView(board: FamilyBoard(), forcedFamily: .systemSmall), 170, 170)
                    }
                    HStack(spacing: 16) {
                        ShoppingWidgetView(board: board, forcedFamily: .accessoryCircular).frame(width: 72, height: 72).clipShape(Circle())
                        TodayWidgetView(board: board, date: now, forcedFamily: .accessoryRectangular).frame(width: 170, height: 72)
                    }
                    .padding(14)
                    .background(Color(white: 0.15), in: RoundedRectangle(cornerRadius: 20))
                    .environment(\.colorScheme, .dark)
                }
                .padding()
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("widgetGallery")
            }
        }
        .frame(maxWidth: .infinity)
        .background(Color(.systemGroupedBackground))
        .task {
            guard let store, let client = store.client else { return board = FamilyBoard() }
            await store.refresh()
            _ = await store.loadLists()
            board = await FamilyBoard.load(store.connection, client: client)
        }
    }

    private func tile(_ content: some View, _ width: CGFloat, _ height: CGFloat) -> some View {
        content
            .padding(16)
            .frame(width: width, height: height)
            .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
#endif
