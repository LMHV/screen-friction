import XCTest
@testable import ScreenFriction

final class BreathingModelTests: XCTestCase {
    func testCyclePhasesAndCosineExpansionBoundaries() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)

        // t = 0s -> inhale start (expansion 0)
        let s0 = BreathingModel.snapshot(startedAt: start, now: start, durationSeconds: 20)
        XCTAssertEqual(s0.phase, .inhale)
        XCTAssertEqual(s0.cycleIndex, 0)
        XCTAssertEqual(s0.phaseIndex, 0)
        XCTAssertEqual(s0.expansion, 0.0, accuracy: 0.0001)
        XCTAssertFalse(s0.isComplete)

        // t = 2s -> inhale midpoint (expansion 0.5)
        let s2 = BreathingModel.snapshot(startedAt: start, now: start.addingTimeInterval(2), durationSeconds: 20)
        XCTAssertEqual(s2.phase, .inhale)
        XCTAssertEqual(s2.phaseIndex, 0)
        XCTAssertEqual(s2.expansion, 0.5, accuracy: 0.0001)

        // t = 4s -> hold start (expansion 1.0)
        let s4 = BreathingModel.snapshot(startedAt: start, now: start.addingTimeInterval(4), durationSeconds: 20)
        XCTAssertEqual(s4.phase, .hold)
        XCTAssertEqual(s4.phaseIndex, 1)
        XCTAssertEqual(s4.expansion, 1.0, accuracy: 0.0001)

        // t = 5s -> hold midpoint (still 1.0)
        let s5 = BreathingModel.snapshot(startedAt: start, now: start.addingTimeInterval(5), durationSeconds: 20)
        XCTAssertEqual(s5.phase, .hold)
        XCTAssertEqual(s5.phaseIndex, 1)
        XCTAssertEqual(s5.expansion, 1.0, accuracy: 0.0001)

        // t = 6s -> exhale start (expansion 1.0)
        let s6 = BreathingModel.snapshot(startedAt: start, now: start.addingTimeInterval(6), durationSeconds: 20)
        XCTAssertEqual(s6.phase, .exhale)
        XCTAssertEqual(s6.phaseIndex, 2)
        XCTAssertEqual(s6.expansion, 1.0, accuracy: 0.0001)

        // t = 8s -> exhale midpoint (expansion 0.5)
        let s8 = BreathingModel.snapshot(startedAt: start, now: start.addingTimeInterval(8), durationSeconds: 20)
        XCTAssertEqual(s8.phase, .exhale)
        XCTAssertEqual(s8.phaseIndex, 2)
        XCTAssertEqual(s8.expansion, 0.5, accuracy: 0.0001)

        // t = 10s -> second cycle inhale (cycleIndex 1, phaseIndex 3)
        let s10 = BreathingModel.snapshot(startedAt: start, now: start.addingTimeInterval(10), durationSeconds: 20)
        XCTAssertEqual(s10.phase, .inhale)
        XCTAssertEqual(s10.cycleIndex, 1)
        XCTAssertEqual(s10.phaseIndex, 3)
        XCTAssertEqual(s10.expansion, 0.0, accuracy: 0.0001)
        XCTAssertFalse(s10.isComplete)
    }

    func testCompletionAndNegativeElapsedClamping() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)

        let before = BreathingModel.snapshot(startedAt: start, now: start.addingTimeInterval(-3), durationSeconds: 10)
        XCTAssertEqual(before.phase, .inhale)
        XCTAssertEqual(before.phaseIndex, 0)
        XCTAssertEqual(before.expansion, 0.0, accuracy: 0.0001)
        XCTAssertFalse(before.isComplete)

        let atEnd = BreathingModel.snapshot(startedAt: start, now: start.addingTimeInterval(10), durationSeconds: 10)
        XCTAssertTrue(atEnd.isComplete)
        XCTAssertEqual(atEnd.expansion, 0.35, accuracy: 0.0001)

        let pastEnd = BreathingModel.snapshot(startedAt: start, now: start.addingTimeInterval(25), durationSeconds: 10)
        XCTAssertTrue(pastEnd.isComplete)
    }
}
