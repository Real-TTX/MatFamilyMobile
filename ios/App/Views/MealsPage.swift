import MatKit
import SwiftUI

/// What there is to eat, a week at a time.
struct MealsPage: View {
    @Environment(AppModel.self) private var model
    @WideLayout private var wide
    let store: FamilyStore
    @State private var week = Day.today.firstOfWeek
    @State private var planning: MealPlan?
    @State private var shopping: ShopLines?
    @State private var isAsking = false
    @State private var problem: String?

    var body: some View {
        List {
            StatusSection(store: store)
            Section {
                HStack {
                    Text(verbatim: Format.range(week, week.adding(6))).font(.title3.bold()).accessibilityIdentifier("week")
                    Spacer()
                    if week != Day.today.firstOfWeek { Button("Today") { week = Day.today.firstOfWeek }.buttonStyle(.bordered).buttonBorderShape(.capsule) }
                    Button { week = week.adding(-7) } label: { Image(systemName: "chevron.left").frame(minWidth: 32, minHeight: 36) }
                        .accessibilityLabel(Text("Previous week"))
                    Button { week = week.adding(7) } label: { Image(systemName: "chevron.right").frame(minWidth: 32, minHeight: 36) }
                        .accessibilityLabel(Text("Next week"))
                        .accessibilityIdentifier("nextWeek")
                }
                .buttonStyle(.borderless)
                if store.canEdit {
                    Button(action: shop) {
                        HStack {
                            Label("Shop for the week", systemImage: "cart")
                            Spacer()
                            if isAsking { ProgressView() }
                        }
                    }
                    .disabled(isAsking)
                    .accessibilityIdentifier("shopWeek")
                }
            }
            ForEach(0..<7, id: \.self) { offset in
                let day = week.adding(offset)
                Section {
                    let meals = (store.weeks[week] ?? []).filter { $0.date == day }
                    ForEach(meals) { meal in
                        MealRow(store: store, meal: meal) { planning = MealPlan(day: day, meal: meal) }
                    }
                    if store.canEdit {
                        Button { planning = MealPlan(day: day) } label: { Label("Plan a meal", systemImage: "plus").font(.subheadline) }
                            .accessibilityIdentifier("plan.\(day.text)")
                    } else if meals.isEmpty {
                        Text("Nothing planned").foregroundStyle(.secondary)
                    }
                } header: {
                    Text(verbatim: day == .today ? "\(Format.day(day)), \(Format.shortDay(day))" : Format.longDay(day))
                }
            }
        }
        .matReadableWidth()
        .refreshable { problem = await store.loadWeek(week) }
        .navigationTitle(Text("Meals"))
        .areaBar()
        .toolbar {
            CircleSwitcher(store: store)
            if !wide {
                ToolbarItem(placement: .primaryAction) {
                    Button { model.go(.recipes) } label: { Label("Recipes", systemImage: "book") }
                        .accessibilityIdentifier("openRecipes")
                }
            }
        }
        .task(id: "\(week.text) \(store.tick) \(store.circleID ?? 0)") { _ = await store.loadWeek(week) }
        .sheet(item: $planning) { MealForm(store: store, plan: $0) }
        .sheet(item: $shopping) { ShopForm(store: store, lines: $0.lines) }
        .problem($problem)
    }

    /// What is past needs nothing any more.
    private func shop() {
        isAsking = true
        Task {
            let (lines, text) = await store.needs(from: max(week, .today), to: max(week.adding(6), .today))
            isAsking = false
            if let lines, !lines.isEmpty {
                shopping = ShopLines(lines: lines)
            } else {
                problem = text ?? String(localized: "The meals of this week have no recipe with ingredients.")
            }
        }
    }
}

/// Which meal a form is about.
struct MealPlan: Identifiable {
    let id = UUID()
    var day: Day
    var meal: Meal?
    var recipe: Int64?
}

struct ShopLines: Identifiable {
    let id = UUID()
    let lines: [String]
}

/// A meal: its recipe opens, everything else is changed.
struct MealRow: View {
    @Environment(AppModel.self) private var model
    let store: FamilyStore
    let meal: Meal
    var edit: (() -> Void)?

