import MatKit
import SwiftUI

/// The first start: which MatFamily.
struct WelcomeView: View {
    @State private var connecting: Host?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    MatWelcomeHeader(logo: Image("Logo"), name: "MatFamily", text: String(localized: "Calendar, lists, meals and photos of your family."))
                }
                .listRowBackground(Color.clear)

                Section {
                    Button { connecting = .cloud } label: {
                        Label("Sign in with MatCloud", systemImage: Host.cloud.symbol)
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .listRowBackground(FamilyTheme.fill)
                    .accessibilityIdentifier("connectCloud")
                }

                Section {
                    Button { connecting = .own } label: {
                        Label("Connect your own MatFamily", systemImage: Host.own.symbol)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .accessibilityIdentifier("connectServer")
                }
            }
            .matReadableWidth()
            .sheet(item: $connecting) { host in
                SignInView(host: host) { connecting = nil }
            }
        }
    }
}

extension Host: Identifiable {
    var id: Self { self }
    var symbol: String { self == .cloud ? "icloud" : "server.rack" }
}
