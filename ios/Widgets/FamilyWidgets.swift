import SwiftUI
import WidgetKit

/// The widgets of MatFamily: today and the shopping list. They ask the MatFamily shown in the app themselves, every 20 minutes, when an event is over and when the app was left.
@main
struct FamilyWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        ShoppingWidget()
    }
}

struct BoardEntry: TimelineEntry {
    let date: Date
    let board: FamilyBoard
}

struct BoardProvider: TimelineProvider {
    func placeholder(in context: Context) -> BoardEntry { BoardEntry(date: Date(), board: .sample) }

    func getSnapshot(in context: Context, completion: @escaping (BoardEntry) -> Void) {
        guard !context.isPreview else { return completion(placeholder(in: context)) }
        Task { completion(BoardEntry(date: Date(), board: await FamilyBoard.load())) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BoardEntry>) -> Void) {
        Task {
            let board = await FamilyBoard.load()
            let now = Date()
            // at the end of every event of today it goes, and midnight begins a new day: also without a network
            let ends = board.events(at: now).compactMap { event in (event.endTime ?? event.startTime)?.on(event.end) }
            let midnight = ClockTime(minutes: 0).on(Day(now).adding(1))
            let entries = ([now] + Set(ends + [midnight]).filter { $0 > now }.sorted()).map { BoardEntry(date: $0, board: board) }
            completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(20 * 60))))
        }
    }
}

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "info.schmoldt.matfamily.today", provider: BoardProvider()) { entry in
            TodayWidgetView(board: entry.board, date: entry.date)
                .containerBackground(Color(.systemBackground), for: .widget)
        }
        .configurationDisplayName("Today")
        .description("Shows what your family has planned today.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline])
    }
}

struct ShoppingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "info.schmoldt.matfamily.shopping", provider: BoardProvider()) { entry in
            ShoppingWidgetView(board: entry.board)
                .containerBackground(Color(.systemBackground), for: .widget)
        }
        .configurationDisplayName("Shopping")
        .description("Shows the shopping list; you check things off right there.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular])
    }
}
