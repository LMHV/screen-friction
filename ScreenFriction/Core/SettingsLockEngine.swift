import Foundation

public enum SettingsUnlockReason: Equatable, Sendable {
    case scheduledWindow(endsAt: Date?)
    case cooldownWindow(until: Date)
}

public enum SettingsLockState: Equatable, Sendable {
    case disabled
    case unlocked(reason: SettingsUnlockReason)
    case cooldownReady
    case locked(nextScheduledWindow: Date?, pendingUnlockAt: Date?)

    public var isModificationAllowed: Bool {
        switch self {
        case .disabled, .unlocked:
            return true
        case .cooldownReady, .locked:
            return false
        }
    }
}

public enum SettingsLockEngine: Sendable {
    public static func state(
        for rawLock: SettingsLockConfig,
        at now: Date,
        calendar: Calendar = .current
    ) -> SettingsLockState {
        let lock = rawLock.normalized()
        guard lock.isEnabled else {
            return .disabled
        }

        // 1. Active scheduled window unlocks automatically
        if lock.supportsScheduledWindow, isInScheduledWindow(lock, at: now, calendar: calendar) {
            let endsAt = currentScheduledWindowEnd(lock, at: now, calendar: calendar)
            return .unlocked(reason: .scheduledWindow(endsAt: endsAt))
        }

        // 2. Active temporary cooldown unlock window (strictly now < unlockedUntil)
        if lock.supportsCooldown, let until = lock.unlockedUntil, now < until {
            return .unlocked(reason: .cooldownWindow(until: until))
        }

        // 3. Cooldown finished and awaiting explicit user activation
        if lock.supportsCooldown, let readyAt = lock.pendingUnlockAt {
            if now >= readyAt {
                return .cooldownReady
            }
            let nextWindow = lock.supportsScheduledWindow
                ? nextScheduledWindowStart(lock, from: now, calendar: calendar)
                : nil
            return .locked(nextScheduledWindow: nextWindow, pendingUnlockAt: readyAt)
        }

        // 4. Locked
        let nextWindow = lock.supportsScheduledWindow
            ? nextScheduledWindowStart(lock, from: now, calendar: calendar)
            : nil
        return .locked(nextScheduledWindow: nextWindow, pendingUnlockAt: nil)
    }

    public static func isInScheduledWindow(
        _ rawLock: SettingsLockConfig,
        at now: Date,
        calendar: Calendar = .current
    ) -> Bool {
        let lock = rawLock.normalized()
        guard lock.isEnabled, lock.supportsScheduledWindow else { return false }

        let weekday = calendar.component(.weekday, from: now)
        let yesterdayWeekday = weekday == 1 ? 7 : weekday - 1
        let minuteOfDay = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)

        if lock.startMinuteOfDay == lock.endMinuteOfDay {
            return lock.weekdays.contains(weekday)
        }

        if lock.startMinuteOfDay < lock.endMinuteOfDay {
            return lock.weekdays.contains(weekday)
                && minuteOfDay >= lock.startMinuteOfDay
                && minuteOfDay < lock.endMinuteOfDay
        }

        // Overnight window (e.g. 23:00 -> 01:00)
        if minuteOfDay >= lock.startMinuteOfDay {
            return lock.weekdays.contains(weekday)
        }
        if minuteOfDay < lock.endMinuteOfDay {
            return lock.weekdays.contains(yesterdayWeekday)
        }
        return false
    }

    public static func currentScheduledWindowEnd(
        _ rawLock: SettingsLockConfig,
        at now: Date,
        calendar: Calendar = .current
    ) -> Date? {
        let lock = rawLock.normalized()
        guard isInScheduledWindow(lock, at: now, calendar: calendar) else { return nil }
        if lock.startMinuteOfDay == lock.endMinuteOfDay {
            return nil
        }

        let startOfToday = calendar.startOfDay(for: now)
        if lock.startMinuteOfDay < lock.endMinuteOfDay {
            return wallClockDate(on: startOfToday, minuteOfDay: lock.endMinuteOfDay, calendar: calendar)
        }

        // Overnight
        let minuteOfDay = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        if minuteOfDay >= lock.startMinuteOfDay {
            guard let startOfTomorrow = calendar.date(byAdding: .day, value: 1, to: startOfToday) else {
                return nil
            }
            return wallClockDate(on: startOfTomorrow, minuteOfDay: lock.endMinuteOfDay, calendar: calendar)
        }
        return wallClockDate(on: startOfToday, minuteOfDay: lock.endMinuteOfDay, calendar: calendar)
    }

    public static func nextScheduledWindowStart(
        _ rawLock: SettingsLockConfig,
        from now: Date,
        calendar: Calendar = .current
    ) -> Date? {
        let lock = rawLock.normalized()
        guard lock.isEnabled, lock.supportsScheduledWindow else { return nil }

        let startOfToday = calendar.startOfDay(for: now)
        for dayOffset in 0...7 {
            guard let dayStart = calendar.date(byAdding: .day, value: dayOffset, to: startOfToday) else {
                continue
            }
            let weekday = calendar.component(.weekday, from: dayStart)
            guard lock.weekdays.contains(weekday) else { continue }

            let candidate: Date?
            if lock.startMinuteOfDay == lock.endMinuteOfDay {
                candidate = dayStart
            } else {
                candidate = wallClockDate(on: dayStart, minuteOfDay: lock.startMinuteOfDay, calendar: calendar)
            }

            if let candidate, candidate > now {
                return candidate
            }
        }
        return nil
    }

    private static func wallClockDate(
        on dayStart: Date,
        minuteOfDay: Int,
        calendar: Calendar
    ) -> Date? {
        var components = calendar.dateComponents([.year, .month, .day], from: dayStart)
        components.hour = minuteOfDay / 60
        components.minute = minuteOfDay % 60
        components.second = 0
        return calendar.date(from: components)
    }
}
