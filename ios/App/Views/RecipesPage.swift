import MatKit
import PhotosUI
import SwiftUI

/// The recipes of the family, the favourites first.
struct RecipesPage: View {
    let store: FamilyStore
    @State private var search = ""
    @State private var isAdding = false
    @State private var problem: String?

    private var found: [Recipe] {
        let word = search.trimmingCharacters(in: .whitespaces)
        return (store.recipes ?? []).filter { word.isEmpty || $0.name.localizedStandardContains(word) }
    }

    var body: some View {
        Group {
            if let recipes = store.recipes {
                if recipes.isEmpty {
                    ContentUnavailableView {
                        Label("No recipes yet", systemImage: "book")
                    } description: {
                        Text("Collect what tastes good to all of you.")
                    } actions: {
                        if store.canEdit { Button("New recipe") { isAdding = true }.modifier(MainButton()) }
                    }
                } else {
                    grid
                }
            } else {
                Placeholder(store: store) { _ = await store.loadRecipes() }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
        .navigationTitle(Text("Recipes"))
        .navigationBarTitleDisplayMode(.inline)
        .solidBar()
        .toolbar {
            if store.canEdit {
                ToolbarItem(placement: .primaryAction) {
                    Button { isAdding = true } label: { Label("New recipe", systemImage: "plus") }.accessibilityIdentifier("add")
                }
            }
        }
        .task(id: "\(store.tick) \(store.circleID ?? 0)") { _ = await store.loadRecipes() }
        .sheet(isPresented: $isAdding) { RecipeForm(store: store) }
        .problem($problem)
    }

    private var grid: some View {
        ScrollView {
            StatusBanner(store: store).padding(.horizontal)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 158, maximum: 280), spacing: 14)], spacing: 14) {
                ForEach(found) { recipe in
                    NavigationLink(value: Route.recipe(recipe.id)) { RecipeCard(store: store, recipe: recipe) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("recipe")
                }
            }
            .padding()
            if found.isEmpty { ContentUnavailableView.search(text: search) }
        }
        .refreshable { problem = await store.loadRecipes() }
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Search recipes"))
    }
}

struct RecipeCard: View {
    let store: FamilyStore
    let recipe: Recipe

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ServerPhoto(store: store, id: recipe.photo, side: 700, symbol: "fork.knife")
                .aspectRatio(4 / 3, contentMode: .fit)
                .overlay(alignment: .topTrailing) {
                    if recipe.favorite {
                        Image(systemName: "heart.fill").font(.footnote).foregroundStyle(.white).padding(7).background(FamilyTheme.fill, in: Circle()).padding(8)
                            .accessibilityLabel(Text("Favourite"))
                    }
                }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: recipe.name).font(.headline).lineLimit(2, reservesSpace: false)
                Text(verbatim: recipe.details).font(.subheadline).foregroundStyle(.secondary)
            }
            .padding(12)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

extension Recipe {
    var details: String { [minutes.map { String(localized: "\($0) min") }, String(localized: "\(servings) servings")].compactMap { $0 }.joined(separator: " · ") }
}

/// A recipe to cook from: the ingredients for as many as eat, the steps in large letters.
struct RecipePage: View {
    @Environment(\.dismiss) private var dismiss
    let store: FamilyStore
    let id: Int64
    @State private var servings: Int?
    @State private var lines: [String]?
    @State private var used: Set<Int> = []
    @State private var isEditing = false
    @State private var isDeleting = false
    @State private var planning: MealPlan?
    @State private var shopping: ShopLines?
    @State private var problem: String?

    private var recipe: RecipeDetail? { store.recipeDetails[id] }

