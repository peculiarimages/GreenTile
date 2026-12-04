import XCTest
@testable import GreenTileKit

final class EdgeExtensionTests: XCTestCase {
    let area = CGRect(x: 0, y: 31, width: 2560, height: 1369)
    let window = CGRect(x: 600, y: 200, width: 800, height: 600)

    func testWithNothingInTheWaySidesGoToTheDisplayEdge() {
        XCTAssertEqual(EdgeExtension.reach(of: window, side: .left, others: [], area: area),
                       .init(x: 0, meetsWindow: false))
        XCTAssertEqual(EdgeExtension.reach(of: window, side: .right, others: [], area: area),
                       .init(x: 2560, meetsWindow: false))
    }

    func testStopsAtTheNearestWindowBesideIt() {
        let near = CGRect(x: 1700, y: 100, width: 400, height: 300)
        let far = CGRect(x: 2000, y: 300, width: 300, height: 300)
        XCTAssertEqual(EdgeExtension.reach(of: window, side: .right, others: [far, near], area: area),
                       .init(x: 1700, meetsWindow: true))
        let left = CGRect(x: 100, y: 500, width: 250, height: 600)
        XCTAssertEqual(EdgeExtension.reach(of: window, side: .left, others: [left], area: area),
                       .init(x: 350, meetsWindow: true))
    }

    func testWindowsAboveOrBelowDoNotStopIt() {
        let above = CGRect(x: 1600, y: 31, width: 400, height: 169)   // ends exactly at the window's top
        let below = CGRect(x: 1600, y: 800, width: 400, height: 200)  // starts exactly at its bottom
        XCTAssertEqual(EdgeExtension.reach(of: window, side: .right, others: [above, below], area: area)?.x, 2560)
    }

    func testOverlappingWindowsAreNotInTheWay() {
        // A big window behind this one, and one that overlaps its right side.
        let behind = CGRect(x: 0, y: 31, width: 2560, height: 1369)
        let overlapping = CGRect(x: 1300, y: 300, width: 500, height: 300)
        XCTAssertEqual(EdgeExtension.reach(of: window, side: .right, others: [behind, overlapping], area: area)?.x, 2560)
        XCTAssertEqual(EdgeExtension.reach(of: window, side: .left, others: [behind, overlapping], area: area)?.x, 0)
    }

    func testNothingToDoAtTheDisplayEdge() {
        let left = TileLayout.leftHalf.frame(in: area)
        XCTAssertNil(EdgeExtension.reach(of: left, side: .left, others: [], area: area))
        XCTAssertNotNil(EdgeExtension.reach(of: left, side: .right, others: [], area: area))
        // Within the tolerance counts as there; past the edge does too.
        XCTAssertNil(EdgeExtension.reach(of: left.offsetBy(dx: 2, dy: 0), side: .left, others: [], area: area))
        XCTAssertNil(EdgeExtension.reach(of: left.offsetBy(dx: -50, dy: 0), side: .left, others: [], area: area))
    }

    func testNothingToDoWhenAlreadyTouchingTheNeighbour() {
        let left = TileLayout.leftHalf.frame(in: area)
        let right = TileLayout.rightHalf.frame(in: area)
        XCTAssertNil(EdgeExtension.reach(of: left, side: .right, others: [right], area: area))
        XCTAssertNil(EdgeExtension.reach(of: right, side: .left, others: [left], area: area))
        // A neighbour that is a point away still counts as touching.
        XCTAssertNil(EdgeExtension.reach(of: left, side: .right, others: [right.offsetBy(dx: 1, dy: 0)], area: area))
    }

    func testExtendedKeepsTheOtherEdges() {
        XCTAssertEqual(EdgeExtension.extended(window, side: .right, to: 1700),
                       CGRect(x: 600, y: 200, width: 1100, height: 600))
        XCTAssertEqual(EdgeExtension.extended(window, side: .left, to: 350),
                       CGRect(x: 350, y: 200, width: 1050, height: 600))
    }

    func testEdgeButtonsSitLevelWithTheTrafficLights() {
        let frame = CGRect(x: 600, y: 200, width: 800, height: 600)
        let lights = CGRect(x: 622, y: 214, width: 62, height: 16)
        let left = OverlayPlacement.edgeButtonFrame(side: .left, trafficLights: lights, windowFrame: frame)!
        XCTAssertEqual(left.midY, lights.midY)
        XCTAssertEqual(left.maxX, lights.minX - OverlayPlacement.edgeButtonGap)
        XCTAssertEqual(left.width, 16)
        XCTAssertGreaterThan(left.minX, frame.minX)
        let right = OverlayPlacement.edgeButtonFrame(side: .right, trafficLights: lights, windowFrame: frame)!
        XCTAssertEqual(right.midY, lights.midY)
        XCTAssertEqual(right.maxX, frame.maxX - OverlayPlacement.chevronEdgeInset)
        XCTAssertEqual(right.width, 16)
    }

    func testLeftEdgeButtonReachesPastATightWindowEdge() {
        // The red light only 7 pt in from the window's edge: the button keeps its minimum width and
        // reaches a little past the window.
        let frame = CGRect(x: 600, y: 200, width: 800, height: 600)
        let lights = CGRect(x: 607, y: 205, width: 52, height: 14)
        let left = OverlayPlacement.edgeButtonFrame(side: .left, trafficLights: lights, windowFrame: frame)!
        XCTAssertEqual(left.width, OverlayPlacement.minimumEdgeButtonWidth)
        XCTAssertEqual(left.maxX, lights.minX - OverlayPlacement.edgeButtonGap)
    }

    func testEdgeButtonHelp() {
        let window = ButtonHelp(extending: .right, meetsWindow: true)
        XCTAssertEqual(window.title, "Extend Right Edge")
        XCTAssertEqual(window.detail, "Stretches the right side to meet the next window")
        let screen = ButtonHelp(extending: .left, meetsWindow: false)
        XCTAssertEqual(screen.title, "Extend Left Edge")
        XCTAssertEqual(screen.detail, "Stretches the left side to the edge of the screen")
        XCTAssertNil(screen.example)
    }
}
