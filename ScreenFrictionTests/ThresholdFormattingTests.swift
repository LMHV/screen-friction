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
}
