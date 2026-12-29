import MatKit
import SwiftUI
import WidgetKit

/// "Today": what is still to come today, on a wide widget with the food and the tasks.
struct TodayWidgetView: View {
    let board: FamilyBoard
    let date: Date
    var forcedFamily: WidgetFamily?
    @Environment(\.widgetFamily) private var environmentFamily

    private var family: WidgetFamily { forcedFamily ?? environmentFamily }
    private var events: [Occurrence] { board.events(at: date) }

    var body: some View { content.widgetURL(FamilyLink.today.url(connection: board.connectionID)) }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryInline:
            if let event = events.first { Label { Text(verbatim: line(event)) } icon: { Image(systemName: "calendar") } } else { Label("Nothing today", systemImage: "calendar") }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                if events.isEmpty { Label("Nothing today", systemImage: "calendar").font(.headline) }
                ForEach(events.prefix(3)) { event in Text(verbatim: line(event)).font(event == events.first ? .headline : .caption).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .systemSmall:
            VStack(alignment: .leading, spacing: 6) {
                head
                list(3)
            }
        case .systemLarge:
            VStack(alignment: .leading, spacing: 10) {
                head
                list(6)
                if let meals = board.home?.meals, !meals.isEmpty, isToday { rows(String(localized: "Food"), "fork.knife", meals.prefix(2).map(\.title)) }
                if !tasks.isEmpty { rows(String(localized: "Tasks"), "checklist", tasks.prefix(3).map(\.text)) }
            }
        default:
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    head
                    list(3)
                }
                if isToday, !(board.home?.meals.isEmpty ?? true) || !tasks.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        if let meals = board.home?.meals, !meals.isEmpty { rows(String(localized: "Food"), "fork.knife", meals.prefix(1).map(\.title)) }
                        if !tasks.isEmpty { rows(String(localized: "Tasks"), "checklist", tasks.prefix(2).map(\.text)) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private var isToday: Bool { board.home?.today == Day(date) }
    private var tasks: [ListItem] { isToday ? board.home?.tasks.filter { !$0.done } ?? [] : [] }
    private func line(_ event: Occurrence) -> String { [event.startTime.map { Format.time($0) }, event.title].compactMap { $0 }.joined(separator: " ") }

    private var head: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(date, format: .dateTime.day()).font(.title.bold()).foregroundStyle(FamilyTheme.text).widgetAccentable()
            Text(date, format: .dateTime.weekday(family == .systemSmall ? .abbreviated : .wide)).font(.subheadline.weight(.semibold))
            Spacer(minLength: 0)
            WidgetReach(reach: board.reach)
        }
        .lineLimit(1)
    }

    private func list(_ most: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if board.reach == .notConnected {
                Text("Open MatFamily to connect.").font(.caption).foregroundStyle(.secondary)
            } else if events.isEmpty {
                Text("Nothing planned for today.").font(.caption).foregroundStyle(.secondary)
                if let next = board.next(after: date) {
                    Text(verbatim: "\(Format.day(next.start)): \(next.title)").font(.caption).lineLimit(2)
                }
            }
            ForEach(events.prefix(most)) { event in
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 1.5).fill(Color(hexText: board.color(event))).frame(width: 3, height: 26)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: event.title).font(.caption.weight(.semibold)).lineLimit(1)
                        Text(verbatim: Format.time(of: event, on: Day(date))).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
            if events.count > most { Text("\(events.count - most) more").font(.caption2).foregroundStyle(.secondary) }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func rows(_ title: String, _ symbol: String, _ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Label { Text(verbatim: title) } icon: { Image(systemName: symbol) }.font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(Array(lines.enumerated()), id: \.offset) { Text(verbatim: $0.element).font(.caption).lineLimit(1) }
        }
    }
}

/// "Shopping": what is still to buy, checked off right there.
struct ShoppingWidgetView: View {
    let board: FamilyBoard
    var forcedFamily: WidgetFamily?
    @Environment(\.widgetFamily) private var environmentFamily

    private var family: WidgetFamily { forcedFamily ?? environmentFamily }

    var body: some View {
        content.widgetURL((board.shopping.map { FamilyLink.list($0.list.id) } ?? .today).url(connection: board.connectionID))
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: "cart").font(.caption)
                    Text(verbatim: String(board.open.count)).font(.title3.bold())
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Shopping: \(board.open.count)"))
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Label("Shopping: \(board.open.count)", systemImage: "cart").font(.headline)
                Text(verbatim: board.open.prefix(4).map(\.text).joined(separator: ", ")).font(.caption).lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "cart.fill").foregroundStyle(FamilyTheme.text).widgetAccentable()
                    Text(verbatim: board.shopping?.list.name ?? String(localized: "Shopping")).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Spacer(minLength: 0)
                    WidgetReach(reach: board.reach)
                    if !board.open.isEmpty { Text(verbatim: String(board.open.count)).font(.subheadline.bold()).foregroundStyle(.secondary) }
                }
                if board.reach == .notConnected {
                    Text("Open MatFamily to connect.").font(.caption).foregroundStyle(.secondary)
                } else if board.open.isEmpty {
                    Text("Nothing on the list").font(.caption).foregroundStyle(.secondary)
                }
                if family == .systemMedium {
                    HStack(alignment: .top, spacing: 14) {
                        column(board.open.prefix(4))
                        column(board.open.dropFirst(4).prefix(4))
                    }
                } else {
                    column(board.open.prefix(family == .systemLarge ? 10 : 4))
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func column(_ items: ArraySlice<ListItem>) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(items) { item in
                HStack(spacing: 6) {
                    Button(intent: CheckItemIntent(item: item.id, list: item.listId)) { Image(systemName: "circle").font(.body).foregroundStyle(.secondary) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Check off “\(item.text)”"))
                    Text(verbatim: [item.quantity, item.text].compactMap { $0 }.joined(separator: " ")).font(.caption).lineLimit(1)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Offline or signed out: a small sign, what is shown is older then.
struct WidgetReach: View {
    let reach: FamilyBoard.Reach

    var body: some View {
        switch reach {
        case .offline: Image(systemName: "wifi.slash").font(.caption).foregroundStyle(.secondary).accessibilityLabel(Text("Offline"))
        case .signedOut: Image(systemName: "person.crop.circle.badge.exclamationmark").font(.caption).foregroundStyle(MatTheme.warningText).accessibilityLabel(Text("Signed out"))
        case .reached, .notConnected: EmptyView()
        }
    }
}
