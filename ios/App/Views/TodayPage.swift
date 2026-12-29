import MatKit
import SwiftUI

/// The start: what is today, what comes, what is to do, what there is to eat and what is new on the pin board.
struct TodayPage: View {
    @Environment(AppModel.self) private var model
    @WideLayout private var wide
    let store: FamilyStore
    @State private var adding: Adding?
    @State private var editing: ListItem?
    @State private var problem: String?

    private enum Adding: String, Identifiable {
        case event, post
        var id: String { rawValue }
    }

    var body: some View {
        Group {
            if let home = store.home {
                if wide { columns(home) } else { List { StatusSection(store: store); left(home); right(home) } }
            } else {
                Placeholder(store: store) { await store.refresh() }
            }
        }
        .background(Color(.systemGroupedBackground))
        .refreshable { await store.refresh() }
        .navigationTitle(Text(verbatim: store.circle?.name ?? ""))
        .pageBar()
        .toolbar {
            CircleSwitcher(store: store)
            if store.canEdit {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button { adding = .event } label: { Label("New event", systemImage: "calendar.badge.plus") }
                        Button { adding = .post } label: { Label("New post", systemImage: "square.and.pencil") }
                    } label: {
                        Label("New", systemImage: "plus")
                    }
                    .accessibilityIdentifier("add")
                }
            }
            if !wide {
                ToolbarItem(placement: .primaryAction) {
                    Button { model.go(.family) } label: { Label("Family", systemImage: "person.2") }
                        .accessibilityIdentifier("openFamily")
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { model.go(.settings) } label: { Label("Settings", systemImage: "gearshape") }
                        .accessibilityIdentifier("openSettings")
                }
            }
        }
        .sheet(item: $adding) { what in
            switch what {
            case .event: EventForm(store: store, day: .today)
            case .post: PostForm(store: store)
            }
        }
        .sheet(item: $editing) { ItemForm(store: store, item: $0) }
        .problem($problem)
    }

    /// On the iPad two columns beside one another, so that the page uses the height.
    private func columns(_ home: Home) -> some View {
        VStack(spacing: 0) {
            StatusBanner(store: store).padding(.horizontal, 20)
            HStack(spacing: 0) {
                List { left(home) }
                List { right(home) }
            }
        }
    }

    @ViewBuilder
    private func left(_ home: Home) -> some View {
        Section {
            if home.now.isEmpty {
                Text("Nothing planned for today.").foregroundStyle(.secondary)
            }
            ForEach(home.now) { OccurrenceLink(store: store, event: $0, day: home.today) }
        } header: {
            Text(verbatim: Format.longDay(home.today))
        }
        if !home.tasks.isEmpty {
            Section {
                ForEach(home.tasks) { task in
                    ItemRow(store: store, item: task) {
                        Task { problem = await store.check(task, done: !store.isDone(task)) }
                    } open: {
                        if store.canEdit { editing = task } else { model.go(.list(task.listId)) }
                    }
                }
            } header: {
                Text("Tasks")
            }
        }
        if !home.soon.isEmpty {
            Section {
                ForEach(home.soon) { OccurrenceLink(store: store, event: $0, day: $0.start, showsDay: true) }
            } header: {
                Text("Coming up")
            }
        }
    }

    @ViewBuilder
    private func right(_ home: Home) -> some View {
        Section {
            if home.meals.isEmpty { Text("Nothing planned yet.").foregroundStyle(.secondary) }
            ForEach(home.meals) { MealRow(store: store, meal: $0) }
        } header: {
            Text("Food today")
        }
        if let lists = store.lists ?? home.lists as [FamilyList]?, !lists.isEmpty {
            Section {
                ForEach(lists.prefix(5)) { ListLink(list: $0) }
            } header: {
                Text("Lists")
            }
        }
        if !home.posts.isEmpty {
            Section {
                ForEach(home.posts.prefix(3)) { post in
                    NavigationLink(value: Route.post(post.id)) { PostRow(store: store, post: post) }
                        .accessibilityIdentifier("post")
                }
            } header: {
                Text("Board")
            }
        }
    }
}
