import XCTest
@testable import DomainModels

final class SmoothScrollTests: XCTestCase {
    func testStrokeFollowsTheFingerAndStaysOnScreen() {
        var stroke = ScrollStroke()
        XCTAssertEqual(stroke.begin(at: CGPoint(x: 0.5, y: 0.5)), [.down(CGPoint(x: 0.5, y: 0.5))])
        XCTAssertTrue(stroke.begin(at: CGPoint(x: 0.1, y: 0.1)).isEmpty, "a second begin is ignored")
        XCTAssertEqual(stroke.move(by: CGVector(dx: 0, dy: -0.2)), [.move(CGPoint(x: 0.5, y: 0.3))])
        XCTAssertEqual(stroke.move(by: CGVector(dx: 0, dy: -5)), [.move(CGPoint(x: 0.5, y: ScrollStroke.safeRange.lowerBound))])
        XCTAssertTrue(stroke.move(by: CGVector(dx: 0, dy: -1)).isEmpty, "no event once at the edge")
        XCTAssertEqual(stroke.end(), [.up(CGPoint(x: 0.5, y: ScrollStroke.safeRange.lowerBound))])
        XCTAssertTrue(stroke.end().isEmpty)
        XCTAssertTrue(stroke.move(by: CGVector(dx: 0.1, dy: 0)).isEmpty)
    }

    func testStartPointIsKeptInsideTheSafeBand() {
        var stroke = ScrollStroke()
        XCTAssertEqual(stroke.begin(at: CGPoint(x: 0, y: 1)), [.down(CGPoint(x: 0.06, y: 0.94))])
    }

    func testArrowTravelRampsThenHoldsSteady() {
        let scroll = ArrowScroll()
        XCTAssertEqual(scroll.travel(heldFor: 0), 0)
        XCTAssertLessThan(scroll.travel(heldFor: 0.06), scroll.travel(heldFor: 0.12))
        let a = scroll.travel(heldFor: 1.0), b = scroll.travel(heldFor: 2.0)
        XCTAssertEqual(b - a, scroll.topSpeed, accuracy: 1e-9)
        XCTAssertEqual(scroll.travel(heldFor: -1), 0)
    }

    func testATapStillMovesAVisibleStep() {
        let scroll = ArrowScroll()
        XCTAssertEqual(scroll.remainingAtRelease(travelled: 0.02), 0.18, accuracy: 1e-9)
        XCTAssertEqual(scroll.remainingAtRelease(travelled: 0.5), 0)
    }

    func testAFastSwipeGoesFurtherThanASlowOneAndNeverBeyondTheTopGain() {
        let profile = ScrollProfile(speed: 1.5, acceleration: 0.5)
        let slow = ScrollCurve.gain(profile, delta: 2, interval: 0.016)
        let fast = ScrollCurve.gain(profile, delta: 60, interval: 0.016)
        let absurd = ScrollCurve.gain(profile, delta: 100_000, interval: 0.016)
        XCTAssertGreaterThan(fast, slow)
        XCTAssertEqual(absurd, 1.5 * 2, accuracy: 0.0001)
        XCTAssertEqual(ScrollCurve.gain(ScrollProfile(speed: 1.5, acceleration: 0), delta: 500, interval: 0.016), 1.5, accuracy: 0.0001)
    }

    func testProfilesStayInsideTheirRanges() {
        let wild = ScrollProfile(speed: 50, acceleration: -3)
        XCTAssertEqual(wild.speed, ScrollProfile.speedRange.upperBound)
        XCTAssertEqual(wild.acceleration, 0)
    }

    func testAClickStaysAClickUntilThePointerLeavesTheTolerance() {
        var slop = TapSlop()
        slop.begin(at: CGPoint(x: 100, y: 100))
        XCTAssertFalse(slop.allowsMove(to: CGPoint(x: 101, y: 102), tolerance: 3))
        XCTAssertFalse(slop.allowsMove(to: CGPoint(x: 99, y: 98), tolerance: 3))
        XCTAssertTrue(slop.allowsMove(to: CGPoint(x: 100, y: 105), tolerance: 3))
        XCTAssertTrue(slop.allowsMove(to: CGPoint(x: 100, y: 101), tolerance: 3), "once it is a drag it stays a drag")
        XCTAssertFalse(slop.end(), "a drag is not a tap")
        slop.begin(at: .zero)
        XCTAssertTrue(slop.end())
    }

    func testZeroToleranceFollowsEveryMovementAndTuningIsClamped() {
        var slop = TapSlop()
        slop.begin(at: .zero)
        XCTAssertTrue(slop.allowsMove(to: CGPoint(x: 0.5, y: 0), tolerance: 0))
        let wild = PointerTuning(tapTolerance: 99, pinchSensitivity: 0, wheelBoost: 50)
        XCTAssertEqual(wild.tapTolerance, 12)
        XCTAssertEqual(wild.pinchSensitivity, 0.5)
        XCTAssertEqual(wild.wheelBoost, 3)
    }
}
