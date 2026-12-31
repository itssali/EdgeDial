import AppKit

enum Edge: String {
    case left, right, top

    /// Which control this edge drives, given the "swap sides" setting.
    var control: Control {
        switch self {
        case .left: return Prefs.swapSides ? .brightness : .volume
        case .right: return Prefs.swapSides ? .volume : .brightness
        case .top: return .keyboard
        }
    }
}

/// Turns raw trackpad frames into edge gestures.
///
/// Life of a gesture:
///   idle      -> one finger lands inside an edge zone             -> tracking
///   tracking  -> it slides far enough along that edge             -> armed
///   tracking  -> it leaves the zone / a 2nd finger lands / click  -> rejected
///   tracking  -> it lifts quickly without moving (a tap)          -> idle
///   armed     -> every frame moves the level; finger lifts        -> idle
///   rejected  -> all fingers lift                                 -> idle
final class GestureEngine {
    private struct Tracking {
        let id: Int32
        let start: CGPoint          // mm
        let startTime: Double
        var candidates: [Edge]      // more than one only in the top corners
        var maxTravel: Double       // mm, furthest the finger got from `start`
        let cursor: CGPoint?        // where the cursor was when the finger landed
    }

    private struct Session {
        let id: Int32
        let edge: Edge
        let control: Control
        var level: Double           // exact position, 0...1
        var written: Double         // last value actually sent to the system
        var actual: Double          // what the system level is right now (shown as the number)
        var muted: Bool             // volume only: still muted, nothing changed yet
        var lastAlong: Double       // mm, finger position along the edge last frame
        let cursor: CGPoint?        // cursor is pinned here while sliding
    }

    private enum Phase {
        case idle
        case tracking(Tracking)
        case armed(Session)
        case rejected
    }

    private var phase: Phase = .idle
    private var lastTap: (edge: Edge, time: Double)?
    private var previousLevel: [Control: Double] = [:]   // for the "custom level" double-tap toggle
    private var watchdog: Timer?

    // Fixed tuning values, in millimetres and seconds.
    private let zoneExitMargin = 6.0     // how far outside the zone the finger may drift before arming
    private let sidewaysLimit = 3.0      // sideways travel beyond this, when larger than travel along the edge, cancels
    private let tapMaxTravel = 2.5
    private let tapMaxDuration = 0.25
    private let doubleTapWindow = 0.45
    private let steps = 16.0             // same number of steps as the volume keys

    // MARK: - Frame handling

