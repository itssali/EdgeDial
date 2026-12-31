// Draws the animation at the top of the README (docs/demo.gif).
// Run it with Tools/make-demo.sh.
//
// It is a drawing, not a screen recording: a small laptop seen from above,
// with a finger sliding on the trackpad. The trackpad picture (PadPreview)
// and the level display (HUDView) are the app's own views, so the animation
// changes when they change.

import AppKit
import SwiftUI

// MARK: - What is on screen at one moment

struct DemoState {
    var caption = ""
    var symbol = "speaker.wave.2.fill"
    var captionOpacity = 1.0
    var finger: CGPoint?          // position on the trackpad, 0...1, origin bottom-left
    var ripple: Double?           // 0...1 while a tap ring is spreading
    var hudOpacity = 0.0
    var edge: Edge = .left
    var control: Control = .volume
    var level = 0.3
    var muted = false
    var brightness = 0.95         // of the drawn screen
    var keyGlow = 0.3             // of the drawn keyboard
}

let duration = 13.0
let framesPerSecond = 20.0

/// 0 before `start`, 1 after `end`, smooth in between.
func ramp(_ t: Double, _ start: Double, _ end: Double) -> Double {
    let x = min(max((t - start) / (end - start), 0), 1)
    return x * x * (3 - 2 * x)
}

/// The whole script of the animation: four scenes, one after the other.
func state(at t: Double) -> DemoState {
    var s = DemoState()
    let zoneMiddle = 0.055   // the middle of an edge zone, as a fraction of the pad width

    switch t {
    case ..<3.4:    // 1. Volume: slide up the left edge.
        s.caption = "Slide the left edge for volume"
        s.symbol = "speaker.wave.2.fill"
        s.captionOpacity = ramp(t, 0.0, 0.3)
        let travel = ramp(t, 0.6, 2.2)
        if t >= 0.4, t < 2.7 { s.finger = CGPoint(x: zoneMiddle, y: 0.22 + 0.58 * travel) }
        s.edge = .left; s.control = .volume
        s.level = 0.30 + 0.58 * travel
        s.hudOpacity = ramp(t, 0.7, 0.85) * (1 - ramp(t, 3.1, 3.35))

    case ..<6.8:    // 2. Brightness: down and back up the right edge.
        let u = t - 3.4
        s.caption = "Slide the right edge for brightness"
        s.symbol = "sun.max.fill"
        let down = ramp(u, 0.6, 1.7), up = ramp(u, 1.8, 2.7)
        let y = 0.80 - 0.50 * down + 0.50 * up
        if u >= 0.4, u < 2.95 { s.finger = CGPoint(x: 1 - zoneMiddle, y: y) }
        s.edge = .right; s.control = .brightness
        s.level = 0.95 - 0.55 * down + 0.55 * up
        s.brightness = s.level
        s.hudOpacity = ramp(u, 0.7, 0.85) * (1 - ramp(u, 3.1, 3.35))

    case ..<10.2:   // 3. Keyboard backlight: right and back left along the top edge.
        let u = t - 6.8
        s.caption = "Slide the top edge for keyboard backlight"
        s.symbol = "keyboard"
        let right = ramp(u, 0.6, 1.7), left = ramp(u, 1.8, 2.7)
        let x = 0.25 + 0.50 * right - 0.50 * left
        if u >= 0.4, u < 2.95 { s.finger = CGPoint(x: x, y: 0.912) }
        s.edge = .top; s.control = .keyboard
        s.level = 0.30 + 0.55 * right - 0.55 * left
        s.keyGlow = s.level
        s.hudOpacity = ramp(u, 0.7, 0.85) * (1 - ramp(u, 3.1, 3.35))

    default:        // 4. Double-tap the left edge: mute.
        let u = t - 10.2
        s.caption = "Double-tap an edge to mute"
        s.symbol = "hand.tap.fill"
        let firstTap = u >= 0.5 && u < 0.64, secondTap = u >= 0.82 && u < 0.96
        if firstTap || secondTap { s.finger = CGPoint(x: zoneMiddle, y: 0.5) }
        if u >= 0.5, u < 0.82 { s.ripple = (u - 0.5) / 0.32 }
        if u >= 0.82, u < 1.3 { s.ripple = (u - 0.82) / 0.48 }
        s.edge = .left; s.control = .volume
        s.level = 0.88
        s.muted = u >= 0.9
        s.hudOpacity = ramp(u, 0.9, 1.0) * (1 - ramp(u, 2.2, 2.45))
        s.captionOpacity = 1 - ramp(u, 2.5, 2.8)
    }
    return s
}

// MARK: - The drawing

