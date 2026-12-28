import CoreHaptics
import Foundation
#if canImport(UIKit)
import UIKit
#endif

public struct HapticCurvePoint: Equatable, Sendable {
    public let time: Double
    public let value: Float

    public init(time: Double, value: Float) {
        self.time = time
        self.value = value
    }
}

public struct HapticMarkerSpec: Equatable, Sendable {
    public let time: Double
    public let intensity: Float
    public let sharpness: Float

    public init(time: Double, intensity: Float, sharpness: Float) {
        self.time = time
        self.intensity = intensity
        self.sharpness = sharpness
    }
}

public struct HapticDiagnosticResult: Equatable, Sendable {
    public let supportsCoreHaptics: Bool
    public let coreHapticsSucceeded: Bool
    public let isLowPowerModeEnabled: Bool
    public let errorSummary: String?

    public init(
        supportsCoreHaptics: Bool,
        coreHapticsSucceeded: Bool,
        isLowPowerModeEnabled: Bool,
        errorSummary: String? = nil
    ) {
        self.supportsCoreHaptics = supportsCoreHaptics
        self.coreHapticsSucceeded = coreHapticsSucceeded
        self.isLowPowerModeEnabled = isLowPowerModeEnabled
        self.errorSummary = errorSummary
    }
}

@MainActor
public protocol HapticsFeedback: Sendable {
    func playReadyTick()
    func playCancelImpact()
    func playEnterSuccess()
    func playBreathingCue(for phase: BreathingPhase)
    func startBreathingSession(durationSeconds: Int, initialElapsedSeconds: Double)
    func stopBreathingSession()
    @discardableResult
    func runDiagnosticPulse() -> HapticDiagnosticResult
}

public extension HapticsFeedback {
    @MainActor
    func playBreathingCue(for phase: BreathingPhase) {}

    @MainActor
    func startBreathingSession(durationSeconds: Int) {
        startBreathingSession(durationSeconds: durationSeconds, initialElapsedSeconds: 0)
    }

    @MainActor
    func startBreathingSession(durationSeconds: Int, initialElapsedSeconds: Double) {}

    @MainActor
    func stopBreathingSession() {}

    @MainActor
    @discardableResult
    func runDiagnosticPulse() -> HapticDiagnosticResult {
        HapticDiagnosticResult(
            supportsCoreHaptics: false,
            coreHapticsSucceeded: false,
            isLowPowerModeEnabled: false,
            errorSummary: nil
        )
    }
}

/// CoreHaptics engine driving continuous breathing waves AND crisp action cues
/// (which work even when iOS "System Haptics" is turned off), backed by retained UIKit generators.
@MainActor
public final class SystemHaptics: HapticsFeedback {
    /// Canonical 10-second 4-2-4 s breath intensity curve (multiplicative on base intensity 1.0).
    internal static let canonicalIntensityCurve: [HapticCurvePoint] = [
        HapticCurvePoint(time: 0.0, value: 0.35),
        HapticCurvePoint(time: 1.2, value: 0.58),
        HapticCurvePoint(time: 2.6, value: 0.82),
        HapticCurvePoint(time: 4.0, value: 0.98),
        HapticCurvePoint(time: 4.35, value: 0.55),
        HapticCurvePoint(time: 5.0, value: 0.68),
        HapticCurvePoint(time: 5.75, value: 0.55),
        HapticCurvePoint(time: 6.0, value: 0.88),
        HapticCurvePoint(time: 7.6, value: 0.58),
        HapticCurvePoint(time: 9.0, value: 0.32),
        HapticCurvePoint(time: 10.0, value: 0.18),
    ]

    /// Base sharpness for continuous breath event. `.hapticSharpnessControl` is additive (`0.35 + delta`).
    internal static let baseContinuousSharpness: Float = 0.35

    /// Additive sharpness delta curve yielding effective sharpness in `[0.18, 0.70]`.
    internal static let canonicalSharpnessDeltaCurve: [HapticCurvePoint] = [
        HapticCurvePoint(time: 0.0, value: -0.15),
        HapticCurvePoint(time: 4.0, value: 0.35),
        HapticCurvePoint(time: 5.0, value: 0.10),
        HapticCurvePoint(time: 6.0, value: 0.20),
        HapticCurvePoint(time: 10.0, value: -0.17),
    ]