    func process(_ touches: [Touch], pad: CGSize, time: Double) {
        PadModel.shared.update(touches: touches)

        guard Prefs.enabled else {
            cancel()
            return
        }
        let down = touches.filter(\.isDown)

        switch phase {
        case .idle:
            guard let touch = down.first else { return }
            // A gesture is exactly one finger. More than one is scrolling, pinching, etc.
            guard down.count == 1 else {
                phase = .rejected
                return
            }
            let point = millimetres(touch, pad)
            let candidates = edges(containing: point, pad: pad).filter { Prefs.isOn($0.control) }
            guard !candidates.isEmpty, activationKeyHeld(), !mouseButtonDown() else {
                phase = .rejected
                return
            }
            phase = .tracking(Tracking(id: touch.id, start: point, startTime: time, candidates: candidates,
                                       maxTravel: 0, cursor: cursorLocation()))

        case .rejected:
            if down.isEmpty { phase = .idle }

        case .tracking(var tracking):
            guard let touch = down.first(where: { $0.id == tracking.id }) else {
                // Finger lifted before the gesture started. A short, still touch is a tap.
                if down.isEmpty {
                    if time - tracking.startTime <= tapMaxDuration, tracking.maxTravel <= tapMaxTravel, let edge = tracking.candidates.first {
                        handleTap(edge: edge, time: time)
                    }
                    phase = .idle
                } else {
                    phase = .rejected
                }
                return
            }
            guard down.count == 1, !mouseButtonDown() else {
                debugLog("rejected: second finger or click")
                phase = .rejected
                return
            }
            let point = millimetres(touch, pad)
            let dx = point.x - tracking.start.x
            let dy = point.y - tracking.start.y
            tracking.maxTravel = max(tracking.maxTravel, (dx * dx + dy * dy).squareRoot())

            var armedEdge: Edge?
            tracking.candidates.removeAll { edge in
                let along = edge == .top ? dx : dy
                let sideways = edge == .top ? dy : dx
                let leftZone = distanceFromEdge(point, edge: edge, pad: pad) > Prefs.zoneMM + zoneExitMargin
                if leftZone || (abs(sideways) > sidewaysLimit && abs(sideways) > abs(along)) {
                    return true
                }
                if armedEdge == nil, abs(along) >= Prefs.startMM {
                    armedEdge = edge
                }
                return false
            }
            if let edge = armedEdge {
                arm(edge: edge, touch: tracking.id, point: point, cursor: tracking.cursor)
            } else if tracking.candidates.isEmpty {
                debugLog("rejected: finger left the edge zone")
                phase = .rejected
            } else {
                phase = .tracking(tracking)
            }

        case .armed(var session):
            guard let touch = down.first(where: { $0.id == session.id }) else {
                endSession()
                phase = down.isEmpty ? .idle : .rejected
                return
            }
            // Extra fingers are ignored once the gesture is running.
            let point = millimetres(touch, pad)
            let along = session.edge == .top ? point.x : point.y
            let delta = along - session.lastAlong
            session.lastAlong = along

            let fine = fineKeyHeld()
            session.level = min(max(session.level + delta / Prefs.rangeMM * (fine ? 0.25 : 1), 0), 1)

            var target = session.level
            if Prefs.snapSteps {
                let grid = fine ? steps * 4 : steps
                target = (target * grid).rounded() / grid
            }
            if abs(target - session.written) > 0.0005 {
                let crossedStep = Int((target * steps).rounded()) != Int((session.written * steps).rounded())
                session.written = target
                session.actual = target
                if target > 0 { session.muted = false }
                apply(session.control, level: target)
                if crossedStep { Haptics.tick() }
            }
            // The bar follows the finger exactly on every frame, so it glides
            // even when the real level is moving in steps. The number shows the real level.
            HUD.shared.show(edge: session.edge, control: session.control, level: session.actual,
                            bar: session.level, muted: session.muted)
            pinCursor(session.cursor)
            phase = .armed(session)
            armWatchdog()
        }
    }

    /// Stop whatever is in progress (app disabled, Mac going to sleep, quitting).
    func cancel() {
        if case .armed = phase { endSession() }
        phase = .idle
    }

    // MARK: - Starting and ending a slide

    private func arm(edge: Edge, touch: Int32, point: CGPoint, cursor: CGPoint?) {
        let control = edge.control
        guard let current = control.get() else {
            debugLog("rejected: \(control.rawValue) not controllable right now")
            phase = .rejected
            return
        }
        let freeze = Prefs.freezeCursor
        if freeze {
            // Disconnect the cursor from the trackpad and put it back where it
            // was when the finger landed (it drifted a little before arming).
            CGAssociateMouseAndMouseCursorPosition(0)
            if let cursor { CGWarpMouseCursorPosition(cursor) }
        }
        let muted = control == .volume && Volume.muted
        // `written` starts on the step grid so nothing is sent to the system
        // until the finger has actually moved the level to a different step.
        let written = Prefs.snapSteps ? (current * steps).rounded() / steps : current
        phase = .armed(Session(id: touch, edge: edge, control: control, level: current, written: written,
                               actual: current, muted: muted, lastAlong: edge == .top ? point.x : point.y, cursor: freeze ? cursor : nil))
        Haptics.bump()
        HUD.shared.show(edge: edge, control: control, level: current, bar: current, muted: muted)
        PadModel.shared.noteSlide(on: edge)
        armWatchdog()
        debugLog("armed \(edge.rawValue) -> \(control.rawValue) at \(current)")
    }

    private func endSession() {
        watchdog?.invalidate()
        watchdog = nil
        guard case .armed(let session) = phase else { return }
        if let cursor = session.cursor {
            CGAssociateMouseAndMouseCursorPosition(1)
            CGWarpMouseCursorPosition(cursor)
        }
        // Let the bar ease onto the real level (they differ slightly when snapping).
        HUD.shared.show(edge: session.edge, control: session.control, level: session.actual,
                        bar: session.actual, muted: session.muted, animated: true)
        HUD.shared.hide(after: 0.9)
        debugLog("ended \(session.control.rawValue) at \(session.written)")
    }

