import MatKit
import SwiftUI

/// Signing in, as in every app of the family (MatKit README › Connecting): the address, then the code the person confirms in the browser – signed in there as always,
/// also through MatIdentity. The app never sees a password.
struct SignInView: View {
    @Environment(AppModel.self) private var model
    let host: Host
    let onDone: () -> Void

    /// Why it did not work, and the same server without encryption if that is worth offering.
    private struct Problem: Equatable {
        var text: String
        var plain: URL?
    }

    @State private var address: String
    @State private var waiting: BrowserSignIn?
    @State private var showPage = false
    /// The app asks the server right now, and there is no code yet.
    @State private var isAsking = false
    @State private var problem: Problem?
    @State private var work: Task<Void, Never>?

    /// - Parameter address: the one the connection has (signing in again); nil: MatCloud's, or an empty field.
    init(host: Host, address: URL? = nil, onDone: @escaping () -> Void) {
        self.host = host
        self.onDone = onDone
        _address = State(initialValue: (address ?? (host == .cloud ? Host.cloudAddress : nil)).map(MatServer.display) ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                if let waiting { code(waiting) } else { field }
                if let problem {
                    Section {
                        Label(problem.text, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(MatTheme.errorText)
                            .accessibilityIdentifier("signInError")
                        if let plain = problem.plain {
                            Button("Connect without encryption") { connect(to: plain) }
                        }
                    }
                }
            }
            .matReadableWidth()
            .navigationTitle(Text(verbatim: host.title))
            .navigationBarTitleDisplayMode(.inline)
            .solidBar()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        work?.cancel()
                        onDone()
                    }
                }
            }
        }
        // never pulled down by accident while the person is in the browser
        .interactiveDismissDisabled(waiting != nil)
        .matSignInPage(isPresented: $showPage, url: waiting?.page, code: waiting?.code ?? "", title: String(localized: "Your code"), tint: FamilyTheme.text)
        .onDisappear { work?.cancel() }
    }

    private var field: some View {
        Section {
            // another address: what was said about the one before does not count any more
            TextField(host == .cloud ? "matcloud.info" : "family.example.com", text: Binding(get: { address }, set: { new in
                if new != address { problem = nil }
                address = new
            }))
            .textContentType(.URL)
            .keyboardType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.go)
            .onSubmit(connect)
            .accessibilityIdentifier("server")
            if !address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, MatServer.normalize(address) == nil {
                Label("That is not a valid address. Example: family.example.com", systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(MatTheme.errorText)
            }
            Button(action: connect) {
                HStack {
                    Text("Connect")
                    Spacer()
                    if isAsking { ProgressView() }
                }
            }
            .disabled(isAsking || MatServer.normalize(address) == nil)
            .accessibilityIdentifier("connect")
        } header: {
            Text(host == .cloud ? "Address of MatCloud" : "Address of MatFamily")
        } footer: {
            Text("You sign in in the browser and allow this iPhone there. The app never sees your password.")
        }
    }

    private func code(_ waiting: BrowserSignIn) -> some View {
        Section {
            MatSignInWaiting(title: String(localized: "Your code"), code: waiting.code,
                             text: String(localized: "Sign in in the browser, check that it shows this code and allow the iPhone. The app goes on by itself."),
                             openTitle: String(localized: "Open the browser"), open: waiting.page == nil ? nil : { showPage = true },
                             changeTitle: String(localized: "Change address")) {
                work?.cancel()
                reset()
            }
        } header: {
            Text(address: MatServer.display(waiting.server))
                .textCase(nil)
        }
    }

    private func connect() {
        if let typed = MatServer.normalize(address) { connect(to: typed) }
    }

    private func connect(to typed: URL) {
        guard !isAsking else { return }
        reset()
        isAsking = true
        work?.cancel()
        work = Task { [host] in
            do {
                let name = MatDevice.label()
                let (_, signIn) = try await MatServer.reach(typed) { address in
                    try await FamilyClient.signIn(at: address, host: host, deviceName: name)
                }
                try Task.checkCancellation()
                show(signIn)
                let pass = try await signIn.wait()
                try Task.checkCancellation()
                showPage = false
                model.connected(pass)
                onDone()
            } catch {
                // stopped by the person: the page shows the address again already, or is gone
                guard !Task.isCancelled else { return }
                let server = waiting?.server ?? typed
                reset()
                problem = ErrorText.connecting(error, to: server, service: host.title).map {
                    Problem(text: $0, plain: MatProblem(error) == .noEncryption ? MatServer.withoutEncryption(server) : nil)
                }
            }
        }
    }

    private func show(_ new: BrowserSignIn) {
        address = MatServer.display(new.server)
        waiting = new
        isAsking = false
        guard new.page != nil else {
            problem = Problem(text: String(localized: "The server named no valid page for the sign-in. Its public address must start with https://."))
            return
        }
        #if DEBUG
        if ProcessInfo.processInfo.environment["MATFAMILY_NO_BROWSER"] == "1" { return }
        #endif
        showPage = true
    }

    /// Back to the address, with nothing said.
    private func reset() {
        showPage = false
        waiting = nil
        isAsking = false
        problem = nil
    }
}
