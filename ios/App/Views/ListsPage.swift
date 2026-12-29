import MatKit
import SwiftUI

/// The lists of the family.
struct ListsPage: View {
    let store: FamilyStore
    @State private var isAdding = false
    @State private var problem: String?

    var body: some View {
        Group {
            if let lists = store.lists {
                if lists.isEmpty {
                    ContentUnavailableView {
                        Label("No lists yet", systemImage: "checklist")
                    } description: {
                        Text("For shopping, tasks or the holiday packing.")
                    } actions: {
                        if store.canEdit { Button("New list") { isAdding = true }.modifier(MainButton()) }
                    }
                } else {
                    List {
                        StatusSection(store: store)
                        Section { ForEach(lists) { ListLink(list: $0) } }
                    }
                }
            } else {
                Placeholder(store: store) { _ = await store.loadLists() }
            }
        }
        .background(Color(.systemGroupedBackground))
        .refreshable { problem = await store.loadLists() }
        .navigationTitle(Text("Lists"))
        .areaBar()
        .toolbar {
            CircleSwitcher(store: store)
            if store.canEdit {
                ToolbarItem(placement: .primaryAction) {
                    Button { isAdding = true } label: { Label("New list", systemImage: "plus") }.accessibilityIdentifier("add")
                }
            }
        }
        .task(id: "\(store.tick) \(store.circleID ?? 0)") { _ = await store.loadLists() }
        .sheet(isPresented: $isAdding) { ListForm(store: store) }
        .problem($problem)
    }
}

struct ListLink: View {
    let list: FamilyList

    var body: some View {
        NavigationLink(value: Route.list(list.id)) {
            HStack(spacing: 12) {
                Image(systemName: list.kind.symbol)
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(Color(hexText: list.color), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .accessibilityHidden(true)
                Text(verbatim: list.name)
                Spacer(minLength: 8)
                if list.open > 0 {
                    Text(verbatim: String(list.open)).foregroundStyle(.secondary).monospacedDigit()
                        .accessibilityLabel(Text("\(list.open) open"))
                } else if list.done > 0 {
                    Image(systemName: "checkmark").foregroundStyle(MatTheme.okText).accessibilityLabel(Text("All done"))
                }
            }
        }
        .accessibilityIdentifier("list.\(list.kind.rawValue)")
    }
}

extension ListKind {
    var symbol: String {
        switch self {
        case .shopping: "cart"
        case .tasks: "checklist"
        case .other: "list.bullet"
        }
    }
}

/// One list: what is on it, a shopping list in the order of the shop. New entries are typed at the top, one after the other.
struct ListPage: View {
    @Environment(\.dismiss) private var dismiss
    let store: FamilyStore
    let id: Int64
    @State private var new = ""
    @State private var editing: ListItem?
    @State private var isEditingList = false
    @State private var isClearing = false
    @State private var problem: String?
    @FocusState private var isTyping: Bool

    private struct Group_: Identifiable {
        let id: Int
        let name: String?
        let items: [ListItem]
    }

    var body: some View {
        Group {
            if let detail = store.list(id) { page(detail) } else { Placeholder(store: store) { _ = await store.loadList(id) } }
        }
        .navigationTitle(Text(verbatim: store.list(id)?.list.name ?? ""))
        .navigationBarTitleDisplayMode(.inline)
        .solidBar()
        .toolbar {
            if store.canEdit, let detail = store.list(id) {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        ShareLink(item: detail.items.filter { !$0.done }.map { [$0.quantity, $0.text].compactMap { $0 }.joined(separator: " ") }.joined(separator: "\n")) {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                        Button { isEditingList = true } label: { Label("Edit list", systemImage: "pencil") }
                        if detail.list.done > 0 { Button { isClearing = true } label: { Label("Remove what is done", systemImage: "trash") } }
                    } label: {
                        Label("Actions", systemImage: "ellipsis.circle")
                    }
                    .accessibilityIdentifier("actions")
                }
            }
        }
        .task(id: store.tick) {
            let text = await store.loadList(id)
            // deleted by somebody meanwhile
            if text != nil, store.status == .reached, store.lists?.contains(where: { $0.id == id }) == false { dismiss() }
        }
        .sheet(item: $editing) { ItemForm(store: store, item: $0) }
        .sheet(isPresented: $isEditingList) { if let list = store.list(id)?.list { ListForm(store: store, list: list) { dismiss() } } }
        .confirm("Remove all entries that are done from the list?", isPresented: $isClearing, button: "Remove") {
            Task { problem = await store.changeList { client, root in try await client.ask(root + "lists/\(id)/clear", method: "POST", .object([:])) } }
        }
        .problem($problem)
    }

