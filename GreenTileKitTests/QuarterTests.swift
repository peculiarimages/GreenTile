import XCTest
@testable import GreenTileKit

/// The optional row of four quarter-width buttons, and the help and greying that go with it.
final class QuarterTests: XCTestCase {
    private let area = CGRect(x: 0, y: 31, width: 2560, height: 1369)

    func testQuartersSplitTheAreaIntoFourEqualColumns() {
        XCTAssertEqual(TileMode.quarters.layouts, [.leftQuarter, .centerLeftQuarter, .centerRightQuarter, .rightQuarter])
        XCTAssertEqual(TileLayout.leftQuarter.frame(in: area), CGRect(x: 0, y: 31, width: 640, height: 1369))
        XCTAssertEqual(TileLayout.centerRightQuarter.frame(in: area), CGRect(x: 1280, y: 31, width: 640, height: 1369))
        XCTAssertTrue(TileMode.quarters.layouts.allSatisfy { $0.isQuarter && $0.mode == .quarters })
    }

    /// Like the thirds, the outer buttons keep the red and green columns; the middle two sit evenly
    /// between them, either side of the yellow light.
    func testOuterQuartersKeepTheirColumnsAndTheMiddleTwoAreEvenlySpread() {
        let slots = TileMode.quarters.slots
        XCTAssertEqual(slots.first?.column, TileMode.thirds.slots.first?.column)
        XCTAssertEqual(slots.last?.column, TileMode.thirds.slots.last?.column)
        XCTAssertEqual(slots.map(\.position), [0, 2.0 / 3.0, 4.0 / 3.0, 2])
        // Every slot has its own panel, and none collides with a chevron's column.
        XCTAssertEqual(Set(slots.map(\.column)).count, 4)
        XCTAssertTrue(slots.allSatisfy { $0.column != -1 && $0.column != 3 })
        XCTAssertTrue(slots.filter { $0.column != 0 && $0.column != 2 }.allSatisfy { $0.column != 1 })
    }

    func testMiddleQuarterButtonsSitBetweenTheLights() {
        let lights = CGRect(x: 22, y: 16, width: 62, height: 16)
        let red = OverlayPlacement.frame(column: 0, trafficLights: lights)
        let green = OverlayPlacement.frame(column: 2, trafficLights: lights)
        let frames = TileMode.quarters.slots.map { OverlayPlacement.frame(position: $0.position, trafficLights: lights) }
        XCTAssertEqual(frames.first, red)
        XCTAssertEqual(frames.last, green)
        XCTAssertEqual(frames.map(\.minX), frames.map(\.minX).sorted())
    }

    func testRightClicksCycleThroughQuartersOnlyWhenIncluded() {
        XCTAssertEqual(TileMode.halves.next(includingQuarters: false), .thirds)
        XCTAssertEqual(TileMode.thirds.next(includingQuarters: false), .halves)
        XCTAssertEqual(TileMode.halves.next(includingQuarters: true), .thirds)
        XCTAssertEqual(TileMode.thirds.next(includingQuarters: true), .quarters)
        XCTAssertEqual(TileMode.quarters.next(includingQuarters: true), .halves)
    }

    func testQuartersFallBackToThirdsWhereNotOffered() {
        XCTAssertEqual(TileMode.quarters.available(includingQuarters: false), .thirds)
        XCTAssertEqual(TileMode.quarters.available(includingQuarters: true), .quarters)
        XCTAssertEqual(TileMode.halves.available(includingQuarters: false), .halves)
    }

    func testQuarterOptionJudgesByNativeDisplayWidth() {
        XCTAssertFalse(QuarterOption.automatic.includesQuarters(onDisplayPixelWidth: 2560))
        XCTAssertFalse(QuarterOption.automatic.includesQuarters(onDisplayPixelWidth: 3839))
        XCTAssertTrue(QuarterOption.automatic.includesQuarters(onDisplayPixelWidth: 3840))
        XCTAssertTrue(QuarterOption.automatic.includesQuarters(onDisplayPixelWidth: 5120))
        XCTAssertTrue(QuarterOption.always.includesQuarters(onDisplayPixelWidth: 1440))
        XCTAssertFalse(QuarterOption.never.includesQuarters(onDisplayPixelWidth: 6016))
    }

