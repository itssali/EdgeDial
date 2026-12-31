import SwiftUI

enum Links {
    static let profile = URL(string: "https://github.com/itssali")!
    static let repo = URL(string: "https://github.com/itssali/EdgeDial")!
    static let issues = URL(string: "https://github.com/itssali/EdgeDial/issues")!
}

/// The "About" block at the bottom of Settings.
struct AboutSection: View {
    @State private var checksAutomatically = Updates.shared.checksAutomatically

    private var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
    }

    var body: some View {
        Section("About") {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 2) {
                    Text("EdgeDial").font(.headline)
                    Text("Version \(version)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("Free and open source. Made by Ali Nasser.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)

            Toggle(isOn: $checksAutomatically) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Check for updates automatically")
                    Text("Asks GitHub once a day whether a newer version exists.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .onChange(of: checksAutomatically) { wanted in Updates.shared.checksAutomatically = wanted }
            Button("Check for Updates…") { Updates.shared.check() }

            link("Support me on GitHub", caption: "Follow me or star the project. It really helps.",
                 symbol: "heart.fill", tint: .pink, to: Links.profile)
            link("Source code", caption: "Read it, build it yourself, or send a fix.",
                 symbol: "chevron.left.forwardslash.chevron.right", tint: .secondary, to: Links.repo)
            link("Report a problem", caption: "Opens the issue list on GitHub.",
                 symbol: "ladybug.fill", tint: .secondary, to: Links.issues)
        }
    }

    private func link(_ title: String, caption: String, symbol: String, tint: Color, to url: URL) -> some View {
        Link(destination: url) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .foregroundStyle(tint)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).foregroundStyle(Color.primary)
                    Text(caption).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
