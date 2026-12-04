import CoreGraphics

/// The maths behind the edge buttons beside the traffic lights: stretch one side of a window out
/// until it meets the next window on that side, or the edge of the display when no window is in
/// the way. The other three edges stay where they are. All rects are in the same (Accessibility)
/// coordinate space.
public enum EdgeExtension {
    /// How far a side reaches when stretched.
    public struct Reach: Equatable, Sendable {
        /// Where the stretched side ends up (an x coordinate).
        public let x: CGFloat
        /// Whether it stops at another window (true) or at the edge of the display (false).
        public let meetsWindow: Bool

        public init(x: CGFloat, meetsWindow: Bool) {
            self.x = x
            self.meetsWindow = meetsWindow
        }
    }

    /// A side this close (in points) to the display edge or to the window it would meet is already
    /// there, so there is nothing to stretch and the button is left out.
    public static let tolerance: CGFloat = 2

    /// How far `side` of `window` reaches when stretched inside `area` (the usable part of the
    /// display the window is on), or nil when it is already there.
    ///
    /// A window in `others` stops it when the two sit beside each other for some of their height
    /// and the other window lies entirely beyond the side being stretched (it starts at or past
    /// that side). Windows that already overlap this one, such as a big window behind it, are not
    /// in the way. The nearest one wins; with none, the side goes to the edge of `area`.
    public static func reach(of window: CGRect, side: DisplaySide, others: [CGRect], area: CGRect) -> Reach? {
        var reach: Reach
        switch side {
        case .right:
            guard window.maxX < area.maxX - tolerance else { return nil }
            reach = Reach(x: area.maxX, meetsWindow: false)
            for other in others where sharesHeight(window, other) && other.minX >= window.maxX - tolerance {
                if other.minX < reach.x { reach = Reach(x: other.minX, meetsWindow: true) }
            }
            guard reach.x - window.maxX > tolerance else { return nil }
        case .left:
            guard window.minX > area.minX + tolerance else { return nil }
            reach = Reach(x: area.minX, meetsWindow: false)
            for other in others where sharesHeight(window, other) && other.maxX <= window.minX + tolerance {
                if other.maxX > reach.x { reach = Reach(x: other.maxX, meetsWindow: true) }
            }
            guard window.minX - reach.x > tolerance else { return nil }
        }
        return reach
    }

    /// `window` with `side` moved out to `x`; the opposite side, the top and the height are kept.
    public static func extended(_ window: CGRect, side: DisplaySide, to x: CGFloat) -> CGRect {
        let x0 = side == .left ? x.rounded() : window.minX
        let x1 = side == .right ? x.rounded() : window.maxX
        return CGRect(x: x0, y: window.minY, width: x1 - x0, height: window.height)
    }

    /// Whether the two windows sit beside each other for more than a point of their height.
    private static func sharesHeight(_ a: CGRect, _ b: CGRect) -> Bool {
        min(a.maxY, b.maxY) - max(a.minY, b.minY) > 1
    }
}
