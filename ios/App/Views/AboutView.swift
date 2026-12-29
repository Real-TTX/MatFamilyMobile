import MatKit
import SwiftUI

/// The version of the app as the settings show it.
enum AppInfo {
    /// `0.1.0 (20261224.1334)`
    static var number: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "0"
        let build = info?["CFBundleVersion"] as? String ?? "0"
        return "\(version) (\(build))"
    }

    static var version: String { String(localized: "Version \(number)") }
}

/// "Über": the one place that says "MatFamily iOS", who makes it, what becomes of the data, and the pages of the maker (App Store Connect has the same addresses).
struct AboutView: View {
    static let privacyPolicy = URL(string: "https://matthix.de/datenschutz")!
    static let help = URL(string: "https://matthix.de/app-support")!
    static let imprint = URL(string: "https://matthix.de/impressum")!

    var body: some View {
        Form {
            Section {
                LabeledContent("App", value: "MatFamily iOS")
                LabeledContent("Version", value: AppInfo.number)
            } footer: {
                Text(verbatim: "© 2026 Matthias Schmoldt")
            }

            Section {
                Text("No advertising, no tracking. Your data is only in MatCloud or on your server, and on this iPhone.")
                Link("Privacy policy", destination: Self.privacyPolicy)
                    .accessibilityIdentifier("privacyPolicy")
            } header: {
                Text("Privacy")
            }

            Section {
                Link(destination: Self.help) { Label("Help and support", systemImage: "questionmark.circle") }
                Link(destination: Self.imprint) { Label("Imprint", systemImage: "info.circle") }
            }
        }
        .matReadableWidth()
        .navigationTitle(Text("About"))
        .navigationBarTitleDisplayMode(.inline)
        .solidBar()
    }
}
