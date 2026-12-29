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
    private(set) var breathingCues: [BreathingPhase] = []
    private(set) var startedBreathingDurations: [Int] = []
    private(set) var startedBreathingOffsets: [Double] = []
    private(set) var stoppedBreathingCount = 0
    private(set) var intensityPercentHistory: [Int] = []
    private(set) var levelPreviewPulseCount = 0
    private(set) var diagnosticPulseCount = 0
    var diagnosticResult = HapticDiagnosticResult(
        supportsCoreHaptics: true,
        coreHapticsSucceeded: true,
        isLowPowerModeEnabled: false,
        isMutedByUser: false,
        errorSummary: nil
    )

    func setIntensityPercent(_ percent: Int) {
        intensityPercentHistory.append(percent)
    }
    func playReadyTick() { readyCount += 1 }
    func playCancelImpact() { cancelCount += 1 }
    func playEnterSuccess() { enterCount += 1 }
    func playBreathingCue(for phase: BreathingPhase) { breathingCues.append(phase) }
    func startBreathingSession(durationSeconds: Int, initialElapsedSeconds: Double) {
        startedBreathingDurations.append(durationSeconds)
        startedBreathingOffsets.append(initialElapsedSeconds)
    }
    func stopBreathingSession() { stoppedBreathingCount += 1 }
    func playLevelPreviewPulse() { levelPreviewPulseCount += 1 }
    func runDiagnosticPulse() -> HapticDiagnosticResult {
        diagnosticPulseCount += 1
        return diagnosticResult
    }
}

private final class MockOvertimeAlerts: OvertimeAlertScheduling, @unchecked Sendable {
    struct ScheduledCall: Equatable {
        let appName: String
        let passKey: String
        let afterSeconds: TimeInterval
        let repeatFollowUps: Bool
    }

    private let lock = NSLock()
    var authState: NotificationAuthState = .authorized
    var bannerStyle: NotificationBannerStyle = .persistent
    private(set) var scheduled: [ScheduledCall] = []
    private(set) var cancelledPassKeys: [String] = []
    private(set) var settingsUnlockReadyDelays: [TimeInterval] = []
    private(set) var settingsUnlockReadyCancelCount: Int = 0
    private(set) var testBannerCount: Int = 0

    func authorizationStatus() async -> NotificationAuthState {
        lock.withLock { authState }
    }

    func diagnostics() async -> NotificationDiagnostics {
        lock.withLock {
            NotificationDiagnostics(
                authState: authState,
                bannersEnabled: authState == .authorized,
                bannerStyle: bannerStyle,
                soundEnabled: authState == .authorized
            )
        }
    }

    func requestAuthorization() async -> Bool { true }

    func scheduleOvertimeAlert(
        appName: String,
        passKey: String,
        afterSeconds: TimeInterval,
        repeatFollowUps: Bool
    ) async {
        lock.withLock {
            scheduled.append(ScheduledCall(
                appName: appName,
                passKey: passKey,
                afterSeconds: afterSeconds,
                repeatFollowUps: repeatFollowUps
            ))
        }
    }

    func cancelOvertimeAlert(passKey: String) {
        lock.withLock {
            cancelledPassKeys.append(passKey)
        }
    }

    func scheduleSettingsUnlockReadyAlert(afterSeconds: TimeInterval) async {
        lock.withLock {
            settingsUnlockReadyDelays.append(afterSeconds)
        }
    }

    func cancelSettingsUnlockReadyAlert() {
        lock.withLock {
            settingsUnlockReadyCancelCount += 1
        }
    }

