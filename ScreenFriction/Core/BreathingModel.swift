import Foundation

public enum BreathingPhase: String, Equatable, Sendable {
    case inhale
    case hold
    case exhale

    public var label: String {
        switch self {
        case .inhale: return "Inhalá"
        case .hold: return "Sostené"
        case .exhale: return "Exhalá"
        }
    }

    public var accessibilityCue: String {
        switch self {
        case .inhale: return "Inhalá lento"
        case .hold: return "Sostené el aire"
        case .exhale: return "Exhalá despacio"
        }
    }
}

public struct BreathingSnapshot: Equatable, Sendable {
    public let phase: BreathingPhase
    public let cycleIndex: Int
    public let phaseIndex: Int
    public let phaseProgress: Double
    public let expansion: Double
    public let isComplete: Bool

    public init(
        phase: BreathingPhase,
        cycleIndex: Int,
        phaseIndex: Int,
        phaseProgress: Double,
        expansion: Double,
        isComplete: Bool
    ) {
        self.phase = phase
        self.cycleIndex = cycleIndex
        self.phaseIndex = phaseIndex
        self.phaseProgress = phaseProgress
        self.expansion = expansion
        self.isComplete = isComplete
    }
}

public enum BreathingModel: Sendable {
    /// 4 s inhale -> 2 s hold -> 4 s exhale = 10 s calm cycle (aligns cleanly with the 10 s default pause).
    public static let inhaleSeconds: Double = 4.0
    public static let holdSeconds: Double = 2.0
    public static let exhaleSeconds: Double = 4.0
    public static let cycleSeconds: Double = inhaleSeconds + holdSeconds + exhaleSeconds

    public static func snapshot(
        startedAt: Date,
        now: Date,
        durationSeconds: Int
    ) -> BreathingSnapshot {
        let clampedDuration = Double(CountdownModel.clampSeconds(durationSeconds))
        let elapsed = max(0.0, now.timeIntervalSince(startedAt))

        if elapsed >= clampedDuration {
            let finalCycles = Int(floor(clampedDuration / cycleSeconds))
            return BreathingSnapshot(
                phase: .exhale,
                cycleIndex: finalCycles,
                phaseIndex: finalCycles * 3 + 2,
                phaseProgress: 1.0,
                expansion: 0.35,
                isComplete: true
            )
        }

        let cycleIndex = Int(floor(elapsed / cycleSeconds))
        let cycleOffset = elapsed.truncatingRemainder(dividingBy: cycleSeconds)

        if cycleOffset < inhaleSeconds {
            let progress = min(1.0, max(0.0, cycleOffset / inhaleSeconds))
            let expansion = 0.5 - 0.5 * cos(Double.pi * progress)
            return BreathingSnapshot(
                phase: .inhale,
                cycleIndex: cycleIndex,
                phaseIndex: cycleIndex * 3,
                phaseProgress: progress,
                expansion: expansion,
                isComplete: false
            )
        }

        let holdEnd = inhaleSeconds + holdSeconds
        if cycleOffset < holdEnd {
            let progress = min(1.0, max(0.0, (cycleOffset - inhaleSeconds) / holdSeconds))
            return BreathingSnapshot(
                phase: .hold,
                cycleIndex: cycleIndex,
                phaseIndex: cycleIndex * 3 + 1,
                phaseProgress: progress,
                expansion: 1.0,
                isComplete: false
            )
        }

        let progress = min(1.0, max(0.0, (cycleOffset - holdEnd) / exhaleSeconds))
        let expansion = 0.5 + 0.5 * cos(Double.pi * progress)
        return BreathingSnapshot(
            phase: .exhale,
            cycleIndex: cycleIndex,
            phaseIndex: cycleIndex * 3 + 2,
            phaseProgress: progress,
            expansion: expansion,
            isComplete: false
        )
    }
}
