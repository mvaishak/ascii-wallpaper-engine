import AppKit

enum WallpaperMark {
    static func draw(in bounds: NSRect, color: NSColor) {
        let side = min(bounds.width, bounds.height)
        let unit = side / 18
        let origin = NSPoint(x: bounds.midX - side / 2, y: bounds.midY - side / 2)
        func point(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
            NSPoint(x: origin.x + x * unit, y: origin.y + y * unit)
        }

        let corners = NSBezierPath()
        corners.lineWidth = 1.4 * unit
        corners.move(to: point(2, 11))
        corners.line(to: point(2, 16))
        corners.line(to: point(7, 16))
        corners.move(to: point(11, 2))
        corners.line(to: point(16, 2))
        corners.line(to: point(16, 7))
        color.setStroke()
        corners.stroke()

        color.setFill()
        for x in [6.25, 10.25] {
            NSBezierPath(rect: NSRect(origin: point(x, 4), size: NSSize(width: 1.5 * unit, height: 10 * unit))).fill()
        }
        for y in [6.25, 10.25] {
            NSBezierPath(rect: NSRect(origin: point(4, y), size: NSSize(width: 10 * unit, height: 1.5 * unit))).fill()
        }
    }

    static func menuImage() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            draw(in: rect, color: .black)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "ASCII Wallpaper Engine"
        return image
    }
}
