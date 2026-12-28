import XCTest
@testable import ScreenFriction

final class MetricsCalculatorTests: XCTestCase {
    private static func utcCalendar() -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }

    private static func utcDate(year: Int, month: Int, day: Int, hour: Int = 12) -> Date {
        utcCalendar().date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    func testEmptyEventsProduceZeroFilledDailySeriesAndNilResistanceRate() {
        let cal = Self.utcCalendar()
        let anchor = Self.utcDate(year: 2026, month: 12, day: 28)

        let week = MetricsCalculator.summarize(events: [], period: .week, anchorDate: anchor, calendar: cal)
        XCTAssertEqual(week.dailySeries.count, 7)
        XCTAssertEqual(week.resistedCount, 0)
        XCTAssertEqual(week.enteredCount, 0)
        XCTAssertEqual(week.emergencyCount, 0)
        XCTAssertNil(week.resistanceRate)
        XCTAssertEqual(week.activeDaysCount, 0)
        XCTAssertEqual(week.daysWithinLimits, 0)
        XCTAssertEqual(week.estimatedMinutesUsed, 0)
        XCTAssertTrue(week.perAppBreakdown.isEmpty)

        let month = MetricsCalculator.summarize(events: [], period: .month, anchorDate: anchor, calendar: cal)
        XCTAssertEqual(month.dailySeries.count, 30)
    }

    func testSummarizesEventsAcrossMonthBoundaryRespectsLimitsAndPrefersMeasuredMinutes() {
        let cal = Self.utcCalendar()
        // Anchor: Jan 3, 2027 -> 7d window covers Dec 28, 2026 .. Jan 3, 2027
        let anchor = Self.utcDate(year: 2027, month: 1, day: 3)
        let dec27Outside = Self.utcDate(year: 2026, month: 12, day: 27)
        let dec29 = Self.utcDate(year: 2026, month: 12, day: 29)
        let jan02 = Self.utcDate(year: 2027, month: 1, day: 2)
        let jan03 = Self.utcDate(year: 2027, month: 1, day: 3)

        func ev(
            date: Date,
            passKey: String,
            appName: String,
            kind: UsageEventKind,
            passMinutes: Int? = nil,
            measuredSeconds: Int? = nil
        ) -> UsageEvent {
            UsageEvent(
                timestamp: date,
                dayKey: UsageLogStore.dayKey(for: date, calendar: cal),
                passKey: passKey,
                appName: appName,
                kind: kind,
                holdSecondsWaited: 10,
                passMinutesGranted: passMinutes,
                measuredDurationSeconds: measuredSeconds
            )
        }

        let events: [UsageEvent] = [
            // Outside window (should be ignored)
            ev(date: dec27Outside, passKey: "binance", appName: "Binance", kind: .entered, passMinutes: 5),
            // Dec 29: 2 resisted (1 blockedByCap + 1 resisted), 1 entered with measured 180s (3 min) -> within limits
            ev(date: dec29, passKey: "binance", appName: "Binance", kind: .resisted),
            ev(date: dec29, passKey: "binance", appName: "Binance", kind: .blockedByCap),
            ev(date: dec29, passKey: "binance", appName: "Binance", kind: .entered, passMinutes: 5, measuredSeconds: 180),
            // Jan 2: 1 blockedBySchedule -> within limits
            ev(date: jan02, passKey: "instagram", appName: "Instagram", kind: .blockedBySchedule),
            // Jan 3: 1 emergencyEntered (5 min pass, no measured seconds -> 5 min) -> NOT within limits
            ev(date: jan03, passKey: "instagram", appName: "Instagram", kind: .emergencyEntered, passMinutes: 5),
        ]

        let summary = MetricsCalculator.summarize(events: events, period: .week, anchorDate: anchor, calendar: cal)

        XCTAssertEqual(summary.dailySeries.count, 7)
        XCTAssertEqual(summary.dailySeries.first?.dayKey, "2026-12-28")
        XCTAssertEqual(summary.dailySeries.last?.dayKey, "2027-01-03")

        XCTAssertEqual(summary.resistedCount, 3)
        XCTAssertEqual(summary.enteredCount, 2)
        XCTAssertEqual(summary.emergencyCount, 1)
        XCTAssertEqual(summary.resistanceRate ?? -1, 0.6, accuracy: 0.0001)
        XCTAssertEqual(summary.activeDaysCount, 3)
        XCTAssertEqual(summary.daysWithinLimits, 2)
        XCTAssertEqual(summary.estimatedMinutesUsed, 8) // 3 min measured + 5 min pass fallback

        // Per-app sorted descending by total attempts: Binance (3) before Instagram (2)
        XCTAssertEqual(summary.perAppBreakdown.map(\.passKey), ["binance", "instagram"])
        XCTAssertEqual(summary.perAppBreakdown[0].resisted, 2)
        XCTAssertEqual(summary.perAppBreakdown[0].entered, 1)
        XCTAssertEqual(summary.perAppBreakdown[0].estimatedMinutesUsed, 3)
        XCTAssertEqual(summary.perAppBreakdown[1].resisted, 1)
        XCTAssertEqual(summary.perAppBreakdown[1].entered, 1)
        XCTAssertEqual(summary.perAppBreakdown[1].emergencyCount, 1)
        XCTAssertEqual(summary.perAppBreakdown[1].estimatedMinutesUsed, 5)
    }

    func testStreakSummaryTracksZeroOpenDaysResetsOnEmergencyAndHandlesEmpty() {
        let cal = Self.utcCalendar()
        let today = Self.utcDate(year: 2026, month: 12, day: 28)

        let empty = MetricsCalculator.streakSummary(events: [], today: today, calendar: cal)
        XCTAssertEqual(empty.currentStreakDays, 0)
        XCTAssertEqual(empty.bestStreakDays, 0)
        XCTAssertEqual(empty.totalTrackedDays, 0)
        XCTAssertNil(empty.firstTrackedDay)

        func ev(day: Int, kind: UsageEventKind) -> UsageEvent {
            let d = Self.utcDate(year: 2026, month: 12, day: day)
            return UsageEvent(
                timestamp: d,
                dayKey: UsageLogStore.dayKey(for: d, calendar: cal),
                passKey: "binance",
                appName: "Binance",
                kind: kind,
                holdSecondsWaited: 10
            )
        }

        // Tracked from Dec 20 through Dec 28 (9 days):
        // Dec 20..23 = 4 clean days (21 & 22 have 0 events -> keep streak alive!)
        // Dec 24 = emergencyEntered -> breaks streak (best = 4)
        // Dec 25..28 = 4 days (Dec 26 has 0 events, Dec 27 blockedByCooldown) -> current = 4, best = 4
        let events = [
            ev(day: 20, kind: .resisted),
            ev(day: 23, kind: .entered),
            ev(day: 24, kind: .emergencyEntered),
            ev(day: 25, kind: .resisted),
            ev(day: 27, kind: .blockedByCooldown),
        ]
        let summary = MetricsCalculator.streakSummary(events: events, today: today, calendar: cal)
        XCTAssertEqual(summary.totalTrackedDays, 9)
        XCTAssertEqual(summary.currentStreakDays, 4)
        XCTAssertEqual(summary.bestStreakDays, 4)
        XCTAssertEqual(summary.firstTrackedDay, Self.utcDate(year: 2026, month: 12, day: 20, hour: 0))

        // Emergency on today resets current streak to 0 while keeping bestStreakDays = 4
        let brokenToday = MetricsCalculator.streakSummary(
            events: events + [ev(day: 28, kind: .emergencyEntered)],
            today: today,
            calendar: cal
        )
        XCTAssertEqual(brokenToday.currentStreakDays, 0)
        XCTAssertEqual(brokenToday.bestStreakDays, 4)
    }

    func testMonthlyCalendarLeadingSlotsStatusesAndBlockedByCooldown() {
        let cal = Self.utcCalendar()
        // Dec 2026: Dec 1 is Tuesday -> Monday-first leadingEmptySlots == 1
        let today = Self.utcDate(year: 2026, month: 12, day: 28)

        func ev(day: Int, kind: UsageEventKind, passMinutes: Int? = nil) -> UsageEvent {
            let d = Self.utcDate(year: 2026, month: 12, day: day)
            return UsageEvent(
                timestamp: d,
                dayKey: UsageLogStore.dayKey(for: d, calendar: cal),
                passKey: "binance",
                appName: "Binance",
                kind: kind,
                holdSecondsWaited: 10,
                passMinutesGranted: passMinutes
            )
        }

        let events = [
            // Dec 24: clean (1 blockedByCooldown -> counts as resisted, 0 entries)
            ev(day: 24, kind: .blockedByCooldown),
            // Dec 25: 0 events -> still clean because tracked since Dec 24
            // Dec 26: balanced (2 entered > 1 resisted, 0 emergency)
            ev(day: 26, kind: .resisted),
            ev(day: 26, kind: .entered, passMinutes: 5),
            ev(day: 26, kind: .entered, passMinutes: 5),
            // Dec 27: exceeded (emergencyEntered)
            ev(day: 27, kind: .emergencyEntered, passMinutes: 5),
            // Dec 28 (today): clean (1 resisted, 1 entered -> resisted >= entered)
            ev(day: 28, kind: .resisted),
            ev(day: 28, kind: .entered, passMinutes: 5),
        ]

        let dec = MetricsCalculator.monthlyCalendar(
            events: events,
            monthAnchor: today,
            today: today,
            calendar: cal
        )

        XCTAssertEqual(dec.leadingEmptySlots, 1) // Dec 1, 2026 is Tuesday
        XCTAssertEqual(dec.days.count, 31)
        XCTAssertEqual(dec.days[22].status, .noData)     // Dec 23 (before Dec 24)
        XCTAssertEqual(dec.days[23].status, .clean)      // Dec 24
        XCTAssertEqual(dec.days[23].resisted, 1)
        XCTAssertEqual(dec.days[24].status, .clean)      // Dec 25 (0 opens)
        XCTAssertEqual(dec.days[25].status, .balanced)   // Dec 26
        XCTAssertEqual(dec.days[25].estimatedMinutesUsed, 10)
        XCTAssertEqual(dec.days[26].status, .exceeded)   // Dec 27
        XCTAssertEqual(dec.days[26].emergencyCount, 1)
        XCTAssertEqual(dec.days[27].status, .clean)      // Dec 28 (today)
        XCTAssertTrue(dec.days[27].isToday)
        XCTAssertEqual(dec.days[28].status, .future)     // Dec 29
        XCTAssertEqual(dec.cleanDaysCount, 3)            // Dec 24, 25, 28
        XCTAssertEqual(dec.withinLimitDaysCount, 4)      // Dec 24, 25, 26, 28
        XCTAssertEqual(dec.exceededDaysCount, 1)         // Dec 27

        // Feb 2026 starts on Sunday -> leadingEmptySlots == 6, 28 days
        let feb = MetricsCalculator.monthlyCalendar(
            events: events,
            monthAnchor: Self.utcDate(year: 2026, month: 2, day: 15),
            today: today,
            calendar: cal
        )
        XCTAssertEqual(feb.leadingEmptySlots, 6)
        XCTAssertEqual(feb.days.count, 28)

        // Leap year Feb 2028 -> 29 days, starts Tuesday (leadingEmptySlots == 1)
        let feb2028 = MetricsCalculator.monthlyCalendar(
            events: [],
            monthAnchor: Self.utcDate(year: 2028, month: 2, day: 10),
            today: Self.utcDate(year: 2028, month: 2, day: 29),
            calendar: cal
        )
        XCTAssertEqual(feb2028.leadingEmptySlots, 1)
        XCTAssertEqual(feb2028.days.count, 29)
    }

    func testStreaksSurviveDSTTransitionAndMalformedDayKeys() {
        var nyCal = Calendar(identifier: .gregorian)
        nyCal.timeZone = TimeZone(identifier: "America/New_York")!
        // 2026 US Spring Forward is Sun March 8, 2026 (23-hour day)
        let mar6 = nyCal.date(from: DateComponents(year: 2026, month: 3, day: 6, hour: 12))!
        let mar10 = nyCal.date(from: DateComponents(year: 2026, month: 3, day: 10, hour: 12))!

        let events = [
            UsageEvent(
                timestamp: mar6,
                dayKey: "corrupt-key",
                passKey: "binance",
                appName: "Binance",
                kind: .resisted,
                holdSecondsWaited: 10
            ),
            UsageEvent(
                timestamp: mar6,
                dayKey: UsageLogStore.dayKey(for: mar6, calendar: nyCal),
                passKey: "binance",
                appName: "Binance",
                kind: .resisted,
                holdSecondsWaited: 10
            ),
        ]

        // March 6, 7, 8 (23h DST), 9, 10 => 5 consecutive days! Corrupt key ignored cleanly.
        let streak = MetricsCalculator.streakSummary(events: events, today: mar10, calendar: nyCal)
        XCTAssertEqual(streak.currentStreakDays, 5)
        XCTAssertEqual(streak.bestStreakDays, 5)
        XCTAssertEqual(streak.totalTrackedDays, 5)
    }
}
