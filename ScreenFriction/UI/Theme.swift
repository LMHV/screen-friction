import SwiftUI

public enum ThresholdTheme {
    // Surfaces & Borders
    public static let bgCanvas = Color(red: 17 / 255, green: 18 / 255, blue: 14 / 255)
    public static let bgCard = Color(red: 28 / 255, green: 30 / 255, blue: 25 / 255)
    public static let bgCardElevated = Color(red: 34 / 255, green: 37 / 255, blue: 31 / 255)
    public static let borderHairline = Color(red: 234 / 255, green: 232 / 255, blue: 223 / 255, opacity: 0.08)
    public static let borderPerforation = Color(red: 234 / 255, green: 232 / 255, blue: 223 / 255, opacity: 0.14)

    // Ink
    public static let inkPrimary = Color(red: 234 / 255, green: 232 / 255, blue: 223 / 255)
    public static let inkSecondary = Color(red: 141 / 255, green: 142 / 255, blue: 132 / 255)
    public static let inkMuted = Color(red: 109 / 255, green: 111 / 255, blue: 101 / 255)

    // Accents
    public static let accentSage = Color(red: 156 / 255, green: 175 / 255, blue: 136 / 255)
    public static let accentSageBright = Color(red: 180 / 255, green: 198 / 255, blue: 160 / 255)
    public static let accentSageInk = Color(red: 20 / 255, green: 22 / 255, blue: 18 / 255)
    public static let accentTerracotta = Color(red: 200 / 255, green: 125 / 255, blue: 102 / 255)
    public static let accentOchre = Color(red: 201 / 255, green: 167 / 255, blue: 98 / 255)

    // Emblem Tones
    public static let emblemWashTop = Color(red: 177 / 255, green: 194 / 255, blue: 157 / 255, opacity: 0.92)
    public static let emblemWashBottom = Color(red: 135 / 255, green: 153 / 255, blue: 118 / 255, opacity: 0.34)
    public static let emblemLine = Color(red: 188 / 255, green: 202 / 255, blue: 168 / 255)

    // Typography
    public static func countdownFont() -> Font {
        .system(size: 76, weight: .regular, design: .serif)
    }

    public static func promptFont() -> Font {
        .system(size: 19, weight: .regular, design: .serif)
    }

    public static func headingFont() -> Font {
        .system(size: 24, weight: .regular, design: .serif)
    }

    public static func microLabelFont() -> Font {
        .system(size: 11.5, weight: .semibold, design: .default)
    }
}

public enum ThresholdFormatting {
    public static func minuteOfDay(_ minute: Int) -> String {
        let clamped = min(1439, max(0, minute))
        let h = clamped / 60
        let m = clamped % 60
        return String(format: "%02d:%02d", h, m)
    }

    public static func weekdaySummary(_ weekdays: Set<Int>) -> String {
        if weekdays == ProtectedSchedule.allWeekdays {
            return "Todos los días"
        }
        if weekdays == [2, 3, 4, 5, 6] {
            return "Lun – Vie"
        }
        if weekdays == [1, 7] {
            return "Sáb – Dom"
        }
        let ordered: [(Int, String)] = [
            (2, "L"), (3, "M"), (4, "X"), (5, "J"), (6, "V"), (7, "S"), (1, "D"),
        ]
        return ordered
            .filter { weekdays.contains($0.0) }
            .map(\.1)
            .joined(separator: " · ")
    }

    public static func minuteDate(_ minute: Int, calendar: Calendar = .current) -> Date {
        let clamped = min(1439, max(0, minute))
        var comps = calendar.dateComponents([.year, .month, .day], from: Date())
        comps.hour = clamped / 60
        comps.minute = clamped % 60
        return calendar.date(from: comps) ?? Date()
    }

    public static func minuteOfDay(from date: Date, calendar: Calendar = .current) -> Int {
        let h = calendar.component(.hour, from: date)
        let m = calendar.component(.minute, from: date)
        return min(1439, max(0, h * 60 + m))
    }
}

public struct ThresholdBackdrop: View {
    public init() {}

    public var body: some View {
        ZStack {
            ThresholdTheme.bgCanvas
            RadialGradient(
                colors: [
                    ThresholdTheme.accentSage.opacity(0.09),
                    .clear,
                ],
                center: UnitPoint(x: 0.5, y: 0.12),
                startRadius: 10,
                endRadius: 340
            )
        }
        .ignoresSafeArea()
    }
}

public struct ThresholdPill: View {
    public let text: String
    public let tint: Color

    public init(_ text: String, tint: Color = ThresholdTheme.accentSage) {
        self.text = text
        self.tint = tint
    }

    public var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .tracking(0.8)
            .foregroundStyle(tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(
                Capsule()
                    .fill(tint.opacity(0.14))
            )
            .overlay(
                Capsule()
                    .stroke(tint.opacity(0.26), lineWidth: 1)
            )
    }
}

public struct ThresholdSectionHeader: View {
    public let title: String
    public let actionTitle: String?
    public let action: (() -> Void)?

    public init(_ title: String, actionTitle: String? = nil, action: (() -> Void)? = nil) {
        self.title = title
        self.actionTitle = actionTitle
        self.action = action
    }

    public var body: some View {
        HStack {
            Text(title.uppercased())
                .font(ThresholdTheme.microLabelFont())
                .tracking(1.6)
                .foregroundStyle(ThresholdTheme.inkSecondary)

            Spacer()

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(ThresholdTheme.accentSage)
            }
        }
    }
}

public struct ThresholdCardSurface<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(ThresholdTheme.bgCard)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(ThresholdTheme.borderHairline, lineWidth: 1)
            )
    }
}

public struct SagePrimaryButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(ThresholdTheme.accentSageInk)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(configuration.isPressed ? ThresholdTheme.accentSageBright : ThresholdTheme.accentSage)
            )
            .scaleEffect(configuration.isPressed ? 0.985 : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

public struct OchreGhostButtonStyle: ButtonStyle {
    public let isEnabled: Bool

    public init(isEnabled: Bool) {
        self.isEnabled = isEnabled
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(isEnabled ? ThresholdTheme.inkPrimary : ThresholdTheme.inkMuted)
            .frame(maxWidth: .infinity, minHeight: 48)
            .padding(.horizontal, 18)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        isEnabled
                            ? ThresholdTheme.accentOchre.opacity(configuration.isPressed ? 0.15 : 0.08)
                            : .clear
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(
                        isEnabled
                            ? ThresholdTheme.accentOchre.opacity(configuration.isPressed ? 0.6 : 0.36)
                            : .clear,
                        lineWidth: 1
                    )
            )
            .scaleEffect(isEnabled && configuration.isPressed ? 0.985 : 1.0)
            .animation(.easeOut(duration: 0.18), value: configuration.isPressed)
            .animation(.easeInOut(duration: 0.3), value: isEnabled)
    }
}
