import AppKit
import GreenTileKit

/// A small chevron (`‹` or `›`) that sends the window to the display on that side. It matches the
/// round tiling buttons: the same green with a darker rim, a soft shadow, darker while hovered and
/// pressed, and the same click-area height.
final class ChevronButton: NSView {
    let side: DisplaySide
    /// Called on a click.
    var onClick: (() -> Void)?
    /// Called with true when the pointer enters the button and false when it leaves.
    var onHoverChange: ((Bool) -> Void)?
    /// Called when a mouse button goes down on the button (the help bubble gets out of the way).
    var onPress: (() -> Void)?

    private(set) var isHovering = false { didSet { needsDisplay = true } }
    private var isPressed = false { didSet { needsDisplay = true } }

    init(side: DisplaySide) {
        self.side = side
        super.init(frame: .zero)
        setAccessibilityRole(.button)
        setAccessibilityLabel(side == .left ? "Move to Left Display" : "Move to Right Display")
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero,
                                       options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
        super.updateTrackingAreas()
    }

    override func mouseEntered(with event: NSEvent) {
        isHovering = true
        onHoverChange?(true)
    }

    override func mouseExited(with event: NSEvent) {
        isHovering = false
        onHoverChange?(false)
    }

    override func mouseDown(with event: NSEvent) {
        isPressed = true
        onPress?()
    }

    override func rightMouseDown(with event: NSEvent) { onPress?() }

    override func mouseUp(with event: NSEvent) {
        isPressed = false
        guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        onClick?()
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        let shade: CGFloat = isPressed ? 0.17 : (isHovering ? 0.07 : 0)
        func tone(_ color: NSColor) -> NSColor { color.blended(withFraction: shade, of: .black) ?? color }

        // Centred in the click area and, vertically, level with the tiling buttons' circles.
        let centre = CGPoint(x: bounds.midX, y: bounds.midY + OverlayPlacement.circleNudgeY)
        // The whole glyph, outline included, is as tall as a tiling button's circle. The proportions
        // come from a design that was 12.4 pt tall (a 8.8 pt path plus a 3.6 pt outline stroke),
        // scaled down to fit.
        let scale = OverlayPlacement.buttonDiameter / 12.4
        let reach = 2.6 * scale       // how far the tip sticks out horizontally
        let halfHeight = 4.4 * scale
        // `outward` is -1 for the left side and 1 for the right: the way the tip points.
        let outward: CGFloat = side == .left ? -1 : 1
        let path = NSBezierPath()
        let tipX = centre.x + outward * reach
        let tailX = centre.x - outward * reach
        path.move(to: CGPoint(x: tailX, y: centre.y - halfHeight))
        path.line(to: CGPoint(x: tipX, y: centre.y))
        path.line(to: CGPoint(x: tailX, y: centre.y + halfHeight))
        path.lineCapStyle = .round
        path.lineJoinStyle = .round

        // A darker, wider stroke underneath forms the rim and casts the soft shadow (NSShadow
        // offsets ignore the view's flip, so a negative height moves it down).
        NSGraphicsContext.saveGraphicsState()
        if !isPressed {
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
            shadow.shadowBlurRadius = 1.2
            shadow.shadowOffset = NSSize(width: 0, height: -0.6)
            shadow.set()
        }
        tone(ButtonPalette.outline).setStroke()
        path.lineWidth = 3.6 * scale
        path.stroke()
        NSGraphicsContext.restoreGraphicsState()

        tone(ButtonPalette.fill).setStroke()
        path.lineWidth = 2.1 * scale
        path.stroke()
    }
}

/// The green corner triangle that stretches one side of a window to the next window or the edge
/// of the display. It sits on the window's top corner, right angle at the corner, covering the
/// rounded corner so the window looks squared off there. Same green and rim as the buttons,
/// darker while hovered and pressed. The whole square panel takes the click.
final class CornerButton: NSView {
    let side: DisplaySide
    var onClick: (() -> Void)?
    var onHoverChange: ((Bool) -> Void)?
    var onPress: (() -> Void)?

    private(set) var isHovering = false { didSet { needsDisplay = true } }
    private var isPressed = false { didSet { needsDisplay = true } }

    init(side: DisplaySide) {
        self.side = side
        super.init(frame: .zero)
        setAccessibilityRole(.button)
        setAccessibilityLabel(side == .left ? "Extend Left Edge" : "Extend Right Edge")
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero,
                                       options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
        super.updateTrackingAreas()
    }

    override func mouseEntered(with event: NSEvent) { isHovering = true; onHoverChange?(true) }
    override func mouseExited(with event: NSEvent) { isHovering = false; onHoverChange?(false) }
    override func mouseDown(with event: NSEvent) { isPressed = true; onPress?() }
    override func rightMouseDown(with event: NSEvent) { onPress?() }

    override func mouseUp(with event: NSEvent) {
        isPressed = false
        guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        onClick?()
    }

    /// The triangle: the right angle at the window's corner (top-left or top-right of the view),
    /// the two straight sides along the top and the outer side.
    var trianglePath: NSBezierPath {
        let b = bounds
        let path = NSBezierPath()
        if side == .left {
            path.move(to: CGPoint(x: b.minX, y: b.minY))
            path.line(to: CGPoint(x: b.maxX, y: b.minY))
            path.line(to: CGPoint(x: b.minX, y: b.maxY))
        } else {
            path.move(to: CGPoint(x: b.maxX, y: b.minY))
            path.line(to: CGPoint(x: b.maxX, y: b.maxY))
            path.line(to: CGPoint(x: b.minX, y: b.minY))
        }
        path.close()
        return path
    }

    override func draw(_ dirtyRect: NSRect) {
        let shade: CGFloat = isPressed ? 0.17 : (isHovering ? 0.07 : 0)
        func tone(_ color: NSColor) -> NSColor { color.blended(withFraction: shade, of: .black) ?? color }
        let path = trianglePath
        // Clip to the view so only the inner (sloping) side shows a rim; the two outer sides sit
        // exactly on the window's edges.
        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        tone(ButtonPalette.fill).setFill()
        path.fill()
        tone(ButtonPalette.outline).setStroke()
        path.lineWidth = 1.5
        path.stroke()
        NSGraphicsContext.restoreGraphicsState()
    }
}
