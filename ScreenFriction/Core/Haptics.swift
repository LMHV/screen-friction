import UIKit

@MainActor
public protocol HapticsFeedback: Sendable {
    func playReadyTick()
    func playCancelImpact()
    func playEnterSuccess()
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
}
