import AppIntents
import Foundation

public struct CheckFrictionIntent: AppIntent {
    public nonisolated static let title: LocalizedStringResource = "Check Friction"
    public nonisolated static let description = IntentDescription(
        "Checks for an active temporary pass in the background and opens the pause screen only when needed."
    )
    public nonisolated static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]

    @Parameter(title: "App Name", default: "Binance")
    public var appName: String

    @Parameter(title: "Hold Seconds", default: 10)
    public var holdSeconds: Int

    @Parameter(title: "Pass Minutes", default: 5)
    public var passMinutes: Int

    public nonisolated static var parameterSummary: some ParameterSummary {
        Summary("Check friction for \(\.$appName)") {
            \.$holdSeconds
            \.$passMinutes
        }
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        if PassStore.shared.hasActivePass(for: appName) {
            return .result()
        }

        let session = FrictionRouter.shared.startPause(
            appName: appName,
            holdSeconds: holdSeconds,
            passMinutes: passMinutes,
            isPreview: false
        )

        do {
            try await continueInForeground(alwaysConfirm: false)
        } catch {
            // Clear the pending session so tapping the app icon later opens HomeView instead of a stale pause.
            FrictionRouter.shared.clearSession(id: session.id)
        }

        return .result()
    }
}

public struct HasActivePassIntent: AppIntent {
    public nonisolated static let title: LocalizedStringResource = "Has Active Pass"
    public nonisolated static let description = IntentDescription(
        "Returns true if a temporary pass is currently active for the given app."
    )
    public nonisolated static let supportedModes: IntentModes = .background

    @Parameter(title: "App Name", default: "Binance")
    public var appName: String

    public nonisolated static var parameterSummary: some ParameterSummary {
        Summary("Has active pass for \(\.$appName)")
    }

    public init() {}

    public func perform() async throws -> some IntentResult & ReturnsValue<Bool> {
        let isActive = PassStore.shared.hasActivePass(for: appName)
        return .result(value: isActive)
    }
}

public struct OpenFrictionScreenIntent: AppIntent {
    public nonisolated static let title: LocalizedStringResource = "Open Friction Screen"
    public nonisolated static let description = IntentDescription(
        "Opens the Threshold friction pause screen immediately for the given app."
    )
    public nonisolated static let supportedModes: IntentModes = .foreground(.immediate)

    @Parameter(title: "App Name", default: "Binance")
    public var appName: String

    @Parameter(title: "Hold Seconds", default: 10)
    public var holdSeconds: Int

    @Parameter(title: "Pass Minutes", default: 5)
    public var passMinutes: Int

    public nonisolated static var parameterSummary: some ParameterSummary {
        Summary("Open friction screen for \(\.$appName)") {
            \.$holdSeconds
            \.$passMinutes
        }
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        FrictionRouter.shared.startPause(
            appName: appName,
            holdSeconds: holdSeconds,
            passMinutes: passMinutes,
            isPreview: false
        )
        return .result()
    }
}

public struct ScreenFrictionShortcuts: AppShortcutsProvider {
    public static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CheckFrictionIntent(),
            phrases: [
                "Check friction in \(.applicationName)",
                "Start pause with \(.applicationName)",
            ],
            shortTitle: "Check Friction",
            systemImageName: "hourglass"
        )
    }
}
