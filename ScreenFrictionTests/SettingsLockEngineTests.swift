import XCTest
@testable import ScreenFriction

final class SettingsLockEngineTests: XCTestCase {
    private static func utcCalendar() -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }

    private static func utcDate(year: Int, month: Int, day: Int, hour: Int, minute: Int) -> Date {
        utcCalendar().date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    func testDisabledLockAlwaysAllowsModifications() {
        let lock = SettingsLockConfig(isEnabled: false)
        let state = SettingsLockEngine.state(
            for: lock,
            at: Self.utcDate(year: 2026, month: 12, day: 28, hour: 12, minute: 0),
            calendar: Self.utcCalendar()
        )
        XCTAssertEqual(state, .disabled)
        XCTAssertTrue(state.isModificationAllowed)
    }

    func testScheduledWindowOvernightAndNextWindowCalculation() {
        let cal = Self.utcCalendar()
        // Sunday (weekday 1) 23:00 -> 01:00 overnight
        let lock = SettingsLockConfig(
            isEnabled: true,
            mode: .scheduledWindow,
            weekdays: [1],
            startMinuteOfDay: 23 * 60,
            endMinuteOfDay: 1 * 60
        )

        // Sun Dec 27 00:30 -> locked (Sat night is not Sunday); next window is Sun Dec 27 23:00
        let sunEarly = Self.utcDate(year: 2026, month: 12, day: 27, hour: 0, minute: 30)
        let earlyState = SettingsLockEngine.state(for: lock, at: sunEarly, calendar: cal)
        XCTAssertFalse(earlyState.isModificationAllowed)
        XCTAssertEqual(
            earlyState,
            .locked(
                nextScheduledWindow: Self.utcDate(year: 2026, month: 12, day: 27, hour: 23, minute: 0),
                pendingUnlockAt: nil
            )
        )

        // Sun Dec 27 23:30 -> unlocked until Mon Dec 28 01:00
        let sunLate = Self.utcDate(year: 2026, month: 12, day: 27, hour: 23, minute: 30)
        let lateState = SettingsLockEngine.state(for: lock, at: sunLate, calendar: cal)
        XCTAssertTrue(lateState.isModificationAllowed)
        XCTAssertEqual(
            lateState,
            .unlocked(reason: .scheduledWindow(endsAt: Self.utcDate(year: 2026, month: 12, day: 28, hour: 1, minute: 0)))
        )

        // Mon Dec 28 00:30 -> unlocked (carried over from Sunday night) until Mon Dec 28 01:00
        let monEarly = Self.utcDate(year: 2026, month: 12, day: 28, hour: 0, minute: 30)
        let monEarlyState = SettingsLockEngine.state(for: lock, at: monEarly, calendar: cal)
        XCTAssertTrue(monEarlyState.isModificationAllowed)
        XCTAssertEqual(
            monEarlyState,
            .unlocked(reason: .scheduledWindow(endsAt: Self.utcDate(year: 2026, month: 12, day: 28, hour: 1, minute: 0)))
        )

        // Mon Dec 28 01:00 -> locked (end exclusive); next window crosses week & year boundary to Sun Jan 3 23:00
        let monEnd = Self.utcDate(year: 2026, month: 12, day: 28, hour: 1, minute: 0)
        let monEndState = SettingsLockEngine.state(for: lock, at: monEnd, calendar: cal)
        XCTAssertFalse(monEndState.isModificationAllowed)
        XCTAssertEqual(
            monEndState,
            .locked(
                nextScheduledWindow: Self.utcDate(year: 2027, month: 1, day: 3, hour: 23, minute: 0),
                pendingUnlockAt: nil
            )
        )

        // start == end -> 24h window on matching weekdays
        let allDaySun = SettingsLockConfig(
            isEnabled: true,
            mode: .scheduledWindow,
            weekdays: [1],
            startMinuteOfDay: 10 * 60,
            endMinuteOfDay: 10 * 60
        )
        XCTAssertTrue(SettingsLockEngine.isInScheduledWindow(allDaySun, at: sunEarly, calendar: cal))
        XCTAssertFalse(SettingsLockEngine.isInScheduledWindow(allDaySun, at: monEnd, calendar: cal))
    }

    func testCooldownLifecycleStatesAndStrictExpiryBoundary() {
        let cal = Self.utcCalendar()
        let t0 = Self.utcDate(year: 2026, month: 12, day: 28, hour: 10, minute: 0)

        var lock = SettingsLockConfig(
            isEnabled: true,
            mode: .cooldown,
            cooldownDelayMinutes: 60,
            unlockWindowMinutes: 15
        )

        // Initial locked with no pending request
        XCTAssertEqual(
            SettingsLockEngine.state(for: lock, at: t0, calendar: cal),
            .locked(nextScheduledWindow: nil, pendingUnlockAt: nil)
        )

        // Pending request in future -> still locked
        let readyAt = t0.addingTimeInterval(3600)
        lock.pendingUnlockAt = readyAt
        let pending = SettingsLockEngine.state(for: lock, at: t0.addingTimeInterval(1800), calendar: cal)
        XCTAssertEqual(pending, .locked(nextScheduledWindow: nil, pendingUnlockAt: readyAt))
        XCTAssertFalse(pending.isModificationAllowed)

        // At/after pendingUnlockAt -> cooldownReady (still locked until explicitly activated!)
        let readyState = SettingsLockEngine.state(for: lock, at: readyAt, calendar: cal)
        XCTAssertEqual(readyState, .cooldownReady)
        XCTAssertFalse(readyState.isModificationAllowed)

        // Activated temporary unlock window -> unlocked until exact boundary
        let unlockedUntil = readyAt.addingTimeInterval(15 * 60)
        lock.pendingUnlockAt = nil
        lock.unlockedUntil = unlockedUntil

        let insideUnlock = SettingsLockEngine.state(for: lock, at: unlockedUntil.addingTimeInterval(-1), calendar: cal)
        XCTAssertEqual(insideUnlock, .unlocked(reason: .cooldownWindow(until: unlockedUntil)))
        XCTAssertTrue(insideUnlock.isModificationAllowed)

        let atBoundary = SettingsLockEngine.state(for: lock, at: unlockedUntil, calendar: cal)
        XCTAssertEqual(atBoundary, .locked(nextScheduledWindow: nil, pendingUnlockAt: nil))
        XCTAssertFalse(atBoundary.isModificationAllowed)
    }

    func testWindowOrCooldownUnlocksByEitherPath() {
        let cal = Self.utcCalendar()
        // Sunday 10:00-12:00 OR cooldown
        var lock = SettingsLockConfig(
            isEnabled: true,
            mode: .windowOrCooldown,
            weekdays: [1],
            startMinuteOfDay: 10 * 60,
            endMinuteOfDay: 12 * 60,
            cooldownDelayMinutes: 60,
            unlockWindowMinutes: 15
        )

        // Sunday 11:00 -> unlocked via scheduled window
        let sunNoonish = Self.utcDate(year: 2026, month: 12, day: 27, hour: 11, minute: 0)
        XCTAssertTrue(SettingsLockEngine.state(for: lock, at: sunNoonish, calendar: cal).isModificationAllowed)

        // Monday 11:00 with active cooldown unlock -> unlocked via cooldown
        let mon = Self.utcDate(year: 2026, month: 12, day: 28, hour: 11, minute: 0)
        let until = mon.addingTimeInterval(600)
        lock.unlockedUntil = until
        XCTAssertEqual(
            SettingsLockEngine.state(for: lock, at: mon, calendar: cal),
            .unlocked(reason: .cooldownWindow(until: until))
        )

        // Scheduled window takes precedence over cooldownReady & cooldownWindow
        lock.pendingUnlockAt = sunNoonish.addingTimeInterval(-60)
        XCTAssertEqual(
            SettingsLockEngine.state(for: lock, at: sunNoonish, calendar: cal),
            .unlocked(reason: .scheduledWindow(endsAt: Self.utcDate(year: 2026, month: 12, day: 27, hour: 12, minute: 0)))
        )

        // Pending cooldown in .windowOrCooldown still populates nextScheduledWindow
        lock.unlockedUntil = nil
        lock.pendingUnlockAt = mon.addingTimeInterval(3600)
        XCTAssertEqual(
            SettingsLockEngine.state(for: lock, at: mon, calendar: cal),
            .locked(
                nextScheduledWindow: Self.utcDate(year: 2027, month: 1, day: 3, hour: 10, minute: 0),
                pendingUnlockAt: mon.addingTimeInterval(3600)
            )
        )
    }

    func testNormalizedClampsBoundsAndClearsUnsupportedTimestamps() {
        let now = Self.utcDate(year: 2026, month: 12, day: 28, hour: 12, minute: 0)
        let raw = SettingsLockConfig(
            isEnabled: true,
            mode: .scheduledWindow,
            weekdays: [],
            startMinuteOfDay: -50,
            endMinuteOfDay: 5000,
            cooldownDelayMinutes: 1,
            unlockWindowMinutes: 999,
            pendingUnlockAt: now.addingTimeInterval(600),
            unlockedUntil: now.addingTimeInterval(1200)
        ).normalized()

        XCTAssertEqual(raw.weekdays, [1])
        XCTAssertEqual(raw.startMinuteOfDay, 0)
        XCTAssertEqual(raw.endMinuteOfDay, 1439)
        XCTAssertEqual(raw.cooldownDelayMinutes, SettingsLockConfig.minCooldownMinutes)
        XCTAssertEqual(raw.unlockWindowMinutes, SettingsLockConfig.maxUnlockWindowMinutes)
        XCTAssertNil(raw.pendingUnlockAt)
        XCTAssertNil(raw.unlockedUntil)

        let disabled = SettingsLockConfig(
            isEnabled: false,
            mode: .cooldown,
            cooldownDelayMinutes: 99999,
            unlockWindowMinutes: 0,
            pendingUnlockAt: now,
            unlockedUntil: now
        ).normalized()
        XCTAssertEqual(disabled.cooldownDelayMinutes, SettingsLockConfig.maxCooldownMinutes)
        XCTAssertEqual(disabled.unlockWindowMinutes, SettingsLockConfig.minUnlockWindowMinutes)
        XCTAssertNil(disabled.pendingUnlockAt)
        XCTAssertNil(disabled.unlockedUntil)
    }

    func testDSTTransitionsPreserveWallClockWindowBoundaries() throws {
        var nyCal = Calendar(identifier: .gregorian)
        nyCal.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))

        let lock = SettingsLockConfig(
            isEnabled: true,
            mode: .scheduledWindow,
            weekdays: [1], // Sunday
            startMinuteOfDay: 10 * 60,
            endMinuteOfDay: 12 * 60
        )

        // Spring-forward Sunday: 2026-03-08 (clocks jump 02:00 -> 03:00)
        let springBefore = try XCTUnwrap(nyCal.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 9, minute: 30)))
        let springStartExpected = try XCTUnwrap(nyCal.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 10, minute: 0)))
        let springInside = try XCTUnwrap(nyCal.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 10, minute: 30)))
        let springEndExpected = try XCTUnwrap(nyCal.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 12, minute: 0)))

        XCTAssertEqual(
            SettingsLockEngine.nextScheduledWindowStart(lock, from: springBefore, calendar: nyCal),
            springStartExpected
        )
        XCTAssertEqual(
            SettingsLockEngine.currentScheduledWindowEnd(lock, at: springInside, calendar: nyCal),
            springEndExpected
        )

        // Fall-back Sunday: 2026-11-01 (clocks repeat 01:00 -> 02:00)
        let fallBefore = try XCTUnwrap(nyCal.date(from: DateComponents(year: 2026, month: 11, day: 1, hour: 9, minute: 30)))
        let fallStartExpected = try XCTUnwrap(nyCal.date(from: DateComponents(year: 2026, month: 11, day: 1, hour: 10, minute: 0)))
        let fallInside = try XCTUnwrap(nyCal.date(from: DateComponents(year: 2026, month: 11, day: 1, hour: 11, minute: 30)))
        let fallEndExpected = try XCTUnwrap(nyCal.date(from: DateComponents(year: 2026, month: 11, day: 1, hour: 12, minute: 0)))

        XCTAssertEqual(
            SettingsLockEngine.nextScheduledWindowStart(lock, from: fallBefore, calendar: nyCal),
            fallStartExpected
        )
        XCTAssertEqual(
            SettingsLockEngine.currentScheduledWindowEnd(lock, at: fallInside, calendar: nyCal),
            fallEndExpected
        )
    }
}
