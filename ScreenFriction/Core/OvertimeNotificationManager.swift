import Foundation
import UserNotifications

public enum NotificationAuthState: Equatable, Sendable {
    case notDetermined
    case authorized
    case denied
}

public enum NotificationBannerStyle: Equatable, Sendable {
    case none
    case temporary
    case persistent
    case unknown
}

public struct NotificationDiagnostics: Equatable, Sendable {
    public let authState: NotificationAuthState
    public let bannersEnabled: Bool
    public let bannerStyle: NotificationBannerStyle
    public let soundEnabled: Bool

    public init(
        authState: NotificationAuthState,
        bannersEnabled: Bool = true,
        bannerStyle: NotificationBannerStyle = .persistent,
        soundEnabled: Bool = true
    ) {
        self.authState = authState
        self.bannersEnabled = bannersEnabled
        self.bannerStyle = bannerStyle
        self.soundEnabled = soundEnabled
    }

    public var isOptimalForVisibility: Bool {
        authState == .authorized && bannersEnabled && bannerStyle == .persistent
    }
}

public protocol NotificationCenterProxy: Sendable {
    func authorizationStatus() async -> NotificationAuthState
    func diagnostics() async -> NotificationDiagnostics
    func requestAuthorization() async -> Bool
    func addNotification(
        identifier: String,
        title: String,
        body: String,
        afterSeconds: TimeInterval
    ) async
    func addNotification(
        identifier: String,
        title: String,
        body: String,
        afterSeconds: TimeInterval,
        categoryIdentifier: String?,
        userInfo: [String: String]
    ) async
    func removePendingNotifications(identifiers: [String])
    func removeDeliveredNotifications(identifiers: [String])
}

public extension NotificationCenterProxy {
    func diagnostics() async -> NotificationDiagnostics {
        let state = await authorizationStatus()
        return NotificationDiagnostics(
            authState: state,
            bannersEnabled: state == .authorized,
            bannerStyle: state == .authorized ? .persistent : .none,
            soundEnabled: state == .authorized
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
        await addNotification(
            identifier: identifier,
            title: title,
            body: body,
            afterSeconds: afterSeconds
        )
    }

    func removeDeliveredNotifications(identifiers: [String]) {}
}

public struct SystemNotificationCenterProxy: NotificationCenterProxy {
    public nonisolated init() {}

    /// `UNUserNotificationCenter.current()` throws an Objective-C exception in non-bundled macOS `swift test` processes.
    internal static var isNotificationCenterAvailable: Bool {
        #if os(macOS)
        return Bundle.main.bundleURL.pathExtension == "app"
        #else
        return true
        #endif
    }

    public func authorizationStatus() async -> NotificationAuthState {
        guard Self.isNotificationCenterAvailable else { return .notDetermined }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return Self.mapAuthState(settings.authorizationStatus)
    }

    public func diagnostics() async -> NotificationDiagnostics {
        guard Self.isNotificationCenterAvailable else {
            return NotificationDiagnostics(authState: .notDetermined)
        }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        let authState = Self.mapAuthState(settings.authorizationStatus)
        let bannerStyle: NotificationBannerStyle
        switch settings.alertStyle {
        case .none:
            bannerStyle = .none
        case .banner:
            bannerStyle = .temporary
        case .alert:
            bannerStyle = .persistent
        @unknown default:
            bannerStyle = .unknown
        }
        return NotificationDiagnostics(
            authState: authState,
            bannersEnabled: settings.alertSetting == .enabled,
            bannerStyle: bannerStyle,
            soundEnabled: settings.soundSetting == .enabled
        )
    }