    /// Separate transient markers at inhale/hold/exhale phase transitions.
    internal static let canonicalPhaseMarkers: [HapticMarkerSpec] = [
        HapticMarkerSpec(time: 0.02, intensity: 0.85, sharpness: 0.45),
        HapticMarkerSpec(time: 4.0, intensity: 0.92, sharpness: 0.65),
        HapticMarkerSpec(time: 6.0, intensity: 0.82, sharpness: 0.35),
    ]

    private var breathingEngine: CHHapticEngine?
    private var continuousPlayer: (any CHHapticPatternPlayer)?
    private var markerPlayer: (any CHHapticPatternPlayer)?
    private var loopTask: Task<Void, Never>?
    private var isCoreHapticsActive = false
    private var sessionToken: UInt64 = 0
    private var sessionTotalDuration: Double = 0
    private var sessionInitialElapsed: Double = 0
    private var sessionStartedInstant: ContinuousClock.Instant?

    private var oneShotEngine: CHHapticEngine?
    private var oneShotPlayer: (any CHHapticPatternPlayer)?
    private var oneShotMarkerPlayer: (any CHHapticPatternPlayer)?
    private var oneShotToken: UInt64 = 0

    #if canImport(UIKit)
    private var notificationFallback: UINotificationFeedbackGenerator?
    private var cancelFallback: UIImpactFeedbackGenerator?
    private var heavyFallback: UIImpactFeedbackGenerator?
    private var inhaleFallback: UIImpactFeedbackGenerator?
    private var holdFallback: UIImpactFeedbackGenerator?
    private var exhaleFallback: UIImpactFeedbackGenerator?
    #endif

    public nonisolated init() {}

    // MARK: - One-Shot Cues

