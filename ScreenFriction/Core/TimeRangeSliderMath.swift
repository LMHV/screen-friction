import Foundation

public enum TimeRangeSliderMath: Sendable {
    public static let totalMinutesInDay = 1440
    public static let maxSliderMinute = 1425

    public static func snapMinute(_ minute: Int, stepMinutes: Int = 15) -> Int {
        let step = max(1, stepMinutes)
        let maxMinute = min(1439, totalMinutesInDay - step)
        let clamped = min(maxMinute, max(0, minute))
        let rounded = Int((Double(clamped) / Double(step)).rounded()) * step
        return min(maxMinute, max(0, rounded))
    }

    public static func minute(forFraction fraction: Double, stepMinutes: Int = 15) -> Int {
        let clampedFraction = min(1.0, max(0.0, fraction))
        let step = max(1, stepMinutes)
        let maxMinute = min(1439, totalMinutesInDay - step)
        let raw = clampedFraction * Double(totalMinutesInDay)
        let rounded = Int((raw / Double(step)).rounded()) * step
        return min(maxMinute, max(0, rounded))
    }

    public static func fraction(forMinute minute: Int) -> Double {
        let clamped = min(1439, max(0, minute))
        return Double(clamped) / Double(totalMinutesInDay)
    }

    /// Prevents dragging one handle directly onto the other (which would accidentally trigger 24h mode).
    public static func resolvedDraggedMinute(
        candidate: Int,
        otherMinute: Int,
        stepMinutes: Int = 15,
        preferHigher: Bool
    ) -> Int {
        let step = max(1, stepMinutes)
        let maxMinute = min(1439, totalMinutesInDay - step)
        let clampedCandidate = min(maxMinute, max(0, candidate))
        let clampedOther = min(maxMinute, max(0, otherMinute))

        guard clampedCandidate == clampedOther else {
            return clampedCandidate
        }

        if preferHigher {
            if clampedOther + step <= maxMinute {
                return clampedOther + step
            }
            return max(0, clampedOther - step)
        } else {
            if clampedOther - step >= 0 {
                return clampedOther - step
            }
            return min(maxMinute, clampedOther + step)
        }
    }

    /// Returns active normalized segments within `0.0...1.0`.
    /// Overnight (`start > end`) returns two segments; `start == end` returns `[0.0...1.0]`.
    public static func segments(startMinute: Int, endMinute: Int) -> [ClosedRange<Double>] {
        let start = min(1439, max(0, startMinute))
        let end = min(1439, max(0, endMinute))
        if start == end {
            return [0.0...1.0]
        }
        let sFrac = fraction(forMinute: start)
        let eFrac = fraction(forMinute: end)
        if start < end {
            return [sFrac...eFrac]
        }
        return [sFrac...1.0, 0.0...eFrac]
    }
}
