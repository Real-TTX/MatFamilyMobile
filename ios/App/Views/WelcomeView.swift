import MatKit
import SwiftUI

/// The first start: which MatFamily.
struct WelcomeView: View {
    @State private var isConnecting = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    MatWelcomeHeader(logo: Image("Logo"), name: "MatFamily", text: String(localized: "Calendar, lists, meals and photos of your family."))
                }
                .listRowBackground(Color.clear)

                Section {
                    Button { isConnecting = true } label: {
                        Label("Connect MatFamily", systemImage: "server.rack")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .listRowBackground(FamilyTheme.fill)
                    .accessibilityIdentifier("connectServer")
                }
            }
            .matReadableWidth()
            .sheet(isPresented: $isConnecting) {
                SignInView { isConnecting = false }
            }
        }
    }
}
