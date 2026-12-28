import Foundation

public enum MetricsPeriod: String, CaseIterable, Identifiable, Sendable {
    case week
    case month

    public var id: String { rawValue }

    public var dayCount: Int {
        switch self {
        case .week: return 7
        case .month: return 30
        }
    }

    public var label: String {
        switch self {
        case .week: return "Semana"
        case .month: return "Mes"
        }
    }
}

public struct DailyMetricPoint: Identifiable, Equatable, Sendable {
    public let dayKey: String
    public let date: Date
    public let resisted: Int
    public let entered: Int

    public var id: String { dayKey }

    public init(dayKey: String, date: Date, resisted: Int, entered: Int) {
        self.dayKey = dayKey
        self.date = date
        self.resisted = resisted
        self.entered = entered
    }
}

public struct AppMetricRow: Identifiable, Equatable, Sendable {
    public let passKey: String
    public let appName: String
    public let resisted: Int
    public let entered: Int
    public let emergencyCount: Int
    public let resistanceRate: Double?
    public let estimatedMinutesUsed: Int

    public var id: String { passKey }

    public var totalAttempts: Int {
        resisted + entered
    }

    public init(
        passKey: String,
        appName: String,
        resisted: Int,
        entered: Int,
        emergencyCount: Int,
        resistanceRate: Double?,
        estimatedMinutesUsed: Int
    ) {
        self.passKey = passKey
        self.appName = appName
        self.resisted = resisted
        self.entered = entered
        self.emergencyCount = emergencyCount
        self.resistanceRate = resistanceRate
        self.estimatedMinutesUsed = estimatedMinutesUsed
    }
}

public struct MetricsSummary: Equatable, Sendable {
    public let period: MetricsPeriod
    public let startDate: Date
    public let endDate: Date
    public let resistedCount: Int
    public let enteredCount: Int
    public let emergencyCount: Int
    public let resistanceRate: Double?
    public let activeDaysCount: Int
    public let daysWithinLimits: Int
    public let estimatedMinutesUsed: Int
    public let dailySeries: [DailyMetricPoint]
    public let perAppBreakdown: [AppMetricRow]

    public init(
        period: MetricsPeriod,
        startDate: Date,
        endDate: Date,
        resistedCount: Int,
        enteredCount: Int,
        emergencyCount: Int,
        resistanceRate: Double?,
        activeDaysCount: Int,
        daysWithinLimits: Int,
        estimatedMinutesUsed: Int,
        dailySeries: [DailyMetricPoint],
        perAppBreakdown: [AppMetricRow]
    ) {
        self.period = period
        self.startDate = startDate
        self.endDate = endDate
        self.resistedCount = resistedCount
        self.enteredCount = enteredCount
        self.emergencyCount = emergencyCount
        self.resistanceRate = resistanceRate
        self.activeDaysCount = activeDaysCount
        self.daysWithinLimits = daysWithinLimits
        self.estimatedMinutesUsed = estimatedMinutesUsed
        self.dailySeries = dailySeries
        self.perAppBreakdown = perAppBreakdown
    }
}

public enum CalendarDayStatus: Equatable, Sendable {
    /// Day is after today.
    case future
    /// Day precedes the earliest tracked activity (or no events recorded yet).
    case noData
    /// Tracked day with zero emergencies and either 0 entries or resisted >= entered.
    case clean
    /// Tracked day within configured limits (zero emergencies), with entered > resisted.
    case balanced
    /// Tracked day with at least one emergency override past a daily cap (breaks streak).
    case exceeded

    public var keepsStreakAlive: Bool {
        self == .clean || self == .balanced
    }
}

public struct StreakSummary: Equatable, Sendable {
    public let currentStreakDays: Int
    public let bestStreakDays: Int
    public let totalTrackedDays: Int
    public let firstTrackedDay: Date?

    public init(
        currentStreakDays: Int,
        bestStreakDays: Int,
        totalTrackedDays: Int,
        firstTrackedDay: Date?
    ) {
        self.currentStreakDays = currentStreakDays
        self.bestStreakDays = bestStreakDays
        self.totalTrackedDays = totalTrackedDays
        self.firstTrackedDay = firstTrackedDay
    }
}