    func scheduleTestBannerAlert(afterSeconds: TimeInterval) async -> Bool {
        lock.withLock {
            guard authState == .authorized else { return false }
            testBannerCount += 1
            return true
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

    @MainActor
    func testRuleCStrictLockAllowsNewAdditionsAndRevokePassWhileBlockingExistingModifications() async {
        // Mon Dec 28, 2026 12:00 UTC (weekday 2)
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let mondayNoon = cal.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 12, minute: 0))!

        let h = Self.makeHarness(startDate: mondayNoon)
        defer { h.cleanup() }

        // Setup existing group with Binance and an existing schedule while unlocked
        let binance = h.configStore.load().apps[0]
        let existingGroup = AppGroup(name: "Finanzas", dailyEntryLimit: 2)
        h.router.saveGroup(existingGroup, memberAppIDs: [binance.id])

        let existingSchedule = ProtectedSchedule(
            name: "Trabajo",
            weekdays: [2, 3, 4, 5, 6],
            startMinuteOfDay: 9 * 60,
            endMinuteOfDay: 18 * 60,
            enforcement: .hardBlock
        )
        h.router.saveSchedule(existingSchedule)

        // Grant an active pass so we can verify revokePass still works while locked
        h.passStore.grantPass(for: "Binance", minutes: 10, at: mondayNoon)
        XCTAssertTrue(h.passStore.hasActivePass(for: "Binance", at: mondayNoon))

        // Lock to Sunday 10:00-12:00 (Monday noon is locked!)
        let lock = SettingsLockConfig(
            isEnabled: true,
            mode: .scheduledWindow,
            weekdays: [1],
            startMinuteOfDay: 10 * 60,
            endMinuteOfDay: 12 * 60
        )
        h.router.saveSettingsLock(lock)
        XCTAssertFalse(h.router.canModifyExistingRules())

        // 1. Adding brand-new enabled app ("Instagram") is ALLOWED
        let instagram = AppRule.fromDefaults(appName: "Instagram", defaults: h.configStore.load().defaults)
        XCTAssertTrue(h.router.saveApp(instagram))
        XCTAssertTrue(h.configStore.load().apps.contains(where: { $0.passKey == "instagram" }))

        // 1b. Adding brand-new DISABLED app while locked is REJECTED (prevents bypassing .allApps schedules)
        let disabledReddit = AppRule(displayName: "Reddit", isEnabled: false)
        XCTAssertFalse(h.router.saveApp(disabledReddit))
        XCTAssertFalse(h.configStore.load().apps.contains(where: { $0.passKey == "reddit" }))

        // 2. Editing or toggling existing app ("Binance") by ID, duplicate passKey, or diacritic/case variant is REJECTED
        var editedBinance = h.configStore.load().apps.first(where: { $0.passKey == "binance" })!
        editedBinance.isEnabled = false
        editedBinance.baseHoldSeconds = 1
        XCTAssertFalse(h.router.saveApp(editedBinance))
        let spoofedBinance = AppRule(displayName: "Bínance", passKey: "fake-key", isEnabled: true, baseHoldSeconds: 1)
        XCTAssertFalse(h.router.saveApp(spoofedBinance))

        let reloadedBinance = h.configStore.load().apps.first(where: { $0.passKey == "binance" })!
        XCTAssertTrue(reloadedBinance.isEnabled)
        XCTAssertEqual(reloadedBinance.baseHoldSeconds, 10)

        // 3. Deleting existing app is REJECTED
        XCTAssertFalse(h.router.deleteApp(id: reloadedBinance.id))
        XCTAssertTrue(h.configStore.load().apps.contains(where: { $0.id == reloadedBinance.id }))

        // 4. Adding a brand-new group is ALLOWED, but strips apps already assigned to another group (Binance!)
        let newGroup = AppGroup(name: "Redes", dailyEntryLimit: 50)
        XCTAssertTrue(h.router.saveGroup(newGroup, memberAppIDs: [instagram.id, reloadedBinance.id]))
        let afterGroup = h.configStore.load()
        XCTAssertTrue(afterGroup.groups.contains(where: { $0.id == newGroup.id }))
        XCTAssertEqual(afterGroup.apps.first(where: { $0.id == instagram.id })?.groupID, newGroup.id)
        XCTAssertEqual(afterGroup.apps.first(where: { $0.id == reloadedBinance.id })?.groupID, existingGroup.id)

        // 5. Editing or deleting existing group is REJECTED
        var editedGroup = existingGroup
        editedGroup.dailyEntryLimit = 99
        XCTAssertFalse(h.router.saveGroup(editedGroup, memberAppIDs: []))
        XCTAssertFalse(h.router.deleteGroup(id: existingGroup.id))
        let afterGroupAttempts = h.configStore.load()
        XCTAssertEqual(afterGroupAttempts.groups.first(where: { $0.id == existingGroup.id })?.dailyEntryLimit, 2)
        XCTAssertEqual(afterGroupAttempts.apps.first(where: { $0.id == reloadedBinance.id })?.groupID, existingGroup.id)

        // 6. Adding a brand-new schedule is ALLOWED; editing/deleting existing schedule is REJECTED
        let newSchedule = ProtectedSchedule(name: "Noche", weekdays: [1, 2, 3, 4, 5, 6, 7], startMinuteOfDay: 22 * 60, endMinuteOfDay: 7 * 60)
        XCTAssertTrue(h.router.saveSchedule(newSchedule))
        var editedSchedule = existingSchedule
        editedSchedule.isEnabled = false
        XCTAssertFalse(h.router.saveSchedule(editedSchedule))
        XCTAssertFalse(h.router.deleteSchedule(id: existingSchedule.id))
        let afterSchedule = h.configStore.load()
        XCTAssertEqual(afterSchedule.schedules.count, 2)
        XCTAssertTrue(afterSchedule.schedules.first(where: { $0.id == existingSchedule.id })?.isEnabled == true)

        // 7. Modifying global defaults or disabling the lock is REJECTED
        var relaxedDefaults = afterSchedule.defaults
        relaxedDefaults.baseHoldSeconds = 1
        XCTAssertFalse(h.router.saveDefaults(relaxedDefaults))
        XCTAssertFalse(h.router.saveSettingsLock(SettingsLockConfig(isEnabled: false)))
        let afterLockAttempts = h.configStore.load()
        XCTAssertEqual(afterLockAttempts.defaults.baseHoldSeconds, 10)
        XCTAssertTrue(afterLockAttempts.settingsLock.isEnabled)

        // 8. Revoking active pass in Hoy is still ALLOWED
        h.router.revokePass(key: "binance")
        XCTAssertFalse(h.passStore.hasActivePass(for: "Binance", at: mondayNoon))

        // 9. requestSettingsUnlock no-ops when mode is .scheduledWindow (does not support cooldown)
        await h.router.requestSettingsUnlock()
        XCTAssertTrue(h.alerts.settingsUnlockReadyDelays.isEmpty)
    }

