import SwiftUI

public struct ThresholdEmblem: View {
    public let isBreathing: Bool
    public let size: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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

            let gradient = Gradient(colors: [
                ThresholdTheme.emblemWashTop,
                ThresholdTheme.emblemWashBottom,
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
            context.fill(barPath, with: .color(ThresholdTheme.emblemLine))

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
                with: .color(ThresholdTheme.emblemLine),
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
