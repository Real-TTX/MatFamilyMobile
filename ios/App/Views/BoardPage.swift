import MatKit
import PhotosUI
import SwiftUI

/// The pin board: photos and messages of the family, the newest first.
struct BoardPage: View {
    let store: FamilyStore
    @State private var isAdding = false
    @State private var isLoading = false
    @State private var problem: String?

    var body: some View {
        Group {
            if let posts = store.posts {
                if posts.isEmpty {
                    ContentUnavailableView {
                        Label("Nothing here yet", systemImage: "photo.on.rectangle.angled")
                    } description: {
                        Text("Share a photo or a message with the family.")
                    } actions: {
                        if store.canEdit { Button("New post") { isAdding = true }.modifier(MainButton()) }
                    }
                } else {
                    feed(posts)
                }
            } else {
                Placeholder(store: store) { _ = await store.loadPosts() }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
        .navigationTitle(Text("Board"))
        .areaBar()
        .toolbar {
            CircleSwitcher(store: store)
            if store.canEdit {
                ToolbarItem(placement: .primaryAction) {
                    Button { isAdding = true } label: { Label("New post", systemImage: "square.and.pencil") }.accessibilityIdentifier("add")
                }
            }
        }
        .task(id: "\(store.tick) \(store.circleID ?? 0)") { _ = await store.loadPosts() }
        .sheet(isPresented: $isAdding) { PostForm(store: store) }
        .problem($problem)
    }

    private func feed(_ posts: [Post]) -> some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                StatusBanner(store: store)
                ForEach(posts) { PostCard(store: store, post: $0, problem: $problem) }
                if store.hasMorePosts {
                    Button {
                        isLoading = true
                        Task {
                            problem = await store.loadOlderPosts()
                            isLoading = false
                        }
                    } label: {
                        if isLoading { ProgressView() } else { Text("Older posts") }
                    }
                    .buttonStyle(.bordered)
                    .frame(minHeight: 44)
                }
            }
            .padding()
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .refreshable { problem = await store.loadPosts() }
    }
}

