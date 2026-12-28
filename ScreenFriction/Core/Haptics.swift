import CoreHaptics
import Foundation
import UIKit

@MainActor
public protocol HapticsFeedback: Sendable {
    func playReadyTick()
    func playCancelImpact()
    func playEnterSuccess()
    func playBreathingCue(for phase: BreathingPhase)
    func startBreathingSession(durationSeconds: Int)
    func stopBreathingSession()
}

public extension HapticsFeedback {
    @MainActor
    func playBreathingCue(for phase: BreathingPhase) {}

    @MainActor
    func startBreathingSession(durationSeconds: Int) {}

    @MainActor
    func stopBreathingSession() {}
}

/// Continuous CoreHaptics breathing engine with strong UIImpactFeedbackGenerator fallback.
/// Produces a smooth, clearly perceptible tactile breath wave (rising during 4 s inhale,
/// pulsing softly during 2 s hold, releasing smoothly during 4 s exhale) without paid entitlements.
@MainActor
public final class SystemHaptics: HapticsFeedback {
    private var engine: CHHapticEngine?
    private var activePlayer: (any CHHapticPatternPlayer)?
    private var loopTask: Task<Void, Never>?
    private var isCoreHapticsActive = false

    private var inhaleFallback: UIImpactFeedbackGenerator?
    private var holdFallback: UIImpactFeedbackGenerator?
    private var exhaleFallback: UIImpactFeedbackGenerator?

    public nonisolated init() {}

    private func generator(for phase: BreathingPhase) -> UIImpactFeedbackGenerator {
        switch phase {
        case .inhale:
            let g = inhaleFallback ?? UIImpactFeedbackGenerator(style: .medium)
            inhaleFallback = g
            return g
        case .hold:
            let g = holdFallback ?? UIImpactFeedbackGenerator(style: .rigid)
            holdFallback = g
            return g
        case .exhale:
            let g = exhaleFallback ?? UIImpactFeedbackGenerator(style: .soft)
            exhaleFallback = g
            return g
        }
    }

    public func playReadyTick() {
        stopBreathingSession()
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(.success)
    }

    public func playCancelImpact() {
        stopBreathingSession()
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.prepare()
        generator.impactOccurred()
    }

    public func playEnterSuccess() {
        stopBreathingSession()
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(.success)
    }

    public func playBreathingCue(for phase: BreathingPhase) {
        // When CoreHaptics continuous breath wave is actively driving the Taptic Engine,
        // skip discrete fallback taps so the wave stays seamless.
        guard !isCoreHapticsActive else { return }
        let gen = generator(for: phase)
        gen.prepare()
        switch phase {
        case .inhale:
            gen.impactOccurred(intensity: 0.85)
        case .hold:
            gen.impactOccurred(intensity: 0.65)
        case .exhale:
            gen.impactOccurred(intensity: 0.80)
        }
    }