    private func page(_ detail: ListDetail) -> some View {
        List {
            StatusSection(store: store)
            if store.canEdit {
                Section {
                    HStack {
                        TextField(Self.hint(detail.list.kind), text: $new)
                            .focused($isTyping)
                            .submitLabel(.done)
                            .onSubmit(add)
                            .accessibilityIdentifier("newItem")
                        if !new.isEmpty {
                            Button(action: add) { Image(systemName: "plus.circle.fill").font(.title2) }
                                .buttonStyle(.borderless)
                                .accessibilityLabel(Text("Add"))
                                .accessibilityIdentifier("addItem")
                        }
                    }
                }
            }
            ForEach(groups(detail)) { group in
                Section {
                    ForEach(group.items) { row($0) }
                } header: {
                    if let name = group.name { Text(verbatim: name) }
                }
            }
            let done = detail.items.filter(\.done)
            if !done.isEmpty {
                Section { ForEach(done) { row($0) } } header: { Text("Done (\(done.count))") }
            }
            if detail.items.isEmpty {
                Section {
                    Text("Nothing on the list").foregroundStyle(.secondary)
                }
            }
        }
        .matReadableWidth()
        .animation(.default, value: detail.items.map(\.done))
        .refreshable { problem = await store.loadList(id) }
        .scrollDismissesKeyboard(.immediately)
    }

    private func row(_ item: ListItem) -> some View {
        ItemRow(store: store, item: item) {
            Task { problem = await store.check(item, done: !store.isDone(item)) }
        } open: {
            if store.canEdit { editing = item }
        }
        .swipeActions {
            if store.canEdit, item.id > 0 {
                Button(role: .destructive) { delete(item) } label: { Label("Delete", systemImage: "trash") }
            }
        }
    }

    static func hint(_ kind: ListKind) -> LocalizedStringKey {
        switch kind {
        case .shopping: "What do you need? e.g. 2 l milk"
        case .tasks: "What needs doing?"
        case .other: "New entry"
        }
    }

    /// What is open: a shopping list by the sections of the shop, with what was added without a network at the end.
    private func groups(_ detail: ListDetail) -> [Group_] {
        let open = detail.items.filter { !$0.done }
        guard detail.list.kind == .shopping else { return open.isEmpty ? [] : [Group_(id: 0, name: nil, items: open)] }
        let order = store.me?.aisles ?? []
        let known = order.compactMap { aisle -> Group_? in
            let items = open.filter { $0.aisle == aisle.id && $0.id > 0 }
            return items.isEmpty ? nil : Group_(id: aisle.id, name: aisle.name, items: items)
        }
        let shown = Set(known.flatMap(\.items).map(\.id))
        let rest = open.filter { !shown.contains($0.id) }
        // What was typed just now has no aisle yet: under the field, where it is seen.
        return (rest.isEmpty ? [] : [Group_(id: -1, name: nil, items: rest)]) + known
    }

    private func add() {
        let text = new.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        new = ""
        // the next one can be typed at once
        isTyping = true
        Task { problem = await store.add(text, to: id) }
    }

    private func delete(_ item: ListItem) {
        Task {
            problem = await store.change { client, root in _ = try await client.data(root + "items/\(item.id)", method: "DELETE") }
            _ = await store.loadList(id)
        }
    }
}

/// A new list, or its name, kind and colour; there it is also deleted.
struct ListForm: View {
    @Environment(\.dismiss) private var dismiss
    let store: FamilyStore
    var list: FamilyList?
    var onDeleted: () -> Void = {}
    @State private var name: String
    @State private var kind: ListKind
    @State private var color: String
    @State private var isDeleting = false
    @State private var problem: String?

    init(store: FamilyStore, list: FamilyList? = nil, onDeleted: @escaping () -> Void = {}) {
        (self.store, self.list, self.onDeleted) = (store, list, onDeleted)
        _name = State(initialValue: list?.name ?? "")
        _kind = State(initialValue: list?.kind ?? .shopping)
        _color = State(initialValue: list?.color ?? store.colors[(store.lists?.count ?? 0) % store.colors.count])
    }

    var body: some View {
        FormSheet(title: list == nil ? "New list" : "List", canSave: !name.trimmingCharacters(in: .whitespaces).isEmpty, save: save) {
            Section {
                TextField("Name", text: $name).accessibilityIdentifier("name")
                Picker("Kind", selection: $kind) {
                    Text("Shopping").tag(ListKind.shopping)
                    Text("Tasks").tag(ListKind.tasks)
                    Text("List").tag(ListKind.other)
                }
            }
            Section { ColorField(colors: store.colors, color: $color) } header: { Text("Colour") }
            if list != nil {
                Section {
                    Button(role: .destructive) { isDeleting = true } label: { Text("Delete list").foregroundStyle(MatTheme.errorText) }
                        .confirm("Delete this list with everything on it?", isPresented: $isDeleting, action: delete)
                }
            }
        }
        .problem($problem)
    }

