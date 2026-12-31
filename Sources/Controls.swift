import AppKit
import CoreAudio

/// The three things an edge can drive.
enum Control: String {
    case volume, brightness, keyboard

    /// Current level 0...1, or nil when this Mac can't control it right now
    /// (for example: lid closed so there is no built-in display).
    func get() -> Double? {
        switch self {
        case .volume: return Volume.get()
        case .brightness: return Brightness.get()
        case .keyboard: return KeyboardBacklight.shared.get()
        }
    }

    func set(_ level: Double) {
        switch self {
        case .volume: Volume.set(level)
        case .brightness: Brightness.set(level)
        case .keyboard: KeyboardBacklight.shared.set(level)
        }
    }
}

// MARK: - Volume (public CoreAudio API)

enum Volume {
    /// 'vmvc': the "virtual main volume", the same value the volume keys move.
    private static let volumeSelector: AudioObjectPropertySelector = 0x766D_7663

    private static func outputDevice() -> AudioObjectID? {
        var device = AudioObjectID(0)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
        return status == noErr && device != 0 ? device : nil
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
    }

    static func get() -> Double? {
        guard let device = outputDevice() else { return nil }
        var address = address(volumeSelector)
        guard AudioObjectHasProperty(device, &address) else { return nil }
        var value = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr else { return nil }
        return Double(value)
    }

    static func set(_ level: Double) {
        guard let device = outputDevice() else { return }
        var address = address(volumeSelector)
        var value = Float32(min(max(level, 0), 1))
        AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &value)
    }

    static var muted: Bool {
        get {
            guard let device = outputDevice() else { return false }
            var address = address(kAudioDevicePropertyMute)
            guard AudioObjectHasProperty(device, &address) else { return false }
            var value = UInt32(0)
            var size = UInt32(MemoryLayout<UInt32>.size)
            AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value)
            return value != 0
        }
        set {
            guard let device = outputDevice() else { return }
            var address = address(kAudioDevicePropertyMute)
            guard AudioObjectHasProperty(device, &address) else { return }
            var value: UInt32 = newValue ? 1 : 0
            AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
        }
    }
}

// MARK: - Display brightness (private DisplayServices framework)

enum Brightness {
    private typealias GetFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetFn = @convention(c) (CGDirectDisplayID, Float) -> Int32

    private static let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)
    private static let getFn: GetFn? = dlsym(handle, "DisplayServicesGetBrightness").map { unsafeBitCast($0, to: GetFn.self) }
    private static let setFn: SetFn? = dlsym(handle, "DisplayServicesSetBrightness").map { unsafeBitCast($0, to: SetFn.self) }

    /// Only the built-in display is supported. External monitors need DDC (not built yet).
    private static func builtinDisplay() -> CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(16, &ids, &count) == .success else { return nil }
        return ids.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }
    }

    static func get() -> Double? {
        guard let getFn, let display = builtinDisplay() else { return nil }
        var value: Float = 0
        return getFn(display, &value) == 0 ? Double(value) : nil
    }

    static func set(_ level: Double) {
        guard let setFn, let display = builtinDisplay() else { return }
        _ = setFn(display, Float(min(max(level, 0), 1)))
    }
}

// MARK: - Keyboard backlight (private CoreBrightness framework)

final class KeyboardBacklight {
    static let shared = KeyboardBacklight()

    private typealias GetFn = @convention(c) (AnyObject, Selector, UInt64) -> Float
    private typealias SetFn = @convention(c) (AnyObject, Selector, Float, UInt64) -> Bool

    private let client: NSObject?
    private let keyboardID: UInt64
    private let getSelector = NSSelectorFromString("brightnessForKeyboard:")
    private let setSelector = NSSelectorFromString("setBrightness:forKeyboard:")

    private init() {
        dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_NOW)
        guard let cls = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else {
            client = nil
            keyboardID = 0
            return
        }
        let candidate = cls.init()
        let idsSelector = NSSelectorFromString("copyKeyboardBacklightIDs")
        var id: UInt64 = 1
        if candidate.responds(to: idsSelector),
           let ids = candidate.perform(idsSelector)?.takeRetainedValue() as? [NSNumber],
           let first = ids.first {
            id = first.uint64Value
        }
        let usable = candidate.responds(to: NSSelectorFromString("brightnessForKeyboard:"))
            && candidate.responds(to: NSSelectorFromString("setBrightness:forKeyboard:"))
        client = usable ? candidate : nil
        keyboardID = id
    }

    func get() -> Double? {
        guard let client else { return nil }
        let fn = unsafeBitCast(client.method(for: getSelector), to: GetFn.self)
        return Double(fn(client, getSelector, keyboardID))
    }

    func set(_ level: Double) {
        guard let client else { return }
        let fn = unsafeBitCast(client.method(for: setSelector), to: SetFn.self)
        _ = fn(client, setSelector, Float(min(max(level, 0), 1)), keyboardID)
    }
}

// MARK: - Haptics

enum Haptics {
    static func tick() {
        guard Prefs.haptics else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
    }

    static func bump() {
        guard Prefs.haptics else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
    }
}
