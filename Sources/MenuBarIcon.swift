import AppKit

/// The menu bar picture: the app icon reduced to one colour. A straight line
/// for the trackpad edge, a ring cut off by it, and a dot where the lit part
/// of the ring ends.
enum MenuBarIcon {
    static let image: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            let edgeX = 3.5
            let centre = NSPoint(x: edgeX + 4.2, y: 9)
            let radius = 5.4
            let litEnd = 48.0     // degrees, where the dot sits

            // The edge.
            let edge = NSBezierPath()
            edge.move(to: NSPoint(x: edgeX, y: 2))
            edge.line(to: NSPoint(x: edgeX, y: 16))
            edge.lineWidth = 1.6
            edge.lineCapStyle = .round
            NSColor.black.setStroke()
            edge.stroke()

            // Nothing of the ring is drawn left of the edge.
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(rect: NSRect(x: edgeX, y: 0, width: 18 - edgeX, height: 18)).addClip()

            let track = NSBezierPath(ovalIn: NSRect(x: centre.x - radius, y: centre.y - radius,
                                                    width: radius * 2, height: radius * 2))
            track.lineWidth = 1.6
            NSColor.black.withAlphaComponent(0.4).setStroke()
            track.stroke()

            let lit = NSBezierPath()
            lit.appendArc(withCenter: centre, radius: radius, startAngle: -140, endAngle: litEnd)
            lit.lineWidth = 1.6
            NSColor.black.setStroke()
            lit.stroke()
            NSGraphicsContext.restoreGraphicsState()

            let dot = NSPoint(x: centre.x + radius * cos(litEnd * .pi / 180),
                              y: centre.y + radius * sin(litEnd * .pi / 180))
            NSColor.black.setFill()
            NSBezierPath(ovalIn: NSRect(x: dot.x - 2.4, y: dot.y - 2.4, width: 4.8, height: 4.8)).fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "EdgeDial"
        return image
    }()
}
