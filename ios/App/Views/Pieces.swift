import MatKit
import SwiftUI

/// A member as a coloured round with the initials.
struct Avatar: View {
    let member: Member
    var side: CGFloat = 30

    var body: some View { InitialsRound(initials: member.initials, color: member.color, side: side).accessibilityLabel(Text(verbatim: member.name)) }
}

struct InitialsRound: View {
    let initials: String
    let color: String
    var side: CGFloat = 30

    var body: some View {
        Text(verbatim: initials)
            .font(.system(size: side * 0.42, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: side, height: side)
            .background(Color(hexText: color), in: Circle())
    }
}

/// Who takes part, their rounds a little over one another.
struct Avatars: View {
    let members: [Member]
    var side: CGFloat = 24

    var body: some View {
        HStack(spacing: -side * 0.25) {
            ForEach(members.prefix(4)) { member in
                Avatar(member: member, side: side).overlay(Circle().stroke(Color(.secondarySystemGroupedBackground), lineWidth: 1.5))
            }
            if members.count > 4 { Text(verbatim: "+\(members.count - 4)").font(.caption2).foregroundStyle(.secondary).padding(.leading, side * 0.4) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: members.map(\.name).formatted(.list(type: .and))))
    }
}

/// An event in a list: its time, its title and place, who takes part.
struct OccurrenceRow: View {
    let store: FamilyStore
    let event: Occurrence
    let day: Day
    /// The day before the time, in lists of several days.
    var showsDay = false

    private var members: [Member] { event.members.compactMap { store.circle?.member($0) } }
    private var color: Color { Color(hexText: members.first?.color ?? store.circle?.color ?? "") }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 4).frame(minHeight: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: event.title).font(.body.weight(.medium)).foregroundStyle(Color.primary)
                Text(verbatim: details).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if event.isBirthday { Image(systemName: "gift").foregroundStyle(FamilyTheme.text).accessibilityHidden(true) } else if !members.isEmpty { Avatars(members: members) }
        }
        .accessibilityElement(children: .combine)
    }

    private var details: String {
        var parts: [String] = []
        if showsDay { parts.append(Format.day(event.start)) }
        if !event.isBirthday, !showsDay || event.startTime != nil { parts.append(Format.time(of: event, on: showsDay ? event.start : day)) }
        if event.isBirthday, !showsDay { parts.append(String(localized: "Birthday")) }
        if let location = event.location, !location.isEmpty { parts.append(location) }
        return parts.joined(separator: " · ")
    }
}

/// An event leads to its page, a birthday to nothing.
struct OccurrenceLink: View {
    let store: FamilyStore
    let event: Occurrence
    let day: Day
    var showsDay = false

    var body: some View {
        if let id = event.eventId {
            NavigationLink(value: Route.event(id, event.date)) { OccurrenceRow(store: store, event: event, day: day, showsDay: showsDay) }
                .accessibilityIdentifier("event")
        } else {
            OccurrenceRow(store: store, event: event, day: day, showsDay: showsDay)
        }
    }
}

/// The round in front of an entry: a tap checks it off or puts it back.
struct CheckRound: View {
    let isDone: Bool
    let name: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                .foregroundStyle(isDone ? AnyShapeStyle(MatTheme.okText) : AnyShapeStyle(Color.secondary))
                .contentTransition(.symbolEffect(.replace))
                .frame(minWidth: 32, minHeight: 36)
        }
        .buttonStyle(.borderless)
        .sensoryFeedback(.success, trigger: isDone) { _, now in now }
        .accessibilityLabel(isDone ? Text("Put “\(name)” back") : Text("Check off “\(name)”"))
        .accessibilityIdentifier("check")
    }
}

/// An entry of a list: checked off at its round, opened everywhere else.
struct ItemRow: View {
    let store: FamilyStore
    let item: ListItem
    let check: () -> Void
    let open: () -> Void

    private var isDone: Bool { store.isDone(item) }
    private var isLate: Bool { !isDone && (item.due.map { $0 < .today } ?? false) }

