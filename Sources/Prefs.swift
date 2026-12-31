import Foundation
import CoreGraphics

/// UserDefaults keys. The settings window writes them with @AppStorage,
/// the gesture engine reads them through `Prefs`.
enum Key {
    static let enabled = "enabled"
    static let volumeEnabled = "volumeEnabled"
    static let brightnessEnabled = "brightnessEnabled"
    static let keyboardEnabled = "keyboardEnabled"
    static let swapSides = "swapSides"
    static let edgeWidth = "edgeWidth"            // 0 narrow, 1 normal, 2 wide
    static let startDistance = "startDistance"    // 0 short, 1 medium, 2 long
    static let speed = "speed"                    // 0 slow, 1 normal, 2 fast
    static let haptics = "haptics"
    static let showHUD = "showHUD"
    static let freezeCursor = "freezeCursor"
    static let snapSteps = "snapSteps"
    static let fineKey = "fineKey"                // modifier name, see Prefs.flags
    static let activationKey = "activationKey"    // modifier name, see Prefs.flags
    static let volumeTap = "volumeTap"            // none | mute | custom
    static let brightnessTap = "brightnessTap"    // none | custom
    static let volumeCustom = "volumeCustom"
    static let brightnessCustom = "brightnessCustom"
    static let debugLog = "debugLog"
    static let guideShown = "guideShown"          // the welcome guide has opened once
}

enum Prefs {
    private static let d = UserDefaults.standard

    static func registerDefaults() {
        d.register(defaults: [
            Key.enabled: true,
            Key.volumeEnabled: true,
            Key.brightnessEnabled: true,
            Key.keyboardEnabled: true,
            Key.swapSides: false,
            Key.edgeWidth: 1,
            Key.startDistance: 1,
            Key.speed: 1,
            Key.haptics: true,
            Key.showHUD: true,
            Key.freezeCursor: true,
            Key.snapSteps: true,
            Key.fineKey: "option",
            Key.activationKey: "none",
            Key.volumeTap: "mute",
            Key.brightnessTap: "none",
            Key.volumeCustom: 0.25,
            Key.brightnessCustom: 1.0,
            Key.debugLog: false,
        ])
    }

    static var enabled: Bool { d.bool(forKey: Key.enabled) }
    static var swapSides: Bool { d.bool(forKey: Key.swapSides) }
    static var haptics: Bool { d.bool(forKey: Key.haptics) }
    static var showHUD: Bool { d.bool(forKey: Key.showHUD) }
    static var freezeCursor: Bool { d.bool(forKey: Key.freezeCursor) }
    static var snapSteps: Bool { d.bool(forKey: Key.snapSteps) }
    static var debugLog: Bool { d.bool(forKey: Key.debugLog) }
    static var volumeTap: String { d.string(forKey: Key.volumeTap) ?? "none" }
    static var brightnessTap: String { d.string(forKey: Key.brightnessTap) ?? "none" }
    static var volumeCustom: Double { d.double(forKey: Key.volumeCustom) }
    static var brightnessCustom: Double { d.double(forKey: Key.brightnessCustom) }

    static func isOn(_ control: Control) -> Bool {
        switch control {
        case .volume: return d.bool(forKey: Key.volumeEnabled)
        case .brightness: return d.bool(forKey: Key.brightnessEnabled)
        case .keyboard: return d.bool(forKey: Key.keyboardEnabled)
        }
    }

    // All distances are millimetres on the trackpad surface.

    /// How far in from an edge still counts as "on the edge".
    static var zoneMM: Double { pick(Key.edgeWidth, [6, 10, 15]) }
    /// How far the finger must slide along the edge before the gesture starts.
    static var startMM: Double { pick(Key.startDistance, [4, 7, 12]) }
    /// Slide length that covers the full 0-100% range.
    static var rangeMM: Double { pick(Key.speed, [75, 50, 35]) }

    private static func pick(_ key: String, _ values: [Double]) -> Double {
        values[min(max(d.integer(forKey: key), 0), values.count - 1)]
    }

    /// Modifier that makes the slide 4x finer while held. nil = feature off.
    static var fineFlags: CGEventFlags? { flags(d.string(forKey: Key.fineKey)) }
    /// Modifier that must be held for a gesture to start. nil = always active.
    static var activationFlags: CGEventFlags? { flags(d.string(forKey: Key.activationKey)) }

    private static func flags(_ name: String?) -> CGEventFlags? {
        switch name {
        case "option": return .maskAlternate
        case "command": return .maskCommand
        case "control": return .maskControl
        case "shift": return .maskShift
        case "fn": return .maskSecondaryFn
        default: return nil
        }
    }
}

/// Debug log, off by default. Turn on with:
///   defaults write info.alinasser.EdgeDial debugLog -bool true
/// Lines go to ~/Library/Logs/EdgeDial.log
func debugLog(_ message: @autoclosure () -> String) {
    guard Prefs.debugLog else { return }
    let line = String(format: "%.3f ", Date().timeIntervalSince1970) + message() + "\n"
    let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/EdgeDial.log")
    if let handle = try? FileHandle(forWritingTo: url) {
        handle.seekToEndOfFile()
        handle.write(line.data(using: .utf8)!)
        try? handle.close()
    } else {
        try? line.write(to: url, atomically: true, encoding: .utf8)
    }
}
