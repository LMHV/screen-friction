import XCTest
@testable import ScreenFriction

@MainActor
private final class MockExitCoordinator: AppExitCoordinating {
    struct EnterCall: Equatable {
        let appName: String
        let launchURLString: String?
    }

    private(set) var cancelCount = 0
    private(set) var enterCalls: [EnterCall] = []

    func exitOnCancel() {
        cancelCount += 1
    }

    func exitOnEnter(appName: String, launchURLString: String?) async {
        enterCalls.append(EnterCall(appName: appName, launchURLString: launchURLString))
    }
}

@MainActor
private final class MockHaptics: HapticsFeedback {
    private(set) var readyCount = 0
    private(set) var cancelCount = 0
    private(set) var enterCount = 0

    func playReadyTick() { readyCount += 1 }
    func playCancelImpact() { cancelCount += 1 }
    func playEnterSuccess() { enterCount += 1 }
}

private final class MockOvertimeAlerts: OvertimeAlertScheduling, @unchecked Sendable {
    struct ScheduledCall: Equatable {
        let appName: String
        let passKey: String
        let afterSeconds: TimeInterval
    }

    private let lock = NSLock()
    var authState: NotificationAuthState = .authorized
    private(set) var scheduled: [ScheduledCall] = []
    private(set) var cancelledPassKeys: [String] = []

    func authorizationStatus() async -> NotificationAuthState {
        lock.withLock { authState }
    }

    func requestAuthorization() async -> Bool { true }

    func scheduleOvertimeAlert(appName: String, passKey: String, afterSeconds: TimeInterval) async {
        lock.withLock {
            scheduled.append(ScheduledCall(appName: appName, passKey: passKey, afterSeconds: afterSeconds))
        }
    }

    func cancelOvertimeAlert(passKey: String) {
        lock.withLock {
            cancelledPassKeys.append(passKey)
        }
    }
}

private final class MutableClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date

    init(_ start: Date) {
        self.current = start
    }

    func now() -> Date {
        lock.withLock { current }
    }

    func advance(by seconds: TimeInterval) {
        lock.withLock { current = current.addingTimeInterval(seconds) }
    }
}

final class FrictionRouterTests: XCTestCase {
    private struct TestHarness {
        let router: FrictionRouter
        let passStore: PassStore
        let configStore: ConfigStore
        let usageLogStore: UsageLogStore
        let exit: MockExitCoordinator
        let haptics: MockHaptics
        let alerts: MockOvertimeAlerts
        let clock: MutableClock
        let cleanup: () -> Void
    }