    var body: some View {
        HStack(spacing: 10) {
            CheckRound(isDone: isDone, name: item.text, action: check)
            Button(action: open) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: item.text)
                            .strikethrough(isDone)
                            .foregroundStyle(isDone ? Color.secondary : Color.primary)
                            .multilineTextAlignment(.leading)
                        if let details { Text(verbatim: details).font(.subheadline).foregroundStyle(isLate ? MatTheme.errorText : Color.secondary) }
                    }
                    Spacer(minLength: 8)
                    if store.isWaiting(item) {
                        Image(systemName: "icloud.slash").font(.footnote).foregroundStyle(.secondary).accessibilityLabel(Text("Not sent yet"))
                    }
                    if let quantity = item.quantity, !quantity.isEmpty { Text(verbatim: quantity).foregroundStyle(.secondary) }
                    if let member = store.circle?.member(item.assignee) { Avatar(member: member, side: 24) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(item.id < 0)
            .accessibilityIdentifier("item")
        }
    }

    private var details: String? {
        let parts = [Format.due(item), item.ruleText, item.notes].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// A picture of the server, or a quiet ground until it is there.
struct ServerPhoto: View {
    let store: FamilyStore
    let id: Int64?
    /// The longer side in pixels.
    var side = 1200
    var symbol = "photo"

    var body: some View {
        Rectangle()
            .fill(Color(.tertiarySystemFill))
            .overlay {
                if let image = store.photos.picture(id, side: side) {
                    Image(uiImage: image).resizable().aspectRatio(contentMode: .fill)
                } else {
                    Image(systemName: symbol).font(.title2).foregroundStyle(.tertiary)
                }
            }
            .clipped()
            // asked again when the server is back
            .task(id: "\(store.status == .reached) \(id ?? 0)") { await store.photos.load(id, side: side, with: store.client) }
            .accessibilityHidden(true)
    }
}

/// The colours of the family as rounds to choose from.
struct ColorField: View {
    let colors: [String]
    @Binding var color: String

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 6)], spacing: 6) {
            ForEach(Array(colors.enumerated()), id: \.element) { index, one in
                Button { color = one } label: {
                    Circle()
                        .fill(Color(hexText: one))
                        .frame(width: 34, height: 34)
                        .overlay { if one == color { Image(systemName: "checkmark").font(.footnote.bold()).foregroundStyle(.white) } }
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Colour \(index + 1)"))
                .accessibilityAddTraits(one == color ? .isSelected : [])
            }
        }
        .padding(.vertical, 2)
    }
}

/// Which members, each a row with a mark.
struct MembersField: View {
    let members: [Member]
    @Binding var chosen: Set<Int64>

    var body: some View {
        ForEach(members) { member in
            Button { if chosen.remove(member.id) == nil { chosen.insert(member.id) } } label: {
                HStack {
                    Avatar(member: member, side: 28)
                    Text(verbatim: member.name).foregroundStyle(Color.primary)
                    Spacer()
                    if chosen.contains(member.id) { Image(systemName: "checkmark").foregroundStyle(FamilyTheme.text) }
                }
            }
            .accessibilityAddTraits(chosen.contains(member.id) ? .isSelected : [])
        }
    }
}

/// How something repeats.
struct RuleFields: View {
    @Binding var rule: Rule?
    let start: Day

