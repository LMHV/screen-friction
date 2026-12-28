import Foundation

public struct CountdownSnapshot: Equatable, Sendable {
    public let remainingSeconds: Int
    public let progress: Double
    public let isReady: Bool

    public init(remainingSeconds: Int, progress: Double, isReady: Bool) {
        self.remainingSeconds = remainingSeconds
        self.progress = progress
        self.isReady = isReady
    }
}

public enum CountdownModel: Sendable {
    public static let defaultHoldSeconds = 10
    public static let minHoldSeconds = 1
    public static let maxHoldSeconds = 180

    public static func clampSeconds(_ value: Int) -> Int {
        min(maxHoldSeconds, max(minHoldSeconds, value))
    }

    public static func snapshot(
        startedAt: Date,
        now: Date,
        durationSeconds: Int
    ) -> CountdownSnapshot {
        let clampedDuration = clampSeconds(durationSeconds)
        let duration = Double(clampedDuration)
        let elapsed = max(0.0, now.timeIntervalSince(startedAt))
        let remaining = max(0.0, duration - elapsed)
        let remainingSeconds = remaining <= 0.0 ? 0 : Int(ceil(remaining))
        let progress = min(1.0, max(0.0, elapsed / duration))
        let isReady = remaining <= 0.0

        return CountdownSnapshot(
            remainingSeconds: remainingSeconds,
            progress: progress,
            isReady: isReady
        )
    }
}
