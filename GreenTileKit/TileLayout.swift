import CoreGraphics

/// The window arrangements offered next to the green button. Every layout spans the full height
/// of the display's usable area and takes one column of an equal-width grid.
public enum TileLayout: String, CaseIterable, Sendable {
    case leftHalf, rightHalf
    case leftThird, centerThird, rightThird
    case leftQuarter, centerLeftQuarter, centerRightQuarter, rightQuarter

    /// Which column of how many this layout occupies.
    private var grid: (column: Int, columns: Int) {
        switch self {
        case .leftHalf: return (0, 2)
        case .rightHalf: return (1, 2)
        case .leftThird: return (0, 3)
        case .centerThird: return (1, 3)
        case .rightThird: return (2, 3)
        case .leftQuarter: return (0, 4)
        case .centerLeftQuarter: return (1, 4)
        case .centerRightQuarter: return (2, 4)
        case .rightQuarter: return (3, 4)
        }
    }

    public var title: String {
        switch self {
        case .leftHalf: return "Tile Left Half"
        case .rightHalf: return "Tile Right Half"
        case .leftThird: return "Tile Left Third"
        case .centerThird: return "Tile Center Third"
        case .rightThird: return "Tile Right Third"
        case .leftQuarter: return "Tile Left Quarter"
        case .centerLeftQuarter: return "Tile Center-Left Quarter"
        case .centerRightQuarter: return "Tile Center-Right Quarter"
        case .rightQuarter: return "Tile Right Quarter"
        }
    }

    /// The part of the screen this layout fills, in words.
    public var region: String {
        switch self {
        case .leftHalf: return "left half"
        case .rightHalf: return "right half"
        case .leftThird: return "left third"
        case .centerThird: return "center third"
        case .rightThird: return "right third"
        case .leftQuarter: return "left quarter"
        case .centerLeftQuarter: return "center-left quarter"
        case .centerRightQuarter: return "center-right quarter"
        case .rightQuarter: return "right quarter"
        }
    }

    public var isThird: Bool { grid.columns == 3 }
    public var isQuarter: Bool { grid.columns == 4 }

    /// How many equal columns the display is split into for this layout (2, 3 or 4).
    public var columns: Int { grid.columns }

    /// The row of buttons this layout belongs to.
    public var mode: TileMode {
        switch grid.columns {
        case 2: return .halves
        case 3: return .thirds
        default: return .quarters
        }
    }

    /// The tile in unit space (0...1, origin top-left, y grows downward, matching Accessibility
    /// coordinates). Used to draw the icon.
    public var slot: CGRect {
        let g = grid
        return CGRect(x: CGFloat(g.column) / CGFloat(g.columns), y: 0, width: 1 / CGFloat(g.columns), height: 1)
    }

    /// The same side in thirds (left half -> left third), if there is one.
    public var thirdVariant: TileLayout? {
        switch self {
        case .leftHalf: return .leftThird
        case .rightHalf: return .rightThird
        default: return nil
        }
    }

    /// The same side in halves (left third -> left half), if there is one. The center third has none.
    public var halfVariant: TileLayout? {
        switch self {
        case .leftThird: return .leftHalf
        case .rightThird: return .rightHalf
        default: return nil
        }
    }

    /// What a click on this button should do when `mode` is the one the user means. A button can
    /// still be showing the previous mode for a moment after Option is pressed or released, so the
    /// click is judged by the mode in force at click time rather than by what was drawn.
    /// The leftmost and rightmost buttons become the leftmost and rightmost tile of that mode; a
    /// middle button (center third, the two middle quarters) has no counterpart and is left alone.
    public func adjusted(for mode: TileMode) -> TileLayout {
        let siblings = mode.layouts
        if siblings.contains(self) { return self }
        let column = grid.column
        if column == 0 { return siblings.first ?? self }
        if column == grid.columns - 1 { return siblings.last ?? self }
        return self
    }

    /// The window frame for `area`. Every column edge is computed from the same expression by both
    /// neighbours and rounded to whole points, so tiles always meet exactly: no overlap, no
    /// hairline gap, whatever the width. `gap` is the spacing between tiles and also the margin to
    /// the area's edge.
    public func frame(in area: CGRect, gap: CGFloat = 0) -> CGRect {
        let inner = area.insetBy(dx: gap / 2, dy: gap / 2)
        let (column, columns) = grid
        func edge(_ k: Int) -> CGFloat {
            (inner.minX + inner.width * CGFloat(k) / CGFloat(columns)).rounded()
        }
        let x0 = edge(column), x1 = edge(column + 1)
        let y0 = inner.minY.rounded(), y1 = inner.maxY.rounded()
        return CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
            .insetBy(dx: gap / 2, dy: gap / 2)
    }
}

/// One button: what it tiles to, and which traffic light it sits under.
public struct TileSlot: Equatable, Sendable {
    public let layout: TileLayout
    /// Which place in the row the button takes, and so which panel shows it: 0 = under the red
    /// button, 1 = under the yellow one, 2 = under the green one. The two middle quarters, which sit
    /// between the lights, are 4 and 5 (3 and -1 are the chevrons).
    public let column: Int
    /// Where the button's centre sits, in traffic-light pitches from the red light: 0 red, 1 yellow,
    /// 2 green. The middle quarters sit at 2/3 and 4/3, so the four buttons are evenly spread from
    /// the red light to the green one.
    public let position: Double