public struct MonthlyCalendarDay: Identifiable, Equatable, Sendable {
    public let dayKey: String
    public let date: Date
    public let dayNumber: Int
    public let isToday: Bool
    public let status: CalendarDayStatus
    public let resisted: Int
    public let entered: Int
    public let emergencyCount: Int
    public let estimatedMinutesUsed: Int

    public var id: String { dayKey }

    public init(
        dayKey: String,
        date: Date,
        dayNumber: Int,
        isToday: Bool,
        status: CalendarDayStatus,
        resisted: Int,
        entered: Int,
        emergencyCount: Int,
        estimatedMinutesUsed: Int
    ) {
        self.dayKey = dayKey
        self.date = date
        self.dayNumber = dayNumber
        self.isToday = isToday
        self.status = status
        self.resisted = resisted
        self.entered = entered
        self.emergencyCount = emergencyCount
        self.estimatedMinutesUsed = estimatedMinutesUsed
    }
}

public struct MonthlyCalendarData: Equatable, Sendable {
    public let monthStart: Date
    /// Number of blank slots before day 1 in a Monday-first 7-column calendar (0 = Mon ... 6 = Sun).
    public let leadingEmptySlots: Int
    public let days: [MonthlyCalendarDay]
    public let cleanDaysCount: Int
    public let withinLimitDaysCount: Int
    public let exceededDaysCount: Int

    public init(
        monthStart: Date,
        leadingEmptySlots: Int,
        days: [MonthlyCalendarDay],
        cleanDaysCount: Int,
        withinLimitDaysCount: Int,
        exceededDaysCount: Int
    ) {
        self.monthStart = monthStart
        self.leadingEmptySlots = leadingEmptySlots
        self.days = days
        self.cleanDaysCount = cleanDaysCount
        self.withinLimitDaysCount = withinLimitDaysCount
        self.exceededDaysCount = exceededDaysCount
    }
}

public enum MetricsCalculator: Sendable {
    private struct DayAccumulator {
        var resisted: Int = 0
        var entered: Int = 0
        var emergency: Int = 0
        var minutes: Int = 0
    }

    public static func summarize(
        events: [UsageEvent],
        period: MetricsPeriod,
        anchorDate: Date,
        calendar: Calendar = .current
    ) -> MetricsSummary {
        let endDay = calendar.startOfDay(for: anchorDate)
        let dayCount = period.dayCount
        let startDay = calendar.date(byAdding: .day, value: -(dayCount - 1), to: endDay) ?? endDay

        var dayDates: [(key: String, date: Date)] = []
        dayDates.reserveCapacity(dayCount)
        var validKeys = Set<String>()

        for offset in 0..<dayCount {
            if let d = calendar.date(byAdding: .day, value: offset, to: startDay) {
                let key = UsageLogStore.dayKey(for: d, calendar: calendar)
                dayDates.append((key, d))
                validKeys.insert(key)
            }
        }

        let windowEvents = events.filter { validKeys.contains($0.dayKey) }

        var resistedTotal = 0
        var enteredTotal = 0
        var emergencyTotal = 0
        var estimatedMinutesTotal = 0

        var perDayResisted: [String: Int] = [:]
        var perDayEntered: [String: Int] = [:]
        var perDayHasEvents = Set<String>()
        var perDayHasEmergency = Set<String>()

        struct AppAcc {
            var appName: String
            var resisted: Int = 0
            var entered: Int = 0
            var emergency: Int = 0
            var minutes: Int = 0
        }
        var perApp: [String: AppAcc] = [:]

        for event in windowEvents {
            perDayHasEvents.insert(event.dayKey)
            var acc = perApp[event.passKey] ?? AppAcc(appName: event.appName)
            acc.appName = event.appName

            if event.kind.countsAsResisted {
                resistedTotal += 1
                perDayResisted[event.dayKey, default: 0] += 1
                acc.resisted += 1
            }

            if event.kind.countsAsEntry {
                enteredTotal += 1
                perDayEntered[event.dayKey, default: 0] += 1
                acc.entered += 1

                if event.kind == .emergencyEntered {
                    emergencyTotal += 1
                    perDayHasEmergency.insert(event.dayKey)
                    acc.emergency += 1
                }

                let eventMinutes = estimatedMinutes(for: event)
                estimatedMinutesTotal += eventMinutes
                acc.minutes += eventMinutes
            }

            perApp[event.passKey] = acc
        }

        let totalAttempts = resistedTotal + enteredTotal
        let resistanceRate: Double? = totalAttempts > 0 ? Double(resistedTotal) / Double(totalAttempts) : nil

        let activeDaysCount = perDayHasEvents.count
        let daysWithinLimits = perDayHasEvents.subtracting(perDayHasEmergency).count

        let dailySeries = dayDates.map { item in
            DailyMetricPoint(
                dayKey: item.key,
                date: item.date,
                resisted: perDayResisted[item.key] ?? 0,
                entered: perDayEntered[item.key] ?? 0
            )
        }

        let perAppBreakdown = perApp.map { key, acc in
            let appTotal = acc.resisted + acc.entered
            let rate: Double? = appTotal > 0 ? Double(acc.resisted) / Double(appTotal) : nil
            return AppMetricRow(
                passKey: key,
                appName: acc.appName,
                resisted: acc.resisted,
                entered: acc.entered,
                emergencyCount: acc.emergency,
                resistanceRate: rate,
                estimatedMinutesUsed: acc.minutes
            )
        }
        .sorted { lhs, rhs in
            if lhs.totalAttempts != rhs.totalAttempts {
                return lhs.totalAttempts > rhs.totalAttempts
            }
            return lhs.appName.localizedCaseInsensitiveCompare(rhs.appName) == .orderedAscending
        }

        return MetricsSummary(
            period: period,
            startDate: startDay,
            endDate: endDay,
            resistedCount: resistedTotal,
            enteredCount: enteredTotal,
            emergencyCount: emergencyTotal,
            resistanceRate: resistanceRate,
            activeDaysCount: activeDaysCount,
            daysWithinLimits: daysWithinLimits,
            estimatedMinutesUsed: estimatedMinutesTotal,
            dailySeries: dailySeries,
            perAppBreakdown: perAppBreakdown
        )
    }

