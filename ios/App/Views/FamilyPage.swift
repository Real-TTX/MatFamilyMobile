import MatKit
import SwiftUI

/// The circle: who belongs to it, invitations, the subscription of the calendar, other circles.
struct FamilyPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    let store: FamilyStore
    @State private var sheet: Sheet?
    @State private var invites: [Invitation] = []
    @State private var feed: URL?
    @State private var isAskingFeed = false
    @State private var isEndingFeed = false
    @State private var isLeaving = false
    @State private var problem: String?

    private enum Sheet: Identifiable {
        case member(Member?), circle, newCircle, join, invite
        var id: String {
            switch self {
            case .member(let member): "member\(member?.id ?? 0)"
            case .circle: "circle"
            case .newCircle: "newCircle"
            case .join: "join"
            case .invite: "invite"
            }
        }
    }

    var body: some View {
        Group {
            if let circle = store.circle { page(circle) } else { Placeholder(store: store) { await store.refresh() } }
        }
        .navigationTitle(Text("Family"))
        .areaBar(isInline: true)
        .toolbar {
            if store.circle?.isAdmin == true {
                ToolbarItem(placement: .primaryAction) { Button("Edit") { sheet = .circle }.accessibilityIdentifier("editCircle") }
            }
        }
        .task(id: "\(store.tick) \(store.circleID ?? 0)") { await loadInvites() }
        .onChange(of: store.circleID) { feed = nil }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .member(let member): MemberForm(store: store, member: member)
            case .circle: CircleForm(store: store, circle: store.circle)
            case .newCircle: CircleForm(store: store, circle: nil)
            case .join: JoinForm(store: store)
            case .invite: InviteForm(store: store)
            }
        }
        .problem($problem)
    }

    private func page(_ circle: CircleDetail) -> some View {
        Form {
            StatusSection(store: store)
            Section {
                ForEach(circle.members) { member in
                    let isOpen = circle.isAdmin || member.isMe
                    Button { if isOpen { sheet = .member(member) } } label: { row(member, isOpen: isOpen) }
                        .disabled(!isOpen)
                        .accessibilityIdentifier("member")
                }
                if circle.isAdmin {
                    Button { sheet = .member(nil) } label: { Label("Add a person", systemImage: "person.badge.plus") }.accessibilityIdentifier("addMember")
                }
            } header: {
                Text(verbatim: circle.name).textCase(nil)
            }
            if circle.isAdmin {
                Section {
                    ForEach(invites) { invite in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: circle.member(invite.memberId)?.name ?? Self.role(invite.role))
                                Text("until \(invite.expires.formatted(date: .abbreviated, time: .omitted))").font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if let url = URL(string: invite.url) {
                                ShareLink(item: url) { Label("Share", systemImage: "square.and.arrow.up").labelStyle(.iconOnly).frame(minWidth: 40, minHeight: 36) }.buttonStyle(.borderless)
                            }
                        }
                        .swipeActions { Button(role: .destructive) { revoke(invite) } label: { Label("Delete", systemImage: "trash") } }
                    }
                    Button { sheet = .invite } label: { Label("Invite", systemImage: "envelope") }.accessibilityIdentifier("invite")
                } header: {
                    Text("Invitations")
                } footer: {
                    Text("An invitation works once, for 7 days.")
                }
            }
            Section {
                if let feed {
                    Button { subscribe(feed) } label: { Label("Subscribe", systemImage: "calendar.badge.plus") }
                    ShareLink(item: feed) { Label("Share the address", systemImage: "square.and.arrow.up") }
                    Button(role: .destructive) { isEndingFeed = true } label: { Text("End the subscription").foregroundStyle(MatTheme.errorText) }
                        .confirm("End the subscription? The address stops working.", isPresented: $isEndingFeed, button: "Stop it", action: endFeed)
                } else {
                    Button(action: loadFeed) {
                        HStack {
                            Label("Show in another calendar", systemImage: "calendar")
                            Spacer()
                            if isAskingFeed { ProgressView() }
                        }
                    }
                    .disabled(isAskingFeed)
                    .accessibilityIdentifier("feed")
                }
            } header: {
                Text("Calendar subscription")
            } footer: {
                if feed != nil { Text("Whoever has this address can read your events.") }
            }
            Section {
                ForEach((store.me?.circles ?? []).filter { $0.id != circle.id }) { other in
                    Button { model.selectCircle(other.id) } label: {
                        HStack {
                            ColorDot(color: other.color)
                            Text(verbatim: other.name).foregroundStyle(Color.primary)
                        }
                    }
                }
                Button { sheet = .newCircle } label: { Label("New circle", systemImage: "plus") }
                Button { sheet = .join } label: { Label("Accept an invitation", systemImage: "envelope.open") }.accessibilityIdentifier("join")
            } header: {
                Text("Other circles")
            }
            if let me = circle.members.first(where: \.isMe) {
                Section {
                    Button(role: .destructive) { isLeaving = true } label: { Text("Leave this circle").foregroundStyle(MatTheme.errorText) }
                        .confirm("Leave this circle? You no longer see its calendar, lists and photos.", isPresented: $isLeaving, button: "Leave") {
                            Task { problem = await store.leave { client, root in _ = try await client.data(root + "members/\(me.id)", method: "DELETE") } }
                        }
                }
            }
        }
        .matReadableWidth()
        .refreshable { await store.refresh() }
    }

    private func row(_ member: Member, isOpen: Bool) -> some View {
        HStack(spacing: 12) {
            Avatar(member: member, side: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: member.name).foregroundStyle(Color.primary)
                Text(verbatim: [Self.role(member.role), member.birthday.map { $0.date.formatted(.dateTime.day().month(.wide)) }].compactMap { $0 }.joined(separator: " · "))
                    .font(.subheadline).foregroundStyle(Color.secondary)
            }
            Spacer()
            // Colours of their own: inside a button .secondary is a pale accent.
            if isOpen { Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(Color(.tertiaryLabel)).accessibilityHidden(true) }
        }
        .accessibilityElement(children: .combine)
    }

    static func role(_ role: Role) -> String {
        switch role {
        case .admin: String(localized: "Organiser")
        case .adult: String(localized: "Adult")
        case .child: String(localized: "Child")
        case .guest: String(localized: "Guest")
        }
    }

    private func loadInvites() async {
        guard store.circle?.isAdmin == true, let client = store.client, let id = store.circleID else { return invites = [] }
        if let new: [Invitation] = try? await client.ask("circles/\(id)/invites"), id == store.circleID { invites = new }
    }

    private func revoke(_ invite: Invitation) {
        Task {
            problem = await store.change { client, root in _ = try await client.data(root + "invites/\(invite.id)", method: "DELETE") }
            await loadInvites()
        }
    }

    private func loadFeed() {
        struct Feed: Decodable { let url: String }
        isAskingFeed = true
        Task {
            problem = await store.change { client, root in
                let answer: Feed = try await client.ask(root + "feed", method: "POST", .object([:]))
                feed = URL(string: answer.url)
            }
            isAskingFeed = false
        }
    }

    /// The calendar of iOS asks itself whether it may subscribe.
    private func subscribe(_ feed: URL) {
        var parts = URLComponents(url: feed, resolvingAgainstBaseURL: false)
        parts?.scheme = "webcal"
        if let url = parts?.url { openURL(url) }
    }

    private func endFeed() {
        Task {
            problem = await store.change { client, root in _ = try await client.data(root + "feed", method: "DELETE") }
            if problem == nil { feed = nil }
        }
    }
}

