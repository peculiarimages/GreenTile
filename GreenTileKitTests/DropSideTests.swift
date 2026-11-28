import XCTest
@testable import GreenTileKit

/// A window dragged in from Stage Manager's strip takes the side it is dropped on.
final class DropSideTests: XCTestCase {
    let area = CGRect(x: 0, y: 31, width: 2400, height: 1369)

    func testHalvesFollowTheDropHalf() {
        XCTAssertEqual(TileLayout.leftHalf.dropped(atX: 1800, in: area), .rightHalf)
        XCTAssertEqual(TileLayout.leftHalf.dropped(atX: 300, in: area), .leftHalf)
        XCTAssertEqual(TileLayout.rightHalf.dropped(atX: 1199, in: area), .leftHalf)
        XCTAssertEqual(TileLayout.rightHalf.dropped(atX: 1200, in: area), .rightHalf)
    }

    func testThirdsFollowTheDropThird() {
        XCTAssertEqual(TileLayout.rightThird.dropped(atX: 100, in: area), .leftThird)
        XCTAssertEqual(TileLayout.leftThird.dropped(atX: 1200, in: area), .centerThird)
        XCTAssertEqual(TileLayout.centerThird.dropped(atX: 2300, in: area), .rightThird)
    }

    func testDropOffTheAreaClampsToTheNearestTile() {
        XCTAssertEqual(TileLayout.rightHalf.dropped(atX: -50, in: area), .leftHalf)
        XCTAssertEqual(TileLayout.leftThird.dropped(atX: 5000, in: area), .rightThird)
    }

    func testSecondDisplay() {
        let left = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
        XCTAssertEqual(TileLayout.leftHalf.dropped(atX: -200, in: left), .rightHalf)
        XCTAssertEqual(TileLayout.rightThird.dropped(atX: -960, in: left), .centerThird)
    }
}

/// A tiled window dragged within its own display takes the tile where it is let go.
final class TileDragTests: XCTestCase {
    let tile = CGRect(x: 0, y: 31, width: 1200, height: 1369)

    func testTitleBarDragIsAMove() {
        let after = tile.offsetBy(dx: 900, dy: 120)
        XCTAssertTrue(TileDrag.isMove(from: tile, to: after, start: CGPoint(x: 600, y: 45),
                                      end: CGPoint(x: 1500, y: 165)))
    }

    func testResizeIsNotAMove() {
        let after = CGRect(x: 0, y: 31, width: 900, height: 1369)
        XCTAssertFalse(TileDrag.isMove(from: tile, to: after, start: CGPoint(x: 1199, y: 500),
                                       end: CGPoint(x: 899, y: 500)))
    }

    func testWindowThatDidNotMoveIsNotAMove() {
        XCTAssertFalse(TileDrag.isMove(from: tile, to: tile, start: CGPoint(x: 600, y: 45),
                                       end: CGPoint(x: 700, y: 45)))
    }

    func testDragThatStartedElsewhereIsNotThisWindowsMove() {
        // Another window was dragged; this one moved for some other reason (its app, macOS).
        let after = tile.offsetBy(dx: 900, dy: 0)
        XCTAssertFalse(TileDrag.isMove(from: tile, to: after, start: CGPoint(x: 1800, y: 45),
                                       end: CGPoint(x: 1500, y: 45)))
    }

    func testPointerLetGoAwayFromTheWindowIsNotThisWindowsMove() {
        let after = tile.offsetBy(dx: 900, dy: 0)
        XCTAssertFalse(TileDrag.isMove(from: tile, to: after, start: CGPoint(x: 600, y: 45),
                                       end: CGPoint(x: 300, y: 45)))
    }

    func testDroppedPointPicksTheTile() {
        let area = CGRect(x: 0, y: 31, width: 2400, height: 1369)
        XCTAssertEqual(Tile.layout(.leftHalf).dropped(atX: 1700, in: area), .layout(.rightHalf))
        XCTAssertEqual(Tile.layout(.rightThird).dropped(atX: 1100, in: area), .layout(.centerThird))
    }
}
