import AppIntents
import XCTest
@testable import ScreenFriction

final class FrictionIntentsTests: XCTestCase {
    func testIntentSupportedModesMatchSpec() {
        XCTAssertEqual(
            CheckFrictionIntent.supportedModes,
            [.background, .foreground(.dynamic)]
        )
        XCTAssertEqual(HasActivePassIntent.supportedModes, .background)
        XCTAssertEqual(
            OpenFrictionScreenIntent.supportedModes,
            .foreground(.immediate)
        )
        XCTAssertEqual(EndAppSessionIntent.supportedModes, .background)
    }

    @MainActor
    func testHasActivePassIntentRespectsActivePassAndDisabledRule() async throws {
        let testAppName = "TestApp-\(UUID().uuidString.prefix(8))"
        defer {
            PassStore.shared.revokePass(for: testAppName)
            if let rule = ConfigStore.shared.rule(for: testAppName) {
                ConfigStore.shared.deleteApp(id: rule.id)
            }
        }

        let intent = HasActivePassIntent()
        intent.appName = testAppName

        let before = try await intent.perform()
        XCTAssertEqual(before.value, false)

        PassStore.shared.grantPass(for: testAppName, minutes: 5)
        let withPass = try await intent.perform()
        XCTAssertEqual(withPass.value, true)

        // Revoke pass, disable rule -> should return true (.allowSilently)
        PassStore.shared.revokePass(for: testAppName)
        let disabledRule = AppRule(displayName: testAppName, isEnabled: false)
        ConfigStore.shared.upsertApp(disabledRule)

        let whenDisabled = try await intent.perform()
        XCTAssertEqual(whenDisabled.value, true)
    }

    @MainActor
    func testOpenFrictionScreenIntentEvaluatesInAppPolicy() async throws {
        let testAppName = "TestApp-\(UUID().uuidString.prefix(8))"
        let customRule = AppRule(
            displayName: testAppName,
            isEnabled: true,
            baseHoldSeconds: 25,
            progressiveStepSeconds: 5,
            maxHoldSeconds: 60,
            passMinutes: 7,
            dailyEntryLimit: 3,
            capBehavior: .hardBlock,
            overtimeAlertEnabled: true,
            overtimeAlertMinutes: 7
        )
        ConfigStore.shared.upsertApp(customRule)
        defer {
            PassStore.shared.revokePass(for: testAppName)
            ConfigStore.shared.deleteApp(id: customRule.id)
            FrictionRouter.shared.handleSceneBackground()
        }

        let intent = OpenFrictionScreenIntent()
        intent.appName = "  \(testAppName)!! "

        _ = try await intent.perform()

        let session = FrictionRouter.shared.activeSession
        XCTAssertNotNil(session)
        XCTAssertEqual(session?.appName, testAppName)
        XCTAssertEqual(session?.holdSeconds, 25)
        XCTAssertEqual(session?.passMinutes, 7)
        XCTAssertEqual(session?.isPreview, false)
    }

    @MainActor
    func testCheckFrictionIntentSkipsPauseWhenActivePassExists() async throws {
        let testAppName = "TestApp-\(UUID().uuidString.prefix(8))"
        defer {
            PassStore.shared.revokePass(for: testAppName)
            if let rule = ConfigStore.shared.rule(for: testAppName) {
                ConfigStore.shared.deleteApp(id: rule.id)
            }
            FrictionRouter.shared.handleSceneBackground()
        }

        FrictionRouter.shared.handleSceneBackground()
        PassStore.shared.grantPass(for: testAppName, minutes: 5)

        let intent = CheckFrictionIntent()
        intent.appName = testAppName

        _ = try await intent.perform()

        XCTAssertNil(FrictionRouter.shared.activeSession)
    }

    @MainActor
    func testCheckFrictionIntentClearsSessionWithoutLoggingWhenForegroundContinuationFails() async throws {
        let testAppName = "TestApp-\(UUID().uuidString.prefix(8))"
        let eventsBefore = UsageLogStore.shared.allEvents().count
        defer {
            PassStore.shared.revokePass(for: testAppName)
            if let rule = ConfigStore.shared.rule(for: testAppName) {
                ConfigStore.shared.deleteApp(id: rule.id)
            }
            FrictionRouter.shared.handleSceneBackground()
        }

        FrictionRouter.shared.handleSceneBackground()
        PassStore.shared.revokePass(for: testAppName)

        let intent = CheckFrictionIntent()
        intent.appName = testAppName

        _ = try await intent.perform()

        XCTAssertNil(FrictionRouter.shared.activeSession)
        XCTAssertEqual(UsageLogStore.shared.allEvents().count, eventsBefore)
    }

    @MainActor
    func testEndAppSessionIntentKeepsActivePassAlive() async throws {
        let testAppName = "TestApp-\(UUID().uuidString.prefix(8))"
        defer {
            PassStore.shared.revokePass(for: testAppName)
            UsageLogStore.shared.clearActiveSession(passKey: AppNameSanitizer.passKey(for: testAppName))
        }

        PassStore.shared.grantPass(for: testAppName, minutes: 5)

        let intent = EndAppSessionIntent()
        intent.appName = testAppName
        _ = try await intent.perform()

        XCTAssertTrue(PassStore.shared.hasActivePass(for: testAppName))
    }

    @MainActor
    func testEndAppSessionIntentWithNilAppNameClosesOpenLiveSession() async throws {
        let testAppName = "TestCloseNil-\(UUID().uuidString.prefix(8))"
        let passKey = AppNameSanitizer.passKey(for: testAppName)
        let now = Date()
        defer {
            PassStore.shared.revokePass(for: testAppName)
            UsageLogStore.shared.clearActiveSession(passKey: passKey)
        }

        let event = UsageLogStore.shared.record(
            UsageEvent(
                timestamp: now,
                dayKey: UsageLogStore.dayKey(for: now),
                passKey: passKey,
                appName: testAppName,
                kind: .entered,
                holdSecondsWaited: 5,
                passMinutesGranted: 5
            )
        )
        PassStore.shared.grantPass(for: testAppName, minutes: 5, at: now)
        UsageLogStore.shared.startActiveSession(passKey: passKey, eventID: event.id, at: now.addingTimeInterval(-30))

        let intent = EndAppSessionIntent()
        intent.appName = nil
        _ = try await intent.perform()

        XCTAssertNil(UsageLogStore.shared.activeSession(for: passKey)?.segmentStartedAt)
        XCTAssertTrue(PassStore.shared.hasActivePass(for: testAppName))
        XCTAssertNotNil(FrictionRouter.shared.lastAutoCloseReceivedAt())
    }

    @MainActor
    func testNilOrEmptyAppNameDoesNotAutoRegisterOrPresentPause() async throws {
        let countBefore = ConfigStore.shared.load().apps.count
        FrictionRouter.shared.handleSceneBackground()

        let checkIntent = CheckFrictionIntent()
        checkIntent.appName = nil
        _ = try await checkIntent.perform()
        XCTAssertNil(FrictionRouter.shared.activeSession)

        let hasPassIntent = HasActivePassIntent()
        hasPassIntent.appName = "   "
        let passResult = try await hasPassIntent.perform()
        XCTAssertEqual(passResult.value, true)

        let openIntent = OpenFrictionScreenIntent()
        openIntent.appName = "---"
        _ = try await openIntent.perform()
        XCTAssertNil(FrictionRouter.shared.activeSession)

        XCTAssertEqual(ConfigStore.shared.load().apps.count, countBefore)
    }
}