    @MainActor
    func testCooldownUnlockLifecycleAndNotifications() async {
        let h = Self.makeHarness()
        defer { h.cleanup() }

        let lock = SettingsLockConfig(
            isEnabled: true,
            mode: .cooldown,
            cooldownDelayMinutes: 60,
            unlockWindowMinutes: 15
        )
        h.router.saveSettingsLock(lock)
        XCTAssertFalse(h.router.canModifyExistingRules())

        // Request unlock -> sets pendingUnlockAt + schedules ready alert; duplicate request is a no-op
        await h.router.requestSettingsUnlock()
        await h.router.requestSettingsUnlock()
        XCTAssertEqual(h.alerts.settingsUnlockReadyDelays, [3600])
        if case let .locked(_, pendingAt) = h.router.settingsLockState() {
            XCTAssertEqual(pendingAt, h.clock.now().addingTimeInterval(3600))
        } else {
            XCTFail("Expected .locked with pendingUnlockAt")
        }

        // Cancel pending request -> clears pendingUnlockAt + cancels ready alert
        h.router.cancelPendingSettingsUnlock()
        XCTAssertEqual(h.alerts.settingsUnlockReadyCancelCount, 2) // 1 on saveSettingsLock + 1 on cancel
        XCTAssertEqual(h.router.settingsLockState(), .locked(nextScheduledWindow: nil, pendingUnlockAt: nil))

        // Re-request and advance clock past 60m -> .cooldownReady (still cannot modify existing rules!)
        await h.router.requestSettingsUnlock()
        h.clock.advance(by: 3600)
        XCTAssertEqual(h.router.settingsLockState(), .cooldownReady)
        XCTAssertFalse(h.router.canModifyExistingRules())

        var binance = h.configStore.load().apps[0]
        binance.baseHoldSeconds = 25
        XCTAssertFalse(h.router.saveApp(binance))
        XCTAssertEqual(h.configStore.load().apps[0].baseHoldSeconds, 10)

        // Explicit activation -> .unlocked(.cooldownWindow) -> edits & lock changes now succeed!
        h.router.activateCooldownUnlock()
        XCTAssertTrue(h.router.canModifyExistingRules())
        if case let .unlocked(.cooldownWindow(until)) = h.router.settingsLockState() {
            XCTAssertEqual(until, h.clock.now().addingTimeInterval(15 * 60))
        } else {
            XCTFail("Expected .unlocked(.cooldownWindow)")
        }

        XCTAssertTrue(h.router.saveApp(binance))
        XCTAssertEqual(h.configStore.load().apps[0].baseHoldSeconds, 25)

        // Early manual re-lock via lockSettingsNow()
        let cancelsBefore = h.alerts.settingsUnlockReadyCancelCount
        h.router.lockSettingsNow()
        XCTAssertFalse(h.router.canModifyExistingRules())
        XCTAssertEqual(h.alerts.settingsUnlockReadyCancelCount, cancelsBefore + 1)
        XCTAssertEqual(h.router.settingsLockState(), .locked(nextScheduledWindow: nil, pendingUnlockAt: nil))

        // Re-unlock, verify strict expiry at exact unlockedUntil boundary via FrictionRouter
        await h.router.requestSettingsUnlock()
        h.clock.advance(by: 3600)
        h.router.activateCooldownUnlock()
        XCTAssertTrue(h.router.canModifyExistingRules())
        h.clock.advance(by: 15 * 60)
        XCTAssertFalse(h.router.canModifyExistingRules())
        binance.baseHoldSeconds = 30
        XCTAssertFalse(h.router.saveApp(binance))

        // Re-unlock again and verify saveSettingsLock succeeds during .unlocked(.cooldownWindow)
        await h.router.requestSettingsUnlock()
        h.clock.advance(by: 3600)
        h.router.activateCooldownUnlock()
        var updatedLock = lock
        updatedLock.cooldownDelayMinutes = 120
        XCTAssertTrue(h.router.saveSettingsLock(updatedLock))
        XCTAssertEqual(h.configStore.load().settingsLock.cooldownDelayMinutes, 120)
        // Saving a reconfigured enabled cooldown lock clears unlockedUntil and locks immediately
        XCTAssertFalse(h.router.canModifyExistingRules())
    }

    @MainActor
    func testSaveAppearanceRevokeAllPassesAndResetStoredActivityRespectSettingsLock() async {
        let h = Self.makeHarness()
        defer { h.cleanup() }

        // Add a second app, group, and schedule, and grant passes + record usage + orphaned active session
        let lemon = AppRule(displayName: "Lemon Cash", dailyEntryLimit: 5)
        XCTAssertTrue(h.router.saveApp(lemon))
        let group = AppGroup(name: "Finanzas", dailyEntryLimit: 8)
        XCTAssertTrue(h.router.saveGroup(group, memberAppIDs: [lemon.id]))
        let schedule = ProtectedSchedule(name: "Noche", weekdays: [1, 2, 3, 4, 5, 6, 7], startMinuteOfDay: 23 * 60, endMinuteOfDay: 7 * 60)
        XCTAssertTrue(h.router.saveSchedule(schedule))

        let d1 = h.router.evaluateAndResolve(appName: "Binance")
        _ = h.router.present(decision: d1, isPreview: false)
        await h.router.handleEnter()

        let d2 = h.router.evaluateAndResolve(appName: "Lemon Cash")
        _ = h.router.present(decision: d2, isPreview: false)
        await h.router.handleEnter()

        // Create an orphaned active session (no active pass) to confirm revokeAllPasses cleans it up too
        h.usageLogStore.startActiveSession(passKey: "orphan", eventID: UUID(), at: h.clock.now())

        // Lock settings via cooldown mode
        let lock = SettingsLockConfig(isEnabled: true, mode: .cooldown, cooldownDelayMinutes: 60, unlockWindowMinutes: 15)
        XCTAssertTrue(h.router.saveSettingsLock(lock))
        XCTAssertFalse(h.router.canModifyExistingRules())

        // 1. saveAppearance is ALWAYS allowed while locked
        h.router.saveAppearance(.light)
        XCTAssertEqual(h.configStore.load().appearance, .light)

        // 2. resetStoredActivityData is REJECTED while locked (prevents bypassing today's daily caps!)
        XCTAssertFalse(h.router.resetStoredActivityData())
        XCTAssertEqual(h.usageLogStore.allEvents().count, 2)
        XCTAssertEqual(h.passStore.activePasses(at: h.clock.now()).count, 2)

        // 3. revokeAllPasses is ALLOWED while locked, cancels overtime alerts for passes + orphaned active sessions
        let passesRevBefore = h.router.passesRevision
        h.router.revokeAllPasses()
        XCTAssertEqual(h.router.passesRevision, passesRevBefore + 1)
        XCTAssertTrue(h.passStore.activePasses(at: h.clock.now()).isEmpty)
        XCTAssertNil(h.usageLogStore.activeSession(for: "binance"))
        XCTAssertNil(h.usageLogStore.activeSession(for: "lemon-cash"))
        XCTAssertNil(h.usageLogStore.activeSession(for: "orphan"))
        XCTAssertTrue(Set(h.alerts.cancelledPassKeys).isSuperset(of: ["binance", "lemon-cash", "orphan"]))

        // 4. Unlock via cooldown -> resetStoredActivityData SUCCEEDS, wipes events + passes + alerts, preserves all rules/groups/schedules/defaults/lock/appearance
        await h.router.requestSettingsUnlock()
        h.clock.advance(by: 3600)
        h.router.activateCooldownUnlock()
        XCTAssertTrue(h.router.canModifyExistingRules())

        h.passStore.grantPass(for: "Binance", minutes: 10, at: h.clock.now())
        let metricsRevBefore = h.router.metricsRevision
        let passesRevBeforeReset = h.router.passesRevision
        let cancelsBeforeReset = h.alerts.cancelledPassKeys.count
        XCTAssertTrue(h.router.resetStoredActivityData())
        XCTAssertEqual(h.router.metricsRevision, metricsRevBefore + 1)
        XCTAssertEqual(h.router.passesRevision, passesRevBeforeReset + 1)
        XCTAssertGreaterThan(h.alerts.cancelledPassKeys.count, cancelsBeforeReset)
        XCTAssertTrue(h.usageLogStore.allEvents().isEmpty)
        XCTAssertTrue(h.passStore.activePasses(at: h.clock.now()).isEmpty)

        // Rules, groups, schedules, defaults, settingsLock, and appearance are 100% intact
        let preserved = h.configStore.load()
        XCTAssertEqual(preserved.apps.count, 2)
        XCTAssertEqual(preserved.groups.count, 1)
        XCTAssertEqual(preserved.schedules.count, 1)
        XCTAssertEqual(preserved.defaults.baseHoldSeconds, 10)
        XCTAssertEqual(preserved.appearance, .light)
        XCTAssertTrue(preserved.settingsLock.isEnabled)
    }

