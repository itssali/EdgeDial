import AppKit
import SwiftUI

final class HUDModel: ObservableObject {
    @Published var edge: Edge = .left
    @Published var control: Control = .volume
    @Published var level: Double = 0     // the real system level, shown as the number
    @Published var bar: Double = 0       // bar fill, follows the finger exactly
    @Published var muted = false
}

/// The small level indicator shown while sliding. It appears on the side of
/// the screen that matches the trackpad edge being used.
final class HUD {
    static let shared = HUD()

    private let model = HUDModel()
    private var panel: NSPanel?
    private var hideWork: DispatchWorkItem?

    private static let sideSize = CGSize(width: 64, height: 236)
    private static let topSize = CGSize(width: 280, height: 60)
    private static let margin = 22.0

    /// `animated` eases the bar to its new position (used for jumps such as
    /// double-tap). While sliding it is false: the bar tracks the finger directly.
    func show(edge: Edge, control: Control, level: Double, bar: Double, muted: Bool, animated: Bool = false) {
        guard Prefs.showHUD else { return }
        hideWork?.cancel()
        hideWork = nil

        // Assign only what changed, so a still finger doesn't redraw the HUD every frame.
        if model.control != control { model.control = control }
        if model.level != level { model.level = level }
        if model.muted != muted {
            withAnimation(.easeOut(duration: 0.2)) { model.muted = muted }
        }
        if model.bar != bar {
            if animated, self.panel?.isVisible == true {
                withAnimation(.easeOut(duration: 0.2)) { model.bar = bar }
            } else {
                model.bar = bar
            }
        }

        let panel = self.panel ?? makePanel()
        self.panel = panel
        if !panel.isVisible || model.edge != edge || panel.alphaValue < 1 {
            model.edge = edge
            panel.setFrame(frame(for: edge), display: true)
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.12
                panel.animator().alphaValue = 1
            }
        }
    }

    func hide(after delay: Double) {
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let panel = self?.panel else { return }
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.25
                panel.animator().alphaValue = 0
            }, completionHandler: {
                if panel.alphaValue == 0 { panel.orderOut(nil) }
            })
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .screenSaver
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.alphaValue = 0
        panel.contentView = NSHostingView(rootView: HUDView(model: model))
        return panel
    }

    /// Screen under the cursor, so the HUD shows up where you're looking.
    private func frame(for edge: Edge) -> CGRect {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main ?? NSScreen.screens[0]
        let area = screen.visibleFrame
        switch edge {
        case .left:
            return CGRect(x: area.minX + Self.margin, y: area.midY - Self.sideSize.height / 2,
                          width: Self.sideSize.width, height: Self.sideSize.height)
        case .right:
            return CGRect(x: area.maxX - Self.margin - Self.sideSize.width, y: area.midY - Self.sideSize.height / 2,
                          width: Self.sideSize.width, height: Self.sideSize.height)
        case .top:
            return CGRect(x: area.midX - Self.topSize.width / 2, y: area.maxY - Self.margin - Self.topSize.height,
                          width: Self.topSize.width, height: Self.topSize.height)
        }
    }
}

/// Not private: Tools/demo draws it for the README animation.
struct HUDView: View {
    @ObservedObject var model: HUDModel

    private var symbol: String {
        switch model.control {
        case .brightness: return "sun.max.fill"
        case .keyboard: return "keyboard"
        case .volume:
            if model.muted || model.level <= 0.001 { return "speaker.slash.fill" }
            if model.level < 0.34 { return "speaker.wave.1.fill" }
            if model.level < 0.67 { return "speaker.wave.2.fill" }
            return "speaker.wave.3.fill"
        }
    }

    private var shownLevel: Double { model.muted ? 0 : model.level }
    private var shownBar: Double { model.muted ? 0 : model.bar }

    var body: some View {
        Group {
            if model.edge == .top {
                HStack(spacing: 12) {
                    icon
                    bar(vertical: false).frame(height: 8)
                    percent.frame(width: 38, alignment: .trailing)
                }
                .padding(.horizontal, 18)
            } else {
                VStack(spacing: 12) {
                    percent
                    bar(vertical: true).frame(width: 8)
                    icon
                }
                .padding(.vertical, 16)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.12)))
        .environment(\.colorScheme, .dark)
    }

    private var icon: some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 26, height: 22)
    }

    private var percent: some View {
        Text("\(Int((shownLevel * 100).rounded()))")
            .font(.system(size: 14, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(.white)
    }

    private func bar(vertical: Bool) -> some View {
        GeometryReader { geometry in
            ZStack(alignment: vertical ? .bottom : .leading) {
                Rectangle().fill(.white.opacity(0.18))
                Rectangle().fill(.white)
                    .frame(width: vertical ? nil : geometry.size.width * shownBar,
                           height: vertical ? geometry.size.height * shownBar : nil)
            }
            .clipShape(Capsule())
        }
    }
}
