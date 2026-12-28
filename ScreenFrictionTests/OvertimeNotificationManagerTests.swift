import XCTest
@testable import ScreenFriction

private final class MockNotificationCenter: NotificationCenterProxy, @unchecked Sendable {
    struct ScheduledItem: Equatable {
        let identifier: String
        let title: String
        let body: String
        let afterSeconds: TimeInterval
    }

    private let lock = NSLock()
    var authState: NotificationAuthState = .authorized
    var requestGrantResult = true
    private(set) var scheduled: [ScheduledItem] = []
    private(set) var removedIdentifiers: [String] = []

    func authorizationStatus() async -> NotificationAuthState {
        lock.withLock { authState }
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
        lock.withLock {
            scheduled.removeAll(where: { $0.identifier == identifier })
            scheduled.append(ScheduledItem(
                identifier: identifier,
                title: title,
                body: body,
                afterSeconds: afterSeconds
            ))
        }
    }

    func removePendingNotifications(identifiers: [String]) {
        lock.withLock {
            removedIdentifiers.append(contentsOf: identifiers)
            scheduled.removeAll(where: { identifiers.contains($0.identifier) })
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
}
