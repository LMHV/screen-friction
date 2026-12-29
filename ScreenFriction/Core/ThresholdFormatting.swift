import Foundation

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

    public static func recentTimestamp(
        _ date: Date,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> String {
        let time = timeOfDay(date, calendar: calendar)
        if calendar.isDate(date, inSameDayAs: now) {
            return "Hoy \(time)"
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(date, inSameDayAs: yesterday)
        {
            return "Ayer \(time)"
        }
        let day = calendar.component(.day, from: date)
        let month = calendar.component(.month, from: date)
        return String(format: "%02d/%02d %@", day, month, time)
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