    @MainActor
    func testDeepLinkAndSilentReopenClampLegacy120MinOvertimeAlertTo60Min() async {
        let h = Self.makeHarness()
        defer { h.cleanup() }

        // Persist raw legacy config with overtimeAlertMinutes = 120 directly via ConfigStore.save
        var rawConfig = h.configStore.load()
        rawConfig.apps[0].overtimeAlertEnabled = true
        rawConfig.apps[0].overtimeAlertMinutes = 120
        rawConfig.apps[0].passMinutes = 120
        h.configStore.save(rawConfig)

        // Deep link with explicit hold clamps overtimeAlertMinutes to 60
        let url = URL(string: "screenfriction://pause?app=Binance&hold=15")!
        h.router.handleDeepLink(url)
        XCTAssertEqual(h.router.activeSession?.overtimeAlertMinutes, 60)
        XCTAssertEqual(h.router.activeSession?.passMinutes, 60)
        h.router.clearSession(id: h.router.activeSession!.id)

        // Silent reopen clamps overtime alert scheduling to <= 60 min (3600s)
        h.passStore.grantPass(for: "Binance", minutes: 60, at: h.clock.now())
        h.usageLogStore.startActiveSession(passKey: "binance", eventID: UUID(), at: h.clock.now())
        h.clock.advance(by: 600) // 10 min elapsed
        h.router.handleAppClosed(appName: "Binance")
        h.clock.advance(by: 30)
        await h.router.handleSilentAppOpen(appName: "Binance")
        XCTAssertEqual(h.alerts.scheduled.last?.afterSeconds, 3000) // 60m - 10m = 50m = 3000s (not 110m!)
    }

    @MainActor
    func testCooldownLifecycleCloseReopenRevokeNotificationActionsAndBreathingHaptics() async {
        let h = Self.makeHarness()
        defer { h.cleanup() }

        var binance = h.configStore.load().apps[0]
        binance.passMinutes = 5
        binance.cooldownMinutes = 15
        binance.dailyEntryLimit = 10
        XCTAssertTrue(h.router.saveApp(binance))

        // 1. Pause presentation + breathing haptic deduplication
        let d1 = h.router.evaluateAndResolve(appName: "Binance")
        let s1 = h.router.present(decision: d1, isPreview: false)!
        h.router.handleBreathingPhaseChanged(sessionID: s1.id, phaseIndex: 0, phase: .inhale)
        h.router.handleBreathingPhaseChanged(sessionID: s1.id, phaseIndex: 0, phase: .inhale) // deduped
        h.router.handleBreathingPhaseChanged(sessionID: s1.id, phaseIndex: 1, phase: .hold)
        XCTAssertEqual(h.haptics.breathingCues, [.inhale, .hold])

        // Disabling guided breathing suppresses breathing haptics
        h.router.saveGuidedBreathingEnabled(false)
        h.router.handleBreathingPhaseChanged(sessionID: s1.id, phaseIndex: 2, phase: .exhale)
        XCTAssertEqual(h.haptics.breathingCues, [.inhale, .hold])
        h.router.saveGuidedBreathingEnabled(true)

        // 2. Enter grants 5m pass + schedules repeating overtime alerts + arms post-pass 15m cooldown
        await h.router.handleEnter()
        XCTAssertEqual(h.alerts.scheduled.last?.repeatFollowUps, true)
        XCTAssertTrue(h.router.activeCooldowns().isEmpty) // pass still active

        // 3. After pass expires (+5m = 300s), cooldown hard-blocks for 15m (until +1200s)
        h.clock.advance(by: 300)
        XCTAssertEqual(h.router.activeCooldowns().map(\.passKey), ["binance"])
        let duringCooldown = h.router.evaluateAndResolve(appName: "Binance")
        if case let .blocked(ctx) = duringCooldown, case let .cooldown(until) = ctx.reason {
            XCTAssertEqual(until, h.clock.now().addingTimeInterval(900))
        } else {
            XCTFail("Expected cooldown hard block after pass expiry")
        }

        // Dismissing cooldown block logs .blockedByCooldown (counts as resisted)
        _ = h.router.present(decision: duringCooldown, isPreview: false)
        h.router.handleCancel()
        XCTAssertEqual(h.usageLogStore.allEvents().last?.kind, .blockedByCooldown)

        // 4. After cooldown finishes (+900s), pause resumes normally
        h.clock.advance(by: 900)
        XCTAssertTrue(h.router.activeCooldowns().isEmpty)
        let afterCooldown = h.router.evaluateAndResolve(appName: "Binance")
        guard case .pause = afterCooldown else {
            XCTFail("Expected normal pause after cooldown expiry")
            return
        }

        // 5. Enter again, then trigger notification "Salir y cerrar pase" -> cancels alerts, revokes pass, starts immediate cooldown
        _ = h.router.present(decision: afterCooldown, isPreview: false)
        await h.router.handleEnter()
        h.clock.advance(by: 60)
        h.router.handleNotificationEndSession(passKey: "binance")
        XCTAssertFalse(h.passStore.hasActivePass(for: "Binance"))
        XCTAssertEqual(h.router.activeCooldowns().map(\.passKey), ["binance"])
        XCTAssertTrue(h.alerts.cancelledPassKeys.contains("binance"))

        // 6. Snooze banner action schedules a 5-min reminder; test notification calls scheduleTestBannerAlert
        await h.router.handleNotificationSnooze(appName: "Binance", passKey: "binance", minutes: 5)
        XCTAssertEqual(h.alerts.scheduled.last?.afterSeconds, 300)
        let testSent = await h.router.sendTestNotification(afterSeconds: 3)
        XCTAssertTrue(testSent)
        XCTAssertEqual(h.alerts.testBannerCount, 1)

        // 7. Resetting stored data while unlocked clears cooldowns too
        XCTAssertTrue(h.router.resetStoredActivityData())
        XCTAssertTrue(h.router.activeCooldowns().isEmpty)
    }

