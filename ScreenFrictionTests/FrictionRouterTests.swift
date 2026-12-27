import XCTest
@testable import ScreenFriction

@MainActor
private final class MockExitCoordinator: AppExitCoordinating {
    private(set) var cancelCount = 0
    private(set) var enteredApps: [String] = []

    func exitOnCancel() {
        cancelCount += 1
    }

    func exitOnEnter(appName: String) async {
        enteredApps.append(appName)
    }
}

@MainActor
private final class MockHaptics: HapticsFeedback {
    private(set) var readyCount = 0
    private(set) var cancelCount = 0
    private(set) var enterCount = 0

    func playReadyTick() {
        readyCount += 1
    }

    func playCancelImpact() {
        cancelCount += 1
    }

    func playEnterSuccess() {
        enterCount += 1
    }
}

final class FrictionRouterTests: XCTestCase {
    private static func makeIsolatedPassStore() -> (store: PassStore, cleanup: () -> Void) {
        let suiteName = "com.lmhv.screenfriction.tests.router.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        let store = PassStore(defaults: defaults, storageKey: "test.router.passes")
        return (store, { defaults.removePersistentDomain(forName: suiteName) })
    }

    @MainActor
    func testStartPauseSanitizesClampsAndAssignsFreshSessionID() {
        let (passStore, cleanup) = Self.makeIsolatedPassStore()
        defer { cleanup() }

        let exit = MockExitCoordinator()
        let haptics = MockHaptics()
        let fixedNow = Date(timeIntervalSince1970: 1_700_000_000)
        let router = FrictionRouter(
            passStore: passStore,
            exitCoordinator: exit,
            haptics: haptics,
            clock: { fixedNow }
        )

        router.startPause(appName: "  Tik   Tok!! ", holdSeconds: 0, passMinutes: 999, isPreview: false)
        let first = router.activeSession
        XCTAssertNotNil(first)
        XCTAssertEqual(first?.appName, "Tik Tok")
        XCTAssertEqual(first?.holdSeconds, 1)
        XCTAssertEqual(first?.passMinutes, 120)
        XCTAssertEqual(first?.isPreview, false)
        XCTAssertEqual(first?.startedAt, fixedNow)

        router.startPause(appName: "Binance", holdSeconds: 10, passMinutes: 5, isPreview: false)
        let second = router.activeSession
        XCTAssertNotNil(second)
        XCTAssertNotEqual(first?.id, second?.id)
    }

    @MainActor
    func testHandleReadyReachedFiresHapticOncePerSession() {
        let (passStore, cleanup) = Self.makeIsolatedPassStore()
        defer { cleanup() }

        let haptics = MockHaptics()
        let testRouter = FrictionRouter(
            passStore: passStore,
            exitCoordinator: MockExitCoordinator(),
            haptics: haptics
        )

        testRouter.startPause(appName: "Binance")
        testRouter.handleReadyReached()
        testRouter.handleReadyReached()
        XCTAssertEqual(haptics.readyCount, 1)

        testRouter.startPause(appName: "Binance")
        testRouter.handleReadyReached()
        XCTAssertEqual(haptics.readyCount, 2)
    }

    @MainActor
    func testLiveCancelPlaysHapticClearsSessionExitsOnceAndBlocksDoubleTap() {
        let (passStore, cleanup) = Self.makeIsolatedPassStore()
        defer { cleanup() }

        let exit = MockExitCoordinator()
        let haptics = MockHaptics()
        let router = FrictionRouter(
            passStore: passStore,
            exitCoordinator: exit,
            haptics: haptics
        )

        router.startPause(appName: "Binance", isPreview: false)
        router.handleCancel()
        router.handleCancel()

        XCTAssertNil(router.activeSession)
        XCTAssertEqual(haptics.cancelCount, 1)
        XCTAssertEqual(exit.cancelCount, 1)
        XCTAssertTrue(exit.enteredApps.isEmpty)
        XCTAssertFalse(passStore.hasActivePass(for: "Binance"))
    }

    @MainActor
    func testLiveEnterGrantsPassBumpsRevisionExitsOnceAndBlocksDoubleTap() async {
        let (passStore, cleanup) = Self.makeIsolatedPassStore()
        defer { cleanup() }

        let fixedNow = Date(timeIntervalSince1970: 1_700_000_000)
        let exit = MockExitCoordinator()
        let haptics = MockHaptics()
        let router = FrictionRouter(
            passStore: passStore,
            exitCoordinator: exit,
            haptics: haptics,
            clock: { fixedNow }
        )

        let initialRevision = router.passesRevision
        router.startPause(appName: "Binance", holdSeconds: 10, passMinutes: 5, isPreview: false)
        await router.handleEnter()
        await router.handleEnter()

        XCTAssertNil(router.activeSession)
        XCTAssertEqual(haptics.enterCount, 1)
        XCTAssertEqual(exit.enteredApps, ["Binance"])
        XCTAssertEqual(router.passesRevision, initialRevision + 1)
        XCTAssertTrue(passStore.hasActivePass(for: "Binance", at: fixedNow.addingTimeInterval(60)))
    }

