import SwiftUI

public enum TimeRangeSliderMath: Sendable {
    public static let totalMinutesInDay = 1440
    public static let maxSliderMinute = 1425

    public static func snapMinute(_ minute: Int, stepMinutes: Int = 15) -> Int {
        let step = max(1, stepMinutes)
        let maxMinute = min(1439, totalMinutesInDay - step)
        let clamped = min(maxMinute, max(0, minute))
        let rounded = Int((Double(clamped) / Double(step)).rounded()) * step
        return min(maxMinute, max(0, rounded))
    }

    public static func minute(forFraction fraction: Double, stepMinutes: Int = 15) -> Int {
        let clampedFraction = min(1.0, max(0.0, fraction))
        let step = max(1, stepMinutes)
        let maxMinute = min(1439, totalMinutesInDay - step)
        let raw = clampedFraction * Double(totalMinutesInDay)
        let rounded = Int((raw / Double(step)).rounded()) * step
        return min(maxMinute, max(0, rounded))
    }

    public static func fraction(forMinute minute: Int) -> Double {
        let clamped = min(1439, max(0, minute))
        return Double(clamped) / Double(totalMinutesInDay)
    }

    /// Prevents dragging one handle directly onto the other (which would accidentally trigger 24h mode).
    public static func resolvedDraggedMinute(
        candidate: Int,
        otherMinute: Int,
        stepMinutes: Int = 15,
        preferHigher: Bool
    ) -> Int {
        let step = max(1, stepMinutes)
        let maxMinute = min(1439, totalMinutesInDay - step)
        let clampedCandidate = min(maxMinute, max(0, candidate))
        let clampedOther = min(maxMinute, max(0, otherMinute))

        guard clampedCandidate == clampedOther else {
            return clampedCandidate
        }

        if preferHigher {
            if clampedOther + step <= maxMinute {
                return clampedOther + step
            }
            return max(0, clampedOther - step)
        } else {
            if clampedOther - step >= 0 {
                return clampedOther - step
            }
            return min(maxMinute, clampedOther + step)
        }
    }

    /// Returns active normalized segments within `0.0...1.0`.
    /// Overnight (`start > end`) returns two segments; `start == end` returns `[0.0...1.0]`.
    public static func segments(startMinute: Int, endMinute: Int) -> [ClosedRange<Double>] {
        let start = min(1439, max(0, startMinute))
        let end = min(1439, max(0, endMinute))
        if start == end {
            return [0.0...1.0]
        }
        let sFrac = fraction(forMinute: start)
        let eFrac = fraction(forMinute: end)
        if start < end {
            return [sFrac...eFrac]
        }
        return [sFrac...1.0, 0.0...eFrac]
    }
}

public struct ThresholdSliderRow: View {
    private let title: String
    private let valueText: String
    @Binding private var value: Int
    private let range: ClosedRange<Int>
    private let step: Int
    private let tint: Color

    public init(
        title: String,
        valueText: String,
        value: Binding<Int>,
        in range: ClosedRange<Int>,
        step: Int = 1,
        tint: Color = ThresholdTheme.accentSage
    ) {
        self.title = title
        self.valueText = valueText
        self._value = value
        self.range = range
        self.step = max(1, step)
        self.tint = tint
    }

    private var sliderBinding: Binding<Double> {
        Binding(
            get: {
                Double(min(range.upperBound, max(range.lowerBound, value)))
            },
            set: { newValue in
                let rounded = Int(newValue.rounded())
                value = min(range.upperBound, max(range.lowerBound, rounded))
            }
        )
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(title)
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundStyle(ThresholdTheme.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 8)

                Text(valueText)
                    .font(.system(size: 13.5, weight: .semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundStyle(tint)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(
                        Capsule()
                            .fill(tint.opacity(0.14))
                    )
            }

            Slider(
                value: sliderBinding,
                in: Double(range.lowerBound)...Double(range.upperBound),
                step: Double(step)
            )
            .tint(tint)
        }
        .padding(.vertical, 4)
    }
}

public struct ThresholdStopSliderRow: View {
    private let title: String
    private let valueText: String
    @Binding private var value: Int
    private let stops: [Int]
    private let tint: Color

    public init(
        title: String,
        valueText: String,
        value: Binding<Int>,
        stops: [Int],
        tint: Color = ThresholdTheme.accentSage
    ) {
        self.title = title
        self.valueText = valueText
        self._value = value
        self.stops = stops.isEmpty ? [0] : stops
        self.tint = tint
    }

    private var nearestIndex: Int {
        var bestIndex = 0
        var bestDistance = Int.max
        for (idx, stop) in stops.enumerated() {
            let distance = abs(stop - value)
            if distance < bestDistance {
                bestDistance = distance
                bestIndex = idx
            }
        }
        return bestIndex
    }