    /// Safety net: if frames stop arriving mid-slide (trackpad unplugged, Mac
    /// sleeping), end the session so the cursor is never left frozen.
    private func armWatchdog() {
        watchdog?.invalidate()
        watchdog = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: false) { [weak self] _ in
            self?.cancel()
        }
    }

    private func apply(_ control: Control, level: Double) {
        control.set(level)
        // Sliding the volume up from mute should be audible.
        if control == .volume, level > 0, Volume.muted {
            Volume.muted = false
        }
    }

    // MARK: - Double-tap

    private func handleTap(edge: Edge, time: Double) {
        guard let previous = lastTap, previous.edge == edge, time - previous.time <= doubleTapWindow else {
            lastTap = (edge, time)
            return
        }
        lastTap = nil
        let control = edge.control
        let action: String
        switch control {
        case .volume: action = Prefs.volumeTap
        case .brightness: action = Prefs.brightnessTap
        case .keyboard: action = "none"
        }
        debugLog("double-tap \(edge.rawValue) -> \(control.rawValue) action \(action)")

        switch action {
        case "mute":
            let nowMuted = !Volume.muted
            Volume.muted = nowMuted
            Haptics.bump()
            let volume = Volume.get() ?? 0
            HUD.shared.show(edge: edge, control: .volume, level: volume, bar: volume, muted: nowMuted, animated: true)
            HUD.shared.hide(after: 1.0)
        case "custom":
            guard let current = control.get() else { return }
            let custom = control == .volume ? Prefs.volumeCustom : Prefs.brightnessCustom
            // Second double-tap goes back to where the level was before the first.
            let target: Double
            if abs(current - custom) < 0.02, let before = previousLevel[control] {
                target = before
            } else {
                previousLevel[control] = current
                target = custom
            }
            apply(control, level: target)
            Haptics.bump()
            HUD.shared.show(edge: edge, control: control, level: target, bar: target, muted: false, animated: true)
            HUD.shared.hide(after: 1.0)
        default:
            break
        }
    }

    // MARK: - Geometry

    private func millimetres(_ touch: Touch, _ pad: CGSize) -> CGPoint {
        CGPoint(x: touch.x * pad.width, y: touch.y * pad.height)
    }

    private func distanceFromEdge(_ point: CGPoint, edge: Edge, pad: CGSize) -> Double {
        switch edge {
        case .left: return point.x
        case .right: return pad.width - point.x
        case .top: return pad.height - point.y
        }
    }

    /// Edges whose zone contains the point. Sides come first, so in a top
    /// corner a tap counts for the side edge.
    private func edges(containing point: CGPoint, pad: CGSize) -> [Edge] {
        [Edge.left, .right, .top].filter { distanceFromEdge(point, edge: $0, pad: pad) <= Prefs.zoneMM }
    }

    // MARK: - Keyboard, mouse button, cursor

    private func activationKeyHeld() -> Bool {
        guard let required = Prefs.activationFlags else { return true }
        return CGEventSource.flagsState(.combinedSessionState).contains(required)
    }

    private func fineKeyHeld() -> Bool {
        guard let fine = Prefs.fineFlags else { return false }
        return CGEventSource.flagsState(.combinedSessionState).contains(fine)
    }

    /// A physical click on the edge is a click or a drag, never a slide gesture.
    private func mouseButtonDown() -> Bool {
        CGEventSource.buttonState(.combinedSessionState, button: .left)
    }

    private func cursorLocation() -> CGPoint? {
        CGEvent(source: nil)?.location
    }

    /// Backup for the cursor freeze: if the cursor still moved, put it back.
    private func pinCursor(_ saved: CGPoint?) {
        guard let saved, let now = cursorLocation() else { return }
        if abs(now.x - saved.x) > 1 || abs(now.y - saved.y) > 1 {
            CGWarpMouseCursorPosition(saved)
        }
    }
}
