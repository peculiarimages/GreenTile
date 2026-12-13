#if DEBUG
import AppKit
import ApplicationServices
import GreenTileKit

/// Developer switches (Debug builds only). Each runs once and exits. Start the ones that need
/// Accessibility with `open -n GreenTile.app --args <switch> <path>` so the app itself (not the
/// terminal) is the process that needs the permission.
///
/// * `--render-overlay <dir>`: writes overlay-<mode>-light/dark.png, the buttons drawn under mock
///   traffic lights (halves and thirds). Needs no permissions.
/// * `--dump-windows <file>`: what the Accessibility scan finds for every window on screen, and
///   where each button would go.
/// * `--selftest-tile <file>`: tiles a throwaway window to every layout on every display.
/// * `--selftest-stacking <file>`: re-fronts a throwaway window and checks its buttons stay in front.
/// * `--selftest-help <file>`: hovers buttons with synthetic events and a simulated pointer; checks the
///   help bubble's timing, text, placement, the 2 s away delay, and its dismissal.
/// * `--selftest-displays <file>`: parks a throwaway window on each real display (needs two); checks the
///   chevrons that send it to a neighbouring display: where they appear, their help, and the move.
/// * `--selftest-edges <file>`: two throwaway windows side by side; checks the green corner
///   triangles: where they appear, their help, and that a click stretches that side to the
///   other window or the display edge.
/// * `--selftest-modes <file>`: fakes the Option key; checks the halves/thirds swap, that each button
///   sits under its traffic light, and what every button does.
enum DebugTools {
    static func runIfRequested() -> Bool {
        let args = CommandLine.arguments
        func path(after flag: String) -> URL? {
            guard let i = args.firstIndex(of: flag), args.indices.contains(i + 1) else { return nil }
            return URL(fileURLWithPath: args[i + 1])
        }
        if let url = path(after: "--render-overlay") { renderOverlay(into: url); return true }
        if let url = path(after: "--dump-windows") { dumpWindows(to: url); return true }
        if let url = path(after: "--selftest-tile") { selfTestTile(report: url); return true }
        if let url = path(after: "--selftest-stacking") { selfTestStacking(report: url); return true }
        if let url = path(after: "--selftest-modes") { selfTestModes(report: url); return true }
        if let url = path(after: "--selftest-help") { selfTestHelp(report: url); return true }
        if let url = path(after: "--selftest-displays") { selfTestDisplays(report: url); return true }
        if let url = path(after: "--selftest-edges") { selfTestEdges(report: url); return true }
        return false
    }

    // MARK: Helpers

