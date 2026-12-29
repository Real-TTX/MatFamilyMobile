import MatKit
import SwiftUI

/// The calendar: a month and the day chosen in it; on the iPad beside one another with the titles in the month.
struct CalendarPage: View {
    @WideLayout private var wide
    let store: FamilyStore
    @State private var month = Day.today.firstOfMonth
    @State private var day = Day.today
    @State private var member: Int64?
    @State private var isAdding = false
    @State private var problem: String?

    var body: some View {
        GeometryReader { place in
            if wide, place.size.width > place.size.height * 0.95 {
                HStack(spacing: 0) {
                    VStack(spacing: 8) {
                        head
                        MonthGrid(store: store, month: month, day: $day, member: member, showsTitles: true)
                    }
                    .padding([.horizontal, .bottom], 16)
                    Divider()
                    agenda(showsHead: false).frame(width: min(360, place.size.width * 0.36))
                }
            } else if wide {
                VStack(spacing: 8) {
                    head
                    MonthGrid(store: store, month: month, day: $day, member: member, showsTitles: true).frame(height: place.size.height * 0.58)
                    agenda(showsHead: false)
                }
                .padding(.horizontal, 16)
            } else {
                agenda(showsHead: true)
            }
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(Text("Calendar"))
        .pageBar(isInline: true)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            CircleSwitcher(store: store)
            if let members = store.circle?.members, members.count > 1 {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Picker("For whom?", selection: $member) {
                            Text("Everybody").tag(Int64?.none)
                            ForEach(members) { Text(verbatim: $0.name).tag(Int64?.some($0.id)) }
                        }
                    } label: {
                        Label("For whom?", systemImage: member == nil ? "person.crop.circle" : "person.crop.circle.fill")
                    }
                    .accessibilityIdentifier("who")
                }
            }
            if store.canEdit {
                ToolbarItem(placement: .primaryAction) {
                    Button { isAdding = true } label: { Label("New event", systemImage: "plus") }
                        .accessibilityIdentifier("add")
                }
            }
        }
        .task(id: "\(month.text) \(store.tick) \(store.circleID ?? 0)") {
            problem = await store.loadMonth(month)
        }
        .sheet(isPresented: $isAdding) { EventForm(store: store, day: day) }
    }

    private var head: some View {
        HStack {
            Text(verbatim: Format.month(month)).font(.title2.bold())
                .accessibilityIdentifier("month")
            Spacer()
            if month != Day.today.firstOfMonth || day != .today {
                Button("Today") { show(.today) }.buttonStyle(.bordered).buttonBorderShape(.capsule)
            }
            Button { move(-1) } label: { Image(systemName: "chevron.left").frame(minWidth: 32, minHeight: 36) }
                .accessibilityLabel(Text("Previous month"))
                .accessibilityIdentifier("previousMonth")
            Button { move(1) } label: { Image(systemName: "chevron.right").frame(minWidth: 32, minHeight: 36) }
                .accessibilityLabel(Text("Next month"))
                .accessibilityIdentifier("nextMonth")
        }
        .buttonStyle(.borderless)
    }

    private func agenda(showsHead: Bool) -> some View {
        List {
            StatusSection(store: store)
            if showsHead {
                Section {
                    VStack(spacing: 8) {
                        head
                        MonthGrid(store: store, month: month, day: $day, member: member, showsTitles: false)
                    }
                    .gesture(DragGesture(minimumDistance: 30).onEnded { drag in
                        if abs(drag.translation.width) > abs(drag.translation.height) * 1.5 { move(drag.translation.width < 0 ? 1 : -1) }
                    })
                }
            }
            Section {
                let events = store.occurrences(on: day, in: month, of: member)
                if events.isEmpty {
                    Text(store.months[month] == nil ? "Loading …" : "Nothing on this day.").foregroundStyle(.secondary)
                }
                ForEach(events) { OccurrenceLink(store: store, event: $0, day: day) }
            } header: {
                Text(verbatim: Format.longDay(day))
            }
            FailureSection(text: store.status == .reached ? problem : nil)
        }
        .refreshable { problem = await store.loadMonth(month) }
    }

    private func show(_ new: Day) { withAnimation { (month, day) = (new.firstOfMonth, new) } }

    private func move(_ months: Int) {
        let new = month.addingMonths(months)
        show(new == Day.today.firstOfMonth ? .today : new)
    }
}