    var body: some View {
        Group {
            if let recipe { page(recipe) } else { Placeholder(store: store) { _ = await store.loadRecipe(id) } }
        }
        .navigationTitle(Text("Recipe"))
        .navigationBarTitleDisplayMode(.inline)
        .solidBar()
        .toolbar {
            if store.canEdit, let recipe {
                ToolbarItem(placement: .primaryAction) {
                    Button { favorite(!recipe.favorite) } label: { Label("Favourite", systemImage: recipe.favorite ? "heart.fill" : "heart") }
                        .accessibilityIdentifier("favorite")
                }
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button { isEditing = true } label: { Label("Edit recipe", systemImage: "pencil") }
                        Button(role: .destructive) { isDeleting = true } label: { Label("Delete recipe", systemImage: "trash") }
                    } label: {
                        Label("Actions", systemImage: "ellipsis.circle")
                    }
                    .accessibilityIdentifier("actions")
                }
            }
        }
        .task(id: store.tick) {
            _ = await store.loadRecipe(id)
            if let servings { lines = await store.lines(of: id, servings: servings) }
        }
        .sheet(isPresented: $isEditing) { if let recipe { RecipeForm(store: store, recipe: recipe) } }
        .sheet(item: $planning) { MealForm(store: store, plan: $0) }
        .sheet(item: $shopping) { ShopForm(store: store, lines: $0.lines) }
        .confirm("Delete this recipe? It also disappears from the plan.", isPresented: $isDeleting, action: delete)
        .problem($problem)
    }

    private func page(_ recipe: RecipeDetail) -> some View {
        let shown = lines ?? recipe.lines
        return Form {
            Section {
                if recipe.photo != nil {
                    ServerPhoto(store: store, id: recipe.photo, side: 1600, symbol: "fork.knife")
                        .aspectRatio(16 / 10, contentMode: .fit)
                        .listRowInsets(EdgeInsets())
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: recipe.name).font(.title2.bold()).accessibilityIdentifier("recipeName")
                    if let minutes = recipe.minutes { Label("\(minutes) min", systemImage: "clock").font(.subheadline).foregroundStyle(.secondary) }
                }
                if store.canEdit {
                    Button { planning = MealPlan(day: .today, recipe: id) } label: { Label("Plan", systemImage: "calendar.badge.plus") }
                        .accessibilityIdentifier("planRecipe")
                    if !shown.isEmpty {
                        Button { shopping = ShopLines(lines: shown) } label: { Label("To the shopping list", systemImage: "cart.badge.plus") }
                            .accessibilityIdentifier("shopRecipe")
                    }
                }
                if let source = recipe.source.flatMap({ MatServer.webPage($0) }) {
                    Link(destination: source) { Label { Text(verbatim: source.host() ?? "") } icon: { Image(systemName: "link") } }
                }
            }
            if !shown.isEmpty {
                Section {
                    Stepper(value: Binding(get: { servings ?? recipe.servings }, set: { scale(to: $0) }), in: 1...100) {
                        Text("\(servings ?? recipe.servings) servings").font(.headline)
                    }
                    .accessibilityIdentifier("servings")
                    ForEach(Array(shown.enumerated()), id: \.offset) { index, line in
                        Button { if used.remove(index) == nil { used.insert(index) } } label: {
                            Text(verbatim: line)
                                .strikethrough(used.contains(index))
                                .foregroundStyle(used.contains(index) ? Color.secondary : Color.primary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                } header: {
                    Text("Ingredients")
                }
            }
            if !recipe.stepLines.isEmpty {
                Section {
                    ForEach(Array(recipe.stepLines.enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(verbatim: String(index + 1)).font(.title3.bold()).foregroundStyle(FamilyTheme.text).frame(minWidth: 22, alignment: .leading)
                            Text(verbatim: step).font(.title3)
                        }
                        .padding(.vertical, 4)
                    }
                } header: {
                    Text("Preparation")
                }
            }
        }
        .matReadableWidth()
    }

    private func scale(to count: Int) {
        servings = count
        Task {
            let new = await store.lines(of: id, servings: count)
            guard servings == count else { return }
            if let new { lines = new } else {
                // without a network the amounts stay as they are written
                (servings, lines) = (nil, nil)
                problem = String(localized: "The server cannot be reached.")
            }
        }
    }

    private func favorite(_ on: Bool) {
        Task { problem = await store.change { client, root in _ = try await client.data(root + "recipes/\(id)/favorite", method: "POST", ["on": .bool(on)]) } }
    }

    private func delete() {
        Task {
            problem = await store.change { client, root in _ = try await client.data(root + "recipes/\(id)", method: "DELETE") }
            if problem == nil { dismiss() }
        }
    }
}

/// A new recipe, or one that is changed.
struct RecipeForm: View {
    let store: FamilyStore
    let recipe: RecipeDetail?
    @State private var name: String
    @State private var ingredients: String
    @State private var steps: String
    @State private var servings: Int
    @State private var minutes: String
    @State private var source: String
    @State private var picked: PhotosPickerItem?
    @State private var photo: Data?
    @State private var removesPhoto = false

    init(store: FamilyStore, recipe: RecipeDetail? = nil) {
        (self.store, self.recipe) = (store, recipe)
        _name = State(initialValue: recipe?.name ?? "")
        _ingredients = State(initialValue: recipe?.ingredients ?? "")
        _steps = State(initialValue: recipe?.steps ?? "")
        _servings = State(initialValue: recipe?.servings ?? 4)
        _minutes = State(initialValue: recipe?.minutes.map(String.init) ?? "")
        _source = State(initialValue: recipe?.source ?? "")
    }

    var body: some View {
        FormSheet(title: recipe == nil ? "New recipe" : "Recipe", canSave: !name.trimmingCharacters(in: .whitespaces).isEmpty, save: save) {
            Section {
                TextField("Name", text: $name).accessibilityIdentifier("name")
                Stepper("\(servings) servings", value: $servings, in: 1...100)
                LabeledContent("Minutes") { TextField("Minutes", text: $minutes, prompt: Text(verbatim: "30")).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
            }
            Section {
                TextField("500 g flour", text: $ingredients, axis: .vertical).lineLimit(4...20).accessibilityIdentifier("ingredients")
            } header: {
                Text("Ingredients")
            } footer: {
                Text("One per line.")
            }
            Section {
                TextField("Mix everything", text: $steps, axis: .vertical).lineLimit(4...30)
            } header: {
                Text("Preparation")
            } footer: {
                Text("One step per line.")
            }
            Section {
                if let photo, let image = UIImage(data: photo) {
                    Image(uiImage: image).resizable().aspectRatio(contentMode: .fit).frame(maxHeight: 200).frame(maxWidth: .infinity).accessibilityHidden(true)
                } else if recipe?.photo != nil, !removesPhoto {
                    ServerPhoto(store: store, id: recipe?.photo, side: 700).aspectRatio(16 / 10, contentMode: .fit).listRowInsets(EdgeInsets())
                }
                PhotosPicker(selection: $picked, matching: .images) { Label("Choose a photo", systemImage: "photo") }
                if photo != nil || (recipe?.photo != nil && !removesPhoto) {
                    Button(role: .destructive) { (photo, picked, removesPhoto) = (nil, nil, true) } label: { Label("Remove the photo", systemImage: "trash").foregroundStyle(MatTheme.errorText) }
                }
            }
            Section {
                TextField("https://", text: $source).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
            } header: {
                Text("Address of the recipe")
            }
        }
        .onChange(of: picked) { _, item in
            guard let item else { return }
            Task { photo = (try? await item.loadTransferable(type: Data.self)).flatMap { Pictures.upload($0) } }
        }
    }

    private func save() async -> String? {
        var form = FormBody()
        for (field, value) in [("name", name), ("ingredients", ingredients), ("steps", steps), ("servings", String(servings)), ("minutes", minutes.trimmingCharacters(in: .whitespaces)),
                               ("source", source.trimmingCharacters(in: .whitespaces)), ("favorite", recipe?.favorite == true ? "true" : "false")] {
            form.add(field, value)
        }
        if removesPhoto, photo == nil { form.add("removePhoto", "true") }
        if let photo { form.add("photo", jpeg: photo) }
        return await store.change { [form] client, root in
            let _: RecipeDetail = try await client.upload(root + "recipes" + (recipe.map { "/\($0.id)" } ?? ""), method: recipe == nil ? "POST" : "PUT", form)
        }
    }
}