    private func save() async -> String? {
        await store.change { client, root in
            _ = try await client.data(root + "lists" + (list.map { "/\($0.id)" } ?? ""), method: list == nil ? "POST" : "PUT",
                                      ["name": .string(name), "kind": .string(kind.rawValue), "color": .string(color)])
        }
    }

    private func delete() {
        guard let list else { return }
        Task {
            problem = await store.change { client, root in _ = try await client.data(root + "lists/\(list.id)", method: "DELETE") }
            if problem == nil {
                dismiss()
                onDeleted()
            }
        }
    }
}

/// An entry with everything it can have: a shopping list has quantities and sections, tasks have a day and somebody who does them.
struct ItemForm: View {
    @Environment(\.dismiss) private var dismiss
    let store: FamilyStore
    let item: ListItem
    @State private var text: String
    @State private var quantity: String
    @State private var aisle: Int
    @State private var notes: String
    @State private var assignee: Int64?
    @State private var due: Day?
    @State private var time: ClockTime?
    @State private var rule: Rule?
    @State private var isDeleting = false
    @State private var problem: String?

    init(store: FamilyStore, item: ListItem) {
        (self.store, self.item) = (store, item)
        _text = State(initialValue: item.text)
        _quantity = State(initialValue: item.quantity ?? "")
        _aisle = State(initialValue: item.aisle)
        _notes = State(initialValue: item.notes ?? "")
        _assignee = State(initialValue: item.assignee)
        _due = State(initialValue: item.due)
        _time = State(initialValue: item.dueTime)
        _rule = State(initialValue: Rule(item.rule))
    }

    private var isShopping: Bool { (store.list(item.listId)?.list.kind ?? store.home?.lists.first { $0.id == item.listId }?.kind) == .shopping }

    var body: some View {
        FormSheet(title: "Entry", canSave: !text.trimmingCharacters(in: .whitespaces).isEmpty, save: save) {
            Section {
                TextField("Text", text: $text).accessibilityIdentifier("text")
                if isShopping {
                    TextField("Quantity", text: $quantity)
                    if let aisles = store.me?.aisles {
                        Picker("Section of the shop", selection: $aisle) { ForEach(aisles) { Text(verbatim: $0.name).tag($0.id) } }
                    }
                }
            }
            if !isShopping {
                Section {
                    Picker("Who does it?", selection: $assignee) {
                        Text("Nobody").tag(Int64?.none)
                        ForEach(store.circle?.members ?? []) { Text(verbatim: $0.name).tag(Int64?.some($0.id)) }
                    }
                }
                Section {
                    Toggle("Due", isOn: Binding(get: { due != nil }, set: { on in
                        due = on ? .today : nil
                        if !on { (time, rule) = (nil, nil) }
                    })).tint(FamilyTheme.fill)
                    if let day = due {
                        DatePicker("Day", selection: Binding(get: { day.date }, set: { due = Day($0) }), displayedComponents: .date)
                        Toggle("Time", isOn: Binding(get: { time != nil }, set: { time = $0 ? ClockTime(minutes: 18 * 60) : nil })).tint(FamilyTheme.fill)
                        if let clock = time {
                            DatePicker("Time", selection: Binding(get: { clock.on(day) }, set: { time = ClockTime($0) }), displayedComponents: .hourAndMinute)
                        }
                        RuleFields(rule: $rule, start: day)
                    }
                }
            }
            Section { TextField("Notes", text: $notes, axis: .vertical).lineLimit(2...8) }
            Section {
                Button(role: .destructive) { isDeleting = true } label: { Text("Delete entry").foregroundStyle(MatTheme.errorText) }
                    .confirm("Delete this entry?", isPresented: $isDeleting, action: delete)
            }
        }
        .problem($problem)
    }

    private func save() async -> String? {
        let body: [String: JSONValue] = [
            "text": .string(text), "quantity": .string(quantity), "aisle": .int(Int64(aisle)), "notes": .string(notes), "assignee": assignee.map { .int($0) } ?? .null,
            "due": due.map { .string($0.text) } ?? .null, "dueTime": time.map { .string($0.text) } ?? .null, "rule": rule.map { .string($0.text) } ?? .null,
        ]
        let problem = await store.change { client, root in _ = try await client.data(root + "items/\(item.id)", method: "PUT", .object(body)) }
        guard problem == nil else { return problem }
        _ = await store.loadList(item.listId)
        if time != nil {
            Task {
                await Reminders.ask()
                await Reminders.plan(for: store)
            }
        }
        return nil
    }

    private func delete() {
        Task {
            problem = await store.change { client, root in _ = try await client.data(root + "items/\(item.id)", method: "DELETE") }
            _ = await store.loadList(item.listId)
            if problem == nil { dismiss() }
        }
    }
}