    @MainActor
    func testLateClosePastPassExpiryStartsCooldownAndClearingOrRenamingWhileActiveDoesNotResurrect() async {
        let h = Self.makeHarness()
        defer { h.cleanup() }

        var binance = h.configStore.load().apps[0]
        binance.passMinutes = 5
        binance.cooldownMinutes = 15
        binance.dailyEntryLimit = 10
        XCTAssertTrue(h.router.saveApp(binance))

        // 1. User enters and stays inside for 25 min (past 5m pass + 15m pre-armed cooldown), then closes
        let d1 = h.router.evaluateAndResolve(appName: "Binance")
        _ = h.router.present(decision: d1, isPreview: false)
        await h.router.handleEnter()
        h.clock.advance(by: 25 * 60) // +1500s: pass and pre-armed cooldown already expired
        XCTAssertTrue(h.router.activeCooldowns().isEmpty)

        h.router.handleAppClosed(appName: "Binance")
        // Fresh 15m cooldown starts from close timestamp because a live session segment was open
        let expectedEnd = h.clock.now().addingTimeInterval(15 * 60)
        XCTAssertEqual(h.router.activeCooldowns().first?.endsAt, expectedEnd)

        // Closing again with no open session must NOT extend the cooldown
        h.clock.advance(by: 60)
        h.router.handleAppClosed(appName: "Binance")
        XCTAssertEqual(h.router.activeCooldowns().first?.endsAt, expectedEnd)

        // 2. While Modo Estricto is locked, editing cooldownMinutes to 0 or resetting data is blocked
        let lock = SettingsLockConfig(isEnabled: true, mode: .cooldown, cooldownDelayMinutes: 60, unlockWindowMinutes: 15)
        XCTAssertTrue(h.router.saveSettingsLock(lock))
        var relaxed = binance
        relaxed.cooldownMinutes = 0
        XCTAssertFalse(h.router.saveApp(relaxed))
        XCTAssertFalse(h.router.resetStoredActivityData())
        XCTAssertEqual(h.router.activeCooldowns().first?.passKey, "binance")

        // Preferences (breathing, style & repeat alerts) remain editable under Modo Estricto
        h.router.saveGuidedBreathingEnabled(false)
        h.router.saveBreathingStyle(.torus)
        h.router.saveRepeatOvertimeAlerts(false)
        XCTAssertFalse(h.configStore.load().guidedBreathingEnabled)
        XCTAssertEqual(h.configStore.load().breathingStyle, .torus)
        XCTAssertFalse(h.configStore.load().repeatOvertimeAlerts)

        // CoreHaptics breathing session lifecycle: starts on appear, scoped disappear ignores stale session IDs,
        // hard-blocked sessions never start breathing, and disable/background/clearSession all stop cleanly
        // (Use "Instagram" since "Binance" is currently in active cooldown above.)
        h.router.saveGuidedBreathingEnabled(true)
        let firstPreview = h.router.startPreviewPause(for: "Instagram")
        XCTAssertFalse(firstPreview.isHardBlocked)
        let startsBefore = h.haptics.startedBreathingDurations.count
        let stopsBefore = h.haptics.stoppedBreathingCount
        h.router.handleBreathingSessionAppear(sessionID: firstPreview.id)
        XCTAssertEqual(h.haptics.startedBreathingDurations.count, startsBefore + 1)

        // Replacement session immediately stops prior breathing haptics; stale onDisappear MUST NOT trigger a second stop
        let replacementPreview = h.router.startPreviewPause(for: "Instagram")
        XCTAssertEqual(h.haptics.stoppedBreathingCount, stopsBefore + 1)
        h.router.handleBreathingSessionAppear(sessionID: replacementPreview.id)
        XCTAssertEqual(h.haptics.startedBreathingDurations.count, startsBefore + 2)
        h.router.handleBreathingSessionDisappear(sessionID: firstPreview.id)
        XCTAssertEqual(h.haptics.stoppedBreathingCount, stopsBefore + 1)

        // Matching disappear stops haptics
        h.router.handleBreathingSessionDisappear(sessionID: replacementPreview.id)
        XCTAssertEqual(h.haptics.stoppedBreathingCount, stopsBefore + 2)

        // clearSession, handleSceneBackground, and saveGuidedBreathingEnabled(false) all stop haptics
        h.router.handleBreathingSessionAppear(sessionID: replacementPreview.id)
        h.router.clearSession(id: replacementPreview.id)
        XCTAssertEqual(h.haptics.stoppedBreathingCount, stopsBefore + 3)

        let bgSession = h.router.startPreviewPause(for: "Instagram")
        h.router.handleBreathingSessionAppear(sessionID: bgSession.id)
        h.router.handleSceneBackground()
        XCTAssertEqual(h.haptics.stoppedBreathingCount, stopsBefore + 4)

        let disableSession = h.router.startPreviewPause(for: "Instagram")
        h.router.handleBreathingSessionAppear(sessionID: disableSession.id)
        h.router.saveGuidedBreathingEnabled(false)
        XCTAssertEqual(h.haptics.stoppedBreathingCount, stopsBefore + 5)
        h.router.handleCancel()

        // Hard-blocked session stops any running breathing haptics on replacement and never starts new ones
        h.router.saveGuidedBreathingEnabled(true)
        let preBlock = h.router.startPreviewPause(for: "Instagram")
        h.router.handleBreathingSessionAppear(sessionID: preBlock.id)
        let stopsBeforeBlocked = h.haptics.stoppedBreathingCount
        let blocked = PolicyDecision.blocked(
            BlockedContext(appName: "Binance", passKey: "binance", groupID: nil, reason: .appDailyCap(used: 3, limit: 3))
        )
        let blockedSession = h.router.present(decision: blocked, isPreview: true)!
        XCTAssertEqual(h.haptics.stoppedBreathingCount, stopsBeforeBlocked + 1)
        let startsBeforeBlocked = h.haptics.startedBreathingDurations.count
        h.router.handleBreathingSessionAppear(sessionID: blockedSession.id)
        XCTAssertEqual(h.haptics.startedBreathingDurations.count, startsBeforeBlocked)
        h.router.handleCancel()

        // Unlock, set cooldownMinutes = 0 while a pass is active -> revoking must NOT resurrect cooldown
        await h.router.requestSettingsUnlock()
        h.clock.advance(by: 3600)
        h.router.activateCooldownUnlock()
        h.passStore.grantPass(for: "Binance", minutes: 5, cooldownMinutes: 15, at: h.clock.now())
        XCTAssertTrue(h.router.saveApp(relaxed))
        h.router.revokePass(key: "binance")
        XCTAssertTrue(h.router.activeCooldowns().isEmpty)
    }

