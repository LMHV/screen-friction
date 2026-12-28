import XCTest
@testable import ScreenFriction

private final class MockNotificationCenter: NotificationCenterProxy, @unchecked Sendable {
    struct ScheduledItem: Equatable {
        let identifier: String
        let title: String
        let body: String
        let afterSeconds: TimeInterval
        let categoryIdentifier: String?
        let userInfo: [String: String]
    }

    private let lock = NSLock()
    var authState: NotificationAuthState = .authorized
    var bannersEnabled = true
    var bannerStyle: NotificationBannerStyle = .persistent
    var soundEnabled = true
    var requestGrantResult = true
    private(set) var scheduled: [ScheduledItem] = []
    private(set) var removedIdentifiers: [String] = []
    private(set) var removedDeliveredIdentifiers: [String] = []

    func authorizationStatus() async -> NotificationAuthState {
        lock.withLock { authState }
    }

    func diagnostics() async -> NotificationDiagnostics {
        lock.withLock {
            NotificationDiagnostics(
                authState: authState,
                bannersEnabled: bannersEnabled,
                bannerStyle: bannerStyle,
                soundEnabled: soundEnabled
            )
        }
    }

    func requestAuthorization() async -> Bool {
        lock.withLock {
            if requestGrantResult { authState = .authorized }
            return requestGrantResult
        }
    }

    func addNotification(
        identifier: String,
        title: String,
        body: String,
        afterSeconds: TimeInterval
    ) async {
        await addNotification(
            identifier: identifier,
            title: title,
            body: body,
            afterSeconds: afterSeconds,
            categoryIdentifier: nil,
            userInfo: [:]
        )
    }

    func addNotification(
        identifier: String,
        title: String,
        body: String,
        afterSeconds: TimeInterval,
        categoryIdentifier: String?,
        userInfo: [String: String]
    ) async {
        lock.withLock {
            scheduled.removeAll(where: { $0.identifier == identifier })
            scheduled.append(ScheduledItem(
                identifier: identifier,
                title: title,
                body: body,
                afterSeconds: afterSeconds,
                categoryIdentifier: categoryIdentifier,
                userInfo: userInfo
            ))
        }
    }

    func removePendingNotifications(identifiers: [String]) {
        lock.withLock {
            removedIdentifiers.append(contentsOf: identifiers)
            scheduled.removeAll(where: { identifiers.contains($0.identifier) })
        }
    }

    func removeDeliveredNotifications(identifiers: [String]) {
        lock.withLock {
            removedDeliveredIdentifiers.append(contentsOf: identifiers)
        }
    }
}

final class OvertimeNotificationManagerTests: XCTestCase {
    func testSchedulesDeterministicIdentifierWhenAuthorizedAndReplacesPrior() async {
        let mock = MockNotificationCenter()
        let manager = OvertimeNotificationManager(center: mock)

        await manager.scheduleOvertimeAlert(appName: "Binance", passKey: "binance", afterSeconds: 300)
        XCTAssertEqual(mock.scheduled.count, 1)
        XCTAssertEqual(mock.scheduled[0].identifier, "screenfriction.overtime.binance")
        XCTAssertEqual(mock.scheduled[0].afterSeconds, 300)
        XCTAssertTrue(mock.scheduled[0].title.contains("Binance"))

        // Rescheduling replaces previous pending alert for same passKey
        await manager.scheduleOvertimeAlert(appName: "Binance", passKey: "binance", afterSeconds: 180)
        XCTAssertEqual(mock.scheduled.count, 1)
        XCTAssertEqual(mock.scheduled[0].afterSeconds, 180)

        manager.cancelOvertimeAlert(passKey: "binance")
        XCTAssertTrue(mock.scheduled.isEmpty)
        XCTAssertTrue(mock.removedIdentifiers.contains("screenfriction.overtime.binance"))
    }

    func testNoOpsSilentlyWhenUnauthorizedOrNonPositiveInterval() async {
        let mock = MockNotificationCenter()
        let manager = OvertimeNotificationManager(center: mock)

        mock.authState = .notDetermined
        await manager.scheduleOvertimeAlert(appName: "Instagram", passKey: "instagram", afterSeconds: 300)
        XCTAssertTrue(mock.scheduled.isEmpty)

        mock.authState = .denied
        await manager.scheduleOvertimeAlert(appName: "Instagram", passKey: "instagram", afterSeconds: 300)
        XCTAssertTrue(mock.scheduled.isEmpty)

        mock.authState = .authorized
        await manager.scheduleOvertimeAlert(appName: "Instagram", passKey: "instagram", afterSeconds: 0)
        await manager.scheduleOvertimeAlert(appName: "Instagram", passKey: "instagram", afterSeconds: -10)
        XCTAssertTrue(mock.scheduled.isEmpty)
    }

