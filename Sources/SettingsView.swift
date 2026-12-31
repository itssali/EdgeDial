import SwiftUI

/// Live finger positions for the trackpad picture in Settings and in the
/// welcome guide. Only updated while one of those windows is open (`live`,
/// set by the app delegate).
final class PadModel: ObservableObject {
    static let shared = PadModel()
    var live = false
    @Published var fingers: [CGPoint] = []   // normalized, origin bottom-left
    @Published var everSawTouch = false
    @Published var triedEdges: Set<Edge> = []   // edges slid on since the welcome guide opened

    /// Called by the gesture engine when a slide starts.
    func noteSlide(on edge: Edge) {
        guard live, !triedEdges.contains(edge) else { return }
        triedEdges.insert(edge)
    }

    func update(touches: [Touch]) {
        guard live else { return }
        let points = touches.filter(\.isDown).map { CGPoint(x: $0.x, y: $0.y) }
        if points != fingers { fingers = points }
        if !points.isEmpty, !everSawTouch { everSawTouch = true }
    }
}

struct SettingsView: View {
    @AppStorage(Key.enabled) private var enabled = true
    @AppStorage(Key.haptics) private var haptics = true
    @AppStorage(Key.showHUD) private var showHUD = true

    @AppStorage(Key.volumeEnabled) private var volumeEnabled = true
    @AppStorage(Key.brightnessEnabled) private var brightnessEnabled = true
    @AppStorage(Key.keyboardEnabled) private var keyboardEnabled = true
    @AppStorage(Key.swapSides) private var swapSides = false
    @AppStorage(Key.edgeWidth) private var edgeWidth = 1

    @AppStorage(Key.startDistance) private var startDistance = 1
    @AppStorage(Key.speed) private var speed = 1
    @AppStorage(Key.snapSteps) private var snapSteps = true
    @AppStorage(Key.freezeCursor) private var freezeCursor = true
    @AppStorage(Key.fineKey) private var fineKey = "option"
    @AppStorage(Key.activationKey) private var activationKey = "none"

    @AppStorage(Key.volumeTap) private var volumeTap = "mute"
    @AppStorage(Key.brightnessTap) private var brightnessTap = "none"
    @AppStorage(Key.volumeCustom) private var volumeCustom = 0.25
    @AppStorage(Key.brightnessCustom) private var brightnessCustom = 1.0

    @ObservedObject private var pad = PadModel.shared
    @State private var launchAtLogin = LoginItem.isOn
    @State private var loginError: String?

    private var volumeSide: String { swapSides ? "right" : "left" }
    private var brightnessSide: String { swapSides ? "left" : "right" }

