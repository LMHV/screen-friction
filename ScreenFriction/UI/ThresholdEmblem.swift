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