    public func playReadyTick() {
        stopBreathingSession()
        let events = [
            CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.78),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.50),
                ],
                relativeTime: 0.0
            ),
            CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 1.0),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.80),
                ],
                relativeTime: 0.11
            ),
        ]
        if case .failure = playOneShotPattern(events: events) {
            triggerUIKitNotification(.success)
        }
    }

    public func playCancelImpact() {
        stopBreathingSession()
        let events = [
            CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.82),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.45),
                ],
                relativeTime: 0.0
            ),
        ]
        if case .failure = playOneShotPattern(events: events) {
            triggerUIKitCancel()
        }
    }

    public func playEnterSuccess() {
        stopBreathingSession()
        let events = [
            CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.72),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.35),
                ],
                relativeTime: 0.0
            ),
            CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.96),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.70),
                ],
                relativeTime: 0.10
            ),
        ]
        if case .failure = playOneShotPattern(events: events) {
            triggerUIKitNotification(.success)
        }
    }

    @discardableResult
    public func runDiagnosticPulse() -> HapticDiagnosticResult {
        stopBreathingSession()
        let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        let supports = CHHapticEngine.capabilitiesForHardware().supportsHaptics
        guard supports else {
            triggerUIKitHeavyFallback()
            return HapticDiagnosticResult(
                supportsCoreHaptics: false,
                coreHapticsSucceeded: false,
                isLowPowerModeEnabled: lowPower,
                errorSummary: nil
            )
        }

        let duration = 1.35
        let waveEvent = CHHapticEvent(
            eventType: .hapticContinuous,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 1.0),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: Self.baseContinuousSharpness),
                CHHapticEventParameter(parameterID: .sustained, value: 1.0),
            ],
            relativeTime: 0.0,
            duration: duration
        )
        let intensityCurve = CHHapticParameterCurve(
            parameterID: .hapticIntensityControl,
            controlPoints: [
                CHHapticParameterCurve.ControlPoint(relativeTime: 0.0, value: 0.48),
                CHHapticParameterCurve.ControlPoint(relativeTime: 0.65, value: 1.0),
                CHHapticParameterCurve.ControlPoint(relativeTime: duration, value: 0.35),
            ],
            relativeTime: 0.0
        )
        let sharpnessCurve = CHHapticParameterCurve(
            parameterID: .hapticSharpnessControl,
            controlPoints: [
                CHHapticParameterCurve.ControlPoint(relativeTime: 0.0, value: 0.0),
                CHHapticParameterCurve.ControlPoint(relativeTime: 0.65, value: 0.40),
                CHHapticParameterCurve.ControlPoint(relativeTime: duration, value: -0.10),
            ],
            relativeTime: 0.0
        )
        let startTick = CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.95),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.60),
            ],
            relativeTime: 0.02
        )
        let endTick = CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 1.0),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.80),
            ],
            relativeTime: 1.25
        )

        switch playOneShotPattern(
            events: [waveEvent],
            parameterCurves: [intensityCurve, sharpnessCurve],
            markerEvents: [startTick, endTick]
        ) {
        case .success:
            return HapticDiagnosticResult(
                supportsCoreHaptics: true,
                coreHapticsSucceeded: true,
                isLowPowerModeEnabled: lowPower,
                errorSummary: nil
            )
        case let .failure(error):
            triggerUIKitHeavyFallback()
            let nsError = error as NSError
            return HapticDiagnosticResult(
                supportsCoreHaptics: true,
                coreHapticsSucceeded: false,
                isLowPowerModeEnabled: lowPower,
                errorSummary: "\(nsError.domain) (\(nsError.code))"
            )
        }
    }

    // MARK: - Breathing Session

    public func playBreathingCue(for phase: BreathingPhase) {
        // When CoreHaptics continuous breath wave is actively driving the Taptic Engine,
        // skip discrete fallback taps so the tactile wave stays seamless.
        guard !isCoreHapticsActive else { return }
        triggerUIKitBreathingFallback(for: phase)
    }

    public func startBreathingSession(
        durationSeconds: Int,
        initialElapsedSeconds: Double = 0
    ) {
        stopBreathingSession()

        sessionToken &+= 1
        let token = sessionToken
        let clampedTotal = Double(CountdownModel.clampSeconds(durationSeconds))
        let clampedElapsed = max(0, min(clampedTotal, initialElapsedSeconds))
        let remaining = clampedTotal - clampedElapsed
        guard remaining > 0.15 else { return }

        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else {
            prepareUIKitBreathingFallbacks()
            return
        }

        do {
            let hapticEngine = try CHHapticEngine()
            hapticEngine.playsHapticsOnly = true
            // Keep engine alive across the entire pause; stopped explicitly in `stopBreathingSession()`.
            hapticEngine.isAutoShutdownEnabled = false
            hapticEngine.resetHandler = Self.makeBreathingResetHandler(owner: self, token: token)
            hapticEngine.stoppedHandler = Self.makeBreathingStoppedHandler(owner: self, token: token)
            try hapticEngine.start()

            self.breathingEngine = hapticEngine
            self.isCoreHapticsActive = true
            self.sessionTotalDuration = clampedTotal
            self.sessionInitialElapsed = clampedElapsed

            let monotonicClock = ContinuousClock()
            let startInstant = monotonicClock.now
            self.sessionStartedInstant = startInstant

            let firstOffset = clampedElapsed.truncatingRemainder(dividingBy: BreathingModel.cycleSeconds)
            let firstDuration = min(BreathingModel.cycleSeconds - firstOffset, remaining)

            // Play first segment immediately synchronously (no async runloop delay).
            guard playCyclePattern(offsetInCycle: firstOffset, duration: firstDuration) else {
                prepareUIKitBreathingFallbacks()
                return
            }

            var scheduledLocalElapsed = firstDuration
            loopTask = Task { @MainActor [weak self] in
                guard let self else { return }
                while !Task.isCancelled,
                      self.sessionToken == token,
                      self.isCoreHapticsActive
                {
                    let nextDeadline = startInstant.advanced(by: .seconds(scheduledLocalElapsed))
                    do {
                        try await monotonicClock.sleep(until: nextDeadline, tolerance: .milliseconds(20))
                    } catch {
                        return
                    }

                    guard !Task.isCancelled,
                          self.sessionToken == token,
                          self.isCoreHapticsActive
                    else {
                        return
                    }

                    let left = remaining - scheduledLocalElapsed
                    guard left > 0.15 else { break }

                    let segmentDuration = min(BreathingModel.cycleSeconds, left)
                    if !self.playCyclePattern(offsetInCycle: 0, duration: segmentDuration) {
                        self.prepareUIKitBreathingFallbacks()
                        return
                    }
                    scheduledLocalElapsed += segmentDuration
                }

                guard !Task.isCancelled, self.sessionToken == token else { return }
                self.stopBreathingSession()
            }
        } catch {
            isCoreHapticsActive = false
            breathingEngine = nil
            prepareUIKitBreathingFallbacks()
        }
    }

    public func stopBreathingSession() {
        sessionToken &+= 1
        loopTask?.cancel()
        loopTask = nil
        isCoreHapticsActive = false
        sessionStartedInstant = nil
        sessionTotalDuration = 0
        sessionInitialElapsed = 0
        try? continuousPlayer?.stop(atTime: CHHapticTimeImmediate)
        continuousPlayer = nil
        try? markerPlayer?.stop(atTime: CHHapticTimeImmediate)
        markerPlayer = nil
        breathingEngine?.stop(completionHandler: nil)
        breathingEngine = nil
    }

    // MARK: - CoreHaptics Recovery Handlers

    /// Nonisolated factories prevent Swift 6 from inferring `@MainActor` isolation on Objective-C
    /// CoreHaptics callbacks invoked on an internal background queue.
    private nonisolated static func makeBreathingResetHandler(
        owner: SystemHaptics,
        token: UInt64
    ) -> CHHapticEngine.ResetHandler {
        { [weak owner] in
            Task { @MainActor [weak owner] in
                guard let owner, owner.sessionToken == token, owner.isCoreHapticsActive else { return }
                owner.recoverBreathingEngine(token: token)
            }
        }
    }

    private nonisolated static func makeBreathingStoppedHandler(
        owner: SystemHaptics,
        token: UInt64
    ) -> CHHapticEngine.StoppedHandler {
        { [weak owner] reason in
            Task { @MainActor [weak owner] in
                guard let owner, owner.sessionToken == token, owner.isCoreHapticsActive else { return }
                if reason == .applicationSuspended {
                    owner.isCoreHapticsActive = false
                    return
                }
                owner.recoverBreathingEngine(token: token)
            }
        }
    }

    private nonisolated static func makeOneShotResetHandler(
        owner: SystemHaptics,
        token: UInt64
    ) -> CHHapticEngine.ResetHandler {
        { [weak owner] in
            Task { @MainActor [weak owner] in
                guard let owner, owner.oneShotToken == token else { return }
                owner.oneShotPlayer = nil
                owner.oneShotMarkerPlayer = nil
                owner.oneShotEngine = nil
            }
        }
    }

    private func recoverBreathingEngine(token: UInt64) {
        guard sessionToken == token,
              isCoreHapticsActive,
              let startedInstant = sessionStartedInstant
        else {
            return
        }
        let elapsedSinceStart = startedInstant.duration(to: ContinuousClock().now)
        let secondsSinceStart = Double(elapsedSinceStart.components.seconds)
            + Double(elapsedSinceStart.components.attoseconds) / 1e18
        let totalElapsed = sessionInitialElapsed + max(0, secondsSinceStart)
        let remaining = sessionTotalDuration - totalElapsed
        guard remaining > 0.15 else {
            stopBreathingSession()
            return
        }

        do {
            if let engine = breathingEngine {
                try engine.start()
            } else {
                let fresh = try CHHapticEngine()
                fresh.playsHapticsOnly = true
                fresh.isAutoShutdownEnabled = false
                fresh.resetHandler = Self.makeBreathingResetHandler(owner: self, token: token)
                fresh.stoppedHandler = Self.makeBreathingStoppedHandler(owner: self, token: token)
                try fresh.start()
                breathingEngine = fresh
            }
            let offset = totalElapsed.truncatingRemainder(dividingBy: BreathingModel.cycleSeconds)
            let segment = min(BreathingModel.cycleSeconds - offset, remaining)
            _ = playCyclePattern(offsetInCycle: offset, duration: segment)
        } catch {
            isCoreHapticsActive = false
            prepareUIKitBreathingFallbacks()
        }
    }

    // MARK: - Pattern Playback

    @discardableResult
    private func playCyclePattern(offsetInCycle: Double, duration: Double) -> Bool {
        guard let engine = breathingEngine, isCoreHapticsActive else { return false }
        let safeOffset = max(0, min(BreathingModel.cycleSeconds - 0.1, offsetInCycle))
        let maxRemainingInCycle = max(0.1, BreathingModel.cycleSeconds - safeOffset)
        let safeDuration = max(0.15, min(maxRemainingInCycle, duration))

        do {
            // Re-ensure engine is running (idempotent when already started).
            try engine.start()

            let continuousEvent = CHHapticEvent(
                eventType: .hapticContinuous,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 1.0),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: Self.baseContinuousSharpness),
                    CHHapticEventParameter(parameterID: .sustained, value: 1.0),
                ],
                relativeTime: 0,
                duration: safeDuration
            )

            let intensityPoints = Self.slicedControlPoints(
                Self.canonicalIntensityCurve,
                startOffset: safeOffset,
                duration: safeDuration
            ).map { CHHapticParameterCurve.ControlPoint(relativeTime: $0.time, value: $0.value) }

            let sharpnessPoints = Self.slicedControlPoints(
                Self.canonicalSharpnessDeltaCurve,
                startOffset: safeOffset,
                duration: safeDuration
            ).map { CHHapticParameterCurve.ControlPoint(relativeTime: $0.time, value: $0.value) }

            let continuousCurves = [
                CHHapticParameterCurve(
                    parameterID: .hapticIntensityControl,
                    controlPoints: intensityPoints,
                    relativeTime: 0
                ),
                CHHapticParameterCurve(
                    parameterID: .hapticSharpnessControl,
                    controlPoints: sharpnessPoints,
                    relativeTime: 0
                ),
            ]

            let bodyPattern = try CHHapticPattern(events: [continuousEvent], parameterCurves: continuousCurves)
            try? continuousPlayer?.stop(atTime: CHHapticTimeImmediate)
            let bodyPlayer = try engine.makePlayer(with: bodyPattern)
            continuousPlayer = bodyPlayer
            try bodyPlayer.start(atTime: CHHapticTimeImmediate)

            // Separate transient markers so continuous parameter curves never attenuate or distort them.
            let markerSpecs = Self.slicedMarkers(
                Self.canonicalPhaseMarkers,
                startOffset: safeOffset,
                duration: safeDuration
            )
            let markerEvents = markerSpecs.map { spec in
                CHHapticEvent(
                    eventType: .hapticTransient,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: spec.intensity),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: spec.sharpness),
                    ],
                    relativeTime: spec.time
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
            return true
        } catch {
            isCoreHapticsActive = false
            return false
        }
    }

    private func playOneShotPattern(
        events: [CHHapticEvent],
        parameterCurves: [CHHapticParameterCurve] = [],
        markerEvents: [CHHapticEvent] = []
    ) -> Result<Void, Error> {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else {
            return .failure(NSError(domain: "CoreHaptics", code: -4809, userInfo: nil))
        }

        do {
            try startOneShot(events: events, parameterCurves: parameterCurves, markerEvents: markerEvents)
            return .success(())
        } catch {
            // Recreate stale engine once and retry.
            oneShotPlayer = nil
            oneShotMarkerPlayer = nil
            oneShotEngine = nil
            do {
                try startOneShot(events: events, parameterCurves: parameterCurves, markerEvents: markerEvents)
                return .success(())
            } catch let retryError {
                return .failure(retryError)
            }
        }
    }

    private func startOneShot(
        events: [CHHapticEvent],
        parameterCurves: [CHHapticParameterCurve],
        markerEvents: [CHHapticEvent]
    ) throws {
        let engine: CHHapticEngine
        if let existing = oneShotEngine {
            engine = existing
        } else {
            oneShotToken &+= 1
            let token = oneShotToken
            let created = try CHHapticEngine()
            created.playsHapticsOnly = true
            created.isAutoShutdownEnabled = true
            created.resetHandler = Self.makeOneShotResetHandler(owner: self, token: token)
            oneShotEngine = created
            engine = created
        }

        try engine.start()
        let pattern = try CHHapticPattern(events: events, parameterCurves: parameterCurves)
        try? oneShotPlayer?.stop(atTime: CHHapticTimeImmediate)
        let player = try engine.makePlayer(with: pattern)
        oneShotPlayer = player
        try player.start(atTime: CHHapticTimeImmediate)

        try? oneShotMarkerPlayer?.stop(atTime: CHHapticTimeImmediate)
        oneShotMarkerPlayer = nil
        if !markerEvents.isEmpty {
            let markersPattern = try CHHapticPattern(events: markerEvents, parameterCurves: [])
            let mPlayer = try engine.makePlayer(with: markersPattern)
            oneShotMarkerPlayer = mPlayer
            try mPlayer.start(atTime: CHHapticTimeImmediate)
        }
    }

    // MARK: - Pure Curve & Marker Slicing (Unit-Tested)

    internal static func slicedControlPoints(
        _ points: [HapticCurvePoint],
        startOffset: Double,
        duration: Double
    ) -> [HapticCurvePoint] {
        let safeStart = max(0, startOffset)
        let safeDuration = max(0.05, duration)
        let windowEnd = safeStart + safeDuration

        guard !points.isEmpty else {
            return [
                HapticCurvePoint(time: 0, value: 0.45),
                HapticCurvePoint(time: safeDuration, value: 0.45),
            ]
        }

        var result: [HapticCurvePoint] = [
            HapticCurvePoint(time: 0, value: interpolate(at: safeStart, in: points)),
        ]

        let epsilon = 0.001
        for point in points where point.time > safeStart + epsilon && point.time < windowEnd - epsilon {
            result.append(HapticCurvePoint(time: point.time - safeStart, value: point.value))
        }

        result.append(
            HapticCurvePoint(time: safeDuration, value: interpolate(at: windowEnd, in: points))
        )
        return result
    }

    internal static func slicedMarkers(
        _ markers: [HapticMarkerSpec],
        startOffset: Double,
        duration: Double
    ) -> [HapticMarkerSpec] {
        let safeStart = max(0, startOffset)
        let safeDuration = max(0.05, duration)
        let windowEnd = safeStart + safeDuration

        return markers.compactMap { marker in
            guard marker.time >= safeStart - 0.015, marker.time < windowEnd - 0.08 else {
                return nil
            }
            let localTime = max(0.005, marker.time - safeStart)
            guard localTime < safeDuration - 0.04 else { return nil }
            return HapticMarkerSpec(
                time: localTime,
                intensity: marker.intensity,
                sharpness: marker.sharpness
            )
        }
    }

    private static func interpolate(at time: Double, in points: [HapticCurvePoint]) -> Float {
        guard let first = points.first, let last = points.last else { return 0.45 }
        if time <= first.time { return first.value }
        if time >= last.time { return last.value }

        for idx in 1..<points.count {
            let prev = points[idx - 1]
            let next = points[idx]
            if time <= next.time {
                let span = max(0.0001, next.time - prev.time)
                let fraction = Float((time - prev.time) / span)
                return prev.value + (next.value - prev.value) * fraction
            }
        }
        return last.value
    }

    // MARK: - Retained UIKit Fallbacks

    private func prepareUIKitBreathingFallbacks() {
        #if canImport(UIKit)
        breathingGenerator(for: .inhale).prepare()
        breathingGenerator(for: .hold).prepare()
        breathingGenerator(for: .exhale).prepare()
        #endif
    }

    private func triggerUIKitBreathingFallback(for phase: BreathingPhase) {
        #if canImport(UIKit)
        let gen = breathingGenerator(for: phase)
        gen.prepare()
        switch phase {
        case .inhale:
            gen.impactOccurred(intensity: 0.90)
        case .hold:
            gen.impactOccurred(intensity: 0.72)
        case .exhale:
            gen.impactOccurred(intensity: 0.85)
        }
        #endif
    }

    private func triggerUIKitCancel() {
        #if canImport(UIKit)
        let gen = cancelFallback ?? UIImpactFeedbackGenerator(style: .medium)
        cancelFallback = gen
        gen.prepare()
        gen.impactOccurred(intensity: 0.85)
        #endif
    }

    private func triggerUIKitHeavyFallback() {
        #if canImport(UIKit)
        let gen = heavyFallback ?? UIImpactFeedbackGenerator(style: .heavy)
        heavyFallback = gen
        gen.prepare()
        gen.impactOccurred(intensity: 1.0)
        #endif
    }

    #if canImport(UIKit)
    private func triggerUIKitNotification(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        let gen = notificationFallback ?? UINotificationFeedbackGenerator()
        notificationFallback = gen
        gen.prepare()
        gen.notificationOccurred(type)
    }

    private func breathingGenerator(for phase: BreathingPhase) -> UIImpactFeedbackGenerator {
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
    #else
    private enum StubNotificationType { case success }
    private func triggerUIKitNotification(_ type: StubNotificationType) {}
    #endif
}