    public func startBreathingSession(durationSeconds: Int) {
        stopBreathingSession()

        let clampedDuration = Double(CountdownModel.clampSeconds(durationSeconds))
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else {
            generator(for: .inhale).prepare()
            generator(for: .hold).prepare()
            generator(for: .exhale).prepare()
            return
        }

        do {
            let hapticEngine = try CHHapticEngine()
            hapticEngine.playsHapticsOnly = true
            hapticEngine.isAutoShutdownEnabled = true
            hapticEngine.resetHandler = { [weak self] in
                Task { @MainActor [weak self] in
                    self?.isCoreHapticsActive = false
                }
            }
            hapticEngine.stoppedHandler = { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.isCoreHapticsActive = false
                }
            }
            try hapticEngine.start()
            self.engine = hapticEngine
            self.isCoreHapticsActive = true

            // Schedule consecutive 10 s breathing cycles up to `clampedDuration`.
            loopTask = Task { @MainActor [weak self] in
                guard let self else { return }
                var remaining = clampedDuration
                while !Task.isCancelled, remaining > 0.15 {
                    let segmentDuration = min(BreathingModel.cycleSeconds, remaining)
                    self.playCyclePattern(duration: segmentDuration)
                    let sleepNs = UInt64(segmentDuration * 1_000_000_000)
                    try? await Task.sleep(nanoseconds: sleepNs)
                    remaining -= segmentDuration
                }
                self.stopBreathingSession()
            }
        } catch {
            isCoreHapticsActive = false
            generator(for: .inhale).prepare()
        }
    }

    public func stopBreathingSession() {
        loopTask?.cancel()
        loopTask = nil
        isCoreHapticsActive = false
        try? activePlayer?.stop(atTime: CHHapticTimeImmediate)
        activePlayer = nil
        engine?.stop(completionHandler: nil)
        engine = nil
    }

    private func playCyclePattern(duration: Double) {
        guard let engine, isCoreHapticsActive else { return }
        let safeDuration = max(0.25, min(BreathingModel.cycleSeconds, duration))

        do {
            var events: [CHHapticEvent] = []
            var curves: [CHHapticParameterCurve] = []

            // 1. Continuous breath body spanning this cycle (clamped to remaining pause duration)
            let continuous = CHHapticEvent(
                eventType: .hapticContinuous,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 1.0),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 1.0),
                ],
                relativeTime: 0,
                duration: safeDuration
            )
            events.append(continuous)

            // Intensity curve: 0s(0.22) -> 2s(0.58) -> 4s(0.88) -> 5s(0.48) -> 6s(0.76) -> 8s(0.42) -> 10s(0.12)
            let rawIntensityPoints: [(Double, Float)] = [
                (0.0, 0.22),
                (1.2, 0.44),
                (2.6, 0.72),
                (4.0, 0.88),
                (4.35, 0.44),
                (5.0, 0.56),
                (5.75, 0.44),
                (6.0, 0.78),
                (7.6, 0.50),
                (9.0, 0.24),
                (10.0, 0.10),
            ]
            let intensityControlPoints = Self.clippedControlPoints(rawIntensityPoints, maxTime: safeDuration)
            curves.append(
                CHHapticParameterCurve(
                    parameterID: .hapticIntensityControl,
                    controlPoints: intensityControlPoints,
                    relativeTime: 0
                )
            )

            // Sharpness curve: rises gently into peak inhale, softens deeply on exhale
            let rawSharpnessPoints: [(Double, Float)] = [
                (0.0, 0.18),
                (4.0, 0.55),
                (5.0, 0.35),
                (6.0, 0.46),
                (10.0, 0.12),
            ]
            let sharpnessControlPoints = Self.clippedControlPoints(rawSharpnessPoints, maxTime: safeDuration)
            curves.append(
                CHHapticParameterCurve(
                    parameterID: .hapticSharpnessControl,
                    controlPoints: sharpnessControlPoints,
                    relativeTime: 0
                )
            )

            // Crisp gentle tactile marker right at inhale start, peak hold (4 s), and exhale release (6 s)
            let markers: [(Double, Float, Float)] = [
                (0.02, 0.62, 0.35),
                (4.0, 0.74, 0.52),
                (6.0, 0.68, 0.28),
            ]
            for (time, intensity, sharpness) in markers where time < safeDuration - 0.08 {
                events.append(
                    CHHapticEvent(
                        eventType: .hapticTransient,
                        parameters: [
                            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
                        ],
                        relativeTime: time
                    )
                )
            }

            let pattern = try CHHapticPattern(events: events, parameterCurves: curves)
            try? activePlayer?.stop(atTime: CHHapticTimeImmediate)
            let player = try engine.makePlayer(with: pattern)
            activePlayer = player
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            isCoreHapticsActive = false
        }
    }

    private static func clippedControlPoints(
        _ points: [(Double, Float)],
        maxTime: Double
    ) -> [CHHapticParameterCurve.ControlPoint] {
        var result: [CHHapticParameterCurve.ControlPoint] = []
        for (time, value) in points where time <= maxTime {
            result.append(CHHapticParameterCurve.ControlPoint(relativeTime: time, value: value))
        }
        if result.isEmpty {
            result.append(CHHapticParameterCurve.ControlPoint(relativeTime: 0, value: 0.35))
        }
        if let last = result.last, last.relativeTime < maxTime {
            result.append(CHHapticParameterCurve.ControlPoint(relativeTime: maxTime, value: last.value))
        }
        return result
    }
}
