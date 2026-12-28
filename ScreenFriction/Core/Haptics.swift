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
    private var continuousPlayer: (any CHHapticPatternPlayer)?
    private var markerPlayer: (any CHHapticPatternPlayer)?
    private var loopTask: Task<Void, Never>?
    private var isCoreHapticsActive = false
    private var sessionToken: UInt64 = 0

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

        sessionToken &+= 1
        let token = sessionToken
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
            hapticEngine.resetHandler = Self.makeResetHandler(owner: self, token: token)
            hapticEngine.stoppedHandler = Self.makeStoppedHandler(owner: self, token: token)
            try hapticEngine.start()
            self.engine = hapticEngine
            self.isCoreHapticsActive = true

            // Anchor cycle timing to a monotonic ContinuousClock instant to prevent drift across long holds.
            let monotonicClock = ContinuousClock()
            let sessionStart = monotonicClock.now

            loopTask = Task { @MainActor [weak self] in
                guard let self else { return }
                var scheduledElapsed = 0.0
                while !Task.isCancelled,
                      self.sessionToken == token,
                      self.isCoreHapticsActive,
                      clampedDuration - scheduledElapsed > 0.15
                {
                    let segmentDuration = min(BreathingModel.cycleSeconds, clampedDuration - scheduledElapsed)
                    self.playCyclePattern(duration: segmentDuration)
                    scheduledElapsed += segmentDuration
                    let nextDeadline = sessionStart.advanced(by: .seconds(scheduledElapsed))
                    do {
                        try await monotonicClock.sleep(until: nextDeadline, tolerance: .milliseconds(20))
                    } catch {
                        return
                    }
                }
                guard !Task.isCancelled, self.sessionToken == token else { return }
                self.stopBreathingSession()
            }
        } catch {
            isCoreHapticsActive = false
            generator(for: .inhale).prepare()
        }
    }

    public func stopBreathingSession() {
        sessionToken &+= 1
        loopTask?.cancel()
        loopTask = nil
        isCoreHapticsActive = false
        try? continuousPlayer?.stop(atTime: CHHapticTimeImmediate)
        continuousPlayer = nil
        try? markerPlayer?.stop(atTime: CHHapticTimeImmediate)
        markerPlayer = nil
        engine?.stop(completionHandler: nil)
        engine = nil
    }

    /// Nonisolated factories prevent Swift 6 from inferring `@MainActor` isolation on Objective-C
    /// CoreHaptics callbacks that CoreHaptics invokes from an internal background queue.
    private nonisolated static func makeResetHandler(
        owner: SystemHaptics,
        token: UInt64
    ) -> CHHapticEngine.ResetHandler {
        { [weak owner] in
            Task { @MainActor [weak owner] in
                guard let owner, owner.sessionToken == token else { return }
                owner.isCoreHapticsActive = false
            }
        }
    }

    private nonisolated static func makeStoppedHandler(
        owner: SystemHaptics,
        token: UInt64
    ) -> CHHapticEngine.StoppedHandler {
        { [weak owner] _ in
            Task { @MainActor [weak owner] in
                guard let owner, owner.sessionToken == token else { return }
                owner.isCoreHapticsActive = false
            }
        }
    }

    private func playCyclePattern(duration: Double) {
        guard let engine, isCoreHapticsActive else { return }
        let safeDuration = max(0.25, min(BreathingModel.cycleSeconds, duration))

        do {
            // 1. Continuous breath body:
            //    - `.hapticIntensityControl` is MULTIPLICATIVE (`1.0 * curve`).
            //    - `.hapticSharpnessControl` is ADDITIVE (`0.0 + curve`), so base sharpness MUST be `0.0`.
            let continuousEvent = CHHapticEvent(
                eventType: .hapticContinuous,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 1.0),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.0),
                ],
                relativeTime: 0,
                duration: safeDuration
            )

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
            let rawSharpnessPoints: [(Double, Float)] = [
                (0.0, 0.18),
                (4.0, 0.55),
                (5.0, 0.35),
                (6.0, 0.46),
                (10.0, 0.12),
            ]

            let continuousCurves = [
                CHHapticParameterCurve(
                    parameterID: .hapticIntensityControl,
                    controlPoints: Self.clippedControlPoints(rawIntensityPoints, maxTime: safeDuration),
                    relativeTime: 0
                ),
                CHHapticParameterCurve(
                    parameterID: .hapticSharpnessControl,
                    controlPoints: Self.clippedControlPoints(rawSharpnessPoints, maxTime: safeDuration),
                    relativeTime: 0
                ),
            ]

            let bodyPattern = try CHHapticPattern(events: [continuousEvent], parameterCurves: continuousCurves)
            try? continuousPlayer?.stop(atTime: CHHapticTimeImmediate)
            let bodyPlayer = try engine.makePlayer(with: bodyPattern)
            continuousPlayer = bodyPlayer
            try bodyPlayer.start(atTime: CHHapticTimeImmediate)

            // 2. Separate transient phase markers so the continuous parameter curves never attenuate or sharpen them.
            let markers: [(Double, Float, Float)] = [
                (0.02, 0.62, 0.35),
                (4.0, 0.74, 0.52),
                (6.0, 0.68, 0.28),
            ]
            let markerEvents = markers
                .filter { $0.0 < safeDuration - 0.08 }
                .map { time, intensity, sharpness in
                    CHHapticEvent(
                        eventType: .hapticTransient,
                        parameters: [
                            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
                        ],
                        relativeTime: time
                    )
                }

            try? markerPlayer?.stop(atTime: CHHapticTimeImmediate)
            markerPlayer = nil
            if !markerEvents.isEmpty {
                let markersPattern = try CHHapticPattern(events: markerEvents, parameterCurves: [])
                let mPlayer = try engine.makePlayer(with: markersPattern)
                markerPlayer = mPlayer
                try mPlayer.start(atTime: CHHapticTimeImmediate)
            }
        } catch {
            isCoreHapticsActive = false
        }
    }

    private static func clippedControlPoints(
        _ points: [(Double, Float)],
        maxTime: Double
    ) -> [CHHapticParameterCurve.ControlPoint] {
        guard !points.isEmpty else {
            return [CHHapticParameterCurve.ControlPoint(relativeTime: 0, value: 0.35)]
        }

        var result: [CHHapticParameterCurve.ControlPoint] = []
        for idx in points.indices {
            let (time, value) = points[idx]
            if time <= maxTime {
                result.append(CHHapticParameterCurve.ControlPoint(relativeTime: time, value: value))
            } else {
                // Linearly interpolate exact endpoint value at `maxTime` for partial cycles.
                if idx > 0 {
                    let (prevTime, prevValue) = points[idx - 1]
                    if prevTime < maxTime {
                        let span = max(0.0001, time - prevTime)
                        let fraction = Float((maxTime - prevTime) / span)
                        let interpolated = prevValue + (value - prevValue) * fraction
                        result.append(CHHapticParameterCurve.ControlPoint(relativeTime: maxTime, value: interpolated))
                    }
                }
                break
            }
        }

        if result.isEmpty {
            result.append(CHHapticParameterCurve.ControlPoint(relativeTime: 0, value: points[0].1))
        }
        if let last = result.last, last.relativeTime < maxTime {
            result.append(CHHapticParameterCurve.ControlPoint(relativeTime: maxTime, value: last.value))
        }
        return result
    }
}
