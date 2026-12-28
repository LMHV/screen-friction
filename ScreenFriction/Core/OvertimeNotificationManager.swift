import Foundation
import UserNotifications

public enum NotificationAuthState: Equatable, Sendable {
    case notDetermined
    case authorized
    case denied
}

public protocol NotificationCenterProxy: Sendable {
    func authorizationStatus() async -> NotificationAuthState
    func requestAuthorization() async -> Bool
    func addNotification(
        identifier: String,
        title: String,
        body: String,
        afterSeconds: TimeInterval
    ) async
    func removePendingNotifications(identifiers: [String])
}

public struct SystemNotificationCenterProxy: NotificationCenterProxy {
    public nonisolated init() {}

    public func authorizationStatus() async -> NotificationAuthState {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return .authorized
        case .denied:
            return .denied
        case .notDetermined:
            return .notDetermined
        @unknown default:
            return .denied
        }
    }

    public func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    public func addNotification(
        identifier: String,
        title: String,
        body: String,
        afterSeconds: TimeInterval
    ) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: max(1, afterSeconds),
            repeats: false
        )
        let request = UNNotificationRequest(
            identifier: identifier,
            content: content,
            trigger: trigger
        )
        try? await center.add(request)
    }

    public func removePendingNotifications(identifiers: [String]) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: identifiers)
    }
}

public protocol OvertimeAlertScheduling: Sendable {
    func authorizationStatus() async -> NotificationAuthState
    func requestAuthorization() async -> Bool
    func scheduleOvertimeAlert(appName: String, passKey: String, afterSeconds: TimeInterval) async
    func cancelOvertimeAlert(passKey: String)
    func scheduleSettingsUnlockReadyAlert(afterSeconds: TimeInterval) async
    func cancelSettingsUnlockReadyAlert()
}

public final class OvertimeNotificationManager: OvertimeAlertScheduling {
    public static let shared = OvertimeNotificationManager()

    private let center: any NotificationCenterProxy

    public nonisolated init(center: any NotificationCenterProxy = SystemNotificationCenterProxy()) {
        self.center = center
    }

    public static let settingsUnlockReadyIdentifier = "screenfriction.settingslock.ready"

    public static func identifier(for passKey: String) -> String {
        "screenfriction.overtime.\(passKey.lowercased())"
    }

    public func authorizationStatus() async -> NotificationAuthState {
        await center.authorizationStatus()
    }

    public func requestAuthorization() async -> Bool {
        await center.requestAuthorization()
    }

    public func scheduleOvertimeAlert(
        appName: String,
        passKey: String,
        afterSeconds: TimeInterval
    ) async {
        guard afterSeconds > 0 else { return }
        guard await center.authorizationStatus() == .authorized else { return }

        let sanitized = AppNameSanitizer.sanitize(appName)
        let minutes = max(1, Int(round(afterSeconds / 60.0)))
        let id = Self.identifier(for: passKey)

        await center.addNotification(
            identifier: id,
            title: "\(sanitized) · \(minutes) min",
            body: "Llevás más de \(minutes) min en \(sanitized). ¿Cerrás ahora?",
            afterSeconds: afterSeconds
        )
    }

    public func cancelOvertimeAlert(passKey: String) {
        center.removePendingNotifications(identifiers: [Self.identifier(for: passKey)])
    }

    public func scheduleSettingsUnlockReadyAlert(afterSeconds: TimeInterval) async {
        guard afterSeconds > 0 else { return }
        guard await center.authorizationStatus() == .authorized else { return }

        await center.addNotification(
            identifier: Self.settingsUnlockReadyIdentifier,
            title: "Edición lista",
            body: "Terminó el tiempo de espera. Abrí ScreenFriction para desbloquear la configuración.",
            afterSeconds: afterSeconds
        )
    }

    public func cancelSettingsUnlockReadyAlert() {
        center.removePendingNotifications(identifiers: [Self.settingsUnlockReadyIdentifier])
    }
}