/// A post in the feed; everything but the heart leads to its page.
private struct PostCard: View {
    @Environment(AppModel.self) private var model
    let store: FamilyStore
    let post: Post
    @Binding var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { model.go(.post(post.id)) } label: {
                VStack(alignment: .leading, spacing: 10) {
                    PostHead(store: store, post: post)
                    if !post.text.isEmpty { Text(verbatim: post.text).multilineTextAlignment(.leading).lineLimit(8) }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("post")
            if !post.photos.isEmpty {
                PostPhotos(store: store, post: post) { model.go(.post(post.id)) }
            }
            HStack(spacing: 20) {
                LikeButton(store: store, post: post, problem: $problem)
                Button { model.go(.post(post.id)) } label: {
                    Label { Text(verbatim: post.comments.isEmpty ? "" : String(post.comments.count)) } icon: { Image(systemName: "bubble.left") }.frame(minHeight: 40)
                }
                .accessibilityLabel(Text("Comments: \(post.comments.count)"))
                Spacer()
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
        }
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

struct PostHead: View {
    let store: FamilyStore
    let post: Post

    var body: some View {
        HStack(spacing: 10) {
            InitialsRound(initials: store.circle?.member(post.author)?.initials ?? String(post.authorName.prefix(1)), color: post.authorColor, side: 36)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: post.authorName).font(.headline)
                Text(verbatim: Format.ago(post.created)).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

/// One photo in its shape, several beside one another.
struct PostPhotos: View {
    let store: FamilyStore
    let post: Post
    let open: () -> Void

    var body: some View {
        let photos = post.photos
        Button(action: open) {
            if let only = photos.first, photos.count == 1 {
                ServerPhoto(store: store, id: only.id).aspectRatio(min(max(Double(only.width) / Double(max(only.height, 1)), 0.8), 1.9), contentMode: .fit)
            } else {
                HStack(spacing: 3) {
                    ForEach(photos.prefix(2)) { photo in
                        ServerPhoto(store: store, id: photo.id)
                            .aspectRatio(0.85, contentMode: .fit)
                            .overlay {
                                if photo.id == photos[1].id, photos.count > 2 {
                                    ZStack {
                                        Color.black.opacity(0.45)
                                        Text(verbatim: "+\(photos.count - 2)").font(.title.bold()).foregroundStyle(.white)
                                    }
                                }
                            }
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Photos: \(photos.count)"))
    }
}

struct LikeButton: View {
    let store: FamilyStore
    let post: Post
    @Binding var problem: String?

    var body: some View {
        Button {
            Task { problem = await store.changePost { client, root in try await client.ask(root + "posts/\(post.id)/like", method: "POST", ["on": .bool(!post.liked)]) } }
        } label: {
            Label { Text(verbatim: post.likes == 0 ? "" : String(post.likes)) } icon: {
                Image(systemName: post.liked ? "heart.fill" : "heart").foregroundStyle(post.liked ? FamilyTheme.text : Color.secondary)
            }
            .frame(minHeight: 40)
        }
        .sensoryFeedback(.impact, trigger: post.liked)
        .accessibilityLabel(Text("Like"))
        .accessibilityValue(Text(verbatim: String(post.likes)))
        .accessibilityAddTraits(post.liked ? .isSelected : [])
        .accessibilityIdentifier("like")
    }
}

/// A post on the start page: who, the beginning of the text and its first photo.
struct PostRow: View {
    let store: FamilyStore
    let post: Post

    var body: some View {
        HStack(spacing: 12) {
            InitialsRound(initials: store.circle?.member(post.author)?.initials ?? String(post.authorName.prefix(1)), color: post.authorColor, side: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: post.text.isEmpty ? String(localized: "Photos: \(post.photos.count)") : post.text).lineLimit(2)
                Text(verbatim: "\(post.authorName) · \(Format.ago(post.created))").font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if let photo = post.photos.first {
                ServerPhoto(store: store, id: photo.id, side: 200).frame(width: 48, height: 48).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// A post with all its photos and what the others say.
struct PostPageView: View {
    @Environment(\.dismiss) private var dismiss
    let store: FamilyStore
    let id: Int64
    @State private var text = ""
    @State private var isSending = false
    @State private var isDeleting = false
    @State private var removing: Comment?
    @State private var shown: Photo?
    @State private var problem: String?

    var body: some View {
        Group {
            if let post = store.post(id) { page(post) } else { Placeholder(store: store) { _ = await store.loadPost(id) } }
        }
        .navigationTitle(Text("Post"))
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.immediately)
        .solidBar()
        .toolbar {
            if store.post(id)?.canDelete == true {
                ToolbarItem(placement: .primaryAction) {
                    Button { isDeleting = true } label: { Label("Delete post", systemImage: "trash") }.accessibilityIdentifier("delete")
                }
            }
        }
        .task(id: store.tick) { _ = await store.loadPost(id) }
        .confirm("Delete this post with its photos and comments?", isPresented: $isDeleting) {
            Task {
                problem = await store.deletePost(id)
                if problem == nil { dismiss() }
            }
        }
        .confirm("Delete this comment?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })) {
            guard let comment = removing else { return }
            Task {
                problem = await store.change { client, root in _ = try await client.data(root + "comments/\(comment.id)", method: "DELETE") }
                _ = await store.loadPost(id)
            }
        }
        .fullScreenCover(item: $shown) { photo in PhotoViewer(store: store, photos: store.post(id)?.photos ?? [photo], first: photo) }
        .problem($problem)
    }

    private func page(_ post: Post) -> some View {
        List {
            StatusSection(store: store)
            Section {
                PostHead(store: store, post: post)
                if !post.text.isEmpty { Text(verbatim: post.text).textSelection(.enabled) }
                ForEach(post.photos) { photo in
                    Button { shown = photo } label: {
                        ServerPhoto(store: store, id: photo.id).aspectRatio(max(Double(photo.width) / Double(max(photo.height, 1)), 0.6), contentMode: .fit)
                    }
                    .buttonStyle(.plain)
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .accessibilityLabel(Text("Photo of \(post.authorName)"))
                }
                LikeButton(store: store, post: post, problem: $problem).buttonStyle(.borderless)
            }
            Section {
                ForEach(post.comments) { comment in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(verbatim: comment.authorName).font(.subheadline.bold())
                            Text(verbatim: Format.ago(comment.created)).font(.caption).foregroundStyle(.secondary)
                        }
                        Text(verbatim: comment.text).textSelection(.enabled)
                    }
                    .swipeActions { if comment.canDelete { Button(role: .destructive) { removing = comment } label: { Label("Delete", systemImage: "trash") } } }
                }
                HStack {
                    TextField("Write a comment", text: $text, axis: .vertical).lineLimit(1...5).accessibilityIdentifier("comment")
                    if isSending {
                        ProgressView()
                    } else if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Button(action: send) { Image(systemName: "arrow.up.circle.fill").font(.title2) }
                            .buttonStyle(.borderless)
                            .accessibilityLabel(Text("Send"))
                            .accessibilityIdentifier("send")
                    }
                }
            } header: {
                Text("Comments")
            }
        }
        .matReadableWidth()
        .refreshable { problem = await store.loadPost(id) }
    }

    private func send() {
        isSending = true
        Task {
            problem = await store.changePost { client, root in try await client.ask(root + "posts/\(id)/comments", method: "POST", ["text": .string(text)]) }
            if problem == nil { text = "" }
            isSending = false
        }
    }
}

/// The photos of a post over the whole screen, from one to the next with a swipe; one can be passed on.
struct PhotoViewer: View {
    @Environment(\.dismiss) private var dismiss
    let store: FamilyStore
    let photos: [Photo]
    @State var first: Photo

    var body: some View {
        TabView(selection: $first) {
            ForEach(photos) { photo in
                Group {
                    if let image = store.photos.picture(photo.id, side: 2400) {
                        Image(uiImage: image).resizable().aspectRatio(contentMode: .fit)
                    } else {
                        ProgressView().tint(.white)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .task { await store.photos.load(photo.id, side: 2400, with: store.client) }
                .tag(photo)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: photos.count > 1 ? .always : .never))
        .background(Color.black.ignoresSafeArea())
        .overlay(alignment: .top) {
            HStack {
                Button { dismiss() } label: { round("xmark") }.accessibilityLabel(Text("Close")).accessibilityIdentifier("close")
                Spacer()
                if let image = store.photos.picture(first.id, side: 2400) {
                    ShareLink(item: Image(uiImage: image), preview: SharePreview(Text("Photo"), image: Image(uiImage: image))) { round("square.and.arrow.up") }
                        .accessibilityLabel(Text("Share"))
                }
            }
            .padding(.horizontal)
        }
        .statusBarHidden()
    }

    private func round(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.headline).foregroundStyle(.white).frame(width: 44, height: 44).background(.black.opacity(0.5), in: Circle())
    }
}

/// A new post: a message, photos or both.
struct PostForm: View {
    static let most = 10
    let store: FamilyStore
    @State private var text = ""
    @State private var picked: [PhotosPickerItem] = []
    @State private var photos: [Data] = []
    @State private var isReading = false
    @FocusState private var isTyping: Bool

    var body: some View {
        FormSheet(title: "New post", action: "Publish", canSave: !isReading && (!photos.isEmpty || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty), save: save) {
            Section {
                TextField("What is new?", text: $text, axis: .vertical).lineLimit(4...14).focused($isTyping).accessibilityIdentifier("text")
            }
            Section {
                PhotosPicker(selection: $picked, maxSelectionCount: Self.most, matching: .images) { Label("Choose photos", systemImage: "photo.on.rectangle") }
                    .accessibilityIdentifier("choosePhotos")
                if isReading { ProgressView() }
                if !photos.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(Array(photos.enumerated()), id: \.offset) { _, data in
                                if let image = Pictures.reduced(data, side: 300) {
                                    Image(uiImage: image).resizable().aspectRatio(contentMode: .fill).frame(width: 96, height: 96).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }
                            }
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("Photos: \(photos.count)"))
                }
            }
        }
        .onAppear { isTyping = true }
        .onChange(of: picked) { _, items in
            isReading = true
            Task {
                var read: [Data] = []
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self), let small = await Task.detached(operation: { Pictures.upload(data) }).value { read.append(small) }
                }
                guard picked == items else { return }
                (photos, isReading) = (read, false)
            }
        }
    }

    private func save() async -> String? {
        var form = FormBody()
        form.add("text", text)
        for photo in photos { form.add("photos", jpeg: photo) }
        let problem = await store.change { [form] client, root in let _: Post = try await client.upload(root + "posts", form) }
        if problem == nil { _ = await store.loadPosts() }
        return problem
    }
}