    @MainActor
    func testBreathingHapticsScenePhaseLifecycleOffsetAndDiagnosticPulse() {
        let h = Self.makeHarness()
        defer { h.cleanup() }

        let session = h.router.startPreviewPause(for: "Binance")
        // Becoming active 0.4s after session start forwards elapsed offset and is idempotent on repeat calls
        h.router.handleBreathingSessionActive(sessionID: session.id, elapsedSeconds: 0.4)
        h.router.handleBreathingSessionActive(sessionID: session.id, elapsedSeconds: 0.8)
        XCTAssertEqual(h.haptics.startedBreathingDurations, [session.holdSeconds])
        XCTAssertEqual(h.haptics.startedBreathingOffsets.count, 1)
        XCTAssertEqual(h.haptics.startedBreathingOffsets[0], 0.4, accuracy: 0.001)

        // Going inactive stops haptics; returning active resumes phase-locked to updated elapsed time
        h.router.handleBreathingSessionInactive(sessionID: session.id)
        XCTAssertEqual(h.haptics.stoppedBreathingCount, 1)
        h.router.handleBreathingSessionActive(sessionID: session.id, elapsedSeconds: 3.2)
        XCTAssertEqual(h.haptics.startedBreathingDurations.count, 2)
        XCTAssertEqual(h.haptics.startedBreathingOffsets.last ?? 0, 3.2, accuracy: 0.001)

        // Diagnostic pulse delegates to haptics engine
        let diag = h.router.runHapticDiagnosticPulse()
        XCTAssertTrue(diag.coreHapticsSucceeded)
        XCTAssertEqual(h.haptics.diagnosticPulseCount, 1)
    }

    @MainActor
    func testResetStoredActivityDataRespectsAllFourStrictModeStates() async {
        // Sunday 2026-12-27 10:30 UTC (weekday 1, minute 630)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let sunday1030 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 27, hour: 10, minute: 30))!
        let h = Self.makeHarness(startDate: sunday1030)
        defer { h.cleanup() }

        // Enable combined mode: Sunday 10:00–12:00 weekly window OR 30 min cooldown
        let lock = SettingsLockConfig(
            isEnabled: true,
            mode: .windowOrCooldown,
            weekdays: [1],
            startMinuteOfDay: 10 * 60,
            endMinuteOfDay: 12 * 60,
            cooldownDelayMinutes: 30,
            unlockWindowMinutes: 15
        )
        XCTAssertTrue(h.router.saveSettingsLock(lock))

        // 1. Inside scheduled window (.unlocked(.scheduledWindow)) -> reset allowed
        h.passStore.grantPass(for: "Binance", minutes: 5, at: h.clock.now())
        XCTAssertTrue(h.router.resetStoredActivityData())
        XCTAssertFalse(h.passStore.hasActivePass(for: "Binance", at: h.clock.now()))

        // 2. Outside window (.locked) -> reset blocked
        h.clock.advance(by: 2 * 3600) // Sunday 12:30
        h.passStore.grantPass(for: "Binance", minutes: 5, at: h.clock.now())
        XCTAssertFalse(h.router.resetStoredActivityData())
        XCTAssertTrue(h.passStore.hasActivePass(for: "Binance", at: h.clock.now()))

        // 3. Cooldown ready but not activated (.cooldownReady) -> still blocked
        await h.router.requestSettingsUnlock()
        h.clock.advance(by: 31 * 60)
        XCTAssertEqual(h.router.settingsLockState(), .cooldownReady)
        XCTAssertFalse(h.router.resetStoredActivityData())

        // 4. Cooldown unlock window active (.unlocked(.cooldownWindow)) -> reset allowed
        h.router.activateCooldownUnlock()
        XCTAssertTrue(h.router.resetStoredActivityData())
        XCTAssertFalse(h.passStore.hasActivePass(for: "Binance", at: h.clock.now()))
    }

