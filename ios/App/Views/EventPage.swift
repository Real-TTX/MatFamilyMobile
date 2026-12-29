import MatKit
import SwiftUI

/// One event: when, where, who; the times of a series are changed one by one, from here on or all.
struct EventPage: View {
    @Environment(\.dismiss) private var dismiss
    let store: FamilyStore
    let id: Int64
    /// The time of the series that was opened.
    let day: Day
    @State private var event: EventDetail?
    @State private var isEditing = false
    @State private var isDeleting = false
    @State private var problem: String?

    var body: some View {
        Group {
            if let event { page(event) } else { Placeholder(store: store, retry: load) }
        }
        .navigationTitle(Text("Event"))
        .navigationBarTitleDisplayMode(.inline)
        .solidBar()
        .toolbar {
            if store.canEdit, event != nil {
                ToolbarItem(placement: .primaryAction) {
                    Button("Edit") { isEditing = true }.accessibilityIdentifier("edit")
                }
            }
        }
        .task(id: store.tick) { await load() }
        .sheet(isPresented: $isEditing) { if let event { EventForm(store: store, event: event, day: day) } }
        .problem($problem)
    }

    private func load() async {
        let (new, text) = await store.event(id)
        if let new { event = new } else if event != nil, let text, store.status == .reached { (problem, event) = (text, nil) }
    }

    /// The days of the time that was opened, not of the first one of the series.
    private var days: (Day, Day)? { event.map { event in (event.rule == nil ? event.start : day, (event.rule == nil ? event.start : day).adding(event.start.days(to: event.end))) } }

    private func page(_ event: EventDetail) -> some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: event.title).font(.title2.bold()).accessibilityIdentifier("eventTitle")
                    if let days { Text(verbatim: when(event, days.0, days.1)).foregroundStyle(.secondary) }
                }
                if let text = event.ruleText { Label { Text(verbatim: text) } icon: { Image(systemName: "repeat") } }
                if let location = event.location, !location.isEmpty { place(location) }
                if let reminder = event.reminder { Label { Text(verbatim: EventForm.reminder(reminder)) } icon: { Image(systemName: "bell") } }
                if event.isPrivate { Label("Only those chosen see it", systemImage: "lock") }
            }
            Section {
                let members = event.members.compactMap { store.circle?.member($0) }
                if members.isEmpty { Text("The whole family") }
                ForEach(members) { member in
                    Label { Text(verbatim: member.name) } icon: { Avatar(member: member, side: 28) }
                }
            } header: {
                Text("Who")
            }
            if let notes = event.notes, !notes.isEmpty {
                Section { Text(verbatim: notes).textSelection(.enabled) } header: { Text("Notes") }
            }
            if event.canDelete {
                Section {
                    Button(role: .destructive) { isDeleting = true } label: { Text("Delete event").foregroundStyle(MatTheme.errorText) }
                        .accessibilityIdentifier("delete")
                        .alert(Text("Delete this event?"), isPresented: $isDeleting) {
                            if event.rule != nil {
                                Button("Only this event", role: .destructive) { delete(.one) }
                                Button("This and the following", role: .destructive) { delete(.following) }
                                Button("All of the series", role: .destructive) { delete(.all) }
                            } else {
                                Button("Delete", role: .destructive) { delete(.all) }
                            }
                            Button("Cancel", role: .cancel) {}
                        }
                }
            }
        }
        .matReadableWidth()
    }

    private func place(_ location: String) -> some View {
        var maps = URLComponents(string: "https://maps.apple.com/")!
        maps.queryItems = [URLQueryItem(name: "q", value: location)]
        return Link(destination: maps.url!) { Label { Text(verbatim: location) } icon: { Image(systemName: "mappin.and.ellipse") } }
    }

    private func when(_ event: EventDetail, _ first: Day, _ last: Day) -> String {
        let start = event.startTime.map { Format.time($0) }, end = event.endTime.map { Format.time($0) }
        if first == last { return ([Format.longDay(first)] + [[start, end == start ? nil : end].compactMap { $0 }.joined(separator: "–")]).filter { !$0.isEmpty }.joined(separator: ", ") }
        return [[Format.shortDay(first), start], [Format.shortDay(last), end]].map { $0.compactMap { $0 }.joined(separator: ", ") }.joined(separator: " – ")
    }

    private func delete(_ scope: SeriesScope) {
        Task {
            let text = await store.change { client, root in
                _ = try await client.data(root + "events/\(id)", [.init(name: "date", value: day.text), .init(name: "scope", value: scope.rawValue)], method: "DELETE")
            }
            if let text { problem = text } else { dismiss() }
        }
    }
}

/// A new event, or one that is changed.
struct EventForm: View {
    let store: FamilyStore
    /// Nil: a new one.
    let event: EventDetail?
    let day: Day
    @State private var title = ""
    @State private var isAllDay = false
    @State private var start: Date
    @State private var end: Date
    @State private var location = ""
    @State private var notes = ""
    @State private var rule: Rule?
    @State private var reminder: Int? = 60
    @State private var members: Set<Int64> = []
    @State private var isPrivate = false
    @State private var scope = SeriesScope.one
    @FocusState private var isTitleFocused: Bool

