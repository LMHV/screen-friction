import Foundation

public enum AppLaunchCatalog: Sendable {
    public struct AppPreset: Identifiable, Equatable, Sendable {
        public let id: String
        public let displayName: String
        public let launchURLString: String?

        public init(displayName: String, launchURLString: String?) {
            self.id = AppNameSanitizer.passKey(for: displayName)
            self.displayName = displayName
            self.launchURLString = launchURLString
        }
    }

    public static let presets: [AppPreset] = [
        AppPreset(displayName: "Binance", launchURLString: "https://app.binance.com/"),
        AppPreset(displayName: "Lemon Cash", launchURLString: "https://lemon.me/app/"),
        AppPreset(displayName: "Instagram", launchURLString: "https://www.instagram.com/"),
        AppPreset(displayName: "X", launchURLString: "https://x.com/"),
        AppPreset(displayName: "YouTube", launchURLString: "https://www.youtube.com/"),
        AppPreset(displayName: "TikTok", launchURLString: "https://www.tiktok.com/"),
        AppPreset(displayName: "Reddit", launchURLString: "https://www.reddit.com/"),
        AppPreset(displayName: "Threads", launchURLString: "https://www.threads.net/"),
        AppPreset(displayName: "WhatsApp", launchURLString: "https://wa.me/"),
        AppPreset(displayName: "Mercado Libre", launchURLString: "https://www.mercadolibre.com.ar/"),
    ]

    public static func preset(for appName: String) -> AppPreset? {
        let key = AppNameSanitizer.passKey(for: appName)
        return presets.first(where: { $0.id == key })
    }
}