    public func requestAuthorization() async -> Bool {
        guard Self.isNotificationCenterAvailable else { return false }
        return (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    public func addNotification(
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

    public func addNotification(
        identifier: String,
        title: String,
        body: String,
        afterSeconds: TimeInterval,
        categoryIdentifier: String?,
        userInfo: [String: String]
    ) async {
        guard Self.isNotificationCenterAvailable else { return }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        content.relevanceScore = 1.0
        if let categoryIdentifier {
            content.categoryIdentifier = categoryIdentifier
        }
        if !userInfo.isEmpty {
            content.userInfo = userInfo
        }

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
        guard Self.isNotificationCenterAvailable else { return }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: identifiers)
    }

    public func removeDeliveredNotifications(identifiers: [String]) {
        guard Self.isNotificationCenterAvailable else { return }
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: identifiers)
    }

    private static func mapAuthState(_ status: UNAuthorizationStatus) -> NotificationAuthState {
        switch status {
        case .authorized, .provisional:
            return .authorized
        #if os(iOS)
        case .ephemeral:
            return .authorized
        #endif
        case .denied:
            return .denied
        case .notDetermined:
            return .notDetermined
        @unknown default:
            return .denied
        }
    }
}

public protocol OvertimeAlertScheduling: Sendable {
    func authorizationStatus() async -> NotificationAuthState
    func diagnostics() async -> NotificationDiagnostics
    func requestAuthorization() async -> Bool
    func scheduleOvertimeAlert(
        appName: String,
        passKey: String,
        afterSeconds: TimeInterval,
        repeatFollowUps: Bool
    ) async
    func cancelOvertimeAlert(passKey: String)
    func scheduleSettingsUnlockReadyAlert(afterSeconds: TimeInterval) async
    func cancelSettingsUnlockReadyAlert()
    func scheduleTestBannerAlert(afterSeconds: TimeInterval) async -> Bool
}

public extension OvertimeAlertScheduling {
    func diagnostics() async -> NotificationDiagnostics {
        let state = await authorizationStatus()
        return NotificationDiagnostics(
            authState: state,
            bannersEnabled: state == .authorized,
            bannerStyle: state == .authorized ? .persistent : .none,
            soundEnabled: state == .authorized
        )
    }

    func scheduleTestBannerAlert(afterSeconds: TimeInterval) async -> Bool {
        await authorizationStatus() == .authorized
    }
}

public final class OvertimeNotificationManager: OvertimeAlertScheduling {
    public static let shared = OvertimeNotificationManager()

    public static let settingsUnlockReadyIdentifier = "screenfriction.settingslock.ready"
    public static let testBannerIdentifier = "screenfriction.test.banner"
    public static let overtimeCategoryIdentifier = "screenfriction.overtime.category"
    public static let endSessionActionIdentifier = "screenfriction.action.endSession"
    public static let snoozeActionIdentifier = "screenfriction.action.snooze5"
    public static let maxFollowUpCount = 3
    public static let followUpIntervalMinutes = 3

    private let center: any NotificationCenterProxy

    public nonisolated init(center: any NotificationCenterProxy = SystemNotificationCenterProxy()) {
        self.center = center
    }

    public static func identifier(for passKey: String) -> String {
        "screenfriction.overtime.\(passKey.lowercased())"
    }

    public static func allIdentifiers(for passKey: String) -> [String] {
        let base = identifier(for: passKey)
        return [base] + (1...maxFollowUpCount).map { "\(base).r\($0)" }
    }

    public func authorizationStatus() async -> NotificationAuthState {
        await center.authorizationStatus()
    }

    public func diagnostics() async -> NotificationDiagnostics {
        await center.diagnostics()
    }

    public func requestAuthorization() async -> Bool {
        await center.requestAuthorization()
    }

    public func scheduleOvertimeAlert(
        appName: String,
        passKey: String,
        afterSeconds: TimeInterval,
        repeatFollowUps: Bool = false
    ) async {
        guard afterSeconds > 0 else { return }
        guard await center.authorizationStatus() == .authorized else { return }

        let sanitized = AppNameSanitizer.sanitize(appName)
        let normalizedKey = passKey.lowercased()
        let baseMinutes = max(1, Int(round(afterSeconds / 60.0)))
        let userInfo: [String: String] = [
            "passKey": normalizedKey,
            "appName": sanitized,
        ]

        // Clear any stale primary + follow-up reminders before scheduling fresh ones.
        cancelOvertimeAlert(passKey: normalizedKey)

        await center.addNotification(
            identifier: Self.identifier(for: normalizedKey),
            title: "\(sanitized) · \(baseMinutes) min",
            body: "Llevás más de \(baseMinutes) min en \(sanitized). ¿Cerrás ahora?",
            afterSeconds: afterSeconds,
            categoryIdentifier: Self.overtimeCategoryIdentifier,
            userInfo: userInfo
        )

        guard repeatFollowUps else { return }

        let baseID = Self.identifier(for: normalizedKey)
        for step in 1...Self.maxFollowUpCount {
            let extraMinutes = step * Self.followUpIntervalMinutes
            let totalMinutes = baseMinutes + extraMinutes
            let delay = afterSeconds + TimeInterval(extraMinutes * 60)
            let body: String
            switch step {
            case 1:
                body = "Seguís en \(sanitized) (+\(extraMinutes) min extra). Tomate un respiro."
            case 2:
                body = "Llevás \(totalMinutes) min en \(sanitized). Cerrá la app para cuidar tu foco."
            default:
                body = "Último aviso · \(totalMinutes) min en \(sanitized)."
            }
            await center.addNotification(
                identifier: "\(baseID).r\(step)",
                title: "\(sanitized) · \(totalMinutes) min",
                body: body,
                afterSeconds: delay,
                categoryIdentifier: Self.overtimeCategoryIdentifier,
                userInfo: userInfo
            )
        }
    }