    private static func pump(_ seconds: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    private static func fmt(_ r: CGRect) -> String {
        "(\(Int(r.minX)), \(Int(r.minY)), \(Int(r.width))x\(Int(r.height)))"
    }

    private static func makeTestWindow(title: String) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 300, y: 500, width: 700, height: 420),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.title = title
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        return window
    }

    /// Frames (Accessibility coordinates) of the button panels stacked directly above `window`,
    /// i.e. the unbroken run of this app's own windows immediately in front of it.
    private static func panelFramesAbove(_ window: NSWindow) -> [CGRect] {
        let list = WindowCatalog.onScreen()
        guard let index = list.firstIndex(where: { Int($0.id) == window.windowNumber }) else { return [] }
        var frames: [CGRect] = []
        var i = index - 1
        // Another running copy of GreenTile puts its own buttons on the test window too: step over
        // them rather than stopping there.
        let isOtherCopy = { (pid: pid_t) in
            NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == Bundle.main.bundleIdentifier
        }
        while i >= 0, list[i].isOwn || isOtherCopy(list[i].pid) {
            if list[i].isOwn { frames.append(list[i].bounds) }
            i -= 1
        }
        return frames.sorted { $0.minX < $1.minX }
    }

    /// The test window's real traffic lights, measured through Accessibility.
    private static func trafficLights(of ax: AXUIElement) -> CGRect? {
        guard let zoom = AX.zoomButton(of: ax).flatMap({ AX.frame(of: $0) }) else { return nil }
        let close = AX.element(ax, kAXCloseButtonAttribute).flatMap { AX.frame(of: $0) }
        return close.map { $0.union(zoom) } ?? zoom
    }

    private static func ownStandardWindow() -> AXUIElement? {
        AX.elements(AXUIElementCreateApplication(getpid()), kAXWindowsAttribute)
            .first { AX.string($0, kAXSubroleAttribute) == kAXStandardWindowSubrole }
    }

    // MARK: Help bubble self-test

    /// Hovers buttons with synthetic events and a simulated pointer, and checks the help bubble: its
    /// pause before showing, its text and placement, that it stays while the pointer is on the
    /// bubble or on the button, that it goes 2 seconds after the pointer is away from both (and
    /// that coming back restarts that clock), and the ways it is dismissed at once.
    private static func selfTestHelp(report file: URL) {
        var report = "AX trusted: \(AXIsProcessTrusted())\n"
        var failures = 0
        func record(_ label: String, _ ok: Bool, _ detail: String = "") {
            if !ok { failures += 1 }
            report += "\(label): \(ok ? "OK" : "FAIL") \(detail)\n"
        }

        var held: NSEvent.ModifierFlags = []
        let controller = OverlayController()
        controller.includesOwnWindows = true
        controller.showsDisplayChevrons = false   // this test is about the tiling buttons
        controller.showsEdgeButtons = false
        controller.modifierFlags = { held }
        controller.start()
        let bubble = controller.helpBubbleForTesting
        // The self-test plays the pointer: it is far away unless a step puts it somewhere.
        let faraway = CGPoint(x: -20000, y: -20000)
        var pointer = faraway
        bubble.pointerLocation = { pointer }

        let window = makeTestWindow(title: "GreenTile help test")
        pump(2.0)

        func finish() {
            report += failures == 0 ? "ALL PASSED\n" : "\(failures) FAILED\n"
            controller.stop()
            window.close()
            try? report.write(to: file, atomically: true, encoding: .utf8)
        }
        typealias Target = (panel: OverlayPanel, button: TileButton)
        func button(_ column: Int) -> Target? {
            controller.panelForTesting(windowNumber: window.windowNumber, column: column).map { ($0, $0.tileButton) }
        }
        func centre(of r: CGRect) -> CGPoint { CGPoint(x: r.midX, y: r.midY) }
        func enter(_ target: Target) {
            pointer = centre(of: target.panel.frame)
            hover(.mouseEntered, target)
        }
        func leave(_ target: Target) {
            hover(.mouseExited, target)
        }
        func hover(_ type: NSEvent.EventType, _ target: Target) {
            let event = NSEvent.enterExitEvent(with: type, location: NSPoint(x: 8, y: 8), modifierFlags: [],
                                               timestamp: ProcessInfo.processInfo.systemUptime,
                                               windowNumber: target.panel.windowNumber, context: nil,
                                               eventNumber: 0, trackingNumber: 0, userData: nil)
            if let event {
                type == .mouseEntered ? target.button.mouseEntered(with: event) : target.button.mouseExited(with: event)
            }
        }
        func up() -> Bool { bubble.isShowingForTesting }
        func shows(_ layout: TileLayout, thirdsByDefault: Bool = false) -> Bool {
            up() && controller.helpForTesting == ButtonHelp(for: layout, thirdsByDefault: thirdsByDefault)
        }
        func text() -> String {
            controller.helpForTesting.map { "\($0.title) | \($0.detail) | \($0.hint)" } ?? "nothing"
        }

        guard let left = button(0) else {
            record("find the buttons", false)
            finish(); return
        }
        record("no bubble before hovering", !up())
        record("the away delay is 2 s", HelpBubble.awayDelay == 2)

        // Long enough for the bubble's pause to have passed.
        let pause = HelpBubble.delay + 0.3

        // 1. The pause, the text and the placement.
        enter(left)
        pump(0.2)
        record("no bubble before the pause is up", !up())
        pump(pause - 0.2)
        record("bubble shows the left-half help after the pause", shows(.leftHalf), text())
        let bubbleAX = WindowCatalog.onScreen().first { Int($0.id) == bubble.windowNumberForTesting }?.bounds
        if let bubbleAX, let buttonFrame = panelFramesAbove(window).first {
            let gap = bubbleAX.minY - buttonFrame.maxY
            record("bubble sits just below the button", gap >= 0 && gap <= 6, "gap \(gap) pt, bubble \(fmt(bubbleAX)), button \(fmt(buttonFrame))")
            record("bubble is left-aligned with the button", abs(bubbleAX.minX - buttonFrame.minX) <= 1)
        } else {
            record("bubble is on screen", false)
        }

        // 1b. The link row: the icon is 3 x the round buttons' height, two blank lines come before it,
        //     and only the row takes clicks (the bubble itself still lets them through).
        let sample = HelpBubbleView(help: ButtonHelp(for: .leftHalf, thirdsByDefault: false))
        record("the icon is 3 x the height of the round buttons",
               HelpLinkView.iconSide == 3 * OverlayPlacement.buttonDiameter && sample.footerRect.height == HelpLinkView.iconSide,
               "\(HelpLinkView.iconSide) pt tall, buttons are \(OverlayPlacement.buttonDiameter) pt")
        let gap = sample.lastTextFrame.minY - sample.footerRect.maxY
        let line = sample.lastTextFrame.height
        record("two blank lines separate the help text from the link row", abs(gap - 2 * line) <= 1.5,
               "gap \(String(format: "%.1f", gap)) pt, one line is \(String(format: "%.1f", line)) pt")
        record("the link row is up with the bubble", bubble.isLinkRowShowingForTesting)
        record("the link row sits inside the bubble", bubble.frameForTesting.contains(bubble.linkPanelFrameForTesting),
               "bubble \(fmt(bubble.frameForTesting)), row \(fmt(bubble.linkPanelFrameForTesting))")
        record("the bubble itself ignores mouse events, only the link row takes them",
               bubble.bubbleIgnoresMouseEventsForTesting && bubble.linkRowAcceptsMouseEventsForTesting)

        // 2. It stays while the pointer is on the button, however long.
        pump(2.6)
        record("stays while the pointer is on the button (2.6 s, longer than the delay)", up())

        // 3. It stays while the pointer is on the bubble, even though it has left the button.
        pointer = centre(of: bubble.frameForTesting)
        leave(left)
        pump(2.6)
        record("stays while the pointer is on the bubble (2.6 s, longer than the delay)", up())

        // 4. It goes about 2 s after the pointer is away from both.
        pointer = faraway
        pump(1.2)
        record("still up 1.2 s after the pointer went away", up())
        pump(1.4)
        record("gone 2.6 s after the pointer went away", !up())

        // 5. Coming back restarts the clock.
        enter(left)
        pump(pause)
        record("bubble is up again", shows(.leftHalf))
        leave(left)
        pointer = faraway
        pump(1.2)
        pointer = centre(of: bubble.frameForTesting)   // back on the bubble: the clock restarts
        pump(0.5)
        pointer = faraway
        pump(1.2)
        record("1.2 s after the second departure it is still up (the clock restarted)", up())
        pump(1.4)
        record("and gone 2.6 s after the second departure", !up())

        // 6. Going off the button and straight back on keeps the same bubble: no hide and re-show.
        enter(left)
        pump(pause)
        leave(left)
        pointer = faraway
        pump(0.3)
        enter(left)
        record("re-entering the button keeps the bubble up with no flicker", shows(.leftHalf))
        bubble.hide()

        // 7. Leaving before the pause is up cancels it.
        enter(left)
        pump(0.15)
        pointer = faraway
        leave(left)
        pump(pause)
        record("leaving before the pause is up cancels the bubble", !up())

        // 8. Moving to the neighbouring button swaps the bubble quickly.
        enter(left)
        pump(pause)
        leave(left)
        if let right = button(2) {
            enter(right)
            pump(0.4)
            record("moving to the right button swaps the bubble within 0.4 s", shows(.rightHalf), text())
            leave(right)
        } else {
            record("right button exists", false)
        }
        bubble.hide()

        // 8b. Clicking the link row opens the project page and puts the bubble away. The events go
        //     through the application, so the click-away monitor sees them: it must not hide the
        //     bubble on the press (the release would then never arrive). The browser is not opened:
        //     the address is recorded instead.
        var opened: [URL] = []
        bubble.openURL = { opened.append($0) }
        enter(left)
        pump(pause)
        record("bubble is up before clicking its link row", up() && bubble.isLinkRowShowingForTesting)
        func linkEvent(_ type: NSEvent.EventType) -> NSEvent? {
            NSEvent.mouseEvent(with: type, location: NSPoint(x: 10, y: 10), modifierFlags: [],
                               timestamp: ProcessInfo.processInfo.systemUptime,
                               windowNumber: bubble.linkPanelWindowNumberForTesting, context: nil,
                               eventNumber: 0, clickCount: 1, pressure: 1)
        }
        if let press = linkEvent(.leftMouseDown), let release = linkEvent(.leftMouseUp) {
            NSApp.sendEvent(press)
            pump(0.1)
            record("pressing on the link row does not dismiss the bubble", up() && bubble.isLinkRowShowingForTesting)
            NSApp.sendEvent(release)
            pump(0.3)
            record("releasing on the link row opens the project page",
                   opened == [URL(string: ProjectLinks.repository)!], "\(opened.map(\.absoluteString))")
            record("the bubble is put away after the click", !up() && !bubble.isLinkRowShowingForTesting)
        } else {
            record("build the link row click events", false)
        }
        leave(left)
        bubble.hide()

        // 9. Pressing the button hides it at once.
        enter(left)
        pump(pause)
        if let down = NSEvent.mouseEvent(with: .leftMouseDown, location: NSPoint(x: 8, y: 8), modifierFlags: [],
                                         timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: left.panel.windowNumber,
                                         context: nil, eventNumber: 0, clickCount: 1, pressure: 1),
           let release = NSEvent.mouseEvent(with: .leftMouseUp, location: NSPoint(x: 200, y: 200), modifierFlags: [],
                                            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: left.panel.windowNumber,
                                            context: nil, eventNumber: 0, clickCount: 1, pressure: 1) {
            record("bubble is up before the press", up())
            left.button.mouseDown(with: down)
            record("pressing the button hides the bubble at once", !up())
            left.button.mouseUp(with: release)   // released outside the button: no click, just resets the look
        }
        leave(left)

        // 10. A click anywhere hides it at once. (Sent through the application so the click monitor sees it.)
        enter(left)
        pump(pause)
        record("bubble is up before the click", up())
        if let down = NSEvent.mouseEvent(with: .leftMouseDown, location: NSPoint(x: 100, y: 100), modifierFlags: [],
                                         timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                         context: nil, eventNumber: 0, clickCount: 1, pressure: 1),
           let release = NSEvent.mouseEvent(with: .leftMouseUp, location: NSPoint(x: 100, y: 100), modifierFlags: [],
                                            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                            context: nil, eventNumber: 0, clickCount: 1, pressure: 1) {
            NSApp.sendEvent(down)
            pump(0.1)
            record("a click anywhere hides the bubble", !up())
            NSApp.sendEvent(release)
        }
        leave(left)
        bubble.hide()

        // 11. Option under a hovering pointer: with Option held the left button is the left THIRD.
        held = [.option]
        pump(0.4)
        enter(left)
        pump(pause)
        record("Option held: bubble shows the left-third help", shows(.leftThird), text())
        held = []
        pump(0.5)
        record("releasing Option updates the bubble to the left-half help", shows(.leftHalf), text())
        leave(left)
        bubble.hide()

        // 12. A bubble for a button that disappears goes with it.
        held = [.option]
        pump(0.4)
        if let middle = button(1) {
            enter(middle)
            pump(pause)
            record("middle button shows the center-third help", shows(.centerThird), text())
            held = []
            pump(0.5)
            record("bubble goes when its button is removed", !up())
        } else {
            record("middle button exists while Option is held", false)
        }
        pointer = faraway

        // 13. Thirds as the default changes the hint wording.
        controller.thirdsByDefault = true
        pump(0.4)
        if let thirdsLeft = button(0) {
            enter(thirdsLeft)
            pump(pause)
            record("thirds default: bubble says how to get halves", shows(.leftThird, thirdsByDefault: true), text())
            leave(thirdsLeft)
            bubble.hide()
        }
        controller.thirdsByDefault = false

        // 14. Resting on the button for 3 s with the bubble up grows it to show the pictures; moving
        //     away and back starts the clock again.
        enter(left)
        pump(pause)
        let small = bubble.frameForTesting
        record("the bubble starts small", up() && !bubble.isExpandedForTesting)
        pump(HelpBubble.expandDelay - 0.6)
        record("still small just before 3 s of resting", !bubble.isExpandedForTesting)
        pump(1.0)
        let large = bubble.frameForTesting
        record("grown after 3 s of resting", bubble.isExpandedForTesting && large.width > small.width && large.height > small.height,
               "small \(fmt(small)) large \(fmt(large))")
        record("the grown bubble keeps its top edge under the button", abs(large.maxY - small.maxY) <= 1)
        record("the link row is still inside the grown bubble",
               bubble.frameForTesting.contains(bubble.linkPanelFrameForTesting))
        leave(left)
        bubble.hide()
        record("hiding puts it back to small for next time", !bubble.isExpandedForTesting)
        enter(left)
        pump(pause + 1.5)
        pointer = faraway
        pump(0.5)
        enter(left)
        pump(2.0)
        record("going away for a moment restarts the 3 s", up() && !bubble.isExpandedForTesting)
        leave(left)
        bubble.hide()
        pointer = faraway

        finish()
    }

    // MARK: Display chevrons self-test

    /// Uses the real displays of this Mac (it needs at least two). Parks a throwaway window on each
    /// display in turn and checks that a chevron appears exactly on the sides where another display
    /// touches and is placed right, that its help names the neighbour, and that clicking it sends the
    /// window there in proportion.
    private static func selfTestDisplays(report file: URL) {
        var report = "AX trusted: \(AXIsProcessTrusted())\n"
        var failures = 0
        func record(_ label: String, _ ok: Bool, _ detail: String = "") {
            if !ok { failures += 1 }
            report += "\(label): \(ok ? "OK" : "FAIL") \(detail)\n"
        }
        let displays = Display.all()
        report += "displays: " + displays.enumerated().map { "[\($0.offset)] \($0.element.name) \(fmt($0.element.frame))" }.joined(separator: "; ") + "\n"
        guard displays.count >= 2 else {
            report += "SKIPPED: this test needs at least two displays\n"
            try? report.write(to: file, atomically: true, encoding: .utf8)
            return
        }
        let frames = displays.map(\.frame)
        let primaryHeight = Display.primaryHeight

        let controller = OverlayController()
        controller.includesOwnWindows = true
        controller.showsEdgeButtons = false   // this test is about the display chevrons
        controller.start()
        let bubble = controller.helpBubbleForTesting
        var pointer = CGPoint(x: -20000, y: -20000)
        bubble.pointerLocation = { pointer }

        let window = makeTestWindow(title: "GreenTile displays test")
        pump(2.0)
        func finish() {
            report += failures == 0 ? "ALL PASSED\n" : "\(failures) FAILED\n"
            controller.stop()
            window.close()
            try? report.write(to: file, atomically: true, encoding: .utf8)
        }
        guard let ax = ownStandardWindow() else {
            record("find the test window", false)
            finish(); return
        }

        /// Puts the window mid-display (optionally tiled) and gives the controller time to notice.
        func park(on index: Int, tile layout: TileLayout? = nil) {
            let usable = displays[index].usable
            AX.setFrame(ax, to: CGRect(x: usable.midX - 350, y: usable.midY - 200, width: 700, height: 400))
            pump(0.4)
            if let layout { WindowActions.tile(ax, layout) }
            pump(1.0)
        }
        func chevron(_ side: DisplaySide) -> ChevronPanel? {
            controller.chevronPanelForTesting(windowNumber: window.windowNumber, side: side)
        }
        func onScreenFrame(of panel: ChevronPanel) -> CGRect {
            ScreenGeometry.flip(panel.frame, primaryHeight: primaryHeight)
        }
        func expectedFrame(_ side: DisplaySide) -> CGRect? {
            guard let lights = trafficLights(of: ax), let windowFrame = AX.frame(of: ax) else { return nil }
            return OverlayPlacement.chevronFrame(side: side, trafficLights: lights, windowFrame: windowFrame)
        }
        func neighbour(of index: Int, _ side: DisplaySide) -> Int? {
            ScreenGeometry.neighbourIndex(of: index, on: side, in: frames, preferring: AX.frame(of: ax))
        }
        func mouseEvent(_ type: NSEvent.EventType, on panel: ChevronPanel) -> NSEvent? {
            NSEvent.mouseEvent(with: type, location: NSPoint(x: panel.frame.width / 2, y: panel.frame.height / 2),
                               modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                               windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
        }

        // 1. On each display, a chevron on exactly the sides that have a neighbouring display.
        for index in displays.indices {
            park(on: index)
            for side in [DisplaySide.left, .right] {
                let label = "on \(displays[index].name): \(side) chevron"
                let actual = chevron(side).map(onScreenFrame)
                guard neighbour(of: index, side) != nil else {
                    record("\(label) is absent (no display on that side)", actual == nil)
                    continue
                }
                if let actual, let expected = expectedFrame(side) {
                    record("\(label) is present and placed correctly",
                           ScreenGeometry.framesMatch(actual, expected, tolerance: 1),
                           "expected \(fmt(expected)) got \(fmt(actual))")
                } else {
                    record("\(label) is present and placed correctly", false, "expected a chevron, got \(actual.map(fmt) ?? "none")")
                }
            }
        }

        // 2. Clicking a chevron (through the button's real mouse-up handling) sends the window across.
        for side in [DisplaySide.left, .right] {
            guard let from = displays.indices.first(where: { ScreenGeometry.neighbourIndex(of: $0, on: side, in: frames) != nil }),
                  let target = ScreenGeometry.neighbourIndex(of: from, on: side, in: frames) else {
                report += "(no display has a neighbour on its \(side): click test for that side not applicable)\n"
                continue
            }
            park(on: from, tile: .leftHalf)
            guard let panel = chevron(side), let before = AX.frame(of: ax),
                  let up = mouseEvent(.leftMouseUp, on: panel) else {
                record("clicking the \(side) chevron", false, "no chevron to click")
                continue
            }
            panel.chevronButton.mouseUp(with: up)
            pump(1.0)
            let expected = ScreenGeometry.mapProportionally(before, from: displays[from].usable, to: displays[target].usable)
            let after = AX.frame(of: ax) ?? .zero
            record("clicking the \(side) chevron sends the window from \(displays[from].name) to \(displays[target].name), in proportion",
                   ScreenGeometry.framesMatch(expected, after, tolerance: 1), "expected \(fmt(expected)) got \(fmt(after))")
            record("a left half stays a left half on the other display",
                   ScreenGeometry.framesMatch(TileLayout.leftHalf.frame(in: displays[target].usable), after, tolerance: 2))
            let way = side == .left ? DisplaySide.right : .left
            record("the way back is now offered on the \(way) side",
                   chevron(way) != nil || expectedFrame(way) == nil,
                   chevron(way) != nil ? "" : "no chevron on \(way)")
        }

        // 3. The help names the neighbour.
        for side in [DisplaySide.left, .right] {
            guard let from = displays.indices.first(where: { ScreenGeometry.neighbourIndex(of: $0, on: side, in: frames) != nil }),
                  let target = ScreenGeometry.neighbourIndex(of: from, on: side, in: frames) else { continue }
            park(on: from)
            guard let panel = chevron(side),
                  let enter = NSEvent.enterExitEvent(with: .mouseEntered, location: NSPoint(x: 4, y: 8), modifierFlags: [],
                                                     timestamp: ProcessInfo.processInfo.systemUptime,
                                                     windowNumber: panel.windowNumber, context: nil, eventNumber: 0,
                                                     trackingNumber: 0, userData: nil) else {
                record("hovering the \(side) chevron", false, "no chevron")
                continue
            }
            pointer = CGPoint(x: panel.frame.midX, y: panel.frame.midY)
            panel.chevronButton.mouseEntered(with: enter)
            pump(0.8)
            let wanted = ButtonHelp(movingToDisplayNamed: displays[target].name, side: side)
            record("hovering the \(side) chevron shows help naming \(displays[target].name)",
                   controller.helpForTesting == wanted && bubble.isShowingForTesting,
                   controller.helpForTesting.map { "\($0.title) | \($0.detail)" } ?? "no bubble")
            bubble.hide()
            pointer = CGPoint(x: -20000, y: -20000)
        }

        // 4. Switching the chevrons off removes them.
        park(on: displays.indices.first(where: { neighbour(of: $0, .left) != nil || neighbour(of: $0, .right) != nil }) ?? 0)
        record("a chevron is up before switching them off", chevron(.left) != nil || chevron(.right) != nil)
        controller.showsDisplayChevrons = false
        pump(0.6)
        record("no chevrons once they are switched off", chevron(.left) == nil && chevron(.right) == nil)
        controller.showsDisplayChevrons = true

        finish()
    }

    // MARK: Corner triangles self-test

    /// Puts two throwaway windows side by side on the main display with a gap between them, and
    /// checks the green corner triangles: each appears on its top corner only while its side can
    /// still be stretched, its help says where the side will stop, and clicking it (through the
    /// button's real mouse-up handling) stretches that side to the other window or the display
    /// edge and leaves the other edges alone. Where a side stops is also checked against every
    /// other window really on screen, since one of those may sit in the gap.
    private static func selfTestEdges(report file: URL) {
        var report = "AX trusted: \(AXIsProcessTrusted())\n"
        var failures = 0
        func record(_ label: String, _ ok: Bool, _ detail: String = "") {
            if !ok { failures += 1 }
            report += "\(label): \(ok ? "OK" : "FAIL") \(detail)\n"
        }
        let displays = Display.all()
        let primaryHeight = Display.primaryHeight
        guard let usable = displays.first?.usable else {
            report += "SKIPPED: no display\n"
            try? report.write(to: file, atomically: true, encoding: .utf8)
            return
        }
        report += "main display usable area: \(fmt(usable))\n"

        let controller = OverlayController()
        controller.includesOwnWindows = true
        controller.showsDisplayChevrons = false   // this test is about the corner triangles
        controller.start()
        let bubble = controller.helpBubbleForTesting
        var pointer = CGPoint(x: -20000, y: -20000)
        bubble.pointerLocation = { pointer }

        let a = makeTestWindow(title: "GreenTile edges test A")
        var b: NSWindow? = makeTestWindow(title: "GreenTile edges test B")
        pump(2.0)
        func finish() {
            report += failures == 0 ? "ALL PASSED\n" : "\(failures) FAILED\n"
            controller.stop()
            a.close()
            b?.close()
            try? report.write(to: file, atomically: true, encoding: .utf8)
        }
        let elements = AX.elements(AXUIElementCreateApplication(getpid()), kAXWindowsAttribute)
        func element(of window: NSWindow) -> AXUIElement? {
            elements.first { AX.windowID(of: $0).map { Int($0) } == window.windowNumber }
        }
        guard let axA = element(of: a), let axB = b.flatMap(element(of:)) else {
            record("find the test windows", false)
            finish(); return
        }

        func edge(_ side: DisplaySide, of window: NSWindow = a) -> EdgePanel? {
            controller.edgePanelForTesting(windowNumber: window.windowNumber, side: side)
        }
        /// Where `side` of window A should stop, judged from every other window on screen now.
        func expectedReach(_ side: DisplaySide) -> EdgeExtension.Reach? {
            guard let frame = AX.frame(of: axA) else { return nil }
            let others = WindowCatalog.onScreen().filter {
                $0.layer == 0 && Int($0.id) != a.windowNumber
                    && OverlayPlacement.isEligible(windowBounds: $0.bounds, displayFrames: displays.map(\.frame))
            }.map(\.bounds)
            return EdgeExtension.reach(of: frame, side: side, others: others, area: usable)
        }
        func checkPlacement(_ side: DisplaySide) {
            let label = "A's \(side) corner"
            guard let panel = edge(side) else { record("\(label) is present", false, "none"); return }
            guard let frame = AX.frame(of: axA) else {
                record("\(label) is placed correctly", false, "could not measure the window"); return
            }
            let expected = OverlayPlacement.cornerFrame(side: side, windowFrame: frame)
            let actual = ScreenGeometry.flip(panel.frame, primaryHeight: primaryHeight)
            record("\(label) is present on the window's top \(side) corner",
                   ScreenGeometry.framesMatch(actual, expected, tolerance: 1),
                   "expected \(fmt(expected)) got \(fmt(actual))")
        }
        func mouseUp(on panel: EdgePanel) {
            guard let up = NSEvent.mouseEvent(with: .leftMouseUp, location: NSPoint(x: panel.frame.width / 2, y: panel.frame.height / 2),
                                              modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                              windowNumber: panel.windowNumber, context: nil, eventNumber: 0,
                                              clickCount: 1, pressure: 1) else { return }
            panel.edgeButton.mouseUp(with: up)
        }
        /// Clicks A's corner on `side` and checks that only that side moved, to where it should.
        func click(_ side: DisplaySide) {
            guard let panel = edge(side), let before = AX.frame(of: axA), let reach = expectedReach(side) else {
                record("clicking A's \(side) corner", false, "no button to click")
                return
            }
            mouseUp(on: panel)
            pump(1.0)
            let after = AX.frame(of: axA) ?? .zero
            let expected = EdgeExtension.extended(before, side: side, to: reach.x)
            record("clicking A's \(side) corner stretches only that side, to \(reach.meetsWindow ? "a window" : "the display edge") at x=\(Int(reach.x))",
                   ScreenGeometry.framesMatch(after, expected, tolerance: 1),
                   "before \(fmt(before)) expected \(fmt(expected)) got \(fmt(after))")
        }

        // Window A from 10% to 40% of the width, B from 50% to 75%, both the same height.
        let w = usable.width, top = usable.minY + 80
        let frameA = CGRect(x: (usable.minX + 0.10 * w).rounded(), y: top, width: (0.30 * w).rounded(), height: 420)
        let frameB = CGRect(x: (usable.minX + 0.50 * w).rounded(), y: top, width: (0.25 * w).rounded(), height: 420)
        AX.setFrame(axA, to: frameA)
        AX.setFrame(axB, to: frameB)
        a.orderFront(nil)
        pump(1.5)
        let placedB = AX.frame(of: axB) ?? frameB

        // 1. Both of A's buttons, level with its traffic lights.
        checkPlacement(.left)
        checkPlacement(.right)

        // 2. The right one's help says it meets a window (B, unless something else is in the gap).
        if let panel = edge(.right),
           let enter = NSEvent.enterExitEvent(with: .mouseEntered, location: NSPoint(x: 4, y: 8), modifierFlags: [],
                                              timestamp: ProcessInfo.processInfo.systemUptime,
                                              windowNumber: panel.windowNumber, context: nil, eventNumber: 0,
                                              trackingNumber: 0, userData: nil) {
            pointer = CGPoint(x: panel.frame.midX, y: panel.frame.midY)
            panel.edgeButton.mouseEntered(with: enter)
            pump(0.8)
            let wanted = ButtonHelp(extending: .right, meetsWindow: expectedReach(.right)?.meetsWindow ?? true)
            record("hovering A's right corner shows its help",
                   controller.helpForTesting == wanted && bubble.isShowingForTesting,
                   controller.helpForTesting.map { "\($0.title) | \($0.detail)" } ?? "no bubble")
            bubble.hide()
            pointer = CGPoint(x: -20000, y: -20000)
        } else {
            record("hovering A's right corner", false, "no button")
        }

        // 3. Right: A meets B (or a window in between), and that button goes.
        let rightReach = expectedReach(.right)
        report += "(A's right side should stop at x=\(rightReach.map { Int($0.x) }.map(String.init) ?? "?"); B's left edge is \(Int(placedB.minX)))\n"
        click(.right)
        pump(0.5)
        record("A's right corner is gone once A meets the window beside it", edge(.right) == nil)
        record("A's left corner is still there", edge(.left) != nil)
        record("B's left corner is absent while A touches it",
               rightReach?.x != placedB.minX || edge(.left, of: b!) == nil)

        // 4. Left: A goes to the display edge (or a window in between).
        click(.left)
        pump(0.5)
        if expectedReach(.left) == nil {
            record("A's left corner is gone once A reaches the edge", edge(.left) == nil)
        }

        // 5. With B gone, A's right side is free again.
        b?.close()
        b = nil
        pump(1.2)
        if let reach = expectedReach(.right) {
            record("A's right corner is back once B has gone", edge(.right) != nil, "next stop x=\(Int(reach.x))")
            click(.right)
        }

        // 6. Switching the corner triangles off removes them.
        if let frame = AX.frame(of: axA) {
            AX.setFrame(axA, to: CGRect(x: (usable.midX - 300).rounded(), y: frame.minY, width: 600, height: frame.height))
        }
        pump(1.0)
        record("a corner triangle is up before switching them off", edge(.left) != nil || edge(.right) != nil)
        controller.showsEdgeButtons = false
        pump(0.6)
        record("no corner triangles once they are switched off", edge(.left) == nil && edge(.right) == nil)

        finish()
    }

    // MARK: Halves / thirds self-test

    /// Drives the real overlay controller with a throwaway window and a faked Option key.
    private static func selfTestModes(report file: URL) {
        var report = "AX trusted: \(AXIsProcessTrusted())\n"
        var failures = 0
        func record(_ label: String, _ ok: Bool, _ detail: String = "") {
            if !ok { failures += 1 }
            report += "\(label): \(ok ? "OK" : "FAIL") \(detail)\n"
        }
        func finish(_ controller: OverlayController, _ window: NSWindow) {
            report += failures == 0 ? "ALL PASSED\n" : "\(failures) FAILED\n"
            controller.stop()
            window.close()
            try? report.write(to: file, atomically: true, encoding: .utf8)
        }

        var held: NSEvent.ModifierFlags = []
        let controller = OverlayController()
        controller.includesOwnWindows = true
        controller.showsDisplayChevrons = false   // this test is about the tiling buttons
        controller.showsEdgeButtons = false
        controller.modifierFlags = { held }
        controller.start()

        let window = makeTestWindow(title: "GreenTile modes test")
        pump(2.0)   // first scan + panel creation

        guard let ax = ownStandardWindow(), let initialLights = trafficLights(of: ax) else {
            record("find the test window and its traffic lights", false)
            finish(controller, window); return
        }
        report += "test window traffic lights: \(fmt(initialLights))\n"

        // Each button must be centred under its own light, at the size of a traffic light. The
        // lights are measured afresh each time: the clicks below move the window.
        func checkRow(_ label: String, columns: [Int]) {
            checkRow(label, positions: columns.map(Double.init))
        }
        func checkRow(_ label: String, positions: [Double]) {
            guard let lights = trafficLights(of: ax) else { record(label, false, "no traffic lights"); return }
            let actual = panelFramesAbove(window)
            let expected = positions.map { OverlayPlacement.frame(position: $0, trafficLights: lights) }
                .sorted { $0.minX < $1.minX }
            let ok = actual.count == expected.count
                && zip(actual, expected).allSatisfy { ScreenGeometry.framesMatch($0, $1, tolerance: 1) }
            record(label, ok, "expected \(expected.map(fmt)) got \(actual.map(fmt))")
        }

        checkRow("halves: buttons under red and green", columns: [0, 2])
        held = [.option]
        pump(0.4)
        checkRow("Option held: buttons under red, yellow and green", columns: [0, 1, 2])

        // Click each button through the real wiring, then read where the window actually went.
        let displays = Display.all()
        func click(_ label: String, column: Int, flags: NSEvent.ModifierFlags, expect: TileLayout) {
            guard let button = controller.panelForTesting(windowNumber: window.windowNumber, column: column)?.tileButton else {
                record(label, false, "no button in column \(column)"); return
            }
            button.onClick?(flags)
            pump(0.5)
            guard let frame = AX.frame(of: ax),
                  let index = ScreenGeometry.areaIndex(for: frame, in: displays.map(\.frame)) else {
                record(label, false, "no frame"); return
            }
            let expected = expect.frame(in: displays[index].usable)
            record(label, ScreenGeometry.framesMatch(expected, frame, tolerance: 1),
                   "expected \(fmt(expected)) got \(fmt(frame))")
        }
        click("left third button (Option held)", column: 0, flags: [.option], expect: .leftThird)
        click("center third button (Option held)", column: 1, flags: [.option], expect: .centerThird)
        click("right third button (Option held)", column: 2, flags: [.option], expect: .rightThird)

        held = []
        pump(0.4)
        checkRow("Option released: back to red and green", columns: [0, 2])
        record("the middle button is gone",
               controller.panelForTesting(windowNumber: window.windowNumber, column: 1) == nil)

        click("Option-click the left HALF button", column: 0, flags: [.option], expect: .leftThird)
        click("Option-click the right HALF button", column: 2, flags: [.option], expect: .rightThird)
        click("plain click left half", column: 0, flags: [], expect: .leftHalf)
        click("plain click right half", column: 2, flags: [], expect: .rightHalf)

        // --- The button for where the window is now is greyed out, and only that one. ---
        pump(0.4)
        func isCurrent(_ column: Int) -> Bool? {
            controller.panelForTesting(windowNumber: window.windowNumber, column: column)?.tileButton.isCurrent
        }
        record("on the right half: the right-half button is greyed out", isCurrent(2) == true)
        record("on the right half: the left-half button is not", isCurrent(0) == false)
        click("plain click left half", column: 0, flags: [], expect: .leftHalf)
        pump(0.4)
        record("on the left half: the greyed button moves to the left", isCurrent(0) == true && isCurrent(2) == false)
        // Resizing the window by hand (here 40 pt narrower) takes it off the tile: no grey button.
        if let frame = AX.frame(of: ax) {
            AX.setFrame(ax, to: CGRect(x: frame.minX, y: frame.minY, width: frame.width - 40, height: frame.height))
            pump(0.6)
            record("resized off the left half: the left button is available again", isCurrent(0) == false && isCurrent(2) == false)
            AX.setFrame(ax, to: frame)
            pump(0.6)
            record("resized back onto the left half: greyed again", isCurrent(0) == true)
        }
        held = [.option]
        pump(0.4)
        record("Option held (thirds): no third is greyed out for a half",
               isCurrent(0) == false && isCurrent(1) == false && isCurrent(2) == false)
        held = []
        pump(0.4)

        // --- Right-click toggles halves/thirds. Events are delivered straight to the button view, so
        //     the real mouse-handling code runs without injecting any system input. ---
        func event(_ type: NSEvent.EventType, on panel: OverlayPanel, flags: NSEvent.ModifierFlags = []) -> NSEvent? {
            NSEvent.mouseEvent(with: type, location: NSPoint(x: panel.frame.width / 2, y: panel.frame.height / 2),
                               modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                               windowNumber: panel.windowNumber, context: nil, eventNumber: 0,
                               clickCount: 1, pressure: 1)
        }
        func rightClick(_ label: String, expectingColumns columns: [Int]) {
            guard let panel = controller.panelForTesting(windowNumber: window.windowNumber, column: 0),
                  let up = event(.rightMouseUp, on: panel) else { record(label, false, "no button"); return }
            panel.tileButton.rightMouseUp(with: up)
            pump(0.4)
            checkRow(label, columns: columns)
        }
        rightClick("right-click switches to thirds", expectingColumns: [0, 1, 2])
        record("default mode is now thirds", controller.thirdsByDefault)
        rightClick("right-click again goes back to halves", expectingColumns: [0, 2])
        record("default mode is back to halves", !controller.thirdsByDefault)

        if let panel = controller.panelForTesting(windowNumber: window.windowNumber, column: 0),
           let up = event(.leftMouseUp, on: panel, flags: [.control]) {
            panel.tileButton.mouseUp(with: up)   // Control-click is a right-click on the Mac
            pump(0.4)
            checkRow("Control-click also switches to thirds", columns: [0, 1, 2])
            rightClick("right-click back to halves", expectingColumns: [0, 2])
        } else {
            record("Control-click", false, "no button")
        }

        // --- With thirds as the default, Option turns the row over to halves. ---
        rightClick("thirds as the default", expectingColumns: [0, 1, 2])
        held = [.option]
        pump(0.4)
        checkRow("Option held while thirds are the default: halves", columns: [0, 2])
        click("click left button with Option (thirds default) = left HALF", column: 0, flags: [.option], expect: .leftHalf)
        click("click right button with Option (thirds default) = right HALF", column: 2, flags: [.option], expect: .rightHalf)
        held = []
        pump(0.4)
        checkRow("Option released: thirds again", columns: [0, 1, 2])
        click("plain click left button (thirds default) = left third", column: 0, flags: [], expect: .leftThird)
        click("plain click middle button (thirds default) = center third", column: 1, flags: [], expect: .centerThird)
        rightClick("right-click restores halves", expectingColumns: [0, 2])

        // --- With quarters included, right-clicks go halves, thirds, quarters, halves. ---
        controller.includesQuarters = true
        pump(0.4)
        let quarterPositions = TileMode.quarters.slots.map(\.position)
        func rightClickTo(_ label: String, positions: [Double]) {
            guard let panel = controller.panelForTesting(windowNumber: window.windowNumber, column: 0),
                  let up = event(.rightMouseUp, on: panel) else { record(label, false, "no button"); return }
            panel.tileButton.rightMouseUp(with: up)
            pump(0.4)
            checkRow(label, positions: positions)
        }
        rightClickTo("quarters on: first right-click gives thirds", positions: [0, 1, 2])
        rightClickTo("second right-click gives four buttons", positions: quarterPositions)
        record("default mode is now quarters", controller.defaultMode == .quarters)
        click("left quarter button", column: 0, flags: [], expect: .leftQuarter)
        click("center-left quarter button", column: 4, flags: [], expect: .centerLeftQuarter)
        click("center-right quarter button", column: 5, flags: [], expect: .centerRightQuarter)
        click("right quarter button", column: 2, flags: [], expect: .rightQuarter)
        pump(0.4)
        record("on the right quarter: that button is greyed out",
               controller.panelForTesting(windowNumber: window.windowNumber, column: 2)?.tileButton.isCurrent == true)
        held = [.option]
        pump(0.4)
        checkRow("Option held while quarters are the default: halves", columns: [0, 2])
        held = []
        pump(0.4)
        rightClickTo("third right-click goes back to halves", positions: [0, 2])
        rightClickTo("thirds again", positions: [0, 1, 2])
        rightClickTo("quarters again", positions: quarterPositions)
        controller.includesQuarters = false
        pump(0.4)
        checkRow("turning quarters off while they show goes back to halves", columns: [0, 2])
        record("default mode is halves after turning quarters off", controller.defaultMode == .halves)

        // --- A real left-button mouse-up event with Option held, delivered to the left button. ---
        if let panel = controller.panelForTesting(windowNumber: window.windowNumber, column: 0),
           let up = event(.leftMouseUp, on: panel, flags: [.option]) {
            panel.tileButton.mouseUp(with: up)
            pump(0.5)
            if let frame = AX.frame(of: ax),
               let index = ScreenGeometry.areaIndex(for: frame, in: displays.map(\.frame)) {
                let expected = TileLayout.leftThird.frame(in: displays[index].usable)
                record("left-button mouse-up event with Option = left third",
                       ScreenGeometry.framesMatch(expected, frame, tolerance: 1),
                       "expected \(fmt(expected)) got \(fmt(frame))")
            }
        }

        finish(controller, window)
    }

    // MARK: Stacking self-test

    /// Are both halves buttons directly in front of `window` in the system's front-to-back list?
    private static func buttonsAreDirectlyAbove(_ window: NSWindow) -> Bool {
        let frames = panelFramesAbove(window)
        let side = OverlayPlacement.hitSize
        return frames.count == TileMode.halves.slots.count && frames.allSatisfy { $0.size == CGSize(width: side, height: side) }
    }

    /// Runs the real overlay controller against a throwaway window and re-fronts that window
    /// repeatedly, the way activation and clicks do, checking that the buttons come back in front
    /// of it every time. Foreground windows losing their buttons is what this guards against.
    private static func selfTestStacking(report file: URL) {
        var report = "AX trusted: \(AXIsProcessTrusted())\n"
        let controller = OverlayController()
        controller.includesOwnWindows = true
        controller.showsDisplayChevrons = false   // this test is about the tiling buttons
        controller.showsEdgeButtons = false
        controller.start()

        let window = makeTestWindow(title: "GreenTile stacking test")
        pump(2.0)

        var failures = 0
        func check(_ label: String, after delay: TimeInterval) {
            pump(delay)
            let actual = buttonsAreDirectlyAbove(window)
            if !actual { failures += 1 }
            report += "\(label): buttons above window = \(actual) \(actual ? "OK" : "FAIL")\n"
        }

        check("initial", after: 0)
        for round in 1...6 {
            // What activation / a click in the window does: bring it to the front of its level.
            window.orderFront(nil)
            pump(0.02)
            report += "round \(round) just after orderFront: buttons above = \(buttonsAreDirectlyAbove(window))\n"
            check("round \(round) +0.3 s", after: 0.3)
        }
        // A burst of re-fronting with no pause, then settle.
        for _ in 1...10 { window.orderFront(nil); pump(0.01) }
        check("after burst +0.3 s", after: 0.3)

        report += failures == 0 ? "ALL PASSED\n" : "\(failures) FAILED\n"
        controller.stop()
        window.close()
        try? report.write(to: file, atomically: true, encoding: .utf8)
    }

    // MARK: Tiling self-test

    /// Creates a throwaway window of our own, tiles it to every layout on every display through the
    /// real `WindowActions` code path, and records whether the frame landed where it should.
    /// No other app's windows are touched.
    private static func selfTestTile(report file: URL) {
        var report = "AX trusted: \(AXIsProcessTrusted())\n"
        let displays = Display.all()
        let window = makeTestWindow(title: "GreenTile tile test")
        pump(0.6)

        guard let ax = ownStandardWindow() else {
            report += "FAIL: could not get the test window through Accessibility\n"
            try? report.write(to: file, atomically: true, encoding: .utf8)
            return
        }

        var failures = 0
        for (index, display) in displays.enumerated() {
            // Park the window mid-display first, so "which display is it on" is exercised too.
            let start = CGRect(x: display.usable.midX - 300, y: display.usable.midY - 200, width: 600, height: 400)
            AX.setFrame(ax, to: start)
            pump(0.3)
            for layout in TileLayout.allCases {
                WindowActions.tile(ax, layout)
                pump(0.4)
                let expected = layout.frame(in: display.usable)
                let actual = AX.frame(of: ax) ?? .zero
                let ok = ScreenGeometry.framesMatch(expected, actual, tolerance: 1)
                if !ok { failures += 1 }
                report += "display \(index) \(layout.title): expected \(fmt(expected)) got \(fmt(actual)) \(ok ? "OK" : "FAIL")\n"
            }
        }
        report += failures == 0 ? "ALL PASSED\n" : "\(failures) FAILED\n"
        window.close()
        try? report.write(to: file, atomically: true, encoding: .utf8)
    }

    // MARK: Rendering

    /// Traffic lights as macOS draws them: three 16pt buttons 7pt apart.
    private static let mockLights = CGRect(x: 22, y: 16, width: 62, height: 16)

    private final class MockWindowCorner: NSView {
        override var isFlipped: Bool { true }
        override func draw(_ dirtyRect: NSRect) {
            let colors: [NSColor] = [.systemRed, .systemYellow, .systemGreen]
            for (i, color) in colors.enumerated() {
                color.setFill()
                NSBezierPath(ovalIn: CGRect(x: DebugTools.mockLights.minX + CGFloat(i) * 23,
                                            y: DebugTools.mockLights.minY, width: 16, height: 16)).fill()
            }
        }
    }

    /// Renders `view` into a PNG at `scale` times its size.
    private static func writePNG(of view: NSView, scale: CGFloat, to url: URL) {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
                                         pixelsWide: Int(view.bounds.width * scale),
                                         pixelsHigh: Int(view.bounds.height * scale),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
        rep.size = view.bounds.size
        view.cacheDisplay(in: view.bounds, to: rep)
        if let png = rep.representation(using: .png, properties: [:]) { try? png.write(to: url) }
    }

    /// A close-up of the three button looks (normal, hover, pressed) for each half and third.
    private static func renderStates(into directory: URL) {
        let styles: [(name: String, appearance: NSAppearance.Name, background: NSColor)] = [
            ("light", .aqua, NSColor(white: 0.93, alpha: 1)),
            ("dark", .darkAqua, NSColor(white: 0.17, alpha: 1)),
        ]
        let side = OverlayPlacement.hitSize
        let layouts: [TileLayout] = [.leftHalf, .rightHalf, .leftThird, .centerThird, .leftQuarter, .centerRightQuarter]
        // The fourth row is a background window's buttons (muted); the last two are greyed out (the
        // window is already there), as is and hovered.
        let states: [(hover: Bool, press: Bool, muted: Bool, current: Bool)] = [
            (false, false, false, false), (true, false, false, false), (false, true, false, false),
            (false, false, true, false), (false, false, false, true), (true, false, false, true)]
        for style in styles {
            let sheet = NSView(frame: CGRect(x: 0, y: 0, width: CGFloat(layouts.count) * (side + 6) + 6,
                                             height: CGFloat(states.count) * (side + 6) + 6))
            sheet.appearance = NSAppearance(named: style.appearance)
            sheet.wantsLayer = true
            sheet.layer?.backgroundColor = style.background.cgColor
            for (row, state) in states.enumerated() {
                for (column, layout) in layouts.enumerated() {
                    let button = TileButton(layout: layout)
                    button.setPreviewState(hovering: state.hover, pressed: state.press, current: state.current)
                    button.alphaValue = state.muted ? CGFloat(ButtonColors.backgroundOpacity) : 1
                    button.frame = CGRect(x: 6 + CGFloat(column) * (side + 6), y: 6 + CGFloat(row) * (side + 6),
                                          width: side, height: side)
                    sheet.addSubview(button)
                }
            }
            writePNG(of: sheet, scale: 16, to: directory.appendingPathComponent("overlay-states-\(style.name).png"))
        }
    }

    /// The help bubble as it looks for a half and for a third, on light and dark backgrounds.
    private static func renderHelp(into directory: URL) {
        let styles: [(name: String, appearance: NSAppearance.Name, background: NSColor)] = [
            ("light", .aqua, NSColor(white: 0.93, alpha: 1)),
            ("dark", .darkAqua, NSColor(white: 0.17, alpha: 1)),
        ]
        for style in styles {
            for (layout, thirdsByDefault, expanded) in [(TileLayout.leftHalf, false, false), (.centerThird, true, false),
                                                        (.leftHalf, false, true)] {
                let bubble = HelpBubbleView(help: ButtonHelp(for: layout, thirdsByDefault: thirdsByDefault), expanded: expanded)
                let margin: CGFloat = 12
                let host = NSView(frame: CGRect(x: 0, y: 0, width: bubble.preferredSize.width + 2 * margin,
                                                height: bubble.preferredSize.height + 2 * margin))
                host.appearance = NSAppearance(named: style.appearance)
                host.wantsLayer = true
                host.layer?.backgroundColor = style.background.cgColor
                bubble.frame.origin = CGPoint(x: margin, y: margin)
                host.addSubview(bubble)
                // The link row is a panel of its own in the app; here it is simply laid over the bubble.
                let link = bubble.makeLinkView()
                link.frame = bubble.footerRect.offsetBy(dx: margin, dy: margin)
                host.addSubview(link)
                writePNG(of: host, scale: 4, to: directory.appendingPathComponent("help-\(layout.rawValue)\(expanded ? "-expanded" : "")-\(style.name).png"))
            }
        }
    }

    /// The chevrons beside the outermost tiling buttons, as they look on a window with a display on
    /// each side.
    private static func renderChevrons(into directory: URL) {
        let styles: [(name: String, appearance: NSAppearance.Name, background: NSColor)] = [
            ("light", .aqua, NSColor(white: 0.93, alpha: 1)),
            ("dark", .darkAqua, NSColor(white: 0.17, alpha: 1)),
        ]
        for style in styles {
            let size = CGSize(width: 130, height: 70)
            let corner = MockWindowCorner(frame: CGRect(origin: .zero, size: size))
            corner.appearance = NSAppearance(named: style.appearance)
            corner.wantsLayer = true
            corner.layer?.backgroundColor = style.background.cgColor
            for slot in TileMode.halves.slots {
                let button = TileButton(layout: slot.layout)
                button.frame = OverlayPlacement.frame(column: slot.column, trafficLights: mockLights)
                corner.addSubview(button)
            }
            for side in [DisplaySide.left, .right] {
                guard let frame = OverlayPlacement.chevronFrame(side: side, trafficLights: mockLights,
                                                                windowFrame: CGRect(origin: .zero, size: size)) else { continue }
                let chevron = ChevronButton(side: side)
                chevron.frame = frame
                corner.addSubview(chevron)
            }
            writePNG(of: corner, scale: 8, to: directory.appendingPathComponent("overlay-chevrons-\(style.name).png"))
        }
    }

    /// The green corner triangles on the top corners of a mock title bar.
    private static func renderEdgeButtons(into directory: URL) {
        let styles: [(name: String, appearance: NSAppearance.Name, background: NSColor)] = [
            ("light", .aqua, NSColor(white: 0.93, alpha: 1)),
            ("dark", .darkAqua, NSColor(white: 0.17, alpha: 1)),
        ]
        for style in styles {
            let size = CGSize(width: 170, height: 50)
            let corner = MockWindowCorner(frame: CGRect(origin: .zero, size: size))
            corner.appearance = NSAppearance(named: style.appearance)
            corner.wantsLayer = true
            corner.layer?.backgroundColor = style.background.cgColor
            for slot in TileMode.halves.slots {
                let button = TileButton(layout: slot.layout)
                button.frame = OverlayPlacement.frame(column: slot.column, trafficLights: mockLights)
                corner.addSubview(button)
            }
            for side in [DisplaySide.left, .right] {
                let frame = OverlayPlacement.cornerFrame(side: side, windowFrame: CGRect(origin: .zero, size: size))
                let button = CornerButton(side: side)
                button.frame = frame
                corner.addSubview(button)
            }
            writePNG(of: corner, scale: 8, to: directory.appendingPathComponent("overlay-edges-\(style.name).png"))
        }
    }

    /// The Accessibility permission window's content, light and dark.
    private static func renderPermission(into directory: URL) {
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            let controller = PermissionWindowController()
            guard let window = controller.window, let content = window.contentView else { continue }
            window.appearance = NSAppearance(named: appearance)
            window.setContentSize(content.fittingSize)
            content.layoutSubtreeIfNeeded()
            content.wantsLayer = true
            content.layer?.backgroundColor = NSColor(white: name == "dark" ? 0.17 : 0.93, alpha: 1).cgColor
            writePNG(of: content, scale: 2, to: directory.appendingPathComponent("permission-\(name).png"))
        }
    }

    private static func renderOverlay(into directory: URL) {
        renderPermission(into: directory)
        renderHelp(into: directory)
        renderChevrons(into: directory)
        renderEdgeButtons(into: directory)
        renderStates(into: directory)
        let styles: [(name: String, appearance: NSAppearance.Name, background: NSColor)] = [
            ("light", .aqua, NSColor(white: 0.93, alpha: 1)),
            ("dark", .darkAqua, NSColor(white: 0.17, alpha: 1)),
        ]
        for mode in TileMode.allCases {
            for style in styles {
                let corner = MockWindowCorner(frame: CGRect(x: 0, y: 0, width: 120, height: 70))
                corner.appearance = NSAppearance(named: style.appearance)
                corner.wantsLayer = true
                corner.layer?.backgroundColor = style.background.cgColor

                // Place each button exactly where the app would.
                for slot in mode.slots {
                    let button = TileButton(layout: slot.layout)
                    button.frame = OverlayPlacement.frame(position: slot.position, trafficLights: mockLights)
                    corner.addSubview(button)
                }

                let scale: CGFloat = 8   // the buttons are small; render large enough to inspect
                guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
                                                 pixelsWide: Int(corner.bounds.width * scale),
                                                 pixelsHigh: Int(corner.bounds.height * scale),
                                                 bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                 colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { continue }
                rep.size = corner.bounds.size
                corner.cacheDisplay(in: corner.bounds, to: rep)
                if let png = rep.representation(using: .png, properties: [:]) {
                    try? png.write(to: directory.appendingPathComponent("overlay-\(mode)-\(style.name).png"))
                }
            }
        }
    }

    // MARK: Accessibility report

    private static func dumpWindows(to file: URL) {
        var report = "AX trusted: \(AXIsProcessTrusted())\n"
        let displayFrames = Display.all().map(\.frame)
        let candidates = WindowCatalog.onScreen().filter {
            $0.layer == 0 && !$0.isOwn
                && OverlayPlacement.isEligible(windowBounds: $0.bounds, displayFrames: displayFrames)
        }
        report += "eligible windows on screen: \(candidates.count)\n"
        let result = WindowScanner.scan(candidates)
        report += "windows that qualify for buttons: \(result.tracked.count)\n\n"
        for window in candidates {
            let app = NSRunningApplication(processIdentifier: window.pid)?.localizedName ?? "pid \(window.pid)"
            var line = "#\(window.id) \(app) bounds=\(fmt(window.bounds))"
            if let info = result.tracked[window.id] {
                let lights = info.lightsRect.offsetBy(dx: window.bounds.minX, dy: window.bounds.minY)
                line += "\n    traffic lights: \(fmt(lights))"
                for column in 0...2 {
                    line += "\n      column \(column): button panel at \(fmt(OverlayPlacement.frame(column: column, trafficLights: lights)))"
                }
            } else {
                line += "\n    (no green button / not tileable)"
                let app = AXUIElementCreateApplication(window.pid)
                if let ax = AX.elements(app, kAXWindowsAttribute).first(where: { AX.windowID(of: $0) == window.id }) {
                    let zoomEnabled = AX.zoomButton(of: ax).flatMap { AX.bool($0, kAXEnabledAttribute) }
                    line += "\n    title=\(AX.string(ax, kAXTitleAttribute) ?? "-") subrole=\(AX.string(ax, kAXSubroleAttribute) ?? "-")"
                        + " sizeSettable=\(AX.isSettable(ax, kAXSizeAttribute)) zoomEnabled=\(zoomEnabled.map(String.init) ?? "-")"
                        + " finderProgress=\(WindowScanner.isFinderProgressWindow(ax))"
                }
            }
            report += line + "\n"
        }
        try? report.write(to: file, atomically: true, encoding: .utf8)
    }
}
#endif