    init(store: FamilyStore, event: EventDetail? = nil, day: Day) {
        (self.store, self.event, self.day) = (store, event, day)
        guard let event else {
            // the next full hour of the day
            let hour = day == .today ? min(Calendar.current.component(.hour, from: Date()) + 1, 22) : 10
            _start = State(initialValue: ClockTime(minutes: hour * 60).on(day))
            _end = State(initialValue: ClockTime(minutes: (hour + 1) * 60).on(day))
            return
        }
        let first = event.rule == nil ? event.start : day
        let last = first.adding(event.start.days(to: event.end))
        _title = State(initialValue: event.title)
        _isAllDay = State(initialValue: event.startTime == nil)
        _start = State(initialValue: (event.startTime ?? ClockTime(minutes: 600)).on(first))
        _end = State(initialValue: (event.endTime ?? event.startTime ?? ClockTime(minutes: 660)).on(last))
        _location = State(initialValue: event.location ?? "")
        _notes = State(initialValue: event.notes ?? "")
        _rule = State(initialValue: Rule(event.rule))
        _reminder = State(initialValue: event.reminder)
        _members = State(initialValue: Set(event.members))
        _isPrivate = State(initialValue: event.isPrivate)
    }

    private var isSeries: Bool { event?.rule != nil }

    var body: some View {
        FormSheet(title: event == nil ? "New event" : "Event", canSave: !title.trimmingCharacters(in: .whitespaces).isEmpty, save: save) {
            Section {
                TextField("What?", text: $title)
                    .focused($isTitleFocused)
                    .accessibilityIdentifier("title")
                TextField("Where?", text: $location)
            }
            if isSeries {
                Section {
                    Picker("Applies to", selection: $scope) {
                        Text("Only this event").tag(SeriesScope.one)
                        Text("This and the following").tag(SeriesScope.following)
                        Text("All of the series").tag(SeriesScope.all)
                    }
                    .accessibilityIdentifier("scope")
                }
            }
            Section {
                Toggle("All day", isOn: $isAllDay).tint(FamilyTheme.fill).accessibilityIdentifier("allDay")
                DatePicker("Start", selection: Binding(get: { start }, set: { new in
                    // the event keeps its length
                    end = end.addingTimeInterval(new.timeIntervalSince(start))
                    start = new
                }), displayedComponents: isAllDay ? .date : [.date, .hourAndMinute])
                DatePicker("End", selection: $end, in: start..., displayedComponents: isAllDay ? .date : [.date, .hourAndMinute])
            }
            if !(isSeries && scope == .one) {
                Section { RuleFields(rule: $rule, start: Day(start)) }
            }
            Section {
                Picker("Reminder", selection: $reminder) {
                    Text("None").tag(Int?.none)
                    ForEach(Self.reminders(with: reminder), id: \.self) { Text(verbatim: Self.reminder($0)).tag(Int?.some($0)) }
                }
            }
            if let all = store.circle?.members {
                Section {
                    MembersField(members: all, chosen: $members)
                } header: {
                    Text("For whom?")
                } footer: {
                    Text("Nobody chosen: for the whole family.")
                }
                if !members.isEmpty {
                    Section { Toggle("Only those chosen see it", isOn: $isPrivate).tint(FamilyTheme.fill) }
                }
            }
            Section { TextField("Notes", text: $notes, axis: .vertical).lineLimit(3...10) }
        }
        .onAppear { isTitleFocused = event == nil }
    }

    private static func reminders(with other: Int?) -> [Int] { Array(Set([0, 10, 30, 60, 120, 1440, 2880, 10080] + [other].compactMap { $0 })).sorted() }

    static func reminder(_ minutes: Int) -> String {
        switch minutes {
        case 0: String(localized: "At the start")
        case 60: String(localized: "1 hour before")
        case 1440: String(localized: "1 day before")
        case 10080: String(localized: "1 week before")
        case let n where n % 1440 == 0: String(localized: "\(n / 1440) days before")
        case let n where n % 60 == 0: String(localized: "\(n / 60) hours before")
        default: String(localized: "\(minutes) minutes before")
        }
    }

    private func save() async -> String? {
        let body: [String: JSONValue] = [
            "title": .string(title), "location": .string(location), "notes": .string(notes),
            "start": .string(Day(start).text), "startTime": isAllDay ? .null : .string(ClockTime(start).text),
            "end": .string(Day(end).text), "endTime": isAllDay ? .null : .string(ClockTime(end).text),
            "rule": rule.map { .string($0.text) } ?? .null, "reminder": reminder.map { .int(Int64($0)) } ?? .null,
            "isPrivate": .bool(isPrivate && !members.isEmpty), "members": .array(members.sorted().map { .int($0) }),
            "date": .string(day.text), "scope": .string(isSeries ? scope.rawValue : SeriesScope.all.rawValue),
        ]
        let problem = await store.change { client, root in
            _ = try await client.data(root + "events" + (event.map { "/\($0.id)" } ?? ""), method: event == nil ? "POST" : "PUT", .object(body))
        }
        if problem == nil, reminder != nil {
            Task {
                await Reminders.ask()
                await Reminders.plan(for: store)
            }
        }
        return problem
    }
}