let violet = Color(red: 0x84 / 255.0, green: 0x66 / 255.0, blue: 0xFF / 255.0)
let canvas = CGSize(width: 760, height: 604)

struct DemoView: View {
    let state: DemoState
    @ObservedObject var hud: HUDModel

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: state.symbol).font(.system(size: 20, weight: .semibold)).foregroundStyle(violet)
                Text(state.caption).font(.system(size: 22, weight: .semibold, design: .rounded)).foregroundStyle(.white)
            }
            .opacity(state.captionOpacity)
            .frame(height: 76)

            screen.frame(width: 460, height: 250)
            Spacer().frame(height: 4)
            body_.frame(width: 460, height: 250)
            Spacer(minLength: 0)
        }
        .frame(width: canvas.width, height: canvas.height)
        .background(LinearGradient(colors: [Color(white: 0.105), Color(white: 0.055)], startPoint: .top, endPoint: .bottom))
        .environment(\.colorScheme, .dark)
    }

    /// The laptop screen: wallpaper, a menu bar, and the level display on the matching side.
    private var screen: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.36, green: 0.28, blue: 0.80), Color(red: 0.16, green: 0.42, blue: 0.82), Color(red: 0.78, green: 0.38, blue: 0.62)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(spacing: 0) {
                HStack(spacing: 9) {
                    Spacer()
                    Image(nsImage: MenuBarIcon.image).resizable().frame(width: 11, height: 11)
                    Image(systemName: "wifi").font(.system(size: 8, weight: .semibold))
                    Image(systemName: "battery.75").font(.system(size: 9))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .frame(height: 15)
                .background(Color.black.opacity(0.22))
                Spacer()
            }
            HUDView(model: hud)
                .frame(width: state.edge == .top ? 280 : 64, height: state.edge == .top ? 60 : 236)
                .scaleEffect(0.72)
                .opacity(state.hudOpacity)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: hudAlignment)
                .padding(.horizontal, state.edge == .top ? 0 : -2)
                .padding(.top, state.edge == .top ? 14 : 0)
            Color.black.opacity((1 - state.brightness) * 0.8)
        }
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(white: 0.02)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.10)))
    }

    private var hudAlignment: Alignment {
        switch state.edge {
        case .left: return .leading
        case .right: return .trailing
        case .top: return .top
        }
    }

    /// The laptop body: three rows of keys, then the trackpad with the finger.
    private var body_: some View {
        VStack(spacing: 12) {
            VStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { _ in
                    HStack(spacing: 5) {
                        ForEach(0..<13, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(Color.white.opacity(0.07 + 0.55 * state.keyGlow))
                                .frame(width: 28, height: 15)
                        }
                    }
                }
            }
            .padding(.top, 14)

            PadPreview(fingers: state.finger.map { [$0] } ?? [], zone: 0.11,
                       left: "speaker.wave.2.fill", right: "sun.max.fill", top: "keyboard",
                       tint: violet)   // the system accent colour draws grey in a window that is never shown
                .overlay(GeometryReader { geometry in
                    if let ripple = state.ripple {
                        let side = 18 + 46 * ripple
                        let width = min(geometry.size.width, geometry.size.height * 1.6)
                        let left = (geometry.size.width - width) / 2
                        Circle().strokeBorder(Color.white.opacity(0.7 * (1 - ripple)), lineWidth: 2)
                            .frame(width: side, height: side)
                            .offset(x: left + 0.055 * width - side / 2, y: geometry.size.height * 0.5 - side / 2)
                    }
                })
                .frame(width: 250, height: 150)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color(white: 0.16)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.10)))
    }
}

// MARK: - Writing the frames

let arguments = CommandLine.arguments
guard arguments.count == 2 else {
    print("Usage: demo <folder for the frames>")
    exit(1)
}
let folder = URL(fileURLWithPath: arguments[1])
try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)   // no Dock icon, no window on screen

let hud = HUDModel()
let hosting = NSHostingView(rootView: DemoView(state: state(at: 0), hud: hud))
hosting.frame = CGRect(origin: .zero, size: canvas)
// The window is never shown; it only gives the view somewhere to draw.
let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
window.contentView = hosting

let frameCount = Int(duration * framesPerSecond)
for index in 0..<frameCount {
    let now = state(at: Double(index) / framesPerSecond)
    hud.edge = now.edge
    hud.control = now.control
    hud.level = now.level
    hud.bar = now.level
    hud.muted = now.muted
    hosting.rootView = DemoView(state: now, hud: hud)
    hosting.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.02))   // let SwiftUI finish drawing

    guard let bitmap = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else { continue }
    hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
    let name = String(format: "frame-%04d.png", index)
    try bitmap.representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent(name))
}
print("Wrote \(frameCount) frames to \(folder.path)")
