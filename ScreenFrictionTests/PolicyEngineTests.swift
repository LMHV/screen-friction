import XCTest
@testable import ScreenFriction

final class PolicyEngineTests: XCTestCase {
    private static func utcCalendar() -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }

    private static func utcDate(year: Int, month: Int, day: Int, hour: Int, minute: Int) -> Date {
        utcCalendar().date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    func testDisabledAppRuleAllowsSilently() {
        var config = ScreenFrictionConfig.initialSeed()
        config.apps[0].isEnabled = false

        let decision = PolicyEngine.evaluate(
            appName: "Binance",
            config: config,
            hasActivePass: false,
            entriesTodayForApp: 0,
            entriesTodayForGroup: 0,
            now: Self.utcDate(year: 2026, month: 12, day: 28, hour: 12, minute: 0),
            calendar: Self.utcCalendar()
        )

        XCTAssertEqual(decision, .allowSilently)
    }

    func testActivePassBypassesEvenDuringHardBlockSchedule() {
        var config = ScreenFrictionConfig.initialSeed()
        config.schedules = [
            ProtectedSchedule(
                name: "Trabajo",
                isEnabled: true,
                weekdays: ProtectedSchedule.allWeekdays,
                startMinuteOfDay: 9 * 60,
                endMinuteOfDay: 18 * 60,
                targetScope: .allApps,
                enforcement: .hardBlock
            ),
        ]

        let decision = PolicyEngine.evaluate(
            appName: "Binance",
            config: config,
            hasActivePass: true,
            entriesTodayForApp: 3,
            entriesTodayForGroup: 3,
            now: Self.utcDate(year: 2026, month: 12, day: 28, hour: 12, minute: 0),
            calendar: Self.utcCalendar()
        )

        XCTAssertEqual(decision, .allowSilently)
    }

    func testOvernightScheduleWeekdayMathAnd24HourSchedule() {
        let cal = Self.utcCalendar()
        // Mon–Fri (2..6) 23:00 -> 07:00
        let overnight = ProtectedSchedule(
            name: "Noche",
            isEnabled: true,
            weekdays: [2, 3, 4, 5, 6],
            startMinuteOfDay: 23 * 60,
            endMinuteOfDay: 7 * 60,
            targetScope: .allApps,
            enforcement: .hardBlock
        )

        // Fri 2026-12-25 23:30 -> active
        XCTAssertTrue(PolicyEngine.isScheduleActive(overnight, at: Self.utcDate(year: 2026, month: 12, day: 25, hour: 23, minute: 30), calendar: cal))
        // Sat 2026-12-26 02:00 -> active (carried over from Friday night)
        XCTAssertTrue(PolicyEngine.isScheduleActive(overnight, at: Self.utcDate(year: 2026, month: 12, day: 26, hour: 2, minute: 0), calendar: cal))
        // Sat 2026-12-26 07:00 -> inactive (end exclusive)
        XCTAssertFalse(PolicyEngine.isScheduleActive(overnight, at: Self.utcDate(year: 2026, month: 12, day: 26, hour: 7, minute: 0), calendar: cal))
        // Sat 2026-12-26 23:30 -> inactive (Saturday not in weekdays)
        XCTAssertFalse(PolicyEngine.isScheduleActive(overnight, at: Self.utcDate(year: 2026, month: 12, day: 26, hour: 23, minute: 30), calendar: cal))
        // Mon 2026-12-28 02:00 -> inactive (Sunday night not in weekdays)
        XCTAssertFalse(PolicyEngine.isScheduleActive(overnight, at: Self.utcDate(year: 2026, month: 12, day: 28, hour: 2, minute: 0), calendar: cal))

        // start == end => 24h on matching weekdays
        let allDayMonday = ProtectedSchedule(
            name: "Lunes",
            isEnabled: true,
            weekdays: [2],
            startMinuteOfDay: 0,
            endMinuteOfDay: 0,
            targetScope: .allApps,
            enforcement: .hardBlock
        )
        XCTAssertTrue(PolicyEngine.isScheduleActive(allDayMonday, at: Self.utcDate(year: 2026, month: 12, day: 28, hour: 15, minute: 0), calendar: cal))
        XCTAssertFalse(PolicyEngine.isScheduleActive(allDayMonday, at: Self.utcDate(year: 2026, month: 12, day: 27, hour: 15, minute: 0), calendar: cal))
    }

    func testScheduleHardBlockAndStrictHoldEnforcement() {
        let cal = Self.utcCalendar()
        let noonMonday = Self.utcDate(year: 2026, month: 12, day: 28, hour: 12, minute: 0)

        var hardConfig = ScreenFrictionConfig.initialSeed()
        hardConfig.schedules = [
            ProtectedSchedule(
                name: "Trabajo",
                isEnabled: true,
                weekdays: [2],
                startMinuteOfDay: 9 * 60,
                endMinuteOfDay: 18 * 60,
                targetScope: .allApps,
                enforcement: .hardBlock
            ),
        ]

        let hardDecision = PolicyEngine.evaluate(
            appName: "Binance",
            config: hardConfig,
            hasActivePass: false,
            entriesTodayForApp: 0,
            entriesTodayForGroup: 0,
            now: noonMonday,
            calendar: cal
        )
        XCTAssertEqual(
            hardDecision,
            .blocked(BlockedContext(
                appName: "Binance",
                passKey: "binance",
                groupID: nil,
                reason: .schedule(name: "Trabajo", endsAtMinute: 18 * 60)
            ))
        )

        var strictConfig = ScreenFrictionConfig.initialSeed()
        strictConfig.schedules = [
            ProtectedSchedule(
                name: "Foco",
                isEnabled: true,
                weekdays: [2],
                startMinuteOfDay: 9 * 60,
                endMinuteOfDay: 18 * 60,
                targetScope: .allApps,
                enforcement: .strictHold(seconds: 30)
            ),
        ]

        let strictDecision = PolicyEngine.evaluate(
            appName: "Binance",
            config: strictConfig,
            hasActivePass: false,
            entriesTodayForApp: 0,
            entriesTodayForGroup: 0,
            now: noonMonday,
            calendar: cal
        )
        if case let .pause(plan) = strictDecision {
            XCTAssertEqual(plan.holdSeconds, 30)
            XCTAssertEqual(plan.activeScheduleName, "Foco")
            XCTAssertFalse(plan.isEmergency)
        } else {
            XCTFail("Expected pause plan under strictHold schedule")
        }
    }

    func testProgressiveFrictionScalesAndClampsAndSupportsSharedGroupProgression() {
        let cal = Self.utcCalendar()
        let now = Self.utcDate(year: 2026, month: 12, day: 28, hour: 12, minute: 0)

        var config = ScreenFrictionConfig.initialSeed()
        config.apps[0].baseHoldSeconds = 10
        config.apps[0].progressiveStepSeconds = 5
        config.apps[0].maxHoldSeconds = 20
        config.apps[0].dailyEntryLimit = nil

        func hold(appEntries: Int, groupEntries: Int = 0) -> Int? {
            if case let .pause(plan) = PolicyEngine.evaluate(
                appName: "Binance",
                config: config,
                hasActivePass: false,
                entriesTodayForApp: appEntries,
                entriesTodayForGroup: groupEntries,
                now: now,
                calendar: cal
            ) {
                return plan.holdSeconds
            }
            return nil
        }

        XCTAssertEqual(hold(appEntries: 0), 10)
        XCTAssertEqual(hold(appEntries: 1), 15)
        XCTAssertEqual(hold(appEntries: 2), 20)
        XCTAssertEqual(hold(appEntries: 5), 20)

        // Shared progressive friction in group
        let group = AppGroup(
            name: "Finanzas",
            isEnabled: true,
            dailyEntryLimit: 10,
            capBehavior: .hardBlock,
            shareProgressiveFriction: true
        )
        config.groups = [group]
        config.apps[0].groupID = group.id

        XCTAssertEqual(hold(appEntries: 0, groupEntries: 2), 20)
    }

    func testDualCapConflictsPrioritizeHardBlockThenLongestEmergencyAndStrictHold() {
        let cal = Self.utcCalendar()
        let now = Self.utcDate(year: 2026, month: 12, day: 28, hour: 12, minute: 0)

        // Case 1: App has emergencyHold(45), Group has hardBlock, both exhausted => hardBlock wins
        let hardGroup = AppGroup(
            name: "Redes",
            isEnabled: true,
            dailyEntryLimit: 5,
            capBehavior: .hardBlock,
            shareProgressiveFriction: false
        )
        var config = ScreenFrictionConfig.initialSeed()
        config.groups = [hardGroup]
        config.apps[0].groupID = hardGroup.id
        config.apps[0].dailyEntryLimit = 3
        config.apps[0].capBehavior = .emergencyHold(seconds: 45)

        let hardWins = PolicyEngine.evaluate(
            appName: "Binance",
            config: config,
            hasActivePass: false,
            entriesTodayForApp: 3,
            entriesTodayForGroup: 5,
            now: now,
            calendar: cal
        )
        XCTAssertEqual(
            hardWins,
            .blocked(BlockedContext(
                appName: "Binance",
                passKey: "binance",
                groupID: hardGroup.id,
                reason: .groupDailyCap(groupName: "Redes", used: 5, limit: 5)
            ))
        )

        // Case 2: Both emergencyHold(45 vs 60) => 60 wins
        config.groups[0].capBehavior = .emergencyHold(seconds: 60)
        let longerEmergency = PolicyEngine.evaluate(
            appName: "Binance",
            config: config,
            hasActivePass: false,
            entriesTodayForApp: 3,
            entriesTodayForGroup: 5,
            now: now,
            calendar: cal
        )
        if case let .pause(plan) = longerEmergency {
            XCTAssertTrue(plan.isEmergency)
            XCTAssertEqual(plan.holdSeconds, 60)
        } else {
            XCTFail("Expected emergency pause plan")
        }

        // Case 3: strictHold(75) beats emergencyHold(60)
        config.schedules = [
            ProtectedSchedule(
                name: "Trabajo",
                isEnabled: true,
                weekdays: [2],
                startMinuteOfDay: 9 * 60,
                endMinuteOfDay: 18 * 60,
                targetScope: .selection(appIDs: [], groupIDs: [hardGroup.id]),
                enforcement: .strictHold(seconds: 75)
            ),
        ]
        let scheduleBeatsEmergency = PolicyEngine.evaluate(
            appName: "Binance",
            config: config,
            hasActivePass: false,
            entriesTodayForApp: 3,
            entriesTodayForGroup: 5,
            now: now,
            calendar: cal
        )
        if case let .pause(plan) = scheduleBeatsEmergency {
            XCTAssertTrue(plan.isEmergency)
            XCTAssertEqual(plan.holdSeconds, 75)
            XCTAssertEqual(plan.activeScheduleName, "Trabajo")
        } else {
            XCTFail("Expected emergency pause raised by strict schedule")
        }
    }

    func testLegacyRuleWithoutLaunchURLFallsBackToCatalogAndSupports600sHolds() {
        let cal = Self.utcCalendar()
        let now = Self.utcDate(year: 2026, month: 12, day: 28, hour: 12, minute: 0)

        var config = ScreenFrictionConfig.initialSeed()
        let legacyLemon = AppRule(
            displayName: "Lemon Cash",
            baseHoldSeconds: 60,
            progressiveStepSeconds: 300,
            maxHoldSeconds: 600,
            passMinutes: 120,
            dailyEntryLimit: 100,
            overtimeAlertEnabled: true,
            overtimeAlertMinutes: 120,
            launchURLString: nil
        )
        config.apps.append(legacyLemon)

        let decision = PolicyEngine.evaluate(
            appName: "Lemon Cash",
            config: config,
            hasActivePass: false,
            entriesTodayForApp: 2,
            entriesTodayForGroup: 0,
            now: now,
            calendar: cal
        )

        if case let .pause(plan) = decision {
            XCTAssertEqual(plan.launchURLString, "https://lemon.me/app/")
            XCTAssertEqual(plan.holdSeconds, 600)
            XCTAssertEqual(plan.passMinutes, 60)
            XCTAssertEqual(plan.overtimeAlertMinutes, 60)
            XCTAssertEqual(plan.dailyEntryLimit, 100)
        } else {
            XCTFail("Expected pause plan for legacy Lemon Cash rule")
        }
    }

    func testCooldownHardBlocksWithCorrectPrecedenceAndExpiresAtBoundary() {
        let cal = Self.utcCalendar()
        let now = Self.utcDate(year: 2026, month: 12, day: 28, hour: 12, minute: 0)
        let cooldownEnd = now.addingTimeInterval(900) // +15 min

        var config = ScreenFrictionConfig.initialSeed()
        config.apps[0].cooldownMinutes = 15
        config.apps[0].dailyEntryLimit = 3
        config.apps[0].capBehavior = .emergencyHold(seconds: 60)

        // 1. Cooldown blocks even when emergency cap is exhausted
        let blockedByCooldown = PolicyEngine.evaluate(
            appName: "Binance",
            config: config,
            hasActivePass: false,
            cooldownUntil: cooldownEnd,
            entriesTodayForApp: 3,
            entriesTodayForGroup: 0,
            now: now,
            calendar: cal
        )
        XCTAssertEqual(
            blockedByCooldown,
            .blocked(BlockedContext(
                appName: "Binance",
                passKey: "binance",
                groupID: nil,
                reason: .cooldown(until: cooldownEnd)
            ))
        )

        // 2. Hard-block daily cap takes precedence over cooldown
        config.apps[0].capBehavior = .hardBlock
        let hardCapWins = PolicyEngine.evaluate(
            appName: "Binance",
            config: config,
            hasActivePass: false,
            cooldownUntil: cooldownEnd,
            entriesTodayForApp: 3,
            entriesTodayForGroup: 0,
            now: now,
            calendar: cal
        )
        XCTAssertEqual(
            hardCapWins,
            .blocked(BlockedContext(
                appName: "Binance",
                passKey: "binance",
                groupID: nil,
                reason: .appDailyCap(used: 3, limit: 3)
            ))
        )

        // 3. Active pass overrides cooldown
        let passWins = PolicyEngine.evaluate(
            appName: "Binance",
            config: config,
            hasActivePass: true,
            cooldownUntil: cooldownEnd,
            entriesTodayForApp: 1,
            entriesTodayForGroup: 0,
            now: now,
            calendar: cal
        )
        XCTAssertEqual(passWins, .allowSilently)

        // 4. At exact cooldown expiry boundary (now == cooldownEnd), normal pause resumes with cooldownMinutes propagated
        let afterExpiry = PolicyEngine.evaluate(
            appName: "Binance",
            config: config,
            hasActivePass: false,
            cooldownUntil: cooldownEnd,
            entriesTodayForApp: 1,
            entriesTodayForGroup: 0,
            now: cooldownEnd,
            calendar: cal
        )
        if case let .pause(plan) = afterExpiry {
            XCTAssertEqual(plan.cooldownMinutes, 15)
            XCTAssertFalse(plan.isEmergency)
        } else {
            XCTFail("Expected normal pause once cooldown expires")
        }
    }
}