    public static func streakSummary(
        events: [UsageEvent],
        today: Date,
        calendar: Calendar = .current
    ) -> StreakSummary {
        let todayStart = calendar.startOfDay(for: today)
        let byDay = aggregateByDay(events: events)

        guard let firstDay = earliestTrackedDay(
            dayKeys: byDay.keys,
            todayStart: todayStart,
            calendar: calendar
        ) else {
            return StreakSummary(
                currentStreakDays: 0,
                bestStreakDays: 0,
                totalTrackedDays: 0,
                firstTrackedDay: nil
            )
        }

        var currentRun = 0
        var bestRun = 0
        var trackedCount = 0
        var cursor = firstDay
        let maxSteps = UsageLogStore.maxRetentionDays + 2

        while cursor <= todayStart, trackedCount < maxSteps {
            let key = UsageLogStore.dayKey(for: cursor, calendar: calendar)
            let emergencyCount = byDay[key]?.emergency ?? 0
            if emergencyCount > 0 {
                currentRun = 0
            } else {
                currentRun += 1
                bestRun = max(bestRun, currentRun)
            }
            trackedCount += 1
            guard let nextDay = calendar.date(byAdding: .day, value: 1, to: cursor) else {
                break
            }
            cursor = calendar.startOfDay(for: nextDay)
        }

        return StreakSummary(
            currentStreakDays: currentRun,
            bestStreakDays: bestRun,
            totalTrackedDays: trackedCount,
            firstTrackedDay: firstDay
        )
    }

