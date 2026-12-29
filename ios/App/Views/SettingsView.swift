import MatKit
import SwiftUI

/// The settings: the app at the top, the connections and new ones, the reminders, the language, the page "Über".
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @AppStorage(Preferences.remindsKey) private var reminds = true
    @State private var adding: Host?

    var body: some View {
        Group {
            Form {
                Section {
                    // as the head of the menu of the PWAs: logo, name and version – never a server or its address (private)
                    MatAppHeader(logo: Image("Logo"), name: "MatFamily", lines: [AppInfo.version])
                }

                Section {
                    ForEach(model.connections) { connection in
                        NavigationLink {
                            ConnectionView(connectionID: connection.id)
                                .matPushedPage()
                        } label: {
                            ConnectionRow(connection: connection, status: model.stores[connection.id]?.status ?? .idle,
                                          isShown: connection.id == model.currentID && model.connections.count > 1)
                        }
                        .accessibilityIdentifier("connection")
                    }
                    Button { adding = .cloud } label: { Label("Sign in with MatCloud", systemImage: Host.cloud.symbol) }
                        .accessibilityIdentifier("addCloud")
                    Button { adding = .own } label: { Label("Connect your own MatFamily", systemImage: Host.own.symbol) }
                        .accessibilityIdentifier("addServer")
                } header: {
                    Text("Connections")
                }

                Section {
                    Toggle("Reminders on this iPhone", isOn: $reminds)
                        .tint(FamilyTheme.fill)
                        .accessibilityIdentifier("reminds")
                        .onChange(of: reminds) {
                            Task {
                                await Reminders.ask()
                                await Reminders.plan(for: model.current)
                            }
                        }
                }

                Section {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    } label: {
                        LabeledContent("Language") {
                            Text(verbatim: Locale.current.localizedString(forLanguageCode: Bundle.main.preferredLocalizations.first ?? "en") ?? "")
                                .foregroundStyle(Color.secondary)
                        }
                    }
                    .foregroundStyle(Color.primary)
                    NavigationLink("About") { AboutView().matPushedPage() }
                        .accessibilityIdentifier("about")
                }
            }
            .matReadableWidth()
            .navigationTitle(Text("Settings"))
            .areaBar(isInline: true)
            .sheet(item: $adding) { host in
                SignInView(host: host) { adding = nil }
            }
        }
    }
}

private struct ConnectionRow: View {
    let connection: Connection
    let status: FamilyStatus
    let isShown: Bool

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                // most are the address of a server
                Text(address: connection.name)
                Text(verbatim: connection.accountName ?? connection.account)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let text = status.text {
                    Text(verbatim: text)
                        .font(.caption)
                        .foregroundStyle(status.color)
                }
            }
            Spacer()
            if isShown {
                Image(systemName: "checkmark")
                    .foregroundStyle(FamilyTheme.text)
                    .accessibilityLabel(Text("Shown"))
            }
        }
    }
}

extension FamilyStatus {
    var color: Color {
        switch self {
        case .reached: MatTheme.okText
        case .idle, .loading: .secondary
        case .offline, .signedOut: MatTheme.warningText
        case .failed: MatTheme.errorText
        }
    }
}

/// A connection: its name, address and account, whether it works; show it, connect it again, disconnect it.
struct ConnectionView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let connectionID: String
    @State private var name = ""
    @State private var isRemoving = false

    private var connection: Connection? { model.connections.first { $0.id == connectionID } }
    private var store: FamilyStore? { model.stores[connectionID] }

    var body: some View {
        Form {
            if let connection, let store {
                Section {
                    TextField("Name", text: $name)
                        .onSubmit { model.rename(connectionID, to: name) }
                    LabeledContent("Address") { Text(address: connection.address) }
                    LabeledContent("Account", value: connection.account)
                    if let text = store.status.text {
                        LabeledContent("Status") {
                            Text(verbatim: text)
                                .foregroundStyle(store.status.color)
                                .accessibilityIdentifier("connectionState")
                        }
                    }
                }

                Section {
                    if connection.id != model.currentID {
                        Button("Show this connection") {
                            model.select(connection.id)
                            model.show(.today)
                        }
                    }
                    Button("Connect again") { model.reconnecting = connection }
                        .accessibilityIdentifier("connectAgain")
                }

                Section {
                    Button(role: .destructive) { isRemoving = true } label: {
                        Text("Disconnect …")
                            .foregroundStyle(MatTheme.errorText)
                    }
                    .accessibilityIdentifier("disconnect")
                    .alert(Text("Disconnect this connection?"), isPresented: $isRemoving) {
                        Button("Disconnect", role: .destructive) {
                            model.disconnect(connectionID)
                            dismiss()
                        }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("Your data stays on the server.")
                    }
                }
            }
        }
        .matReadableWidth()
        .navigationTitle(Text(verbatim: connection?.name ?? ""))
        .navigationBarTitleDisplayMode(.inline)
        .solidBar()
        .task { await store?.refresh() }
        .onAppear { name = connection?.name ?? "" }
        .onDisappear { if let connection, name != connection.name { model.rename(connectionID, to: name) } }
    }
}