    @MainActor
    func testPreviewCancelAndEnterNeverPersistPassesOrTriggerSystemExit() async {
        let (passStore, cleanup) = Self.makeIsolatedPassStore()
        defer { cleanup() }

        let fixedNow = Date(timeIntervalSince1970: 1_700_000_000)
        let exit = MockExitCoordinator()
        let haptics = MockHaptics()
        let router = FrictionRouter(
            passStore: passStore,
            exitCoordinator: exit,
            haptics: haptics,
            clock: { fixedNow }
        )

        router.startPause(appName: "Binance", isPreview: true)
        router.handleCancel()
        XCTAssertNil(router.activeSession)
        XCTAssertEqual(haptics.cancelCount, 1)
        XCTAssertEqual(exit.cancelCount, 0)
        XCTAssertFalse(passStore.hasActivePass(for: "Binance", at: fixedNow))

        router.startPause(appName: "Binance", isPreview: true)
        await router.handleEnter()
        XCTAssertNil(router.activeSession)
        XCTAssertEqual(haptics.enterCount, 1)
        XCTAssertTrue(exit.enteredApps.isEmpty)
        XCTAssertFalse(passStore.hasActivePass(for: "Binance", at: fixedNow))
    }

    @MainActor
    func testSceneBackgroundClearsActiveSessionAndUnlocksActions() {
        let (passStore, cleanup) = Self.makeIsolatedPassStore()
        defer { cleanup() }

        let router = FrictionRouter(
            passStore: passStore,
            exitCoordinator: MockExitCoordinator(),
            haptics: MockHaptics()
        )

        router.startPause(appName: "Binance")
        XCTAssertNotNil(router.activeSession)

        router.handleSceneBackground()
        XCTAssertNil(router.activeSession)
        XCTAssertFalse(router.isActionLocked)
    }

    @MainActor
    func testClearSessionOnlyClearsMatchingSessionID() {
        let (passStore, cleanup) = Self.makeIsolatedPassStore()
        defer { cleanup() }

        let router = FrictionRouter(
            passStore: passStore,
            exitCoordinator: MockExitCoordinator(),
            haptics: MockHaptics()
        )

        let first = router.startPause(appName: "Binance")
        let second = router.startPause(appName: "Instagram")

        router.clearSession(id: first.id)
        XCTAssertEqual(router.activeSession?.id, second.id)

        router.clearSession(id: second.id)
        XCTAssertNil(router.activeSession)
        XCTAssertFalse(router.isActionLocked)
    }

    @MainActor
    func testRevokePassRemovesFromStoreAndIncrementsRevision() {
        let (passStore, cleanup) = Self.makeIsolatedPassStore()
        defer { cleanup() }

        let fixedNow = Date(timeIntervalSince1970: 1_700_000_000)
        passStore.grantPass(for: "Binance", minutes: 5, at: fixedNow)

        let router = FrictionRouter(
            passStore: passStore,
            exitCoordinator: MockExitCoordinator(),
            haptics: MockHaptics(),
            clock: { fixedNow }
        )

        let before = router.passesRevision
        XCTAssertEqual(router.activePasses(at: fixedNow).count, 1)

        router.revokePass(key: "binance")
        XCTAssertEqual(router.passesRevision, before + 1)
        XCTAssertTrue(router.activePasses(at: fixedNow).isEmpty)
    }

    @MainActor
    func testHandleDeepLinkStartsLivePauseAndIgnoresUnrelatedURLs() {
        let (passStore, cleanup) = Self.makeIsolatedPassStore()
        defer { cleanup() }

        let router = FrictionRouter(
            passStore: passStore,
            exitCoordinator: MockExitCoordinator(),
            haptics: MockHaptics()
        )

        router.handleDeepLink(URL(string: "https://example.com/pause?app=Binance")!)
        XCTAssertNil(router.activeSession)

        router.handleDeepLink(URL(string: "screenfriction://unknown?app=Binance")!)
        XCTAssertNil(router.activeSession)

        router.handleDeepLink(URL(string: "screenfriction://pause?app=Instagram&hold=15&pass=3")!)
        XCTAssertEqual(router.activeSession?.appName, "Instagram")
        XCTAssertEqual(router.activeSession?.holdSeconds, 15)
        XCTAssertEqual(router.activeSession?.passMinutes, 3)
        XCTAssertEqual(router.activeSession?.isPreview, false)
    }
}