    public static func monthlyCalendar(
        events: [UsageEvent],
        monthAnchor: Date,
        today: Date,
        calendar: Calendar = .current
    ) -> MonthlyCalendarData {
        let todayStart = calendar.startOfDay(for: today)
        let todayKey = UsageLogStore.dayKey(for: todayStart, calendar: calendar)
        let byDay = aggregateByDay(events: events)
        let firstTrackedDay = earliestTrackedDay(
            dayKeys: byDay.keys,
            todayStart: todayStart,
            calendar: calendar
        )

        let monthComps = calendar.dateComponents([.year, .month], from: monthAnchor)
        let monthStart = calendar.date(from: DateComponents(year: monthComps.year, month: monthComps.month, day: 1))
            .map { calendar.startOfDay(for: $0) }
            ?? calendar.startOfDay(for: monthAnchor)

        let weekday = calendar.component(.weekday, from: monthStart) // 1 = Sun, 2 = Mon ... 7 = Sat
        let leadingEmptySlots = (weekday + 5) % 7 // 0 = Mon ... 6 = Sun
        let dayRange = calendar.range(of: .day, in: .month, for: monthStart) ?? 1..<31

        var days: [MonthlyCalendarDay] = []
        days.reserveCapacity(dayRange.count)
        var cleanCount = 0
        var withinLimitCount = 0
        var exceededCount = 0

        for dayNumber in dayRange {
            guard let date = calendar.date(byAdding: .day, value: dayNumber - 1, to: monthStart) else {
                continue
            }
            let dayStart = calendar.startOfDay(for: date)
            let key = UsageLogStore.dayKey(for: dayStart, calendar: calendar)
            let acc = byDay[key] ?? DayAccumulator()

            let status: CalendarDayStatus
            if dayStart > todayStart {
                status = .future
            } else if let firstTrackedDay, dayStart >= firstTrackedDay {
                if acc.emergency > 0 {
                    status = .exceeded
                    exceededCount += 1
                } else if acc.entered == 0 || acc.resisted >= acc.entered {
                    status = .clean
                    cleanCount += 1
                    withinLimitCount += 1
                } else {
                    status = .balanced
                    withinLimitCount += 1
                }
            } else {
                status = .noData
            }

            days.append(
                MonthlyCalendarDay(
                    dayKey: key,
                    date: dayStart,
                    dayNumber: dayNumber,
                    isToday: key == todayKey,
                    status: status,
                    resisted: acc.resisted,
                    entered: acc.entered,
                    emergencyCount: acc.emergency,
                    estimatedMinutesUsed: acc.minutes
                )
            )
        }

        return MonthlyCalendarData(
            monthStart: monthStart,
            leadingEmptySlots: leadingEmptySlots,
            days: days,
            cleanDaysCount: cleanCount,
            withinLimitDaysCount: withinLimitCount,
            exceededDaysCount: exceededCount
        )
    }

    // MARK: - Private Helpers

    private static func estimatedMinutes(for event: UsageEvent) -> Int {
        if let measured = event.measuredDurationSeconds {
            return max(0, Int(round(Double(measured) / 60.0)))
        }
        return max(0, event.passMinutesGranted ?? 0)
    }

    private static func aggregateByDay(events: [UsageEvent]) -> [String: DayAccumulator] {
        var map: [String: DayAccumulator] = [:]
        for event in events {
            var acc = map[event.dayKey] ?? DayAccumulator()
            if event.kind.countsAsResisted {
                acc.resisted += 1
            }
            if event.kind.countsAsEntry {
                acc.entered += 1
                if event.kind == .emergencyEntered {
                    acc.emergency += 1
                }
                acc.minutes += estimatedMinutes(for: event)
            }
            map[event.dayKey] = acc
        }
        return map
    }

    private static func earliestTrackedDay(
        dayKeys: Dictionary<String, DayAccumulator>.Keys,
        todayStart: Date,
        calendar: Calendar
    ) -> Date? {
        let parsedEarliest = dayKeys
            .compactMap { key -> Date? in
                guard let parsed = date(fromDayKey: key, calendar: calendar) else {
                    return nil
                }
                let start = calendar.startOfDay(for: parsed)
                return start <= todayStart ? start : nil
            }
            .min()
        guard let parsedEarliest else {
            return nil
        }
        let retentionFloor = calendar.date(
            byAdding: .day,
            value: -UsageLogStore.maxRetentionDays,
            to: todayStart
        ) ?? parsedEarliest
        return max(parsedEarliest, calendar.startOfDay(for: retentionFloor))
    }

    private static func date(fromDayKey key: String, calendar: Calendar) -> Date? {
        let parts = key.split(separator: "-")
        guard parts.count == 3,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2])
        else {
            return nil
        }
        return calendar.date(from: DateComponents(year: year, month: month, day: day))
    }
}
