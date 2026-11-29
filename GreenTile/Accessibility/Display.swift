import AppKit
import GreenTileKit

/// A connected display in Accessibility coordinates.
struct Display {
    /// The display's name, e.g. "Thunderbolt Display".
    let name: String
    /// Full frame of the display.
    let frame: CGRect
    /// Area not covered by the menu bar or the Dock.
    let usable: CGRect
    /// The display's native width in pixels (its widest mode), e.g. 3840 for a 4K display however
    /// it is scaled. 0 if unknown.
    var pixelWidth: Int = 0

    /// AppKit measures y from the bottom of the primary display; Accessibility from its top.
    static var primaryHeight: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }

    static func all() -> [Display] {
        let height = primaryHeight
        return NSScreen.screens.map {
            Display(name: $0.localizedName,
                    frame: ScreenGeometry.flip($0.frame, primaryHeight: height),
                    usable: ScreenGeometry.flip($0.visibleFrame, primaryHeight: height),
                    pixelWidth: nativePixelWidth(of: $0))
        }
    }

    /// Native widths by display, so the list of modes is read once per display rather than on
    /// every poll.
    private static var nativeWidths: [CGDirectDisplayID: Int] = [:]

    private static func nativePixelWidth(of screen: NSScreen) -> Int {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            return Int(screen.frame.width * screen.backingScaleFactor)
        }
        let id = CGDirectDisplayID(number.uint32Value)
        if let known = nativeWidths[id] { return known }
        let options = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
        let modes = CGDisplayCopyAllDisplayModes(id, options) as? [CGDisplayMode] ?? []
        let widest = max(modes.map(\.pixelWidth).max() ?? 0, CGDisplayPixelsWide(id),
                         Int(screen.frame.width * screen.backingScaleFactor))
        nativeWidths[id] = widest
        return widest
    }
}
