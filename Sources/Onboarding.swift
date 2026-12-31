import SwiftUI

/// The welcome guide. It opens the first time the app runs, and again from
/// "Welcome Guide…" in the menu bar item. Four pages: welcome, try a slide,
/// two options, done.
struct OnboardingView: View {
    /// Called by the Done button; the app delegate closes the window.
    let onFinish: () -> Void

    @State private var page = 0
    private let lastPage = 3

    var body: some View {
        VStack(spacing: 0) {
            // A ZStack so the old and new page overlap while they cross-fade.
            ZStack {
                currentPage
                    .id(page)
                    .transition(.opacity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 44)
            .padding(.top, 44)

            HStack {
                Button("Back") { show(page - 1) }
                    .opacity(page == 0 ? 0 : 1)
                    .disabled(page == 0)
                Spacer()
                Button(page == lastPage ? "Done" : "Continue") {
                    if page == lastPage { onFinish() } else { show(page + 1) }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
            .overlay(PageDots(count: lastPage + 1, current: page))
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
        }
        .frame(width: 560, height: 500)
    }

    @ViewBuilder private var currentPage: some View {
        switch page {
        case 0: WelcomePage()
        case 1: TryPage()
        case 2: OptionsPage()
        default: DonePage()
        }
    }

    private func show(_ target: Int) {
        withAnimation(.easeInOut(duration: 0.25)) { page = target }
    }
}

// MARK: - Pages

private struct WelcomePage: View {
    @State private var appeared = false

    var body: some View {
        VStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 124, height: 124)
                .scaleEffect(appeared ? 1 : 0.85)
                .opacity(appeared ? 1 : 0)
            PageTitle("Welcome to EdgeDial",
                      "Slide a finger along an edge of your trackpad to change a level. No keys, no menus.")
            HStack(spacing: 12) {
                EdgeCard(edge: "Left edge", control: Edge.left.control)
                EdgeCard(edge: "Top edge", control: Edge.top.control)
                EdgeCard(edge: "Right edge", control: Edge.right.control)
            }
            .padding(.top, 12)
            Spacer(minLength: 0)
        }
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) { appeared = true }
        }
    }
}

/// Live trackpad picture. Each edge gets a tick once a slide has started on it.
private struct TryPage: View {
    @ObservedObject private var pad = PadModel.shared

    private var noTrackpad: Bool {
        !MultitouchMonitor.shared.isAvailable || MultitouchMonitor.shared.deviceCount == 0
    }

    var body: some View {
        VStack(spacing: 14) {
            PageTitle("Try it", "Rest one finger on an edge of the trackpad, then slide along it.")
            PadPreview(fingers: pad.fingers, zone: 0.11,
                       left: symbol(for: .left), right: symbol(for: .right), top: symbol(for: .top),
                       done: pad.triedEdges)
                .frame(height: 170)
                .padding(.top, 6)
            HStack(spacing: 10) {
                ForEach([Edge.left, .top, .right], id: \.self) { edge in
                    TriedChip(control: edge.control, tried: pad.triedEdges.contains(edge),
                              off: !Prefs.isOn(edge.control))
                }
            }
            Text(noTrackpad ? "No trackpad found. EdgeDial needs a built-in trackpad or a Magic Trackpad."
                            : "This is the real thing: the level changes as you slide.")
                .font(.caption)
                .foregroundStyle(noTrackpad ? Color.orange : Color.secondary)
            Spacer(minLength: 0)
        }
    }

    /// nil hides the zone, for an edge that is switched off in Settings.
    private func symbol(for edge: Edge) -> String? {
        Prefs.isOn(edge.control) ? edge.control.symbol : nil
    }
}

private struct OptionsPage: View {
    @AppStorage(Key.swapSides) private var swapSides = false
    @State private var launchAtLogin = LoginItem.isOn
    @State private var loginError: String?
    @State private var checksAutomatically = Updates.shared.checksAutomatically

