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
    }

    func testHasActivePassIntentReflectsPassStoreState() async throws {
        let testAppName = "TestApp-\(UUID().uuidString.prefix(8))"
        defer { PassStore.shared.revokePass(for: testAppName) }

        var intent = HasActivePassIntent()
        intent.appName = testAppName

        let before = try await intent.perform()
        XCTAssertEqual(before.value, false)

        PassStore.shared.grantPass(for: testAppName, minutes: 5)

        let after = try await intent.perform()
        XCTAssertEqual(after.value, true)
    }

    @MainActor
    func testOpenFrictionScreenIntentConfiguresLivePauseSession() async throws {
        let testAppName = "TestApp-\(UUID().uuidString.prefix(8))"
        defer {
            PassStore.shared.revokePass(for: testAppName)
            FrictionRouter.shared.handleSceneBackground()
        }

        var intent = OpenFrictionScreenIntent()
        intent.appName = "  \(testAppName)!! "
        intent.holdSeconds = 0
        intent.passMinutes = 999

        _ = try await intent.perform()

        let session = FrictionRouter.shared.activeSession
        XCTAssertNotNil(session)
        XCTAssertEqual(session?.appName, testAppName)
        XCTAssertEqual(session?.holdSeconds, 1)
        XCTAssertEqual(session?.passMinutes, 120)
        XCTAssertEqual(session?.isPreview, false)
    }

    @MainActor
    func testCheckFrictionIntentSkipsPauseWhenActivePassExists() async throws {
        let testAppName = "TestApp-\(UUID().uuidString.prefix(8))"
        defer {
            PassStore.shared.revokePass(for: testAppName)
            FrictionRouter.shared.handleSceneBackground()
        }

        FrictionRouter.shared.handleSceneBackground()
        PassStore.shared.grantPass(for: testAppName, minutes: 5)

        var intent = CheckFrictionIntent()
        intent.appName = testAppName
        intent.holdSeconds = 10
        intent.passMinutes = 5

        _ = try await intent.perform()

        XCTAssertNil(FrictionRouter.shared.activeSession)
    }

    @MainActor
    func testCheckFrictionIntentClearsSessionWhenForegroundContinuationFails() async throws {
        let testAppName = "TestApp-\(UUID().uuidString.prefix(8))"
        defer {
            PassStore.shared.revokePass(for: testAppName)
            FrictionRouter.shared.handleSceneBackground()
        }

        FrictionRouter.shared.handleSceneBackground()
        PassStore.shared.revokePass(for: testAppName)

        let intent = CheckFrictionIntent()
        intent.appName = testAppName
        intent.holdSeconds = 10
        intent.passMinutes = 5

        _ = try await intent.perform()

        // Outside a real Shortcuts host, continueInForeground throws and the catch path must clear activeSession.
        XCTAssertNil(FrictionRouter.shared.activeSession)
    }
}