/// A member: a child or a grandmother is one without an account.
struct MemberForm: View {
    @Environment(\.dismiss) private var dismiss
    let store: FamilyStore
    let member: Member?
    @State private var name: String
    @State private var color: String
    @State private var role: Role
    @State private var birthday: Day?
    @State private var isDeleting = false
    @State private var problem: String?

    init(store: FamilyStore, member: Member?) {
        (self.store, self.member) = (store, member)
        let used = store.circle?.members.map(\.color) ?? []
        _name = State(initialValue: member?.name ?? "")
        _color = State(initialValue: member?.color ?? store.colors.first { !used.contains($0) } ?? store.colors[0])
        _role = State(initialValue: member?.role ?? .child)
        _birthday = State(initialValue: member?.birthday)
    }

    private var isAdmin: Bool { store.circle?.isAdmin == true }

    var body: some View {
        FormSheet(title: "Person", canSave: !name.trimmingCharacters(in: .whitespaces).isEmpty, save: save) {
            Section {
                TextField("Name", text: $name).accessibilityIdentifier("name")
                if isAdmin { RolePicker(role: $role, hasAdmin: member?.hasAccount == true) }
            }
            Section {
                Toggle("Birthday", isOn: Binding(get: { birthday != nil }, set: { birthday = $0 ? Day(year: 2015, month: 6, day: 15) : nil })).tint(FamilyTheme.fill)
                if let day = birthday {
                    DatePicker("Birthday", selection: Binding(get: { day.date }, set: { birthday = Day($0) }), in: ...Date(), displayedComponents: .date)
                }
            }
            Section { ColorField(colors: store.colors, color: $color) } header: { Text("Colour") }
            if let member, isAdmin, !member.isMe {
                Section {
                    Button(role: .destructive) { isDeleting = true } label: { Text("Remove from the circle").foregroundStyle(MatTheme.errorText) }
                        .confirm("Remove this person from the circle?", isPresented: $isDeleting, button: "Remove") {
                            Task {
                                problem = await store.change { client, root in _ = try await client.data(root + "members/\(member.id)", method: "DELETE") }
                                if problem == nil { dismiss() }
                            }
                        }
                }
            }
        }
        .problem($problem)
    }