    private var indexBinding: Binding<Double> {
        Binding(
            get: { Double(nearestIndex) },
            set: { newIndex in
                let idx = min(stops.count - 1, max(0, Int(newIndex.rounded())))
                value = stops[idx]
            }
        )
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(title)
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundStyle(ThresholdTheme.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 8)

                Text(valueText)
                    .font(.system(size: 13.5, weight: .semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundStyle(tint)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(
                        Capsule()
                            .fill(tint.opacity(0.14))
                    )
            }

            if stops.count > 1 {
                Slider(
                    value: indexBinding,
                    in: 0...Double(stops.count - 1),
                    step: 1
                )
                .tint(tint)
            }
        }
        .padding(.vertical, 4)
    }
}

public struct TimeRangeSlider: View {
    @Binding private var startMinute: Int
    @Binding private var endMinute: Int
    private let defaultStartMinute: Int
    private let defaultEndMinute: Int
    private let stepMinutes: Int
    private let accentColor: Color

    @State private var cachedRange: (start: Int, end: Int)
    @State private var activeThumb: Thumb?

    private enum Thumb {
        case start
        case end
    }

    private static let tickLabels: [(fraction: Double, label: String)] = [
        (0.0, "00:00"),
        (0.25, "06:00"),
        (0.5, "12:00"),
        (0.75, "18:00"),
        (1.0, "24:00"),
    ]

    public init(
        startMinute: Binding<Int>,
        endMinute: Binding<Int>,
        defaultStartMinute: Int = 9 * 60,
        defaultEndMinute: Int = 18 * 60,
        stepMinutes: Int = 15,
        accentColor: Color = ThresholdTheme.accentSage
    ) {
        self._startMinute = startMinute
        self._endMinute = endMinute
        self.defaultStartMinute = defaultStartMinute
        self.defaultEndMinute = defaultEndMinute
        self.stepMinutes = max(1, stepMinutes)
        self.accentColor = accentColor

        let initStart = startMinute.wrappedValue
        let initEnd = endMinute.wrappedValue
        if initStart != initEnd {
            _cachedRange = State(initialValue: (initStart, initEnd))
        } else {
            _cachedRange = State(initialValue: (defaultStartMinute, defaultEndMinute))
        }
    }

    private var isAllDay: Bool {
        startMinute == endMinute
    }

