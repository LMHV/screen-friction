import XCTest
@testable import ScreenFriction

final class UsageLogStoreTests: XCTestCase {
    private static func makeTempDir() -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("screen-friction-usage-tests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private static func makeCalendar() -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }

    func testEntriesTodayCountsOnlyEnteredAndEmergencyEnteredAndResetsNextDay() {
        let dir = Self.makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let cal = Self.makeCalendar()
        let day1 = cal.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 10))!
        let day2 = cal.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 9))!
        let day1Key = UsageLogStore.dayKey(for: day1, calendar: cal)

        let store = UsageLogStore(directoryURL: dir, clock: { day1 }, calendar: cal)
        store.record(UsageEvent(timestamp: day1, dayKey: day1Key, passKey: "binance", appName: "Binance", kind: .resisted, holdSecondsWaited: 4))
        store.record(UsageEvent(timestamp: day1, dayKey: day1Key, passKey: "binance", appName: "Binance", kind: .blockedByCap, holdSecondsWaited: 0))
        store.record(UsageEvent(timestamp: day1, dayKey: day1Key, passKey: "binance", appName: "Binance", kind: .blockedBySchedule, holdSecondsWaited: 0))
        store.record(UsageEvent(timestamp: day1, dayKey: day1Key, passKey: "binance", appName: "Binance", kind: .entered, holdSecondsWaited: 10, passMinutesGranted: 5))
        store.record(UsageEvent(timestamp: day1, dayKey: day1Key, passKey: "binance", appName: "Binance", kind: .emergencyEntered, holdSecondsWaited: 60, passMinutesGranted: 5))
        store.record(UsageEvent(timestamp: day1, dayKey: day1Key, passKey: "instagram", appName: "Instagram", kind: .entered, holdSecondsWaited: 10, passMinutesGranted: 5))

        XCTAssertEqual(store.entriesToday(for: "binance", on: day1), 2)
        XCTAssertEqual(store.entriesToday(forGroupMemberPassKeys: ["binance", "instagram"], on: day1), 3)
        XCTAssertEqual(store.entriesToday(for: "binance", on: day2), 0)

        // Persists across reload
        let reloaded = UsageLogStore(directoryURL: dir, clock: { day1 }, calendar: cal)
        XCTAssertEqual(reloaded.allEvents().count, 6)
        XCTAssertEqual(reloaded.entriesToday(for: "binance", on: day1), 2)
    }

    func testPrunesEventsOlderThan365DaysOnWrite() {
        let dir = Self.makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let cal = Self.makeCalendar()
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 12))!
        let oldDate = cal.date(byAdding: .day, value: -370, to: now)!
        let recentDate = cal.date(byAdding: .day, value: -10, to: now)!

        let store = UsageLogStore(directoryURL: dir, clock: { now }, calendar: cal)
        store.record(UsageEvent(timestamp: oldDate, dayKey: UsageLogStore.dayKey(for: oldDate, calendar: cal), passKey: "binance", appName: "Binance", kind: .entered, holdSecondsWaited: 10))
        store.record(UsageEvent(timestamp: recentDate, dayKey: UsageLogStore.dayKey(for: recentDate, calendar: cal), passKey: "binance", appName: "Binance", kind: .resisted, holdSecondsWaited: 3))

        let events = store.allEvents()
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events[0].timestamp, recentDate)
    }

    func testMultiHopSessionAccumulatesDurationAndClampsClockSkewAndMax4Hours() {
        let dir = Self.makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let cal = Self.makeCalendar()
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        let store = UsageLogStore(directoryURL: dir, clock: { t0 }, calendar: cal)

        let entered = store.record(UsageEvent(
            timestamp: t0,
            dayKey: UsageLogStore.dayKey(for: t0, calendar: cal),
            passKey: "binance",
            appName: "Binance",
            kind: .entered,
            holdSecondsWaited: 10,
            passMinutesGranted: 5
        ))

        store.startActiveSession(passKey: "binance", eventID: entered.id, at: t0)

        // First close after 120s
        let firstEnd = store.endActiveSessionSegment(passKey: "binance", at: t0.addingTimeInterval(120))
        XCTAssertEqual(firstEnd?.accumulatedSeconds, 120)
        XCTAssertNil(firstEnd?.segmentStartedAt)

        // Reopen at t0+150s, close at t0+240s (+90s = 210s)
        let resumed = store.resumeActiveSessionSegment(passKey: "binance", at: t0.addingTimeInterval(150))
        XCTAssertNotNil(resumed?.segmentStartedAt)
        let secondEnd = store.endActiveSessionSegment(passKey: "binance", at: t0.addingTimeInterval(240))
        XCTAssertEqual(secondEnd?.accumulatedSeconds, 210)

        // Clock skew (end before start) adds 0
        _ = store.resumeActiveSessionSegment(passKey: "binance", at: t0.addingTimeInterval(300))
        let skewEnd = store.endActiveSessionSegment(passKey: "binance", at: t0.addingTimeInterval(250))
        XCTAssertEqual(skewEnd?.accumulatedSeconds, 210)

        // 10-hour segment clamps total measuredDurationSeconds to 14_400s
        _ = store.resumeActiveSessionSegment(passKey: "binance", at: t0.addingTimeInterval(400))
        let hugeEnd = store.endActiveSessionSegment(passKey: "binance", at: t0.addingTimeInterval(400 + 36_000))
        XCTAssertEqual(hugeEnd?.accumulatedSeconds, 14_400)

        let updatedEvent = store.allEvents().first(where: { $0.id == entered.id })
        XCTAssertEqual(updatedEvent?.measuredDurationSeconds, 14_400)

        // Clearing active session removes it
        store.clearActiveSession(passKey: "binance")
        XCTAssertNil(store.endActiveSessionSegment(passKey: "binance", at: t0.addingTimeInterval(50_000)))
    }

    func testClearAllActiveSessionsAndResetAllPersistCleanly() {
        let dir = Self.makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let cal = Self.makeCalendar()
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        let store = UsageLogStore(directoryURL: dir, clock: { t0 }, calendar: cal)

        let e1 = store.record(UsageEvent(
            timestamp: t0,
            dayKey: UsageLogStore.dayKey(for: t0, calendar: cal),
            passKey: "binance",
            appName: "Binance",
            kind: .entered,
            holdSecondsWaited: 10,
            passMinutesGranted: 5
        ))
        let e2 = store.record(UsageEvent(
            timestamp: t0,
            dayKey: UsageLogStore.dayKey(for: t0, calendar: cal),
            passKey: "lemon cash",
            appName: "Lemon Cash",
            kind: .resisted,
            holdSecondsWaited: 4
        ))

        store.startActiveSession(passKey: "binance", eventID: e1.id, at: t0)
        store.startActiveSession(passKey: "lemon cash", eventID: e2.id, at: t0)

        let clearedSessions = Set(store.clearAllActiveSessions())
        XCTAssertEqual(clearedSessions, Set(["binance", "lemon cash"]))
        XCTAssertNil(store.activeSession(for: "binance"))
        XCTAssertNil(store.activeSession(for: "lemon cash"))
        XCTAssertEqual(store.allEvents().count, 2)

        store.startActiveSession(passKey: "binance", eventID: e1.id, at: t0)
        let resetSessionKeys = Set(store.resetAll())
        XCTAssertEqual(resetSessionKeys, Set(["binance"]))
        XCTAssertTrue(store.allEvents().isEmpty)
        XCTAssertNil(store.activeSession(for: "binance"))

        // Verify persisted empty across fresh instance
        let reloaded = UsageLogStore(directoryURL: dir, clock: { t0 }, calendar: cal)
        XCTAssertTrue(reloaded.allEvents().isEmpty)
        XCTAssertNil(reloaded.activeSession(for: "binance"))
    }

    func testOpenActiveSessionsAndLastAutoCloseAtPersistAndSurviveResetAll() {
        let dir = Self.makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let cal = Self.makeCalendar()
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        let store = UsageLogStore(directoryURL: dir, clock: { t0 }, calendar: cal)

        XCTAssertNil(store.lastAutoCloseAt())
        XCTAssertTrue(store.openActiveSessions().isEmpty)

        let e1 = store.record(UsageEvent(
            timestamp: t0,
            dayKey: UsageLogStore.dayKey(for: t0, calendar: cal),
            passKey: "instagram",
            appName: "Instagram",
            kind: .entered,
            holdSecondsWaited: 10,
            passMinutesGranted: 5
        ))
        store.startActiveSession(passKey: "instagram", eventID: e1.id, at: t0)
        XCTAssertEqual(store.openActiveSessions().map(\.passKey), ["instagram"])

        let closeTime = t0.addingTimeInterval(95)
        store.recordAutoClose(at: closeTime)
        _ = store.endActiveSessionSegment(passKey: "instagram", at: closeTime)
        XCTAssertTrue(store.openActiveSessions().isEmpty)
        XCTAssertEqual(store.lastAutoCloseAt(), closeTime)

        // Survives reload and resetAll()
        let reloaded = UsageLogStore(directoryURL: dir, clock: { closeTime }, calendar: cal)
        XCTAssertEqual(reloaded.lastAutoCloseAt(), closeTime)
        XCTAssertEqual(reloaded.appName(forEventID: e1.id), "Instagram")
        _ = reloaded.resetAll()
        XCTAssertEqual(reloaded.lastAutoCloseAt(), closeTime)
        XCTAssertEqual(UsageLogStore(directoryURL: dir, clock: { closeTime }, calendar: cal).lastAutoCloseAt(), closeTime)

        // Legacy events.json without `lastAutoCloseAt` decodes cleanly with `nil`
        let legacyDir = Self.makeTempDir()
        defer { try? FileManager.default.removeItem(at: legacyDir) }
        let legacyJSON = #"{"events":[],"activeSessions":{}}"#
        try? Data(legacyJSON.utf8).write(to: legacyDir.appendingPathComponent("events.json"))
        let legacyStore = UsageLogStore(directoryURL: legacyDir, clock: { t0 }, calendar: cal)
        XCTAssertNil(legacyStore.lastAutoCloseAt())
        XCTAssertTrue(legacyStore.allEvents().isEmpty)
    }
}