    var body: some View {
        HStack(spacing: 12) {
            Button {
                if let recipe = meal.recipeId { model.go(.recipe(recipe)) } else if store.canEdit { edit?() }
            } label: {
                HStack(spacing: 12) {
                    if let photo = store.recipes?.first(where: { $0.id == meal.recipeId })?.photo {
                        ServerPhoto(store: store, id: photo, side: 200, symbol: "fork.knife").frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: meal.title).foregroundStyle(Color.primary).multilineTextAlignment(.leading)
                        Text(verbatim: Format.kind(meal.kind)).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("meal")
            if store.canEdit, meal.recipeId != nil, let edit {
                Button(action: edit) { Image(systemName: "pencil").frame(minWidth: 36, minHeight: 36) }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(Text("Edit"))
            }
        }
        .task { if store.recipes == nil { _ = await store.loadRecipes() } }
    }
}

/// Plans a meal: a recipe, or simply what there is.
struct MealForm: View {
    @Environment(\.dismiss) private var dismiss
    let store: FamilyStore
    let plan: MealPlan
    @State private var day: Day
    @State private var kind: MealKind
    @State private var text: String
    @State private var recipe: Int64?
    @State private var isDeleting = false
    @State private var problem: String?

    init(store: FamilyStore, plan: MealPlan) {
        (self.store, self.plan) = (store, plan)
        _day = State(initialValue: plan.meal?.date ?? plan.day)
        _kind = State(initialValue: plan.meal?.kind ?? .dinner)
        _text = State(initialValue: plan.meal?.text ?? "")
        _recipe = State(initialValue: plan.meal?.recipeId ?? plan.recipe)
    }

    var body: some View {
        FormSheet(title: plan.meal == nil ? "Plan a meal" : "Meal", canSave: recipe != nil || !text.trimmingCharacters(in: .whitespaces).isEmpty, save: save) {
            Section {
                Picker("Recipe", selection: $recipe) {
                    Text("No recipe").tag(Int64?.none)
                    ForEach(store.recipes ?? []) { Text(verbatim: $0.name).tag(Int64?.some($0.id)) }
                }
                .pickerStyle(.navigationLink)
                .accessibilityIdentifier("recipe")
                TextField(recipe == nil ? "What is there to eat?" : "Note", text: $text).accessibilityIdentifier("text")
            }
            Section {
                DatePicker("Day", selection: Binding(get: { day.date }, set: { day = Day($0) }), displayedComponents: .date)
                Picker("Meal", selection: $kind) { ForEach(MealKind.allCases) { Text(verbatim: Format.kind($0)).tag($0) } }
            }
            if plan.meal != nil {
                Section {
                    Button(role: .destructive) { isDeleting = true } label: { Text("Remove from the plan").foregroundStyle(MatTheme.errorText) }
                        .confirm("Remove this meal from the plan?", isPresented: $isDeleting, button: "Remove", action: delete)
                }
            }
        }
        .task { _ = await store.loadRecipes() }
        .problem($problem)
    }

    private func save() async -> String? {
        await store.change { client, root in
            _ = try await client.data(root + "meals" + (plan.meal.map { "/\($0.id)" } ?? ""), method: plan.meal == nil ? "POST" : "PUT",
                                      ["date": .string(day.text), "kind": .string(kind.rawValue), "text": .string(text), "recipeId": recipe.map { .int($0) } ?? .null])
        }
    }

    private func delete() {
        guard let meal = plan.meal else { return }
        Task {
            problem = await store.change { client, root in _ = try await client.data(root + "meals/\(meal.id)", method: "DELETE") }
            if problem == nil { dismiss() }
        }
    }
}

/// Which ingredients go onto which shopping list: what is in the house is left out with a tap.
struct ShopForm: View {
    let store: FamilyStore
    let lines: [String]
    @State private var left: Set<Int> = []
    @State private var list: Int64?

    private var lists: [FamilyList] { (store.lists ?? store.home?.lists ?? []).filter { $0.kind == .shopping } }

    var body: some View {
        FormSheet(title: "Shopping list", action: "Add", canSave: left.count < lines.count, save: save) {
            if lists.count > 1 {
                Section {
                    Picker("Which list?", selection: Binding(get: { list ?? lists.first?.id }, set: { list = $0 })) {
                        ForEach(lists) { Text(verbatim: $0.name).tag(Int64?.some($0.id)) }
                    }
                }
            }
            Section {
                ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                    Button { if left.remove(index) == nil { left.insert(index) } } label: {
                        HStack {
                            Image(systemName: left.contains(index) ? "circle" : "checkmark.circle.fill")
                                .foregroundStyle(left.contains(index) ? Color.secondary : FamilyTheme.text)
                            Text(verbatim: line).foregroundStyle(left.contains(index) ? Color.secondary : Color.primary)
                            Spacer()
                        }
                    }
                    .accessibilityAddTraits(left.contains(index) ? [] : .isSelected)
                }
            } footer: {
                Text("Tap what you still have.")
            }
        }
        .task { _ = await store.loadLists() }
    }

    private func save() async -> String? {
        let chosen = lines.enumerated().filter { !left.contains($0.offset) }.map { JSONValue.string($0.element) }
        let target = list ?? lists.first?.id
        return await store.changeList { client, root in
            try await client.ask(root + "shop", method: "POST", ["listId": target.map { .int($0) } ?? .null, "lines": .array(chosen)])
        }
    }
}
