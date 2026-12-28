import Foundation
#if canImport(UIKit)
import UIKit
#endif

@MainActor
public protocol URLOpening: Sendable {
    func open(_ url: URL, universalLinksOnly: Bool) async -> Bool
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
    public func open(_ url: URL, universalLinksOnly: Bool) async -> Bool {
        #if canImport(UIKit)
        let options: [UIApplication.OpenExternalURLOptionsKey: Any] = universalLinksOnly
            ? [.universalLinksOnly: true]
            : [:]
        return await UIApplication.shared.open(url, options: options)
        #else
        return false
        #endif
    }
}

public struct SystemAppSuspender: AppSuspending {
    public nonisolated init() {}

    @MainActor
    public func suspend() {
        #if canImport(UIKit)
        UIControl().sendAction(
            NSSelectorFromString("suspend"),
            to: UIApplication.shared,
            for: nil
        )
        #endif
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
            let universalOnly = (scheme == "http" || scheme == "https")
            let opened = await urlOpener.open(url, universalLinksOnly: universalOnly)
            if opened {
                return
            }
        }

        if let fallbackURL = Self.returnShortcutURL(for: sanitized) {
            _ = await urlOpener.open(fallbackURL, universalLinksOnly: false)
        }
    }
}
