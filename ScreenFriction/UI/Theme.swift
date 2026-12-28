import SwiftUI
import UIKit

public extension AppAppearance {
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

public enum ThresholdTheme {
    private static func adaptive(
        light: (CGFloat, CGFloat, CGFloat, CGFloat),
        dark: (CGFloat, CGFloat, CGFloat, CGFloat)
    ) -> Color {
        Color(uiColor: UIColor { traits in
            let c = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: c.0 / 255.0, green: c.1 / 255.0, blue: c.2 / 255.0, alpha: c.3)
        })
    }

    // Surfaces & Borders
    public static let bgCanvas = adaptive(
        light: (245, 243, 236, 1.0),
        dark: (17, 18, 14, 1.0)
    )
    public static let bgCard = adaptive(
        light: (255, 255, 255, 1.0),
        dark: (28, 30, 25, 1.0)
    )
    public static let bgCardElevated = adaptive(
        light: (236, 233, 223, 1.0),
        dark: (34, 37, 31, 1.0)
    )
    public static let borderHairline = adaptive(
        light: (26, 28, 22, 0.10),
        dark: (234, 232, 223, 0.08)
    )
    public static let borderPerforation = adaptive(
        light: (26, 28, 22, 0.18),
        dark: (234, 232, 223, 0.14)
    )

    // Ink
    public static let inkPrimary = adaptive(
        light: (26, 28, 22, 1.0),
        dark: (234, 232, 223, 1.0)
    )
    public static let inkSecondary = adaptive(
        light: (85, 88, 77, 1.0),
        dark: (141, 142, 132, 1.0)
    )
    public static let inkMuted = adaptive(
        light: (102, 105, 93, 1.0),
        dark: (109, 111, 101, 1.0)
    )

    // Accents (WCAG-verified for both Light and Dark)
    public static let accentSage = adaptive(
        light: (78, 103, 61, 1.0),
        dark: (156, 175, 136, 1.0)
    )
    public static let accentSageBright = adaptive(
        light: (63, 85, 48, 1.0),
        dark: (180, 198, 160, 1.0)
    )
    public static let accentSageInk = adaptive(
        light: (247, 246, 241, 1.0),
        dark: (20, 22, 18, 1.0)
    )
    public static let accentTerracotta = adaptive(
        light: (158, 71, 47, 1.0),
        dark: (200, 125, 102, 1.0)
    )
    public static let accentOchre = adaptive(
        light: (126, 92, 23, 1.0),
        dark: (201, 167, 98, 1.0)
    )

    // Emblem Tones
    public static let emblemWashTop = adaptive(
        light: (78, 103, 61, 0.88),
        dark: (177, 194, 157, 0.92)
    )
    public static let emblemWashBottom = adaptive(
        light: (98, 124, 78, 0.28),
        dark: (135, 153, 118, 0.34)
    )
    public static let emblemLine = adaptive(
        light: (74, 98, 57, 1.0),
        dark: (188, 202, 168, 1.0)
    )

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

    public static func durationSeconds(_ seconds: Int) -> String {
        let clamped = max(0, seconds)
        if clamped < 60 {
            return "\(clamped) s"
        }
        let minutes = clamped / 60
        let remSeconds = clamped % 60
        if remSeconds == 0 {
            return "\(minutes) min"
        }
        return "\(minutes) min \(remSeconds) s"
    }

    public static func countdownDisplay(seconds: Int) -> String {
        let clamped = max(0, seconds)
        if clamped < 60 {
            return String(format: "%02d", clamped)
        }
        let minutes = clamped / 60
        let remSeconds = clamped % 60
        return String(format: "%02d:%02d", minutes, remSeconds)
    }

    public static func durationMinutes(_ minutes: Int) -> String {
        let clamped = max(0, minutes)
        if clamped < 60 {
            return "\(clamped) min"
        }
        let hours = clamped / 60
        let remMinutes = clamped % 60
        if remMinutes == 0 {
            return "\(hours) h"
        }
        return "\(hours) h \(remMinutes) min"
    }