    var body: some View {
        Form {
            Section {
                Toggle("Edge gestures", isOn: $enabled)
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { wanted in setLaunchAtLogin(wanted) }
                if let loginError {
                    Text(loginError).font(.caption).foregroundStyle(.red)
                }
            }

            Section("Edges") {
                PadPreview(fingers: pad.fingers, zone: [0.07, 0.11, 0.16][min(max(edgeWidth, 0), 2)],
                           left: swapSides ? (brightnessEnabled ? "sun.max.fill" : nil) : (volumeEnabled ? "speaker.wave.2.fill" : nil),
                           right: swapSides ? (volumeEnabled ? "speaker.wave.2.fill" : nil) : (brightnessEnabled ? "sun.max.fill" : nil),
                           top: keyboardEnabled ? "keyboard" : nil)
                    .frame(height: 150)
                    .frame(maxWidth: .infinity)
                    .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 4, trailing: 12))
                Text(pad.everSawTouch ? "Trackpad is being read. Your fingers show up above."
                                      : "Touch the trackpad: your fingers should show up above.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Toggle("Volume on the \(volumeSide) edge", isOn: $volumeEnabled)
                Toggle("Brightness on the \(brightnessSide) edge", isOn: $brightnessEnabled)
                Toggle("Keyboard backlight on the top edge", isOn: $keyboardEnabled)
                Toggle("Swap sides", isOn: $swapSides)
                Picker("Edge width", selection: $edgeWidth) {
                    Text("Narrow").tag(0)
                    Text("Normal").tag(1)
                    Text("Wide").tag(2)
                }
                .pickerStyle(.segmented)
            }

            Section("Sliding") {
                Picker("Starts after sliding", selection: $startDistance) {
                    Text("4 mm").tag(0)
                    Text("7 mm").tag(1)
                    Text("12 mm").tag(2)
                }
                .pickerStyle(.segmented)
                Picker("Speed", selection: $speed) {
                    Text("Slow").tag(0)
                    Text("Normal").tag(1)
                    Text("Fast").tag(2)
                }
                .pickerStyle(.segmented)
                Toggle("Snap to 16 steps", isOn: $snapSteps)
                Toggle("Freeze the cursor while sliding", isOn: $freezeCursor)
                Toggle("Haptic ticks", isOn: $haptics)
                Toggle("Show the level on screen", isOn: $showHUD)
                modifierPicker("Hold for fine control", selection: $fineKey)
                modifierPicker("Only work while holding", selection: $activationKey)
            }

            Section("Double-tap an edge") {
                Picker("Volume edge", selection: $volumeTap) {
                    Text("Nothing").tag("none")
                    Text("Mute / unmute").tag("mute")
                    Text("Jump to a set level").tag("custom")
                }
                if volumeTap == "custom" {
                    levelSlider("Volume level", value: $volumeCustom)
                }
                Picker("Brightness edge", selection: $brightnessTap) {
                    Text("Nothing").tag("none")
                    Text("Jump to a set level").tag("custom")
                }
                if brightnessTap == "custom" {
                    levelSlider("Brightness level", value: $brightnessCustom)
                }
            }

            AboutSection()
        }
        .formStyle(.grouped)
        .frame(width: 440, height: 720)
        .onAppear { launchAtLogin = LoginItem.isOn }
    }

    private func modifierPicker(_ title: String, selection: Binding<String>) -> some View {
        Picker(title, selection: selection) {
            Text("Off").tag("none")
            Text("⌥ Option").tag("option")
            Text("⌘ Command").tag("command")
            Text("⌃ Control").tag("control")
            Text("⇧ Shift").tag("shift")
            Text("fn").tag("fn")
        }
    }

    private func levelSlider(_ title: String, value: Binding<Double>) -> some View {
        HStack {
            Text(title)
            Slider(value: value, in: 0...1)
            Text("\(Int((value.wrappedValue * 100).rounded()))%")
                .monospacedDigit()
                .frame(width: 44, alignment: .trailing)
        }
    }

    private func setLaunchAtLogin(_ wanted: Bool) {
        // When macOS refuses, the switch is set back below, which calls this
        // again; the guard stops that second call from wiping the error.
        guard wanted != LoginItem.isOn else { return }
        loginError = LoginItem.set(wanted)
        launchAtLogin = LoginItem.isOn
    }
}

/// A drawing of the trackpad: tinted edge zones plus a dot per finger.
/// Edges listed in `done` turn green with a tick (used by the welcome guide).
struct PadPreview: View {
    let fingers: [CGPoint]
    let zone: Double          // zone width as a fraction of the pad width
    let left: String?
    let right: String?
    let top: String?
    var done: Set<Edge> = []
    var tint: Color = .accentColor   // Tools/demo passes a fixed colour

    var body: some View {
        GeometryReader { geometry in
            let height = geometry.size.height
            let width = min(geometry.size.width, height * 1.6)
            let zoneSize = width * zone
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.primary.opacity(0.06))
                if let top {
                    zoneShape(symbol: top, done: done.contains(.top))
                        .frame(width: width, height: zoneSize)
                }
                if let left {
                    zoneShape(symbol: left, done: done.contains(.left))
                        .frame(width: zoneSize, height: height)
                }
                if let right {
                    zoneShape(symbol: right, done: done.contains(.right))
                        .frame(width: zoneSize, height: height)
                        .offset(x: width - zoneSize)
                }
                ForEach(Array(fingers.enumerated()), id: \.offset) { _, finger in
                    Circle()
                        .fill(tint)
                        .frame(width: 16, height: 16)
                        .offset(x: finger.x * width - 8, y: (1 - finger.y) * height - 8)
                }
            }
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.15)))
            .frame(maxWidth: .infinity)
        }
    }

    private func zoneShape(symbol: String, done: Bool) -> some View {
        Rectangle()
            .fill((done ? Color.green : tint).opacity(done ? 0.32 : 0.22))
            .overlay(Image(systemName: done ? "checkmark" : symbol).font(.system(size: 10)).foregroundStyle(.secondary))
            .animation(.easeOut(duration: 0.2), value: done)
    }
}
