import XCTest
@testable import ScreenFriction

final class CountdownModelTests: XCTestCase {
    func testInitialSnapshotAtStart() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let snap = CountdownModel.snapshot(startedAt: start, now: start, durationSeconds: 10)

        XCTAssertEqual(snap.remainingSeconds, 10)
        XCTAssertEqual(snap.progress, 0.0, accuracy: 0.0001)
        XCTAssertFalse(snap.isReady)
    }

    func testMidHoldSnapshotRoundsRemainingUpAndTracksProgress() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let now = start.addingTimeInterval(3.2)
        let snap = CountdownModel.snapshot(startedAt: start, now: now, durationSeconds: 10)

        XCTAssertEqual(snap.remainingSeconds, 7)
        XCTAssertEqual(snap.progress, 0.32, accuracy: 0.001)
        XCTAssertFalse(snap.isReady)
    }

    func testExactCompletionAndOvershootClampToReady() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)

        let exact = CountdownModel.snapshot(
            startedAt: start,
            now: start.addingTimeInterval(10),
            durationSeconds: 10
        )
        XCTAssertEqual(exact.remainingSeconds, 0)
        XCTAssertEqual(exact.progress, 1.0, accuracy: 0.0001)
        XCTAssertTrue(exact.isReady)

        let overshoot = CountdownModel.snapshot(
            startedAt: start,
            now: start.addingTimeInterval(15),
            durationSeconds: 10
        )
        XCTAssertEqual(overshoot.remainingSeconds, 0)
        XCTAssertEqual(overshoot.progress, 1.0, accuracy: 0.0001)
        XCTAssertTrue(overshoot.isReady)
    }

    func testClockSkewBehindStartDoesNotProduceNegativeProgress() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let earlier = start.addingTimeInterval(-2)
        let snap = CountdownModel.snapshot(startedAt: start, now: earlier, durationSeconds: 10)

        XCTAssertEqual(snap.remainingSeconds, 10)
        XCTAssertEqual(snap.progress, 0.0, accuracy: 0.0001)
        XCTAssertFalse(snap.isReady)
    }

    func testClampSecondsBoundsBetween1And600() {
        XCTAssertEqual(CountdownModel.clampSeconds(0), 1)
        XCTAssertEqual(CountdownModel.clampSeconds(-5), 1)
        XCTAssertEqual(CountdownModel.clampSeconds(10), 10)
        XCTAssertEqual(CountdownModel.clampSeconds(180), 180)
        XCTAssertEqual(CountdownModel.clampSeconds(600), 600)
        XCTAssertEqual(CountdownModel.clampSeconds(999), 600)
    }

    func testSupportsExtendedHoldsUpTo600SecondsWithoutEarlyUnlock() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)

        let atStart = CountdownModel.snapshot(startedAt: start, now: start, durationSeconds: 600)
        XCTAssertEqual(atStart.remainingSeconds, 600)
        XCTAssertFalse(atStart.isReady)

        let at300s = CountdownModel.snapshot(
            startedAt: start,
            now: start.addingTimeInterval(300),
            durationSeconds: 600
        )
        XCTAssertEqual(at300s.remainingSeconds, 300)
        XCTAssertFalse(at300s.isReady)

        let at600s = CountdownModel.snapshot(
            startedAt: start,
            now: start.addingTimeInterval(600),
            durationSeconds: 600
        )
        XCTAssertEqual(at600s.remainingSeconds, 0)
        XCTAssertEqual(at600s.progress, 1.0, accuracy: 0.0001)
        XCTAssertTrue(at600s.isReady)
    }
}