    public static func shortDurationMinutes(_ minutes: Int) -> String {
        let clamped = max(0, minutes)
        if clamped < 60 {
            return "\(clamped)m"
        }
        let hours = clamped / 60
        let remMinutes = clamped % 60
        if remMinutes == 0 {
            return "\(hours)h"
        }
        return "\(hours)h \(remMinutes)m"
    }

    public static func timeOfDay(_ date: Date, calendar: Calendar = .current) -> String {
        let hour = calendar.component(.hour, from: date)
        let minute = calendar.component(.minute, from: date)
        return String(format: "%02d:%02d", hour, minute)
    }

    public static func remainingClock(seconds: Int) -> String {
        let clamped = max(0, seconds)
        let hours = clamped / 3600
        let minutes = (clamped % 3600) / 60
        let secs = clamped % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%02d:%02d", minutes, secs)
    }

    public static func defaultsSummary(for defaults: GlobalRuleDefaults) -> String {
        let norm = defaults.normalized()
        var hold = durationSeconds(norm.baseHoldSeconds)
        if norm.progressiveStepSeconds > 0 {
            hold += " (+\(durationSeconds(norm.progressiveStepSeconds)))"
        }
        var parts: [String] = [hold, "pase \(norm.passMinutes) min"]
        if norm.cooldownMinutes > 0 {
            parts.append("enfriamiento \(durationMinutes(norm.cooldownMinutes))")
        }
        if let limit = norm.dailyEntryLimit {
            parts.append("\(limit)/día")
        }
        if norm.overtimeAlertEnabled {
            parts.append("aviso \(norm.overtimeAlertMinutes) min")
        }
        return parts.joined(separator: " · ")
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
    @Environment(\.colorScheme) private var colorScheme

    public init() {}

    public var body: some View {
        ZStack {
            ThresholdTheme.bgCanvas
            RadialGradient(
                colors: [
                    ThresholdTheme.accentSage.opacity(colorScheme == .dark ? 0.09 : 0.11),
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
    public let allowsTruncation: Bool

    public init(
        _ text: String,
        tint: Color = ThresholdTheme.accentSage,
        allowsTruncation: Bool = false
    ) {
        self.text = text
        self.tint = tint
        self.allowsTruncation = allowsTruncation
    }

    public var body: some View {
        pillText
            .font(.system(size: 11, weight: .semibold))
            .tracking(0.6)
            .monospacedDigit()
            .lineLimit(1)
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

    @ViewBuilder
    private var pillText: some View {
        if allowsTruncation {
            Text(text)
                .minimumScaleFactor(0.82)
                .truncationMode(.tail)
        } else {
            Text(text)
                .fixedSize(horizontal: true, vertical: false)
        }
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
        HStack(spacing: 12) {
            Text(title.uppercased())
                .font(ThresholdTheme.microLabelFont())
                .tracking(1.6)
                .foregroundStyle(ThresholdTheme.inkSecondary)

            Spacer()

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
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
                            ? ThresholdTheme.accentOchre.opacity(configuration.isPressed ? 0.16 : 0.09)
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

public struct TerracottaActionButtonStyle: ButtonStyle {
    public let isEnabled: Bool

    public init(isEnabled: Bool) {
        self.isEnabled = isEnabled
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15.5, weight: .semibold))
            .foregroundStyle(isEnabled ? ThresholdTheme.accentTerracotta : ThresholdTheme.inkMuted.opacity(0.65))
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, 18)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        isEnabled
                            ? ThresholdTheme.accentTerracotta.opacity(configuration.isPressed ? 0.20 : 0.12)
                            : ThresholdTheme.bgCardElevated.opacity(0.8)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(
                        isEnabled
                            ? ThresholdTheme.accentTerracotta.opacity(configuration.isPressed ? 0.55 : 0.34)
                            : ThresholdTheme.borderHairline,
                        lineWidth: 1
                    )
            )
            .scaleEffect(isEnabled && configuration.isPressed ? 0.985 : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}