    @MainActor
    private static func makeHarness(startDate: Date = Date(timeIntervalSince1970: 1_798_459_200)) -> TestHarness {
        let id = UUID().uuidString
        let suiteName = "com.lmhv.screenfriction.tests.router.\(id)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)

        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("screen-friction-router-tests-\(id)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!

        let clock = MutableClock(startDate)
        let passStore = PassStore(defaults: defaults, storageKey: "test.router.passes", clock: { clock.now() })
        let configStore = ConfigStore(directoryURL: dir)
        let usageLogStore = UsageLogStore(directoryURL: dir, clock: { clock.now() }, calendar: cal)
        let exit = MockExitCoordinator()
        let haptics = MockHaptics()
        let alerts = MockOvertimeAlerts()

        let router = FrictionRouter(
            passStore: passStore,
            configStore: configStore,
            usageLogStore: usageLogStore,
            exitCoordinator: exit,
            haptics: haptics,
            overtimeAlerts: alerts,
            clock: { clock.now() },
            calendar: cal
        )

        return TestHarness(
            router: router,
            passStore: passStore,
            configStore: configStore,
            usageLogStore: usageLogStore,
            exit: exit,
            haptics: haptics,
            alerts: alerts,
            clock: clock,
            cleanup: {
                defaults.removePersistentDomain(forName: suiteName)
                try? FileManager.default.removeItem(at: dir)
            }
        )
    }

    @MainActor
    func testLiveCancelAndHardBlockDismissLogExactlyOnceAndBlockDoubleTap() {
        let h = Self.makeHarness()
        defer { h.cleanup() }

        let decision = h.router.evaluateAndResolve(appName: "Binance")
        _ = h.router.present(decision: decision, isPreview: false)
        h.router.handleCancel()
        h.router.handleCancel()
        // Subsequent sceneBackground after suspend() must NOT double-log
        h.router.handleSceneBackground()

        XCTAssertNil(h.router.activeSession)
        XCTAssertEqual(h.haptics.cancelCount, 1)
        XCTAssertEqual(h.exit.cancelCount, 1)
        XCTAssertEqual(h.usageLogStore.allEvents().map(\.kind), [.resisted])

        // Hard-blocked cap presentation logs .blockedByCap once
        let blocked = PolicyDecision.blocked(
            BlockedContext(appName: "Binance", passKey: "binance", groupID: nil, reason: .appDailyCap(used: 3, limit: 3))
        )
        _ = h.router.present(decision: blocked, isPreview: false)
        h.router.handleCancel()
        XCTAssertEqual(h.usageLogStore.allEvents().map(\.kind), [.resisted, .blockedByCap])
    }

    @MainActor
    func testSwipeHomeDuringLivePauseOrBlockLogsOnceWhileClearSessionLogsNothing() {
        let h = Self.makeHarness()
        defer { h.cleanup() }

        let pauseDecision = h.router.evaluateAndResolve(appName: "Binance")
        _ = h.router.present(decision: pauseDecision, isPreview: false)
        h.router.handleSceneBackground()

        XCTAssertNil(h.router.activeSession)
        XCTAssertEqual(h.usageLogStore.allEvents().map(\.kind), [.resisted])

        // Failed continueInForeground calls clearSession(id:) -> logs ZERO events
        let session = h.router.present(decision: pauseDecision, isPreview: false)
        XCTAssertNotNil(session)
        h.router.clearSession(id: session!.id)
        XCTAssertNil(h.router.activeSession)
        XCTAssertEqual(h.usageLogStore.allEvents().count, 1)

        // clearSession with wrong ID does not clobber newer session
        let first = h.router.present(decision: pauseDecision, isPreview: false)!
        let second = h.router.present(decision: pauseDecision, isPreview: false)!
        XCTAssertNotEqual(first.id, second.id)
        h.router.clearSession(id: first.id)
        XCTAssertEqual(h.router.activeSession?.id, second.id)
    }

    @MainActor
    func testLiveEnterGrantsPassLogsEventSchedulesOvertimeAlertAndPassesLaunchURL() async {
        let h = Self.makeHarness()
        defer { h.cleanup() }

        let decision = h.router.evaluateAndResolve(appName: "Binance")
        _ = h.router.present(decision: decision, isPreview: false)
        await h.router.handleEnter()
        await h.router.handleEnter()

        XCTAssertNil(h.router.activeSession)
        XCTAssertEqual(h.haptics.enterCount, 1)
        XCTAssertTrue(h.passStore.hasActivePass(for: "Binance", at: h.clock.now().addingTimeInterval(60)))
        XCTAssertEqual(h.usageLogStore.allEvents().map(\.kind), [.entered])
        XCTAssertEqual(h.alerts.scheduled.count, 1)
        XCTAssertEqual(h.alerts.scheduled[0].passKey, "binance")
        XCTAssertEqual(h.alerts.scheduled[0].afterSeconds, 300)
        XCTAssertEqual(h.exit.enterCalls, [.init(appName: "Binance", launchURLString: "https://app.binance.com/")])
    }

    @MainActor
    func testPreviewModeNeverPersistsPassesLogsEventsSchedulesAlertsOrExits() async {
        let h = Self.makeHarness()
        defer { h.cleanup() }

        _ = h.router.startPreviewPause(for: "Binance")
        h.router.handleCancel()
        _ = h.router.startPreviewPause(for: "Binance")
        await h.router.handleEnter()

        XCTAssertTrue(h.usageLogStore.allEvents().isEmpty)
        XCTAssertFalse(h.passStore.hasActivePass(for: "Binance"))
        XCTAssertTrue(h.alerts.scheduled.isEmpty)
        XCTAssertEqual(h.exit.cancelCount, 0)
        XCTAssertTrue(h.exit.enterCalls.isEmpty)
    }

    @MainActor
    func testMultiHopCloseKeepsPassCancelsAlertAndReArmsOnlyWhileUnderOvertimeLimit() async {
        let h = Self.makeHarness()
        defer { h.cleanup() }

        // Configure 10-min pass with 5-min (300s) overtime alert so pass stays active past 300s
        var binance = h.configStore.load().apps[0]
        binance.passMinutes = 10
        binance.overtimeAlertMinutes = 5
        h.router.saveApp(binance)

        let decision = h.router.evaluateAndResolve(appName: "Binance")
        _ = h.router.present(decision: decision, isPreview: false)
        await h.router.handleEnter()
        XCTAssertEqual(h.alerts.scheduled.count, 1)

        // Close after 120s: pass stays alive, alert cancelled, 120s accumulated
        h.clock.advance(by: 120)
        h.router.handleAppClosed(appName: "Binance")
        XCTAssertTrue(h.passStore.hasActivePass(for: "Binance"))
        XCTAssertEqual(h.alerts.cancelledPassKeys, ["binance"])

        // Reopen silently at +150s: remaining overtime = 300 - 120 = 180s -> re-armed!
        h.clock.advance(by: 30)
        XCTAssertTrue(h.passStore.hasActivePass(for: "Binance"))
        await h.router.handleSilentAppOpen(appName: "Binance")
        XCTAssertEqual(h.alerts.scheduled.count, 2)
        XCTAssertEqual(h.alerts.scheduled[1].afterSeconds, 180)

        // Close after another 200s (total 320s >= 300s, total wall time 350s < 600s pass)
        h.clock.advance(by: 200)
        h.router.handleAppClosed(appName: "Binance")

        // Reopen silently while pass is STILL active: accumulated 320s >= 300s -> must NOT re-arm alert
        h.clock.advance(by: 10)
        XCTAssertTrue(h.passStore.hasActivePass(for: "Binance"))
        await h.router.handleSilentAppOpen(appName: "Binance")
        XCTAssertEqual(h.alerts.scheduled.count, 2)
    }

    @MainActor
    func testSilentAppOpenDoesNotReArmOvertimeAlertWhenRuleDisabled() async {
        let h = Self.makeHarness()
        defer { h.cleanup() }

        var binance = h.configStore.load().apps[0]
        binance.passMinutes = 10
        binance.overtimeAlertMinutes = 5
        h.router.saveApp(binance)

        let decision = h.router.evaluateAndResolve(appName: "Binance")
        _ = h.router.present(decision: decision, isPreview: false)
        await h.router.handleEnter()
        XCTAssertEqual(h.alerts.scheduled.count, 1)

        h.clock.advance(by: 60)
        h.router.handleAppClosed(appName: "Binance")

        // Disable rule while pass is still active
        binance.isEnabled = false
        h.router.saveApp(binance)

        h.clock.advance(by: 10)
        XCTAssertTrue(h.passStore.hasActivePass(for: "Binance"))
        await h.router.handleSilentAppOpen(appName: "Binance")
        XCTAssertEqual(h.alerts.scheduled.count, 1)
    }

    @MainActor
    func testRevokePassCancelsOvertimeAlertAndClearsActiveSession() async {
        let h = Self.makeHarness()
        defer { h.cleanup() }

        let decision = h.router.evaluateAndResolve(appName: "Binance")
        _ = h.router.present(decision: decision, isPreview: false)
        await h.router.handleEnter()

        let before = h.router.passesRevision
        h.router.revokePass(key: "binance")

        XCTAssertEqual(h.router.passesRevision, before + 1)
        XCTAssertFalse(h.passStore.hasActivePass(for: "Binance"))
        XCTAssertEqual(h.alerts.cancelledPassKeys, ["binance"])
        XCTAssertNil(h.usageLogStore.activeSession(for: "binance"))
    }
}