    private func save() async -> String? {
        await store.change { client, root in
            _ = try await client.data(root + "members" + (member.map { "/\($0.id)" } ?? ""), method: member == nil ? "POST" : "PUT",
                                      ["name": .string(name), "color": .string(color), "role": .string(role.rawValue), "birthday": birthday.map { .string($0.text) } ?? .null])
        }
    }
}

/// What somebody may do, with a sentence about it.
struct RolePicker: View {
    @Binding var role: Role
    var hasAdmin = true

    var body: some View {
        Picker("Role", selection: $role) {
            ForEach(Role.allCases.filter { $0 != .admin || hasAdmin }) { Text(verbatim: FamilyPage.role($0)).tag($0) }
        }
        Text(hint).font(.footnote).foregroundStyle(.secondary)
    }

    private var hint: LocalizedStringKey {
        switch role {
        case .admin: "Can do everything, also invite and remove people."
        case .adult: "Can add and change everything."
        case .child: "Joins in, but does not delete what others made."
        case .guest: "Only looks, for example grandparents or a babysitter."
        }
    }
}

/// An invitation is a link: it is passed on with whatever the family uses.
struct InviteForm: View {
    @Environment(\.dismiss) private var dismiss
    let store: FamilyStore
    @State private var role = Role.adult
    @State private var member: Int64?
    @State private var url: URL?

    private var without: [Member] { store.circle?.members.filter { !$0.hasAccount } ?? [] }

    var body: some View {
        if let url {
            NavigationStack {
                Form {
                    Section {
                        Text(verbatim: url.absoluteString).font(.footnote).textSelection(.enabled)
                        ShareLink(item: url) { Label("Share the invitation", systemImage: "square.and.arrow.up").font(.headline) }.accessibilityIdentifier("shareInvite")
                    } footer: {
                        Text("An invitation works once, for 7 days.")
                    }
                }
                .matReadableWidth()
                .navigationTitle(Text("Invitation"))
                .navigationBarTitleDisplayMode(.inline)
                .solidBar()
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.accessibilityIdentifier("done") } }
            }
        } else {
            // the form stays open: it goes on with the link
            NavigationStack {
                InviteFields(store: store, role: $role, member: $member, without: without) { url = $0 } cancel: { dismiss() }
            }
        }
    }
}

private struct InviteFields: View {
    let store: FamilyStore
    @Binding var role: Role
    @Binding var member: Int64?
    let without: [Member]
    let made: (URL) -> Void
    let cancel: () -> Void
    @State private var isAsking = false
    @State private var problem: String?

    var body: some View {
        Form {
            Section {
                if !without.isEmpty {
                    Picker("Who?", selection: $member) {
                        Text("Somebody new").tag(Int64?.none)
                        ForEach(without) { Text(verbatim: $0.name).tag(Int64?.some($0.id)) }
                    }
                }
                if member == nil { RolePicker(role: $role) }
            }
            Section {
                Button(action: ask) {
                    HStack {
                        Text("Create the invitation")
                        Spacer()
                        if isAsking { ProgressView() }
                    }
                }
                .disabled(isAsking)
                .accessibilityIdentifier("createInvite")
            }
        }
        .matReadableWidth()
        .navigationTitle(Text("Invite"))
        .navigationBarTitleDisplayMode(.inline)
        .solidBar()
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: cancel) } }
        .problem($problem)
    }

    private func ask() {
        isAsking = true
        let role = without.first { $0.id == member }?.role ?? role
        Task {
            var invite: Invitation?
            problem = await store.change { client, root in
                invite = try await client.ask(root + "invites", method: "POST", ["role": .string(role.rawValue), "memberId": member.map { .int($0) } ?? .null])
            }
            isAsking = false
            if let url = invite.flatMap({ URL(string: $0.url) }) { made(url) }
        }
    }
}