    var body: some View {
        Picker("Repeat", selection: Binding(get: { rule?.unit }, set: { unit in
            rule = unit.map { unit in
                var new = Rule(unit)
                new.until = rule?.until
                return new
            }
        })) {
            Text("Never").tag(Rule.Unit?.none)
            Text("Daily").tag(Rule.Unit?.some(.daily))
            Text("Weekly").tag(Rule.Unit?.some(.weekly))
            Text("Monthly").tag(Rule.Unit?.some(.monthly))
            Text("Yearly").tag(Rule.Unit?.some(.yearly))
        }
        .accessibilityIdentifier("repeat")
        if let current = rule {
            Stepper(value: Binding(get: { current.every }, set: { rule?.every = $0 }), in: 1...99) { Text(verbatim: Self.interval(current)) }
            if current.unit == .weekly { weekdays(current) }
            Toggle("Ends", isOn: Binding(get: { current.until != nil }, set: { rule?.until = $0 ? start.addingMonths(3) : nil })).tint(FamilyTheme.fill)
            if let until = current.until {
                DatePicker("Last day", selection: Binding(get: { until.date }, set: { rule?.until = Day($0) }), in: start.date..., displayedComponents: .date)
            }
        }
    }

    private func weekdays(_ current: Rule) -> some View {
        // nothing chosen: the day of the start
        let chosen = current.weekdays.isEmpty ? [Rule.code(start)] : current.weekdays
        return HStack(spacing: 4) {
            ForEach(Array(Rule.codes.enumerated()), id: \.element) { index, code in
                let isOn = chosen.contains(code)
                // 4 January 2027 is a Monday
                let day = Day(year: 2027, month: 1, day: 4 + index)
                Button {
                    var new = chosen
                    if new.remove(code) == nil { new.insert(code) }
                    if !new.isEmpty { rule?.weekdays = new }
                } label: {
                    Text(day.date, format: .dateTime.weekday(.narrow))
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .foregroundStyle(isOn ? Color.white : Color.primary)
                        .background(isOn ? FamilyTheme.fill : Color(.tertiarySystemFill), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(day.date, format: .dateTime.weekday(.wide)))
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }

    static func interval(_ rule: Rule) -> String {
        switch (rule.unit, rule.every) {
        case (.daily, 1): String(localized: "every day")
        case (.daily, let n): String(localized: "every \(n) days")
        case (.weekly, 1): String(localized: "every week")
        case (.weekly, let n): String(localized: "every \(n) weeks")
        case (.monthly, 1): String(localized: "every month")
        case (.monthly, let n): String(localized: "every \(n) months")
        case (.yearly, 1): String(localized: "every year")
        case (.yearly, let n): String(localized: "every \(n) years")
        }
    }
}

/// A form over the page: its title, "Cancel" and "Save", which waits for the server and closes the form when it said yes.
struct FormSheet<Fields: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: LocalizedStringKey
    var action: LocalizedStringKey = "Save"
    let canSave: Bool
    /// Nil: it worked.
    let save: () async -> String?
    @ViewBuilder let fields: Fields
    @State private var isSaving = false
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            Form { fields }
                .matReadableWidth()
                .navigationTitle(Text(title))
                .navigationBarTitleDisplayMode(.inline)
                .solidBar()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    // Between the two buttons there is little room with large letters.
                    ToolbarItem(placement: .principal) { Text(title).font(.headline).lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader) }
                    ToolbarItem(placement: .confirmationAction) {
                        if isSaving {
                            ProgressView()
                        } else {
                            Button(action) {
                                isSaving = true
                                Task {
                                    problem = await save()
                                    isSaving = false
                                    if problem == nil { dismiss() }
                                }
                            }
                            .disabled(!canSave)
                            .accessibilityIdentifier("save")
                        }
                    }
                }
                .problem($problem)
        }
        // what was typed does not go with a careless swipe
        .interactiveDismissDisabled(isSaving || canSave)
    }
}

extension View {
    /// A question before something is deleted.
    func confirm(_ title: LocalizedStringKey, isPresented: Binding<Bool>, button: LocalizedStringKey = "Delete", action: @escaping () -> Void) -> some View {
        alert(Text(title), isPresented: isPresented) {
            Button(button, role: .destructive, action: action)
            Button("Cancel", role: .cancel) {}
        }
    }
}

/// The colour of a circle or a list in front of its name.
struct ColorDot: View {
    let color: String
    var body: some View { Circle().fill(Color(hexText: color)).frame(width: 12, height: 12).accessibilityHidden(true) }
}
