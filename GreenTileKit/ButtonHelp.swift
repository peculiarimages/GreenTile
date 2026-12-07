/// The help shown when the pointer rests on a button: what it is, what it does, and how to switch
/// between halves and thirds. Kept free of any UI so the wording can be tested.
public struct ButtonHelp: Equatable, Sendable {
    /// The button's name, e.g. "Tile Left Half".
    public let title: String
    /// What a click does.
    public let detail: String
    /// How to get the other row of buttons, which depends on what is showing and why.
    public let hint: String
    /// The example picture shown, with the demo animation, once the pointer has rested on the
    /// button for a while (a resource name without extension), if there is one for this button.
    public let example: String?
    /// The animation the grown bubble shows instead of the general ones (tiling, and ⌘-drag
    /// resizing), for a button that has its own (a resource name without extension).
    public let animation: String?

    /// Help for the chevron that sends a window to the display beside this one.
    /// - Parameters:
    ///   - name: the neighbouring display's name, e.g. "Thunderbolt Display".
    ///   - side: which side that display is on.
    public init(movingToDisplayNamed name: String, side: DisplaySide) {
        title = side == .left ? "Move to Left Display" : "Move to Right Display"
        detail = "Sends this window to \(name)"
        hint = "Keeps its size and place in proportion"
        example = "how-two-displays"
        animation = nil
    }

    /// Help for the green corner triangle that stretches one side of the window.
    /// - Parameters:
    ///   - side: the side it stretches.
    ///   - meetsWindow: whether that side stops at another window (or else at the display edge).
    public init(extending side: DisplaySide, meetsWindow: Bool) {
        let name = side == .left ? "left" : "right"
        title = side == .left ? "Extend Left Edge" : "Extend Right Edge"
        detail = meetsWindow
            ? "Stretches the \(name) side to meet the next window"
            : "Stretches the \(name) side to the edge of the screen"
        hint = "The other edges stay where they are"
        example = nil
        animation = "green-corners"
    }

    /// - Parameters:
    ///   - layout: the button's layout.
    ///   - thirdsByDefault: whether thirds are the default row (chosen with a right-click).
    public init(for layout: TileLayout, thirdsByDefault: Bool) {
        self.init(for: layout, defaultMode: thirdsByDefault ? .thirds : .halves)
    }

    /// - Parameters:
    ///   - layout: the button's layout.
    ///   - defaultMode: the row chosen with right-clicks.
    ///   - includesQuarters: whether right-clicks also offer quarters.
    ///   - isCurrent: whether the window is already on this tile (the button is greyed out).
    public init(for layout: TileLayout, defaultMode: TileMode, includesQuarters: Bool = false, isCurrent: Bool = false) {
        title = layout.title
        detail = isCurrent ? "This window already fills the \(layout.region)" : "Fills the \(layout.region) of this screen"
        animation = nil
        switch layout.mode {
        case .halves: example = "how-halves"
        case .thirds: example = "how-thirds"
        case .quarters: example = "how-quarters"
        }

        // Option turns the default row over, so it is being held exactly when the row on show
        // (the one this button belongs to) differs from the default.
        if layout.mode != defaultMode {
            hint = "Release \u{2325} to go back to \(defaultMode.name)"
        } else {
            let withOption = TileMode.effective(default: defaultMode, optionHeld: true)
            let next = defaultMode.next(includingQuarters: includesQuarters)
            hint = withOption == next
                ? "Hold \u{2325} or right-click for \(next.name)"
                : "Hold \u{2325} for \(withOption.name), right-click for \(next.name)"
        }
    }
}
