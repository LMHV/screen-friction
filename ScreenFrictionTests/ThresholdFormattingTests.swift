import XCTest
@testable import ScreenFriction

final class ThresholdFormattingTests: XCTestCase {
    func testDefaultsSummaryFormatsDefaultValues() {
        let defaults = GlobalRuleDefaults()
        XCTAssertEqual(
            ThresholdFormatting.defaultsSummary(for: defaults),
            "10 s (+5 s) · pase 5 min · aviso 5 min"
        )
    }

    func testDefaultsSummaryOmitsProgressiveStepAndOvertimeWhenDisabledAndIncludesDailyLimit() {
        let defaults = GlobalRuleDefaults(
            baseHoldSeconds: 90,
            progressiveStepSeconds: 0,
            maxHoldSeconds: 300,
            passMinutes: 15,
            dailyEntryLimit: 8,
            overtimeAlertEnabled: false,
            overtimeAlertMinutes: 10
        )
        XCTAssertEqual(
            ThresholdFormatting.defaultsSummary(for: defaults),
            "1 min 30 s · pase 15 min · 8/día"
        )
    }

    func testDefaultsSummaryNormalizesOutOfBoundsValues() {
        let raw = GlobalRuleDefaults(
            baseHoldSeconds: 999,
            progressiveStepSeconds: 999,
            maxHoldSeconds: 999,
            passMinutes: 120,
            dailyEntryLimit: 250,
            overtimeAlertEnabled: true,
            overtimeAlertMinutes: 180
        )
        XCTAssertEqual(
            ThresholdFormatting.defaultsSummary(for: raw),
            "2 min (+5 min) · pase 60 min · 100/día · aviso 60 min"
        )
    }

    func testDefaultsSummaryNormalizesLowerBoundValues() {
        let raw = GlobalRuleDefaults(
            baseHoldSeconds: 0,
            progressiveStepSeconds: -5,
            maxHoldSeconds: 0,
            passMinutes: 0,
            dailyEntryLimit: 0,
            overtimeAlertEnabled: true,
            overtimeAlertMinutes: 0
        )
        XCTAssertEqual(
            ThresholdFormatting.defaultsSummary(for: raw),
            "1 s · pase 1 min · 1/día · aviso 1 min"
        )
    }

    func testMainTabCasesAreDistinct() {
        let tabs: Set<MainTab> = [.today, .rules, .metrics, .settings]
        XCTAssertEqual(tabs.count, 4)
    }

    func testCooldownFormattingAndDefaultsSummaryWithCooldown() {
        XCTAssertEqual(ThresholdFormatting.durationMinutes(0), "0 min")
        XCTAssertEqual(ThresholdFormatting.durationMinutes(15), "15 min")
        XCTAssertEqual(ThresholdFormatting.durationMinutes(60), "1 h")
        XCTAssertEqual(ThresholdFormatting.durationMinutes(90), "1 h 30 min")
        XCTAssertEqual(ThresholdFormatting.shortDurationMinutes(45), "45m")
        XCTAssertEqual(ThresholdFormatting.shortDurationMinutes(120), "2h")
        XCTAssertEqual(ThresholdFormatting.shortDurationMinutes(75), "1h 15m")
        XCTAssertEqual(ThresholdFormatting.remainingClock(seconds: 75), "01:15")
        XCTAssertEqual(ThresholdFormatting.remainingClock(seconds: 3665), "1:01:05")

        let defaults = GlobalRuleDefaults(
            baseHoldSeconds: 10,
            progressiveStepSeconds: 5,
            passMinutes: 5,
            cooldownMinutes: 15,
            overtimeAlertEnabled: true,
            overtimeAlertMinutes: 5
        )
        XCTAssertEqual(
            ThresholdFormatting.defaultsSummary(for: defaults),
            "10 s (+5 s) · pase 5 min · enfriamiento 15 min · aviso 5 min"
        )
    }

    func testAppBuildInfoDisplayLabelHandlesSHAAndWhitespaceCleanly() {
        let withSHA = AppBuildInfo(version: "2.6.0", build: "9", commitSHA: "a1b2c3d")
        XCTAssertEqual(withSHA.displayLabel, "ScreenFriction · v2.6.0 (9 · a1b2c3d)")

        let withoutSHA = AppBuildInfo(version: "2.6.0", build: "9", commitSHA: nil)
        XCTAssertEqual(withoutSHA.displayLabel, "ScreenFriction · v2.6.0 (9)")

        let blankSHA = AppBuildInfo(version: " 2.6.0 ", build: " 9 ", commitSHA: "   ")
        XCTAssertNil(blankSHA.commitSHA)
        XCTAssertEqual(blankSHA.displayLabel, "ScreenFriction · v2.6.0 (9)")

        let fallback = AppBuildInfo(version: "", build: " ", commitSHA: "")
        XCTAssertEqual(fallback.displayLabel, "ScreenFriction · v0.0.0 (0)")
    }

    func testRecentTimestampFormatsTodayYesterdayAndOlderDates() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 15, minute: 30))!
        let earlierToday = cal.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 9, minute: 5))!
        let yesterday = cal.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 22, minute: 14))!
        let older = cal.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 8, minute: 3))!

        XCTAssertEqual(ThresholdFormatting.recentTimestamp(earlierToday, now: now, calendar: cal), "Hoy 09:05")
        XCTAssertEqual(ThresholdFormatting.recentTimestamp(yesterday, now: now, calendar: cal), "Ayer 22:14")
        XCTAssertEqual(ThresholdFormatting.recentTimestamp(older, now: now, calendar: cal), "07/12 08:03")
    }
}