/// The days of a month: on the phone with a dot for each event, on a wide screen with the titles.
struct MonthGrid: View {
    let store: FamilyStore
    let month: Day
    @Binding var day: Day
    let member: Int64?
    let showsTitles: Bool

    var body: some View {
        let weeks = month.weeksOfMonth
        VStack(spacing: showsTitles ? 4 : 2) {
            HStack(spacing: 0) {
                ForEach(weeks.first ?? []) { one in
                    Text(one.date, format: .dateTime.weekday(showsTitles ? .abbreviated : .narrow))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel(Text(one.date, format: .dateTime.weekday(.wide)))
                }
            }
            ForEach(weeks, id: \.first) { week in
                HStack(spacing: showsTitles ? 4 : 0) { ForEach(week) { cell($0) } }
            }
        }
    }

    private func cell(_ one: Day) -> some View {
        let events = store.occurrences(on: one, in: month, of: member)
        let isIn = one.month == month.month
        return Button { day = one } label: {
            Group {
                if showsTitles { tall(one, events) } else { small(one, events) }
            }
            .opacity(isIn ? 1 : 0.4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: Format.longDay(one)))
        .accessibilityValue(events.isEmpty ? Text(verbatim: "") : Text(verbatim: events.map(\.title).formatted(.list(type: .and))))
        .accessibilityAddTraits(one == day ? .isSelected : [])
        .accessibilityIdentifier("day.\(one.text)")
    }

    private func number(_ one: Day) -> some View {
        Text(verbatim: String(one.day))
            .font(.body.weight(one == .today ? .bold : .regular))
            // Seven columns: two digits have no room for the largest letters.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .lineLimit(1).minimumScaleFactor(0.6)
            .monospacedDigit()
            .foregroundStyle(one == day ? Color.white : one == .today ? FamilyTheme.text : Color.primary)
            .frame(width: 32, height: 32)
            .background { if one == day { Circle().fill(FamilyTheme.fill) } }
    }

    private func small(_ one: Day, _ events: [Occurrence]) -> some View {
        VStack(spacing: 1) {
            number(one)
            HStack(spacing: 3) {
                ForEach(events.prefix(3)) { Circle().fill(color($0)).frame(width: 5, height: 5) }
            }
            .frame(height: 6)
        }
        .frame(maxWidth: .infinity, minHeight: 42)
    }

    private func tall(_ one: Day, _ events: [Occurrence]) -> some View {
        GeometryReader { place in
            // as many titles as fit, the last line says how many more there are
            let fits = max(0, Int((place.size.height - 40) / 19))
            let shown = events.count > fits ? max(0, fits - 1) : events.count
            VStack(alignment: .leading, spacing: 2) {
                number(one)
                ForEach(events.prefix(shown)) { event in
                    Text(verbatim: event.startTime.map { "\(Format.time($0)) \(event.title)" } ?? event.title)
                        .font(.caption2)
                        .lineLimit(1)
                        .foregroundStyle(event.startTime == nil ? Color.white : Color.primary)
                        .padding(.horizontal, 4)
                        .frame(maxWidth: .infinity, minHeight: 17, alignment: .leading)
                        .background(event.startTime == nil ? color(event) : color(event).opacity(0.22), in: RoundedRectangle(cornerRadius: 4))
                }
                if shown < events.count { Text(verbatim: "+\(events.count - shown)").font(.caption2).foregroundStyle(.secondary).padding(.leading, 4) }
                Spacer(minLength: 0)
            }
            .padding(3)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(one == day ? FamilyTheme.fill : .clear, lineWidth: 1.5))
    }

    private func color(_ event: Occurrence) -> Color { Color(hexText: event.members.first.flatMap { store.circle?.member($0)?.color } ?? store.circle?.color ?? "") }
}
