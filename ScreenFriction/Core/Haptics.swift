import UIKit

@MainActor
public protocol HapticsFeedback: Sendable {
    func playReadyTick()
    func playCancelImpact()
    func playEnterSuccess()
    func playBreathingCue(for phase: BreathingPhase)
}

public extension HapticsFeedback {
    @MainActor
    func playBreathingCue(for phase: BreathingPhase) {}
}

public struct SystemHaptics: HapticsFeedback {
    public nonisolated init() {}

    @MainActor
    public func playReadyTick() {
        let generator = UIImpactFeedbackGenerator(style: .soft)
        generator.prepare()
        generator.impactOccurred()
    }

    @MainActor
    public func playCancelImpact() {
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.prepare()
        generator.impactOccurred()
    }

    @MainActor
    public func playEnterSuccess() {
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(.success)
    }

    @MainActor
    public func playBreathingCue(for phase: BreathingPhase) {
        switch phase {
        case .inhale:
            let generator = UIImpactFeedbackGenerator(style: .soft)
            generator.prepare()
            generator.impactOccurred(intensity: 0.55)
        case .hold:
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.prepare()
            generator.impactOccurred(intensity: 0.35)
        case .exhale:
            let generator = UIImpactFeedbackGenerator(style: .soft)
            generator.prepare()
            generator.impactOccurred(intensity: 0.72)
        }
    }
}