    func testOptionTurnsQuartersIntoHalves() {
        XCTAssertEqual(TileMode.effective(default: .quarters, optionHeld: false), .quarters)
        XCTAssertEqual(TileMode.effective(default: .quarters, optionHeld: true), .halves)
        XCTAssertEqual(TileMode.effective(default: .halves, optionHeld: true), .thirds)
    }

    func testAdjustedMapsTheOuterQuartersAndLeavesTheMiddleOnes() {
        XCTAssertEqual(TileLayout.leftQuarter.adjusted(for: .halves), .leftHalf)
        XCTAssertEqual(TileLayout.rightQuarter.adjusted(for: .thirds), .rightThird)
        XCTAssertEqual(TileLayout.leftHalf.adjusted(for: .quarters), .leftQuarter)
        XCTAssertEqual(TileLayout.centerLeftQuarter.adjusted(for: .halves), .centerLeftQuarter)
        XCTAssertEqual(TileLayout.centerRightQuarter.adjusted(for: .quarters), .centerRightQuarter)
    }

    func testAQuarterDroppedOverAnotherColumnTakesThatQuarter() {
        XCTAssertEqual(TileLayout.leftQuarter.dropped(atX: 1500, in: area), .centerRightQuarter)
        XCTAssertEqual(TileLayout.rightQuarter.dropped(atX: 10, in: area), .leftQuarter)
    }

    func testMatchingTellsQuartersFromThirds() {
        XCTAssertEqual(TileLayout.matching(TileLayout.centerLeftQuarter.frame(in: area), in: area), .centerLeftQuarter)
        XCTAssertEqual(TileLayout.matching(TileLayout.leftThird.frame(in: area), in: area), .leftThird)
    }

    func testHintsWithQuartersIncluded() {
        XCTAssertEqual(ButtonHelp(for: .leftHalf, defaultMode: .halves, includesQuarters: true).hint,
                       "Hold \u{2325} or right-click for thirds")
        XCTAssertEqual(ButtonHelp(for: .leftThird, defaultMode: .thirds, includesQuarters: true).hint,
                       "Hold \u{2325} for halves, right-click for quarters")
        XCTAssertEqual(ButtonHelp(for: .leftQuarter, defaultMode: .quarters, includesQuarters: true).hint,
                       "Hold \u{2325} or right-click for halves")
        XCTAssertEqual(ButtonHelp(for: .leftHalf, defaultMode: .quarters, includesQuarters: true).hint,
                       "Release \u{2325} to go back to quarters")
        XCTAssertEqual(ButtonHelp(for: .centerLeftQuarter, defaultMode: .quarters, includesQuarters: true).title,
                       "Tile Center-Left Quarter")
    }

    func testGreyedOutButtonSaysTheWindowIsAlreadyThere() {
        XCTAssertEqual(ButtonHelp(for: .leftHalf, defaultMode: .halves, isCurrent: true).detail,
                       "This window already fills the left half")
        XCTAssertEqual(ButtonHelp(for: .leftHalf, defaultMode: .halves).detail, "Fills the left half of this screen")
    }

    func testEachKindOfButtonHasItsExamplePicture() {
        XCTAssertEqual(ButtonHelp(for: .rightHalf, thirdsByDefault: false).example, "how-halves")
        XCTAssertEqual(ButtonHelp(for: .centerThird, thirdsByDefault: true).example, "how-thirds")
        XCTAssertEqual(ButtonHelp(for: .leftQuarter, defaultMode: .quarters).example, "how-quarters")
        XCTAssertEqual(ButtonHelp(movingToDisplayNamed: "Studio Display", side: .left).example, "how-two-displays")
    }
}