    func testSettingsUnlockReadyAlertSchedulesCancelsAndNoOpsWhenUnauthorized() async {
        let mock = MockNotificationCenter()
        let manager = OvertimeNotificationManager(center: mock)

        await manager.scheduleSettingsUnlockReadyAlert(afterSeconds: 3600)
        XCTAssertEqual(mock.scheduled.count, 1)
        XCTAssertEqual(mock.scheduled[0].identifier, "screenfriction.settingslock.ready")
        XCTAssertEqual(mock.scheduled[0].afterSeconds, 3600)

        manager.cancelSettingsUnlockReadyAlert()
        XCTAssertTrue(mock.scheduled.isEmpty)
        XCTAssertTrue(mock.removedIdentifiers.contains("screenfriction.settingslock.ready"))

        mock.authState = .denied
        await manager.scheduleSettingsUnlockReadyAlert(afterSeconds: 3600)
        XCTAssertTrue(mock.scheduled.isEmpty)

        mock.authState = .authorized
        await manager.scheduleSettingsUnlockReadyAlert(afterSeconds: 0)
        await manager.scheduleSettingsUnlockReadyAlert(afterSeconds: -5)
        XCTAssertTrue(mock.scheduled.isEmpty)
    }

    func testRepeatingFollowUpsScheduleAllFourAlertsAndCancelClearsPendingAndDelivered() async {
        let mock = MockNotificationCenter()
        let manager = OvertimeNotificationManager(center: mock)

        await manager.scheduleOvertimeAlert(
            appName: "Binance",
            passKey: "binance",
            afterSeconds: 300,
            repeatFollowUps: true
        )

        XCTAssertEqual(mock.scheduled.count, 4)
        XCTAssertEqual(
            mock.scheduled.map(\.identifier),
            [
                "screenfriction.overtime.binance",
                "screenfriction.overtime.binance.r1",
                "screenfriction.overtime.binance.r2",
                "screenfriction.overtime.binance.r3",
            ]
        )
        XCTAssertEqual(mock.scheduled.map(\.afterSeconds), [300, 480, 660, 840])
        XCTAssertTrue(mock.scheduled.allSatisfy { $0.categoryIdentifier == OvertimeNotificationManager.overtimeCategoryIdentifier })
        XCTAssertEqual(mock.scheduled[0].userInfo["passKey"], "binance")

        manager.cancelOvertimeAlert(passKey: "binance")
        XCTAssertTrue(mock.scheduled.isEmpty)
        XCTAssertTrue(Set(mock.removedIdentifiers).isSuperset(of: OvertimeNotificationManager.allIdentifiers(for: "binance")))
        XCTAssertTrue(Set(mock.removedDeliveredIdentifiers).isSuperset(of: OvertimeNotificationManager.allIdentifiers(for: "binance")))
    }

    func testDiagnosticsAndTestBannerAlert() async {
        let mock = MockNotificationCenter()
        mock.bannerStyle = .temporary
        let manager = OvertimeNotificationManager(center: mock)

        let diag = await manager.diagnostics()
        XCTAssertEqual(diag.authState, .authorized)
        XCTAssertEqual(diag.bannerStyle, .temporary)
        XCTAssertFalse(diag.isOptimalForVisibility)

        mock.bannerStyle = .persistent
        let optimalDiag = await manager.diagnostics()
        XCTAssertTrue(optimalDiag.isOptimalForVisibility)

        let sent = await manager.scheduleTestBannerAlert(afterSeconds: 3)
        XCTAssertTrue(sent)
        XCTAssertEqual(mock.scheduled.last?.identifier, OvertimeNotificationManager.testBannerIdentifier)
        XCTAssertEqual(mock.scheduled.last?.afterSeconds, 3)

        mock.authState = .denied
        let deniedSent = await manager.scheduleTestBannerAlert(afterSeconds: 3)
        XCTAssertFalse(deniedSent)
    }
}