    public init(layout: TileLayout, column: Int, position: Double? = nil) {
        self.layout = layout
        self.column = column
        self.position = position ?? Double(column)
    }
}

/// Which set of buttons is showing: two halves normally, three thirds while Option is held, and
/// four quarters when the quarter option is on and a right-click has picked them.
public enum TileMode: String, CaseIterable, Sendable {
    case halves, thirds, quarters

    /// The halves sit under the red and green buttons (the yellow one is left clear); the thirds
    /// sit under all three.
    public var slots: [TileSlot] {
        switch self {
        case .halves:
            return [TileSlot(layout: .leftHalf, column: 0), TileSlot(layout: .rightHalf, column: 2)]
        case .thirds:
            return [TileSlot(layout: .leftThird, column: 0),
                    TileSlot(layout: .centerThird, column: 1),
                    TileSlot(layout: .rightThird, column: 2)]
        case .quarters:
            // Like the thirds, the outer buttons sit under red and green; the middle is split in
            // two, so two buttons sit either side of the yellow one instead of one under it.
            return [TileSlot(layout: .leftQuarter, column: 0),
                    TileSlot(layout: .centerLeftQuarter, column: 4, position: 2.0 / 3.0),
                    TileSlot(layout: .centerRightQuarter, column: 5, position: 4.0 / 3.0),
                    TileSlot(layout: .rightQuarter, column: 2)]
        }
    }

    /// "halves", "thirds" or "quarters", for the help text.
    public var name: String { rawValue }

    /// The row a right-click switches to: halves, then thirds, then quarters when they are
    /// included, then back to halves.
    public func next(includingQuarters: Bool) -> TileMode {
        switch self {
        case .halves: return .thirds
        case .thirds: return includingQuarters ? .quarters : .halves
        case .quarters: return .halves
        }
    }

    /// This row where quarters are not offered (a display narrower than 4K, say): quarters fall
    /// back to thirds, the nearest row; the others stay.
    public func available(includingQuarters: Bool) -> TileMode {
        self == .quarters && !includingQuarters ? .thirds : self
    }

    public var layouts: [TileLayout] { slots.map(\.layout) }

    /// The mode in force: halves or thirds as chosen with a right-click (`thirdsByDefault`), turned
    /// over while Option is held.
    public static func effective(thirdsByDefault: Bool, optionHeld: Bool) -> TileMode {
        effective(default: thirdsByDefault ? .thirds : .halves, optionHeld: optionHeld)
    }

    /// The mode in force for a default row chosen with right-clicks: Option turns halves into
    /// thirds, and thirds or quarters into halves, while it is held.
    public static func effective(default mode: TileMode, optionHeld: Bool) -> TileMode {
        guard optionHeld else { return mode }
        return mode == .halves ? .thirds : .halves
    }
}

/// Whether the row of quarter-width buttons is offered: automatically on displays at least 4K
/// wide (3840 pixels), or always, or never.
public enum QuarterOption: String, CaseIterable, Sendable {
    case automatic, always, never

    /// Displays at least this many pixels wide count as 4K.
    public static let automaticMinimumPixelWidth = 3840

    /// Whether quarters are offered on a display `pixelWidth` pixels wide (its native width).
    public func includesQuarters(onDisplayPixelWidth pixelWidth: Int) -> Bool {
        switch self {
        case .automatic: return pixelWidth >= Self.automaticMinimumPixelWidth
        case .always: return true
        case .never: return false
        }
    }

    public var title: String {
        switch self {
        case .automatic: return "Automatic (Displays 4K or Wider)"
        case .always: return "Always"
        case .never: return "Never"
        }
    }
}

extension TileLayout {
    /// The layout `frame` is tiled to in `area`, if any. Windows do not always land exactly on the
    /// tile: some apps size in steps (a terminal's character cells) or have a minimum size. So the
    /// position may be off by `positionTolerance` points and the size by `sizeTolerance`, and of
    /// several layouts within those limits the closest wins.
    public static func matching(_ frame: CGRect, in area: CGRect, gap: CGFloat = 0,
                                positionTolerance: CGFloat = 2, sizeTolerance: CGFloat = 16) -> TileLayout? {
        var best: (layout: TileLayout, distance: CGFloat)?
        for layout in allCases {
            let tile = layout.frame(in: area, gap: gap)
            let dx = abs(frame.minX - tile.minX), dy = abs(frame.minY - tile.minY)
            let dw = abs(frame.width - tile.width), dh = abs(frame.height - tile.height)
            guard dx <= positionTolerance, dy <= positionTolerance,
                  dw <= sizeTolerance, dh <= sizeTolerance else { continue }
            let distance = dx + dy + dw + dh
            if best == nil || distance < best!.distance { best = (layout, distance) }
        }
        return best?.layout
    }
}

extension TileLayout {
    /// The tile of the same size whose column holds `x` in `area`: a half dropped over the right
    /// half of the display becomes the right half, a third dropped over the middle becomes the
    /// centre third. Used when a window is dragged in from Stage Manager's strip, where the drop
    /// point says which side the user wants.
    public func dropped(atX x: CGFloat, in area: CGRect) -> TileLayout {
        let siblings = mode.layouts
        guard area.width > 0 else { return self }
        let column = Int(((x - area.minX) / area.width * CGFloat(siblings.count)).rounded(.down))
        return siblings[min(max(column, 0), siblings.count - 1)]
    }
}