    @MainActor
    func testHapticIntensitySyncsOnInitStaysEditableWhenLockedStopsAtZeroAndPreviewsLevel() {
        let h = Self.makeHarness()
        defer { h.cleanup() }

        // Router init syncs default 75% intensity to haptics engine
        XCTAssertEqual(h.haptics.intensityPercentHistory.first, 75)

        // Enable strict mode lock -> haptic intensity preference stays editable
        let lock = SettingsLockConfig(isEnabled: true, mode: .cooldown, cooldownDelayMinutes: 60, unlockWindowMinutes: 15)
        XCTAssertTrue(h.router.saveSettingsLock(lock))
        XCTAssertFalse(h.router.canModifyExistingRules())

        h.router.saveHapticIntensityPercent(100)
        XCTAssertEqual(h.configStore.load().hapticIntensityPercent, 100)
        XCTAssertEqual(h.haptics.intensityPercentHistory.last, 100)

        h.router.playHapticLevelPreview()
        XCTAssertEqual(h.haptics.levelPreviewPulseCount, 1)

        // Active breathing session stops immediately when intensity drops to 0%, and new sessions do not start haptics at 0%
        let session = h.router.startPreviewPause(for: "Binance")
        h.router.handleBreathingSessionActive(sessionID: session.id, elapsedSeconds: 0)
        let stopsBeforeZero = h.haptics.stoppedBreathingCount
        let startsBeforeZero = h.haptics.startedBreathingDurations.count

        h.router.saveHapticIntensityPercent(0)
        XCTAssertEqual(h.configStore.load().hapticIntensityPercent, 0)
        XCTAssertEqual(h.haptics.intensityPercentHistory.last, 0)
        XCTAssertEqual(h.haptics.stoppedBreathingCount, stopsBeforeZero + 1)

        let mutedSession = h.router.startPreviewPause(for: "Binance")
        h.router.handleBreathingSessionActive(sessionID: mutedSession.id, elapsedSeconds: 0)
        h.router.handleBreathingPhaseChanged(sessionID: mutedSession.id, phaseIndex: 0, phase: .inhale)
        XCTAssertEqual(h.haptics.startedBreathingDurations.count, startsBeforeZero)
        XCTAssertTrue(h.haptics.breathingCues.isEmpty)

        // Fresh router created from persisted non-default value (35%) syncs 35% on init
        h.configStore.updateHapticIntensityPercent(35)
        let freshHaptics = MockHaptics()
        let clock = h.clock
        _ = FrictionRouter(
            passStore: h.passStore,
            configStore: h.configStore,
            usageLogStore: h.usageLogStore,
            exitCoordinator: h.exit,
            haptics: freshHaptics,
            overtimeAlerts: h.alerts,
            clock: { clock.now() }
        )
        XCTAssertEqual(freshHaptics.intensityPercentHistory, [35])
    }