    private var isOvernight: Bool {
        startMinute > endMinute
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Toggle("Todo el día (24 h)", isOn: Binding(
                get: { isAllDay },
                set: { enabled in
                    if enabled {
                        if startMinute != endMinute {
                            cachedRange = (startMinute, endMinute)
                        }
                        startMinute = 0
                        endMinute = 0
                    } else {
                        let restored = cachedRange.start != cachedRange.end
                            ? cachedRange
                            : (start: defaultStartMinute, end: defaultEndMinute)
                        startMinute = restored.start
                        endMinute = restored.end
                    }
                }
            ))
            .tint(accentColor)

            if isAllDay {
                HStack(spacing: 8) {
                    Image(systemName: "sun.max")
                        .foregroundStyle(accentColor)
                    Text("Activo las 24 horas en los días seleccionados.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(ThresholdTheme.inkSecondary)
                }
            } else {
                HStack(spacing: 12) {
                    timeReadoutBadge(
                        label: "DESDE",
                        minute: startMinute,
                        isActive: activeThumb == .start,
                        onAdjust: { delta in
                            let candidate = TimeRangeSliderMath.snapMinute(startMinute + delta, stepMinutes: stepMinutes)
                            startMinute = TimeRangeSliderMath.resolvedDraggedMinute(
                                candidate: candidate,
                                otherMinute: endMinute,
                                stepMinutes: stepMinutes,
                                preferHigher: delta > 0
                            )
                        }
                    )

                    Image(systemName: "arrow.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(ThresholdTheme.inkMuted)

                    timeReadoutBadge(
                        label: "HASTA",
                        minute: endMinute,
                        isActive: activeThumb == .end,
                        onAdjust: { delta in
                            let candidate = TimeRangeSliderMath.snapMinute(endMinute + delta, stepMinutes: stepMinutes)
                            endMinute = TimeRangeSliderMath.resolvedDraggedMinute(
                                candidate: candidate,
                                otherMinute: startMinute,
                                stepMinutes: stepMinutes,
                                preferHigher: delta > 0
                            )
                        }
                    )
                }

                dualTrack
                    .frame(height: 36)

                HStack {
                    ForEach(Self.tickLabels, id: \.label) { tick in
                        Text(tick.label)
                            .font(.system(size: 10.5, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(ThresholdTheme.inkMuted)
                        if tick.label != "24:00" {
                            Spacer()
                        }
                    }
                }

                if isOvernight {
                    HStack(spacing: 8) {
                        Image(systemName: "moon.stars")
                            .foregroundStyle(ThresholdTheme.accentOchre)
                        Text("Cruza medianoche (continúa hasta la mañana siguiente)")
                            .font(.system(size: 12.5))
                            .foregroundStyle(ThresholdTheme.inkSecondary)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func timeReadoutBadge(
        label: String,
        minute: Int,
        isActive: Bool,
        onAdjust: @escaping (Int) -> Void
    ) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.system(size: 10.5, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(ThresholdTheme.inkSecondary)

            Spacer(minLength: 4)

            Text(ThresholdFormatting.minuteOfDay(minute))
                .font(.system(size: 15, weight: .semibold))
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(isActive ? accentColor : ThresholdTheme.inkPrimary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(ThresholdTheme.bgCardElevated)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(isActive ? accentColor.opacity(0.6) : ThresholdTheme.borderHairline, lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label == "DESDE" ? "Desde" : "Hasta") \(ThresholdFormatting.minuteOfDay(minute))")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onAdjust(stepMinutes)
            case .decrement: onAdjust(-stepMinutes)
            @unknown default: break
            }
        }
    }

    private var dualTrack: some View {
        let thumbSize: CGFloat = 26

        return GeometryReader { proxy in
            let usableWidth = max(1, proxy.size.width - thumbSize)
            let startX = thumbSize / 2 + CGFloat(TimeRangeSliderMath.fraction(forMinute: startMinute)) * usableWidth
            let endX = thumbSize / 2 + CGFloat(TimeRangeSliderMath.fraction(forMinute: endMinute)) * usableWidth
            let segments = TimeRangeSliderMath.segments(startMinute: startMinute, endMinute: endMinute)
            let fillColor = isOvernight ? ThresholdTheme.accentOchre : accentColor

            ZStack(alignment: .leading) {
                // Background track
                Capsule()
                    .fill(ThresholdTheme.bgCardElevated)
                    .frame(height: 6)
                    .padding(.horizontal, thumbSize / 2)

                // Active segment(s)
                ForEach(Array(segments.enumerated()), id: \.offset) { _, seg in
                    let segStart = thumbSize / 2 + CGFloat(seg.lowerBound) * usableWidth
                    let maxRemainingWidth = max(0, thumbSize / 2 + usableWidth - segStart)
                    let segWidth = min(maxRemainingWidth, max(4, CGFloat(seg.upperBound - seg.lowerBound) * usableWidth))
                    Capsule()
                        .fill(fillColor)
                        .frame(width: segWidth, height: 6)
                        .offset(x: segStart)
                }

                // Start thumb
                thumbCircle(isActive: activeThumb == .start, color: fillColor, size: thumbSize)
                    .position(x: startX, y: proxy.size.height / 2)
                    .zIndex(activeThumb == .start ? 2 : 1)

                // End thumb
                thumbCircle(isActive: activeThumb == .end, color: fillColor, size: thumbSize)
                    .position(x: endX, y: proxy.size.height / 2)
                    .zIndex(activeThumb == .end ? 2 : 1)
            }
            .contentShape(Rectangle())
            .accessibilityHidden(true)
            .gesture(
                DragGesture(minimumDistance: 6)
                    .onChanged { value in
                        let chosen: Thumb
                        if let current = activeThumb {
                            chosen = current
                        } else {
                            guard abs(value.translation.width) >= abs(value.translation.height) else {
                                return
                            }
                            let startDist = abs(value.startLocation.x - startX)
                            let endDist = abs(value.startLocation.x - endX)
                            if abs(startX - endX) < 28, min(startDist, endDist) < 28 {
                                // Break close-thumb ties by drag direction
                                let draggingRight = value.translation.width >= 0
                                if startX <= endX {
                                    chosen = draggingRight ? .end : .start
                                } else {
                                    chosen = draggingRight ? .start : .end
                                }
                            } else {
                                chosen = startDist <= endDist ? .start : .end
                            }
                            activeThumb = chosen
                        }

                        let rawFrac = Double((value.location.x - thumbSize / 2) / usableWidth)
                        let snapped = TimeRangeSliderMath.minute(forFraction: rawFrac, stepMinutes: stepMinutes)

                        switch chosen {
                        case .start:
                            let preferHigher = startMinute < endMinute
                                || (startMinute == endMinute && value.translation.width >= 0)
                            startMinute = TimeRangeSliderMath.resolvedDraggedMinute(
                                candidate: snapped,
                                otherMinute: endMinute,
                                stepMinutes: stepMinutes,
                                preferHigher: preferHigher
                            )
                        case .end:
                            let preferHigher = endMinute < startMinute
                                || (endMinute == startMinute && value.translation.width >= 0)
                            endMinute = TimeRangeSliderMath.resolvedDraggedMinute(
                                candidate: snapped,
                                otherMinute: startMinute,
                                stepMinutes: stepMinutes,
                                preferHigher: preferHigher
                            )
                        }
                    }
                    .onEnded { _ in
                        activeThumb = nil
                    }
            )
        }
    }

    private func thumbCircle(isActive: Bool, color: Color, size: CGFloat) -> some View {
        Circle()
            .fill(ThresholdTheme.bgCard)
            .frame(width: size, height: size)
            .overlay(
                Circle()
                    .stroke(color, lineWidth: isActive ? 3 : 2.2)
            )
            .shadow(color: .black.opacity(0.18), radius: isActive ? 5 : 2.5, x: 0, y: 1.5)
            .scaleEffect(isActive ? 1.12 : 1.0)
            .animation(.easeOut(duration: 0.12), value: isActive)
    }
}
