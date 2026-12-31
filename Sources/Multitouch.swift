import AppKit
import IOKit

/// One finger in one trackpad frame. x/y are normalized: (0,0) is the
/// bottom-left corner of the pad, (1,1) the top-right.
struct Touch {
    let id: Int32
    let state: Int32
    let x: Double
    let y: Double

    /// States 3 (just landed) and 4 (touching) mean the finger is on the glass.
    /// Lower values are hovering, higher values are lifting off.
    var isDown: Bool { state == 3 || state == 4 }
}

private typealias FrameCallback = @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, Int32, Double, Int32) -> Int32

/// Called by MultitouchSupport on its own thread for every trackpad frame.
private let frameCallback: FrameCallback = { device, touches, count, timestamp, _ in
    MultitouchMonitor.shared.handleFrame(device: device, touches: touches, count: Int(count), timestamp: timestamp)
    return 0
}

/// Reads raw finger positions from every trackpad through Apple's private
/// MultitouchSupport framework and forwards each frame to `onFrame` on the main thread.
final class MultitouchMonitor {
    static let shared = MultitouchMonitor()

    /// (touches, pad size in mm, timestamp in seconds). Always called on the main thread.
    var onFrame: (([Touch], CGSize, Double) -> Void)?
    private(set) var deviceCount = 0
    private(set) var framesSeen = 0

    private typealias CreateListFn = @convention(c) () -> Unmanaged<CFArray>?
    private typealias RegisterFn = @convention(c) (UnsafeMutableRawPointer?, FrameCallback) -> Void
    private typealias StartFn = @convention(c) (UnsafeMutableRawPointer?, Int32) -> Int32
    private typealias StopFn = @convention(c) (UnsafeMutableRawPointer?) -> Int32
    private typealias DimensionsFn = @convention(c) (UnsafeMutableRawPointer?, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>) -> Int32

    private let createList: CreateListFn?
    private let register: RegisterFn?
    private let unregister: RegisterFn?
    private let startDevice: StartFn?
    private let stopDevice: StopFn?
    private let dimensions: DimensionsFn?

    private var devices: [AnyObject] = []
    private var padSizes: [UnsafeMutableRawPointer: CGSize] = [:]
    private let lock = NSLock()
    private var restartPending = false
    private var notifyPort: IONotificationPortRef?
    private var notifyIterators: [io_iterator_t] = []

    /// Used when the device won't tell us its size (MacBook trackpads are roughly this).
    private static let fallbackPad = CGSize(width: 150, height: 95)

    private init() {
        let handle = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW)
        func symbol<T>(_ name: String, _ type: T.Type) -> T? {
            dlsym(handle, name).map { unsafeBitCast($0, to: type) }
        }
        createList = symbol("MTDeviceCreateList", CreateListFn.self)
        register = symbol("MTRegisterContactFrameCallback", RegisterFn.self)
        unregister = symbol("MTUnregisterContactFrameCallback", RegisterFn.self)
        startDevice = symbol("MTDeviceStart", StartFn.self)
        stopDevice = symbol("MTDeviceStop", StopFn.self)
        dimensions = symbol("MTDeviceGetSensorSurfaceDimensions", DimensionsFn.self)
    }

    var isAvailable: Bool { createList != nil && register != nil && startDevice != nil }

    func start() {
        guard isAvailable, devices.isEmpty, let list = createList?()?.takeRetainedValue() as? [AnyObject] else { return }
        var sizes: [UnsafeMutableRawPointer: CGSize] = [:]
        for device in list {
            let pointer = Unmanaged.passUnretained(device).toOpaque()
            var width: Int32 = 0, height: Int32 = 0
            // Reported in hundredths of a millimetre.
            if let dimensions, dimensions(pointer, &width, &height) == 0, width > 0, height > 0 {
                sizes[pointer] = CGSize(width: Double(width) / 100, height: Double(height) / 100)
            }
        }
        lock.lock()
        padSizes = sizes
        lock.unlock()
        for device in list {
            let pointer = Unmanaged.passUnretained(device).toOpaque()
            register?(pointer, frameCallback)
            _ = startDevice?(pointer, 0)
        }
        devices = list
        deviceCount = list.count
        debugLog("monitoring \(list.count) trackpad(s), sizes \(sizes.values.map { "\($0.width)x\($0.height)" })")
    }

    func stop() {
        for device in devices {
            let pointer = Unmanaged.passUnretained(device).toOpaque()
            unregister?(pointer, frameCallback)
            _ = stopDevice?(pointer)
        }
        devices = []
        deviceCount = 0
    }

    /// Re-open the trackpads a moment from now. Used after wake and when a
    /// trackpad is plugged in or removed. Several requests collapse into one.
    func restartSoon() {
        guard !restartPending else { return }
        restartPending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [self] in
            restartPending = false
            stop()
            start()
        }
    }

    /// Ask IOKit to tell us when a trackpad appears or disappears (e.g. a Magic Trackpad).
    func watchForDeviceChanges() {
        guard notifyPort == nil, let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        notifyPort = port
        IONotificationPortSetDispatchQueue(port, .main)
        let callback: IOServiceMatchingCallback = { _, iterator in
            let hadEntries = MultitouchMonitor.drain(iterator)
            if hadEntries { MultitouchMonitor.shared.restartSoon() }
        }
        for kind in [kIOFirstMatchNotification, kIOTerminatedNotification] {
            var iterator: io_iterator_t = 0
            if IOServiceAddMatchingNotification(port, kind, IOServiceMatching("AppleMultitouchDevice"), callback, nil, &iterator) == KERN_SUCCESS {
                // The notification only arms once the iterator has been emptied.
                // Devices already present are ignored here: start() handles them.
                MultitouchMonitor.drain(iterator)
                notifyIterators.append(iterator)
            }
        }
    }

    @discardableResult
    private static func drain(_ iterator: io_iterator_t) -> Bool {
        var found = false
        while case let object = IOIteratorNext(iterator), object != 0 {
            IOObjectRelease(object)
            found = true
        }
        return found
    }

    // MARK: - Frame parsing (runs on the MultitouchSupport thread)

    /// Each touch record is 96 bytes. We read only the four fields we need,
    /// by byte offset, so nothing depends on Swift's struct layout.
    private static let touchStride = 96
    private static let offsetID = 16         // Int32  identifier, stable while the finger stays down
    private static let offsetState = 20      // Int32  touch state
    private static let offsetX = 32          // Float  normalized x
    private static let offsetY = 36          // Float  normalized y

    fileprivate func handleFrame(device: UnsafeMutableRawPointer?, touches: UnsafeMutableRawPointer?, count: Int, timestamp: Double) {
        var parsed: [Touch] = []
        if let touches, count > 0 {
            parsed.reserveCapacity(count)
            for index in 0..<count {
                let record = UnsafeRawPointer(touches) + index * Self.touchStride
                parsed.append(Touch(
                    id: record.loadUnaligned(fromByteOffset: Self.offsetID, as: Int32.self),
                    state: record.loadUnaligned(fromByteOffset: Self.offsetState, as: Int32.self),
                    x: Double(record.loadUnaligned(fromByteOffset: Self.offsetX, as: Float.self)),
                    y: Double(record.loadUnaligned(fromByteOffset: Self.offsetY, as: Float.self))))
            }
        }
        lock.lock()
        let pad = device.flatMap { padSizes[$0] } ?? Self.fallbackPad
        lock.unlock()
        DispatchQueue.main.async { [self] in
            framesSeen += 1
            onFrame?(parsed, pad, timestamp)
        }
    }
}