    @MainActor
    func testHandleAppClosedResolvesOpenSessionWhenAppNameIsNilSpringBoardUnrelatedOrFastSwitched() async {
        let h = Self.makeHarness()
        defer { h.cleanup() }

        var instagram = AppRule(
            displayName: "Instagram",
            isEnabled: true,
            baseHoldSeconds: 10,
            passMinutes: 5,
            cooldownMinutes: 10,
            overtimeAlertEnabled: true,
            overtimeAlertMinutes: 5
        )
        instagram.dailyEntryLimit = 10
        XCTAssertTrue(h.router.saveApp(instagram))

        // 1. Enter Instagram, exit with `appName == nil` (1-action Shortcut) -> cancels Instagram alerts, closes segment, records telemetry
        let d1 = h.router.evaluateAndResolve(appName: "Instagram")
        _ = h.router.present(decision: d1, isPreview: false)
        await h.router.handleEnter()
        h.clock.advance(by: 90)

        h.router.handleAppClosed(appName: nil)
        XCTAssertTrue(h.alerts.cancelledPassKeys.contains("instagram"))
        XCTAssertNil(h.usageLogStore.activeSession(for: "instagram")?.segmentStartedAt)
        XCTAssertEqual(h.usageLogStore.activeSession(for: "instagram")?.accumulatedSeconds, 90)
        XCTAssertEqual(h.router.lastAutoCloseReceivedAt(), h.clock.now())
        XCTAssertTrue(h.passStore.hasActivePass(for: "Instagram", at: h.clock.now()))

        // 2. Reopen Instagram silently, exit with legacy `Get Current App` returning "SpringBoard" -> still closes Instagram
        h.clock.advance(by: 30)
        await h.router.handleSilentAppOpen(appName: "Instagram")
        XCTAssertNotNil(h.usageLogStore.activeSession(for: "instagram")?.segmentStartedAt)
        h.clock.advance(by: 45)
        let cancelsBeforeSB = h.alerts.cancelledPassKeys.filter { $0 == "instagram" }.count

        h.router.handleAppClosed(appName: "SpringBoard")
        XCTAssertEqual(h.alerts.cancelledPassKeys.filter { $0 == "instagram" }.count, cancelsBeforeSB + 1)
        XCTAssertNil(h.usageLogStore.activeSession(for: "instagram")?.segmentStartedAt)
        XCTAssertEqual(h.usageLogStore.activeSession(for: "instagram")?.accumulatedSeconds, 135)

        // 3. Reopen Instagram silently, switch directly to Binance (already has active pass -> opens 0.2s before Instagram close fires):
        //    even if legacy `Get Current App` passes "Binance" (or nil), ONLY Instagram closes and Binance stays open!
        h.clock.advance(by: 10)
        await h.router.handleSilentAppOpen(appName: "Instagram")
        h.clock.advance(by: 60)

        let dBin = h.router.evaluateAndResolve(appName: "Binance")
        _ = h.router.present(decision: dBin, isPreview: false)
        await h.router.handleEnter()
        h.clock.advance(by: 0.2)

        let binCancelsBefore = h.alerts.cancelledPassKeys.filter { $0 == "binance" }.count
        h.router.handleAppClosed(appName: "Binance")
        XCTAssertNil(h.usageLogStore.activeSession(for: "instagram")?.segmentStartedAt)
        XCTAssertNotNil(h.usageLogStore.activeSession(for: "binance")?.segmentStartedAt)
        XCTAssertEqual(h.alerts.cancelledPassKeys.filter { $0 == "binance" }.count, binCancelsBefore)

        // 4. Quick close of single open app (< 2.5s) still closes immediately
        h.clock.advance(by: 0.5)
        h.router.handleAppClosed(appName: nil)
        XCTAssertNil(h.usageLogStore.activeSession(for: "binance")?.segmentStartedAt)
        XCTAssertEqual(h.alerts.cancelledPassKeys.filter { $0 == "binance" }.count, binCancelsBefore + 1)

        // 5. Lingering snoozed alert with NO open live session: `nil`, `"SpringBoard"`, and configured-but-closed `"Binance"`
        //    all cancel lingering alerts across Instagram without revoking passes or pushing cooldowns forward
        let igCooldownBeforeDup = h.passStore.activeCooldownEnd(for: "Instagram", at: h.clock.now().addingTimeInterval(400))
        let cancelsBeforeNil = h.alerts.cancelledPassKeys.filter { $0 == "instagram" }.count
        h.router.handleAppClosed(appName: nil)
        XCTAssertEqual(h.alerts.cancelledPassKeys.filter { $0 == "instagram" }.count, cancelsBeforeNil + 1)

        h.clock.advance(by: 60)
        h.router.handleAppClosed(appName: "SpringBoard")
        XCTAssertEqual(h.alerts.cancelledPassKeys.filter { $0 == "instagram" }.count, cancelsBeforeNil + 2)

        h.router.handleAppClosed(appName: "Binance")
        XCTAssertEqual(h.alerts.cancelledPassKeys.filter { $0 == "instagram" }.count, cancelsBeforeNil + 3)
        XCTAssertTrue(h.passStore.hasActivePass(for: "Instagram", at: h.clock.now()))
        XCTAssertEqual(
            h.passStore.activeCooldownEnd(for: "Instagram", at: h.clock.now().addingTimeInterval(400)),
            igCooldownBeforeDup
        )

        // 6. Whitespace ("   ") and unrelated app ("WhatsApp") close open live session; fast switch with nil & both < 2.5s closes ONLY oldest
        h.passStore.revokeAllPasses(at: h.clock.now())
        h.passStore.clearAllCooldowns()

        _ = h.router.present(decision: h.router.evaluateAndResolve(appName: "Instagram"), isPreview: false)
        await h.router.handleEnter()
        h.clock.advance(by: 20)
        h.router.handleAppClosed(appName: "   ")
        XCTAssertNil(h.usageLogStore.activeSession(for: "instagram")?.segmentStartedAt)

        await h.router.handleSilentAppOpen(appName: "Instagram")
        h.clock.advance(by: 20)
        h.router.handleAppClosed(appName: "WhatsApp")
        XCTAssertNil(h.usageLogStore.activeSession(for: "instagram")?.segmentStartedAt)

        // Fast switch where BOTH sessions are < 2.5s old (Instagram 1.0s earlier, Binance 0.2s earlier):
        // closing with `nil` closes ONLY Instagram (oldest) and keeps Binance open!
        await h.router.handleSilentAppOpen(appName: "Instagram")
        h.clock.advance(by: 1.0)
        _ = h.router.present(decision: h.router.evaluateAndResolve(appName: "Binance"), isPreview: false)
        await h.router.handleEnter()
        h.clock.advance(by: 0.2)
        h.router.handleAppClosed(appName: nil)
        XCTAssertNil(h.usageLogStore.activeSession(for: "instagram")?.segmentStartedAt)
        XCTAssertNotNil(h.usageLogStore.activeSession(for: "binance")?.segmentStartedAt)
        h.router.handleAppClosed(appName: nil)
        XCTAssertNil(h.usageLogStore.activeSession(for: "binance")?.segmentStartedAt)

        // 7. Multi-word app ("Lemon Cash") whose rule is deleted before post-expiry close preserves "Lemon Cash" display name in cooldown
        var defaults = h.configStore.load().defaults
        defaults.cooldownMinutes = 12
        XCTAssertTrue(h.router.saveDefaults(defaults))
        let lemonRule = AppRule(displayName: "Lemon Cash", isEnabled: true, baseHoldSeconds: 5, passMinutes: 2, cooldownMinutes: 12)
        XCTAssertTrue(h.router.saveApp(lemonRule))
        _ = h.router.present(decision: h.router.evaluateAndResolve(appName: "Lemon Cash"), isPreview: false)
        await h.router.handleEnter()
        XCTAssertTrue(h.router.deleteApp(id: lemonRule.id))
        h.clock.advance(by: 20 * 60) // past 2m pass + 12m pre-armed cooldown
        h.router.handleAppClosed(appName: nil)
        let lemonCooldown = h.router.activeCooldowns().first(where: { $0.passKey == "lemon-cash" })
        XCTAssertEqual(lemonCooldown?.displayName, "Lemon Cash")
    }
}
