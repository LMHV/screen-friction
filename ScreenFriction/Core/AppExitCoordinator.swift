import UIKit

@MainActor
public protocol URLOpening: Sendable {
    func open(
        _ url: URL,
        options: [UIApplication.OpenExternalURLOptionsKey: Any]
    ) async -> Bool
}

@MainActor
public protocol AppSuspending: Sendable {
    func suspend()
}

@MainActor
public protocol AppExitCoordinating: Sendable {
    func exitOnCancel()
    func exitOnEnter(appName: String, launchURLString: String?) async
}

public struct SystemURLOpener: URLOpening {
    public nonisolated init() {}

    @MainActor
    public func open(
        _ url: URL,
        options: [UIApplication.OpenExternalURLOptionsKey: Any]
    ) async -> Bool {
        await UIApplication.shared.open(url, options: options)
    }
}

public struct SystemAppSuspender: AppSuspending {
    public nonisolated init() {}

    @MainActor
    public func suspend() {
        UIControl().sendAction(
            NSSelectorFromString("suspend"),
            to: UIApplication.shared,
            for: nil
        )
    }
}

public struct AppExitCoordinator: AppExitCoordinating {
    public static let returnShortcutName = "ScreenFrictionReturn"

    private let urlOpener: any URLOpening
    private let suspender: any AppSuspending

    public nonisolated init(
        urlOpener: any URLOpening = SystemURLOpener(),
        suspender: any AppSuspending = SystemAppSuspender()
    ) {
        self.urlOpener = urlOpener
        self.suspender = suspender
    }

    public static func returnShortcutURL(for appName: String) -> URL? {
        let sanitized = AppNameSanitizer.sanitize(appName)
        var components = URLComponents()
        components.scheme = "shortcuts"
        components.host = "run-shortcut"
        components.queryItems = [
            URLQueryItem(name: "name", value: returnShortcutName),
            URLQueryItem(name: "input", value: "text"),
            URLQueryItem(name: "text", value: "enter:\(sanitized)"),
        ]
        return components.url
    }

    @MainActor
    public func exitOnCancel() {
        suspender.suspend()
    }

    @MainActor
    public func exitOnEnter(appName: String, launchURLString: String?) async {
        let sanitized = AppNameSanitizer.sanitize(appName)

        if let raw = launchURLString?.trimmingCharacters(in: .whitespacesAndNewlines),
           !raw.isEmpty,
           let url = URL(string: raw),
           let scheme = url.scheme?.lowercased()
        {
            let options: [UIApplication.OpenExternalURLOptionsKey: Any] =
                (scheme == "http" || scheme == "https")
                    ? [.universalLinksOnly: true]
                    : [:]
            let opened = await urlOpener.open(url, options: options)
            if opened {
                return
            }
        }

        if let fallbackURL = Self.returnShortcutURL(for: sanitized) {
            _ = await urlOpener.open(fallbackURL, options: [:])
        }
    }
}
