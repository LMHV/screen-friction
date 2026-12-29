import XCTest
@testable import ScreenFriction

final class HapticsCurveTests: XCTestCase {
    @MainActor
    func testFullCycleCurveSlicingPreservesAllControlPointsInStrictOrder() {
        let intensity = SystemHaptics.slicedControlPoints(
            SystemHaptics.canonicalIntensityCurve,
            startOffset: 0,
            duration: BreathingModel.cycleSeconds
        )
        XCTAssertEqual(intensity.count, SystemHaptics.canonicalIntensityCurve.count)
        XCTAssertEqual(intensity.first?.time ?? -1, 0, accuracy: 0.0001)
        XCTAssertEqual(intensity.last?.time ?? -1, 10.0, accuracy: 0.0001)
        assertStrictlyAscending(intensity)
        for point in intensity {
            XCTAssertGreaterThanOrEqual(point.value, 0.0)
            XCTAssertLessThanOrEqual(point.value, 1.0)
        }

        let sharpness = SystemHaptics.slicedControlPoints(
            SystemHaptics.canonicalSharpnessDeltaCurve,
            startOffset: 0,
            duration: BreathingModel.cycleSeconds
        )
        XCTAssertEqual(sharpness.count, SystemHaptics.canonicalSharpnessDeltaCurve.count)
        assertStrictlyAscending(sharpness)
        for point in sharpness {
            XCTAssertGreaterThanOrEqual(point.value, -1.0)
            XCTAssertLessThanOrEqual(point.value, 1.0)
            let effective = SystemHaptics.baseContinuousSharpness + point.value
            XCTAssertGreaterThanOrEqual(effective, 0.0)
            XCTAssertLessThanOrEqual(effective, 1.0)
        }

        // Negative and beyond-cycle offsets clamp safely with >= 2 strictly ascending points
        let negative = SystemHaptics.slicedControlPoints(
            SystemHaptics.canonicalIntensityCurve,
            startOffset: -2.0,
            duration: 2.0
        )
        XCTAssertGreaterThanOrEqual(negative.count, 2)
        assertStrictlyAscending(negative)

        let pastEnd = SystemHaptics.slicedControlPoints(
            SystemHaptics.canonicalIntensityCurve,
            startOffset: 15.0,
            duration: 1.5
        )
        XCTAssertEqual(pastEnd.count, 2)
        XCTAssertEqual(pastEnd[0].value, SystemHaptics.canonicalIntensityCurve.last!.value, accuracy: 0.001)
        XCTAssertEqual(pastEnd[1].value, SystemHaptics.canonicalIntensityCurve.last!.value, accuracy: 0.001)
        assertStrictlyAscending(pastEnd)
    }

    @MainActor
    func testPartialAndOffsetCurveSlicingLinearlyInterpolatesBothBoundaries() {
        // Slice [2.0, 5.0] across points (1.2, 0.58) -> (2.6, 0.82) -> (4.0, 0.98) -> (4.35, 0.55) -> (5.0, 0.68)
        let sliced = SystemHaptics.slicedControlPoints(
            SystemHaptics.canonicalIntensityCurve,
            startOffset: 2.0,
            duration: 3.0
        )
        XCTAssertGreaterThanOrEqual(sliced.count, 2)
        XCTAssertEqual(sliced.first?.time ?? -1, 0.0, accuracy: 0.0001)
        XCTAssertEqual(sliced.last?.time ?? -1, 3.0, accuracy: 0.0001)
        assertStrictlyAscending(sliced)

        let expectedStart = Float(0.58 + (0.82 - 0.58) * ((2.0 - 1.2) / (2.6 - 1.2)))
        XCTAssertEqual(sliced.first?.value ?? 0, expectedStart, accuracy: 0.001)
        XCTAssertEqual(sliced.last?.value ?? 0, 0.68, accuracy: 0.001)

        // Short 0.4 s tail slice near end of cycle still has >= 2 strictly ascending points
        let tail = SystemHaptics.slicedControlPoints(
            SystemHaptics.canonicalIntensityCurve,
            startOffset: 9.6,
            duration: 0.4
        )
        XCTAssertGreaterThanOrEqual(tail.count, 2)
        XCTAssertEqual(tail.first?.time ?? -1, 0.0, accuracy: 0.0001)
        XCTAssertEqual(tail.last?.time ?? -1, 0.4, accuracy: 0.0001)
        assertStrictlyAscending(tail)
    }

    @MainActor
    func testSlicedMarkersShiftByStartOffsetAndExcludeOutOfWindowMarkers() {
        // Full 10s cycle keeps all 3 markers
        let full = SystemHaptics.slicedMarkers(
            SystemHaptics.canonicalPhaseMarkers,
            startOffset: 0,
            duration: 10.0
        )
        XCTAssertEqual(full.count, 3)

        // Starting at 0.35s (e.g. Shortcuts foreground launch delay) drops t=0.02s, shifts 4.0s -> 3.65s and 6.0s -> 5.65s
        let delayed = SystemHaptics.slicedMarkers(
            SystemHaptics.canonicalPhaseMarkers,
            startOffset: 0.35,
            duration: 9.65
        )
        XCTAssertEqual(delayed.count, 2)
        XCTAssertEqual(delayed[0].time, 3.65, accuracy: 0.001)
        XCTAssertEqual(delayed[1].time, 5.65, accuracy: 0.001)

        // Short 3.5s hold starting at 0s keeps only initial marker (0.02s)
        let shortHold = SystemHaptics.slicedMarkers(
            SystemHaptics.canonicalPhaseMarkers,
            startOffset: 0,
            duration: 3.5
        )
        XCTAssertEqual(shortHold.count, 1)
        XCTAssertEqual(shortHold[0].time, 0.02, accuracy: 0.001)
    }

