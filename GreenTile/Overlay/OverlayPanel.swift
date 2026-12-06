import AppKit
import GreenTileKit

/// A borderless panel that never takes focus, so clicking a button leaves the active app alone.
/// It lives at the normal window level and is ordered directly above its own window, which means
/// other windows that cover that window also cover the button. One panel per button (rather than
/// one wide panel per window) keeps the empty space between buttons genuinely empty: clicks there
/// reach the window beneath.
class ButtonPanel: NSPanel {
    /// The window this button belongs to.
    var targetWindow: AXUIElement?

    init(content: NSView) {
        let side = OverlayPlacement.hitSize
        super.init(contentRect: CGRect(x: 0, y: 0, width: side, height: side),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false   // the system's traffic lights cast none either
        level = .normal
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]
        contentView = content
    }

    /// Whether the button belongs to a window in the background: it is then drawn half
    /// see-through (`ButtonColors.backgroundOpacity`) so the active window's buttons stand out.
    var isMuted = false {
        didSet { alphaValue = isMuted ? CGFloat(ButtonColors.backgroundOpacity) : 1 }
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// A panel holding one round tiling button.
final class OverlayPanel: ButtonPanel {
    let tileButton: TileButton

    var layout: TileLayout { tileButton.layout }

    /// Whether the window's display offers quarters (for the right-click and the help).
    var includesQuarters = false

    init(layout: TileLayout) {
        tileButton = TileButton(layout: layout)
        super.init(content: tileButton)
    }
}

/// A panel holding a chevron that sends the window to the neighbouring display.
final class ChevronPanel: ButtonPanel {
    let chevronButton: ChevronButton
    /// The neighbouring display's name, for the help bubble.
    var neighbourName = ""

    var side: DisplaySide { chevronButton.side }

    init(side: DisplaySide) {
        chevronButton = ChevronButton(side: side)
        super.init(content: chevronButton)
    }
}

/// A panel holding a green corner triangle on the window's top corner, which stretches that side
/// of the window to the next window or the edge of the display.
final class EdgePanel: ButtonPanel {
    let edgeButton: CornerButton
    /// Whether that side would stop at another window (for the help bubble).
    var meetsWindow = false

    var side: DisplaySide { edgeButton.side }

    init(side: DisplaySide) {
        edgeButton = CornerButton(side: side)
        super.init(content: edgeButton)
        setContentSize(CGSize(width: OverlayPlacement.cornerSize, height: OverlayPlacement.cornerSize))
    }
}