    public func cancelOvertimeAlert(passKey: String) {
        let ids = Self.allIdentifiers(for: passKey)
        center.removePendingNotifications(identifiers: ids)
        center.removeDeliveredNotifications(identifiers: ids)
    }

    public func scheduleSettingsUnlockReadyAlert(afterSeconds: TimeInterval) async {
        guard afterSeconds > 0 else { return }
        guard await center.authorizationStatus() == .authorized else { return }

        await center.addNotification(
            identifier: Self.settingsUnlockReadyIdentifier,
            title: "Edición lista",
            body: "Terminó el tiempo de espera. Abrí ScreenFriction para desbloquear la configuración.",
            afterSeconds: afterSeconds,
            categoryIdentifier: nil,
            userInfo: [:]
        )
    }

    public func cancelSettingsUnlockReadyAlert() {
        center.removePendingNotifications(identifiers: [Self.settingsUnlockReadyIdentifier])
        center.removeDeliveredNotifications(identifiers: [Self.settingsUnlockReadyIdentifier])
    }

    public func scheduleTestBannerAlert(afterSeconds: TimeInterval = 3) async -> Bool {
        guard afterSeconds > 0 else { return false }
        guard await center.authorizationStatus() == .authorized else { return false }

        await center.addNotification(
            identifier: Self.testBannerIdentifier,
            title: "ScreenFriction · Prueba de aviso",
            body: "Si este cartel queda arriba de la pantalla, tus avisos están bien configurados.",
            afterSeconds: afterSeconds,
            categoryIdentifier: nil,
            userInfo: [:]
        )
        return true
    }
}

public final class ScreenFrictionNotificationDelegate: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    public static let shared = ScreenFrictionNotificationDelegate()

    private struct SendableBox<Value>: @unchecked Sendable {
        let value: Value
    }

    private override init() {
        super.init()
    }

    public func install() {
        guard SystemNotificationCenterProxy.isNotificationCenterAvailable else { return }
        let center = UNUserNotificationCenter.current()
        let endSessionAction = UNNotificationAction(
            identifier: OvertimeNotificationManager.endSessionActionIdentifier,
            title: "Salir y cerrar pase",
            options: [.foreground]
        )
        let snoozeAction = UNNotificationAction(
            identifier: OvertimeNotificationManager.snoozeActionIdentifier,
            title: "Recordar en 5 min",
            options: []
        )
        let category = UNNotificationCategory(
            identifier: OvertimeNotificationManager.overtimeCategoryIdentifier,
            actions: [endSessionAction, snoozeAction],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category])
        center.delegate = self
    }

    public nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

    public nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        let passKey = userInfo["passKey"] as? String
        let appName = userInfo["appName"] as? String
        let actionID = response.actionIdentifier
        let completionBox = SendableBox(value: completionHandler)

        Task { @MainActor in
            switch actionID {
            case OvertimeNotificationManager.endSessionActionIdentifier:
                if let passKey {
                    FrictionRouter.shared.handleNotificationEndSession(passKey: passKey)
                }
            case OvertimeNotificationManager.snoozeActionIdentifier:
                if let passKey, let appName {
                    await FrictionRouter.shared.handleNotificationSnooze(
                        appName: appName,
                        passKey: passKey,
                        minutes: 5
                    )
                }
            default:
                break
            }
            completionBox.value()
        }
    }
}