/// The name and the colour of a circle, or a new one.
struct CircleForm: View {
    @Environment(\.dismiss) private var dismiss
    let store: FamilyStore
    let circle: CircleDetail?
    @State private var name: String
    @State private var color: String
    @State private var isDeleting = false
    @State private var problem: String?

    init(store: FamilyStore, circle: CircleDetail?) {
        (self.store, self.circle) = (store, circle)
        _name = State(initialValue: circle?.name ?? "")
        _color = State(initialValue: circle?.color ?? store.colors[0])
    }

    var body: some View {
        FormSheet(title: circle == nil ? "New circle" : "Circle", canSave: !name.trimmingCharacters(in: .whitespaces).isEmpty, save: save) {
            Section { TextField("e.g. The Millers", text: $name).accessibilityIdentifier("name") } header: { Text("Name of the circle") }
            Section { ColorField(colors: store.colors, color: $color) } header: { Text("Colour") }
            if let circle {
                Section {
                    Button(role: .destructive) { isDeleting = true } label: { Text("Delete circle").foregroundStyle(MatTheme.errorText) }
                        .confirm("Delete “\(circle.name)” with the calendar, lists, recipes and photos? This cannot be undone.", isPresented: $isDeleting) {
                            Task {
                                problem = await store.leave { client, root in _ = try await client.data(String(root.dropLast()), method: "DELETE") }
                                if problem == nil { dismiss() }
                            }
                        }
                }
            }
        }
        .problem($problem)
    }

    private func save() async -> String? {
        let body: JSONValue = ["name": .string(name), "color": .string(color)]
        if circle != nil { return await store.change { client, root in _ = try await client.data(String(root.dropLast()), method: "PUT", body) } }
        return await store.enter { try await $0.ask("circles", method: "POST", body) }
    }
}

/// Accepts an invitation: the link somebody of the family sent.
struct JoinForm: View {
    let store: FamilyStore
    @State private var link = ""

    /// The token at the end of the link.
    static func token(_ text: String) -> UUID? {
        text.trimmingCharacters(in: .whitespacesAndNewlines).split(whereSeparator: { "/?#".contains($0) }).reversed().lazy.compactMap { UUID(uuidString: String($0)) }.first
    }

    var body: some View {
        FormSheet(title: "Invitation", action: "Join", canSave: Self.token(link) != nil, save: save) {
            Section {
                TextField("https://", text: $link).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled().accessibilityIdentifier("link")
                PasteButton(payloadType: String.self) { texts in Task { @MainActor in link = texts.first ?? link } }
            } footer: {
                Text("Paste the link you were sent.")
            }
        }
    }

    private func save() async -> String? {
        guard let token = Self.token(link)?.uuidString.lowercased() else { return nil }
        return await store.enter { try await $0.ask("invites/\(token)/join", method: "POST", .object([:])) }
    }
}

/// Signed in, but in no circle yet.
struct FirstCirclePage: View {
    let store: FamilyStore
    @State private var isMaking = false
    @State private var isJoining = false
    @State private var showsSettings = false

    var body: some View {
        NavigationStack {
            ContentUnavailableView {
                Label("What is your family called?", systemImage: "house")
            } description: {
                Text("Then you invite the others.")
            } actions: {
                Button("New circle") { isMaking = true }.modifier(MainButton()).accessibilityIdentifier("newCircle")
                Button("Accept an invitation") { isJoining = true }.padding(.top, 8)
            }
            .background(Color(.systemGroupedBackground))
            .toolbar {
                ToolbarItem(placement: .primaryAction) { Button { showsSettings = true } label: { Label("Settings", systemImage: "gearshape") } }
            }
            .navigationDestination(isPresented: $showsSettings) { SettingsView() }
        }
        .sheet(isPresented: $isMaking) { CircleForm(store: store, circle: nil) }
        .sheet(isPresented: $isJoining) { JoinForm(store: store) }
    }
}