    @MainActor
    func testIntensityAndSharpnessScalingIsMonotonicBoundedAndMatchesBaselineAt75Percent() {
        // 0% silences intensity and markers completely
        XCTAssertEqual(SystemHaptics.scaledIntensity(0.8, percent: 0), 0.0)
        XCTAssertTrue(SystemHaptics.scaledMarkers(for: 0).isEmpty)
        for point in SystemHaptics.scaledIntensityCurve(for: 0) {
            XCTAssertEqual(point.value, 0.0)
        }

        // 75% matches canonical v2.6 baseline (curves + markers)
        let baseCurve = SystemHaptics.scaledIntensityCurve(for: 75)
        for (scaled, canonical) in zip(baseCurve, SystemHaptics.canonicalIntensityCurve) {
            XCTAssertEqual(scaled.value, canonical.value, accuracy: 0.0001)
        }
        let baseSharpness = SystemHaptics.scaledSharpnessDeltaCurve(for: 75)
        for (scaled, canonical) in zip(baseSharpness, SystemHaptics.canonicalSharpnessDeltaCurve) {
            XCTAssertEqual(scaled.value, canonical.value, accuracy: 0.0001)
        }
        XCTAssertEqual(SystemHaptics.scaledMarkers(for: 75), SystemHaptics.canonicalPhaseMarkers)

        // 100% markers stay within legal [0, 1] bounds and out-of-range percents clamp cleanly
        let maxMarkers = SystemHaptics.scaledMarkers(for: 100)
        XCTAssertEqual(maxMarkers.count, SystemHaptics.canonicalPhaseMarkers.count)
        for marker in maxMarkers {
            XCTAssertGreaterThanOrEqual(marker.intensity, 0.0)
            XCTAssertLessThanOrEqual(marker.intensity, 1.0)
            XCTAssertGreaterThanOrEqual(marker.sharpness, 0.05)
            XCTAssertLessThanOrEqual(marker.sharpness, 0.95)
        }
        XCTAssertEqual(SystemHaptics.scaledIntensity(0.60, percent: -10), 0.0)
        XCTAssertEqual(
            SystemHaptics.scaledIntensity(0.60, percent: 150),
            SystemHaptics.scaledIntensity(0.60, percent: 100),
            accuracy: 0.0001
        )
        XCTAssertEqual(SystemHaptics.scaledEffectiveSharpness(0.80, percent: 100), 0.95, accuracy: 0.0001)
        XCTAssertEqual(SystemHaptics.scaledEffectiveSharpness(0.18, percent: 5), 0.05, accuracy: 0.0001)

        // 100% is strictly stronger than 75% (below saturation) and stays within [0, 1]
        XCTAssertGreaterThan(
            SystemHaptics.scaledIntensity(0.58, percent: 100),
            SystemHaptics.scaledIntensity(0.58, percent: 75)
        )
        XCTAssertGreaterThan(
            SystemHaptics.scaledEffectiveSharpness(0.50, percent: 100),
            SystemHaptics.scaledEffectiveSharpness(0.50, percent: 75)
        )

        // Monotonicity and CoreHaptics legal bounds across every 5% stop from 0% to 100%
        var prevIntensity: Float = -1
        var prevSharpness: Float = -1
        for percent in stride(from: 0, through: 100, by: 5) {
            let intensity = SystemHaptics.scaledIntensity(0.60, percent: percent)
            XCTAssertGreaterThanOrEqual(intensity, prevIntensity)
            XCTAssertGreaterThanOrEqual(intensity, 0.0)
            XCTAssertLessThanOrEqual(intensity, 1.0)
            prevIntensity = intensity

            let sharpness = SystemHaptics.scaledEffectiveSharpness(0.50, percent: percent)
            XCTAssertGreaterThanOrEqual(sharpness, prevSharpness)
            XCTAssertGreaterThanOrEqual(sharpness, 0.0)
            XCTAssertLessThanOrEqual(sharpness, 1.0)
            prevSharpness = sharpness

            for delta in SystemHaptics.scaledSharpnessDeltaCurve(for: percent) {
                XCTAssertGreaterThanOrEqual(delta.value, -1.0)
                XCTAssertLessThanOrEqual(delta.value, 1.0)
                let effective = SystemHaptics.baseContinuousSharpness + delta.value
                XCTAssertGreaterThanOrEqual(effective, 0.0)
                XCTAssertLessThanOrEqual(effective, 1.0)
            }
        }
    }

    private func assertStrictlyAscending(_ points: [HapticCurvePoint]) {
        for idx in 1..<points.count {
            XCTAssertLessThan(points[idx - 1].time, points[idx].time)
        }
    }
}
