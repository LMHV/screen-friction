import XCTest
@testable import ScreenFriction

final class TimeRangeSliderMathTests: XCTestCase {
    func testMinuteForFractionSnapsClampsAndNeverWrapsToZeroAtEnd() {
        XCTAssertEqual(TimeRangeSliderMath.minute(forFraction: -0.5, stepMinutes: 15), 0)
        XCTAssertEqual(TimeRangeSliderMath.minute(forFraction: 0.0, stepMinutes: 15), 0)
        XCTAssertEqual(TimeRangeSliderMath.minute(forFraction: 0.5, stepMinutes: 15), 720)
        XCTAssertEqual(TimeRangeSliderMath.minute(forFraction: 0.75, stepMinutes: 15), 1080)
        XCTAssertEqual(TimeRangeSliderMath.minute(forFraction: 1.0, stepMinutes: 15), 1425)
        XCTAssertEqual(TimeRangeSliderMath.minute(forFraction: 1.5, stepMinutes: 15), 1425)

        // All 96 quarter-hour stops round-trip cleanly with 0 mismatches
        for minute in stride(from: 0, through: 1425, by: 15) {
            let frac = TimeRangeSliderMath.fraction(forMinute: minute)
            XCTAssertEqual(TimeRangeSliderMath.minute(forFraction: frac, stepMinutes: 15), minute)
        }
    }

    func testResolvedDraggedMinuteSkipsCollisionToAvoidAccidentalAllDay() {
        // Colliding in middle skips in preferred drag direction
        XCTAssertEqual(
            TimeRangeSliderMath.resolvedDraggedMinute(candidate: 600, otherMinute: 600, stepMinutes: 15, preferHigher: true),
            615
        )
        XCTAssertEqual(
            TimeRangeSliderMath.resolvedDraggedMinute(candidate: 600, otherMinute: 600, stepMinutes: 15, preferHigher: false),
            585
        )
        // Colliding at lower boundary 0 skips up to 15 even if preferHigher is false
        XCTAssertEqual(
            TimeRangeSliderMath.resolvedDraggedMinute(candidate: 0, otherMinute: 0, stepMinutes: 15, preferHigher: false),
            15
        )
        // Colliding at upper boundary 1425 skips down to 1410 even if preferHigher is true
        XCTAssertEqual(
            TimeRangeSliderMath.resolvedDraggedMinute(candidate: 1425, otherMinute: 1425, stepMinutes: 15, preferHigher: true),
            1410
        )
        // Non-colliding passes through
        XCTAssertEqual(
            TimeRangeSliderMath.resolvedDraggedMinute(candidate: 540, otherMinute: 1080, stepMinutes: 15, preferHigher: true),
            540
        )
    }

    func testSegmentsHandleNormalOvernightAndAllDayRanges() {
        // Normal: 09:00 -> 18:00
        let normal = TimeRangeSliderMath.segments(startMinute: 9 * 60, endMinute: 18 * 60)
        XCTAssertEqual(normal.count, 1)
        XCTAssertEqual(normal[0].lowerBound, 9.0 / 24.0, accuracy: 0.0001)
        XCTAssertEqual(normal[0].upperBound, 18.0 / 24.0, accuracy: 0.0001)

        // Overnight: 22:00 -> 07:00
        let overnight = TimeRangeSliderMath.segments(startMinute: 22 * 60, endMinute: 7 * 60)
        XCTAssertEqual(overnight.count, 2)
        XCTAssertEqual(overnight[0].lowerBound, 22.0 / 24.0, accuracy: 0.0001)
        XCTAssertEqual(overnight[0].upperBound, 1.0, accuracy: 0.0001)
        XCTAssertEqual(overnight[1].lowerBound, 0.0, accuracy: 0.0001)
        XCTAssertEqual(overnight[1].upperBound, 7.0 / 24.0, accuracy: 0.0001)

        // 24h all-day: start == end
        let allDay = TimeRangeSliderMath.segments(startMinute: 0, endMinute: 0)
        XCTAssertEqual(allDay.count, 1)
        XCTAssertEqual(allDay[0].lowerBound, 0.0, accuracy: 0.0001)
        XCTAssertEqual(allDay[0].upperBound, 1.0, accuracy: 0.0001)
    }

    func testDurationSecondsAndCountdownDisplayFormatting() {
        XCTAssertEqual(ThresholdFormatting.durationSeconds(0), "0 s")
        XCTAssertEqual(ThresholdFormatting.durationSeconds(45), "45 s")
        XCTAssertEqual(ThresholdFormatting.durationSeconds(60), "1 min")
        XCTAssertEqual(ThresholdFormatting.durationSeconds(90), "1 min 30 s")
        XCTAssertEqual(ThresholdFormatting.durationSeconds(300), "5 min")
        XCTAssertEqual(ThresholdFormatting.durationSeconds(600), "10 min")

        XCTAssertEqual(ThresholdFormatting.countdownDisplay(seconds: 0), "00")
        XCTAssertEqual(ThresholdFormatting.countdownDisplay(seconds: 9), "09")
        XCTAssertEqual(ThresholdFormatting.countdownDisplay(seconds: 59), "59")
        XCTAssertEqual(ThresholdFormatting.countdownDisplay(seconds: 60), "01:00")
        XCTAssertEqual(ThresholdFormatting.countdownDisplay(seconds: 95), "01:35")
        XCTAssertEqual(ThresholdFormatting.countdownDisplay(seconds: 600), "10:00")
    }
}
