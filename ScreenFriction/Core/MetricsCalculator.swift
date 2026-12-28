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

public enum MetricsCalculator: Sendable {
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

                let eventMinutes: Int
                if let measured = event.measuredDurationSeconds {
                    eventMinutes = max(0, Int(round(Double(measured) / 60.0)))
                } else {
                    eventMinutes = max(0, event.passMinutesGranted ?? 0)
                }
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
}
