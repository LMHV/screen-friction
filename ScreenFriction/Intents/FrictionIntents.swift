import AppIntents
import Foundation

private func resolvedIntentAppName(_ raw: String?) -> String? {
    guard let raw else { return nil }
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard trimmed.unicodeScalars.contains(where: { CharacterSet.alphanumerics.contains($0) }) else {
        return nil
    }
    return trimmed
}

public struct CheckFrictionIntent: AppIntent {
    public nonisolated static let title: LocalizedStringResource = "Check Friction"
    public nonisolated static let description = IntentDescription(
        "Evaluates your ScreenFriction rules, groups, schedules, and active pass in the background and opens the pause or block screen only when needed."
    )
    public nonisolated static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]

    @Parameter(
        title: "App Name",
        inputConnectionBehavior: .connectToPreviousIntentResult
    )
    public var appName: String?

    public nonisolated static var parameterSummary: some ParameterSummary {
        Summary("Check friction for \(\.$appName)")
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        guard let targetApp = resolvedIntentAppName(appName) else {
            return .result()
        }

        let decision = FrictionRouter.shared.evaluateAndResolve(appName: targetApp, autoRegister: true)

        if case .allowSilently = decision {
            await FrictionRouter.shared.handleSilentAppOpen(appName: targetApp)
            return .result()
        }

        guard let session = FrictionRouter.shared.present(decision: decision, isPreview: false) else {
            return .result()
        }

        do {
            try await continueInForeground(alwaysConfirm: false)
        } catch {
            // Clear pending session without logging an event if iOS declines foreground transition.
            FrictionRouter.shared.clearSession(id: session.id)
        }

        return .result()
    }
}

public struct HasActivePassIntent: AppIntent {
    public nonisolated static let title: LocalizedStringResource = "Has Active Pass"
    public nonisolated static let description = IntentDescription(
        "Returns true if the app can open silently (active temporary pass or protection disabled)."
    )
    public nonisolated static let supportedModes: IntentModes = .background

    @Parameter(
        title: "App Name",
        inputConnectionBehavior: .connectToPreviousIntentResult
    )
    public var appName: String?

    public nonisolated static var parameterSummary: some ParameterSummary {
        Summary("Has active pass for \(\.$appName)")
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<Bool> {
        guard let targetApp = resolvedIntentAppName(appName) else {
            return .result(value: true)
        }

        let decision = FrictionRouter.shared.evaluateAndResolve(appName: targetApp, autoRegister: true)
        if case .allowSilently = decision {
            await FrictionRouter.shared.handleSilentAppOpen(appName: targetApp)
            return .result(value: true)
        }
        return .result(value: false)
    }
}

public struct OpenFrictionScreenIntent: AppIntent {
    public nonisolated static let title: LocalizedStringResource = "Open Friction Screen"
    public nonisolated static let description = IntentDescription(
        "Opens the Threshold friction pause or block screen immediately using your in-app rules."
    )
    public nonisolated static let supportedModes: IntentModes = .foreground(.immediate)

    @Parameter(
        title: "App Name",
        inputConnectionBehavior: .connectToPreviousIntentResult
    )
    public var appName: String?

    public nonisolated static var parameterSummary: some ParameterSummary {
        Summary("Open friction screen for \(\.$appName)")
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        guard let targetApp = resolvedIntentAppName(appName) else {
            return .result()
        }

        let decision = FrictionRouter.shared.evaluateAndResolve(appName: targetApp, autoRegister: true)
        _ = FrictionRouter.shared.present(decision: decision, isPreview: false)
        return .result()
    }
}

public struct EndAppSessionIntent: AppIntent {
    public nonisolated static let title: LocalizedStringResource = "End App Session"
    public nonisolated static let description = IntentDescription(
        "Cancels pending overtime alerts and records elapsed session duration when leaving a protected app, while keeping any active pass alive. Leave App Name empty to automatically close the active app session."
    )
    public nonisolated static let supportedModes: IntentModes = .background

    @Parameter(
        title: "App Name",
        description: "Optional. Leave empty in 'When [Apps] is Closed' automations so ScreenFriction automatically closes the active session."
    )
    public var appName: String?

    public nonisolated static var parameterSummary: some ParameterSummary {
        Summary("End active app session") {
            \.$appName
        }
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        let targetApp = resolvedIntentAppName(appName)
        FrictionRouter.shared.handleAppClosed(appName: targetApp)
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
        AppShortcut(
            intent: EndAppSessionIntent(),
            phrases: [
                "End app session in \(.applicationName)",
            ],
            shortTitle: "End App Session",
            systemImageName: "stop.circle"
        )
    }
}