    var body: some View {
        VStack(spacing: 14) {
            PageTitle("Make it yours", "Three choices to start with. Everything else is in Settings.")
            VStack(spacing: 0) {
                OptionRow(title: "Launch at login",
                          caption: "Start EdgeDial when you log in, so the edges always work.",
                          isOn: $launchAtLogin)
                Divider().padding(.leading, 16)
                OptionRow(title: "Swap sides",
                          caption: "Volume on the right edge, brightness on the left.",
                          isOn: $swapSides)
                Divider().padding(.leading, 16)
                OptionRow(title: "Check for updates",
                          caption: "Ask GitHub once a day whether a newer version exists.",
                          isOn: $checksAutomatically)
            }
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.05)))
            .padding(.top, 6)
            if let loginError {
                Text(loginError).font(.caption).foregroundStyle(.red)
            }
            VStack(alignment: .leading, spacing: 10) {
                Tip(symbol: "hand.tap.fill", text: "Double-tap the volume edge to mute.")
                Tip(symbol: "option", text: "Hold Option while sliding for finer steps.")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
            .padding(.leading, 16)
            Spacer(minLength: 0)
        }
        .onChange(of: launchAtLogin) { wanted in
            // When macOS refuses, the switch is set back below, which calls
            // this again; the guard stops that second call from wiping the error.
            guard wanted != LoginItem.isOn else { return }
            loginError = LoginItem.set(wanted)
            launchAtLogin = LoginItem.isOn
        }
        .onChange(of: checksAutomatically) { wanted in Updates.shared.checksAutomatically = wanted }
    }
}

private struct DonePage: View {
    var body: some View {
        VStack(spacing: 14) {
            // A small drawing of the menu bar with the EdgeDial icon picked out.
            HStack(spacing: 16) {
                Image(systemName: "wifi")
                Image(nsImage: MenuBarIcon.image)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .foregroundStyle(.white)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.accentColor))
                Image(systemName: "battery.75")
                Image(systemName: "magnifyingglass")
            }
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 22)
            .padding(.vertical, 10)
            .background(Capsule().fill(Color.primary.opacity(0.06)))
            .padding(.bottom, 14)
            PageTitle("You're all set",
                      "EdgeDial stays in the menu bar. Click its icon to pause the edges or open Settings.")
        }
        // This page is short, so it sits in the middle instead of at the top.
        .frame(maxHeight: .infinity)
        .padding(.bottom, 30)
    }
}

// MARK: - Small pieces

private struct PageTitle: View {
    let title: String
    let subtitle: String

    init(_ title: String, _ subtitle: String) {
        self.title = title
        self.subtitle = subtitle
    }

    var body: some View {
        VStack(spacing: 8) {
            Text(title).font(.system(size: 27, weight: .bold))
            Text(subtitle)
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct EdgeCard: View {
    let edge: String
    let control: Control

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: control.symbol)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(height: 26)
            Text(edge).font(.system(size: 13, weight: .semibold))
            Text(control.title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.05)))
    }
}

private struct TriedChip: View {
    let control: Control
    let tried: Bool
    let off: Bool      // switched off in Settings, so it can't be tried

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: tried ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(tried ? Color.green : Color.secondary)
            Text(off ? "\(control.title) (off)" : control.title)
        }
        .font(.system(size: 12, weight: .medium))
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(tried ? Color.green.opacity(0.14) : Color.primary.opacity(0.05)))
        .opacity(off ? 0.5 : 1)
        .animation(.easeOut(duration: 0.2), value: tried)
    }
}

private struct OptionRow: View {
    let title: String
    let caption: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(caption).font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

private struct Tip: View {
    let symbol: String
    let text: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(Color.accentColor)
                .frame(width: 20)
            Text(text).font(.system(size: 13)).foregroundStyle(.secondary)
        }
    }
}

private struct PageDots: View {
    let count: Int
    let current: Int

    var body: some View {
        HStack(spacing: 7) {
            ForEach(0..<count, id: \.self) { index in
                Circle()
                    .fill(index == current ? Color.accentColor : Color.primary.opacity(0.18))
                    .frame(width: 7, height: 7)
            }
        }
    }
}

// Names and pictures for the three controls, as shown in the guide.
extension Control {
    var title: String {
        switch self {
        case .volume: return "Volume"
        case .brightness: return "Brightness"
        case .keyboard: return "Keyboard backlight"
        }
    }

    var symbol: String {
        switch self {
        case .volume: return "speaker.wave.2.fill"
        case .brightness: return "sun.max.fill"
        case .keyboard: return "keyboard"
        }
    }
}
