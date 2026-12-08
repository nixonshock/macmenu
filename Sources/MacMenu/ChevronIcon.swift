import AppKit

/// The status-item glyph: two stacked chevrons pointing down — "everything under here".
enum ChevronIcon {
    static func image(width: CGFloat = 15, height: CGFloat = 15) -> NSImage {
        let size = NSSize(width: width, height: height)
        let image = NSImage(size: size, flipped: false) { _ in
            NSColor.black.setStroke()
            let strokes: [CGFloat] = [10.8, 6.0]
            for top in strokes {
                let path = NSBezierPath()
                path.lineWidth = 1.7
                path.lineCapStyle = .round
                path.lineJoinStyle = .round
                path.move(to: NSPoint(x: 2.4, y: top))
                path.line(to: NSPoint(x: width / 2, y: top - 3.6))
                path.line(to: NSPoint(x: width - 2.4, y: top))
                path.stroke()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
