import SwiftUI

public struct ThresholdEmblem: View {
    public let isBreathing: Bool
    public let size: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var expanded = false

    public init(isBreathing: Bool, size: CGFloat = 72) {
        self.isBreathing = isBreathing
        self.size = size
    }

    public var body: some View {
        Canvas { context, canvasSize in
            let s = min(canvasSize.width, canvasSize.height) / 80.0
            let ox = (canvasSize.width - 80.0 * s) / 2.0
            let oy = (canvasSize.height - 80.0 * s) / 2.0
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: ox + x * s, y: oy + y * s)
            }

            // Left filled semicircle
            var leftPath = Path()
            leftPath.addArc(
                center: pt(35, 40),
                radius: 27 * s,
                startAngle: .degrees(90),
                endAngle: .degrees(270),
                clockwise: false
            )
            leftPath.closeSubpath()

            let washTop = colorScheme == .dark
                ? Color(red: 177 / 255, green: 194 / 255, blue: 157 / 255, opacity: 0.92)
                : Color(red: 78 / 255, green: 103 / 255, blue: 61 / 255, opacity: 0.88)
            let washBottom = colorScheme == .dark
                ? Color(red: 135 / 255, green: 153 / 255, blue: 118 / 255, opacity: 0.34)
                : Color(red: 98 / 255, green: 124 / 255, blue: 78 / 255, opacity: 0.28)
            let lineColor = colorScheme == .dark
                ? Color(red: 188 / 255, green: 202 / 255, blue: 168 / 255)
                : Color(red: 74 / 255, green: 98 / 255, blue: 57 / 255)

            let gradient = Gradient(colors: [
                washTop,
                washBottom,
            ])
            context.fill(
                leftPath,
                with: .linearGradient(
                    gradient,
                    startPoint: pt(12, 22),
                    endPoint: pt(36, 58)
                )
            )

            // Center Threshold divider bar
            let barRect = CGRect(
                x: ox + 37.5 * s,
                y: oy + 7.0 * s,
                width: 5.0 * s,
                height: 66.0 * s
            )
            let barPath = Path(roundedRect: barRect, cornerRadius: 2.5 * s)
            context.fill(barPath, with: .color(lineColor))

            // Right open arc
            var arcPath = Path()
            arcPath.addArc(
                center: pt(45, 40),
                radius: 25.5 * s,
                startAngle: .degrees(-90),
                endAngle: .degrees(90),
                clockwise: false
            )
            context.stroke(
                arcPath,
                with: .color(lineColor),
                style: StrokeStyle(lineWidth: 4.5 * s, lineCap: .round)
            )
        }
        .frame(width: size, height: size)
        .scaleEffect(currentScale)
        .opacity(currentOpacity)
        .accessibilityHidden(true)
        .onAppear {
            syncAnimation()
        }
        .onChange(of: isBreathing) { _, _ in
            syncAnimation()
        }
        .onChange(of: reduceMotion) { _, _ in
            syncAnimation()
        }
    }

    private var currentScale: CGFloat {
        guard isBreathing, !reduceMotion else { return 1.0 }
        return expanded ? 1.035 : 0.97
    }

    private var currentOpacity: Double {
        guard isBreathing, !reduceMotion else { return 0.96 }
        return expanded ? 1.0 : 0.84
    }

    private func syncAnimation() {
        if isBreathing, !reduceMotion {
            expanded = false
            withAnimation(.easeInOut(duration: 2.3).repeatForever(autoreverses: true)) {
                expanded = true
            }
        } else {
            withAnimation(.easeOut(duration: 0.45)) {
                expanded = false
            }
        }
    }
}

public struct ThresholdBreathingAura: View {
    public let expansion: Double
    public let phase: BreathingPhase
    public let isReady: Bool
    public let isEmergency: Bool
    public let isActive: Bool
    public let size: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    public init(
        expansion: Double,
        phase: BreathingPhase,
        isReady: Bool,
        isEmergency: Bool,
        isActive: Bool,
        size: CGFloat = 104
    ) {
        self.expansion = min(1.0, max(0.0, expansion))
        self.phase = phase
        self.isReady = isReady
        self.isEmergency = isEmergency
        self.isActive = isActive
        self.size = size
    }

    private var accentColor: Color {
        if isReady {
            return ThresholdTheme.accentOchre
        }
        if isEmergency {
            return ThresholdTheme.accentTerracotta
        }
        return ThresholdTheme.accentSage
    }

    private var effectiveExpansion: Double {
        guard isActive, !reduceMotion else { return 0.35 }
        return isReady ? 0.42 : expansion
    }

    public var body: some View {
        let e = effectiveExpansion
        let isDark = colorScheme == .dark
        let ringScale = size / 104.0

        ZStack {
            // Soft radial ambient breath wash
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            accentColor.opacity((isDark ? 0.24 : 0.20) + e * (isDark ? 0.16 : 0.14)),
                            accentColor.opacity(0.05 + e * 0.06),
                            .clear,
                        ],
                        center: .center,
                        startRadius: 6 * ringScale,
                        endRadius: (36 + 18 * e) * ringScale
                    )
                )
                .frame(width: size, height: size)

            // Outer organic breath ripple
            Circle()
                .stroke(
                    accentColor.opacity(0.14 + e * 0.24),
                    style: StrokeStyle(lineWidth: 1.0, dash: [3, 4])
                )
                .frame(
                    width: (68 + 30 * e) * ringScale,
                    height: (68 + 30 * e) * ringScale
                )

            // Mid translucent breath halo + crisp hairline
            Circle()
                .fill(accentColor.opacity((isDark ? 0.07 : 0.08) + e * 0.08))
                .overlay(
                    Circle()
                        .stroke(
                            accentColor.opacity(0.24 + e * (phase == .hold ? 0.42 : 0.30)),
                            lineWidth: phase == .hold && !isReady && isActive ? 1.8 : 1.2
                        )
                )
                .frame(
                    width: (58 + 24 * e) * ringScale,
                    height: (58 + 24 * e) * ringScale
                )

            // Symmetrical breath arcs that widen smoothly on inhale and settle on exhale
            if isActive {
                let sweep = 0.09 + 0.16 * e
                Circle()
                    .trim(from: 0.0, to: sweep)
                    .stroke(
                        accentColor.opacity(0.45 + e * 0.40),
                        style: StrokeStyle(lineWidth: 2.0, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90 - sweep * 180))
                    .frame(
                        width: (64 + 26 * e) * ringScale,
                        height: (64 + 26 * e) * ringScale
                    )

                Circle()
                    .trim(from: 0.0, to: sweep)
                    .stroke(
                        accentColor.opacity(0.45 + e * 0.40),
                        style: StrokeStyle(lineWidth: 2.0, lineCap: .round)
                    )
                    .rotationEffect(.degrees(90 - sweep * 180))
                    .frame(
                        width: (64 + 26 * e) * ringScale,
                        height: (64 + 26 * e) * ringScale
                    )
            }

            // Core Threshold emblem gently scaling with the breath
            ThresholdEmblem(isBreathing: false, size: 54 * ringScale)
                .scaleEffect(isActive && !reduceMotion ? (0.94 + 0.10 * e) : 1.0)
        }
        .frame(width: size, height: size)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: effectiveExpansion)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: isReady)
        .accessibilityHidden(true)
    }
}
