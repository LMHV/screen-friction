import Foundation
import Observation

public struct PauseSession: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let appName: String
    public let holdSeconds: Int
    public let passMinutes: Int
    public let isPreview: Bool
    public let startedAt: Date

    public init(
        id: UUID = UUID(),
        appName: String,
        holdSeconds: Int,
        passMinutes: Int,
        isPreview: Bool,
        startedAt: Date
    ) {
        self.id = id
        self.appName = appName
        self.holdSeconds = holdSeconds
        self.passMinutes = passMinutes
        self.isPreview = isPreview
        self.startedAt = startedAt
    }
}

@Observable
@MainActor
public final class FrictionRouter {
    public static let shared = FrictionRouter()

    public private(set) var activeSession: PauseSession?
    public private(set) var isActionLocked: Bool = false
    public private(set) var passesRevision: Int = 0

    private let passStore: PassStore
    private let exitCoordinator: any AppExitCoordinating
    private let haptics: any HapticsFeedback
    private let clock: @Sendable () -> Date
    private var readyHapticSessionID: UUID?

    public init(
        passStore: PassStore = .shared,
        exitCoordinator: any AppExitCoordinating = AppExitCoordinator(),
        haptics: any HapticsFeedback = SystemHaptics(),
        clock: @escaping @Sendable () -> Date = Date.init
    ) {
        self.passStore = passStore
        self.exitCoordinator = exitCoordinator
        self.haptics = haptics
        self.clock = clock
    }

    @discardableResult
    public func startPause(
        appName: String?,
        holdSeconds: Int = CountdownModel.defaultHoldSeconds,
        passMinutes: Int = PassStore.defaultPassMinutes,
        isPreview: Bool = false
    ) -> PauseSession {
        let sanitized = AppNameSanitizer.sanitize(appName)
        let clampedHold = CountdownModel.clampSeconds(holdSeconds)
        let clampedPass = PassStore.clampMinutes(passMinutes)

        isActionLocked = false
        readyHapticSessionID = nil
        let session = PauseSession(
            id: UUID(),
            appName: sanitized,
            holdSeconds: clampedHold,
            passMinutes: clampedPass,
            isPreview: isPreview,
            startedAt: clock()
        )
        activeSession = session
        return session
    }

    public func clearSession(id: UUID) {
        guard activeSession?.id == id else {
            return
        }
        activeSession = nil
        isActionLocked = false
        readyHapticSessionID = nil
    }

    public func handleReadyReached() {
        guard let session = activeSession, readyHapticSessionID != session.id else {
            return
        }
        readyHapticSessionID = session.id
        haptics.playReadyTick()
    }

    public func handleCancel() {
        guard !isActionLocked, let session = activeSession else {
            return
        }
        isActionLocked = true
        haptics.playCancelImpact()
        activeSession = nil

        if !session.isPreview {
            exitCoordinator.exitOnCancel()
        }
    }

    public func handleEnter() async {
        guard !isActionLocked, let session = activeSession else {
            return
        }
        isActionLocked = true
        haptics.playEnterSuccess()
        activeSession = nil

        if !session.isPreview {
            passStore.grantPass(
                for: session.appName,
                minutes: session.passMinutes,
                at: clock()
            )
            passesRevision += 1
            await exitCoordinator.exitOnEnter(appName: session.appName)
        }
    }

    public func handleSceneBackground() {
        activeSession = nil
        isActionLocked = false
        readyHapticSessionID = nil
    }

    public func handleDeepLink(_ url: URL) {
        guard
            url.scheme?.lowercased() == "screenfriction",
            url.host?.lowercased() == "pause"
        else {
            return
        }

        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let items = components?.queryItems ?? []
        let app = items.first(where: { $0.name == "app" })?.value
        let hold = items.first(where: { $0.name == "hold" })?.value.flatMap(Int.init)
            ?? CountdownModel.defaultHoldSeconds
        let pass = items.first(where: { $0.name == "pass" })?.value.flatMap(Int.init)
            ?? PassStore.defaultPassMinutes

        startPause(appName: app, holdSeconds: hold, passMinutes: pass, isPreview: false)
    }

    public func activePasses(at now: Date? = nil) -> [ActivePass] {
        _ = passesRevision
        return passStore.activePasses(at: now ?? clock())
    }

    public func revokePass(key: String) {
        passStore.revokePass(key: key)
        passesRevision += 1
    }
}
