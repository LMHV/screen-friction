import Foundation
import Observation

public enum PauseSessionMode: Equatable, Sendable {
    case normal
    case emergency(capLabel: String)
    case hardBlocked(BlockedContext)
}

public struct PauseSession: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let appName: String
    public let passKey: String
    public let groupID: UUID?
    public let holdSeconds: Int
    public let passMinutes: Int
    public let cooldownMinutes: Int
    public let entriesUsedToday: Int
    public let dailyEntryLimit: Int?
    public let groupName: String?
    public let groupEntriesUsedToday: Int?
    public let groupDailyLimit: Int?
    public let overtimeAlertMinutes: Int?
    public let launchURLString: String?
    public let activeScheduleName: String?
    public let mode: PauseSessionMode
    public let isPreview: Bool
    public let startedAt: Date

    public init(
        id: UUID = UUID(),
        appName: String,
        passKey: String,
        groupID: UUID? = nil,
        holdSeconds: Int,
        passMinutes: Int,
        cooldownMinutes: Int = 0,
        entriesUsedToday: Int = 0,
        dailyEntryLimit: Int? = nil,
        groupName: String? = nil,
        groupEntriesUsedToday: Int? = nil,
        groupDailyLimit: Int? = nil,
        overtimeAlertMinutes: Int? = nil,
        launchURLString: String? = nil,
        activeScheduleName: String? = nil,
        mode: PauseSessionMode = .normal,
        isPreview: Bool = false,
        startedAt: Date
    ) {
        self.id = id
        self.appName = appName
        self.passKey = passKey
        self.groupID = groupID
        self.holdSeconds = holdSeconds
        self.passMinutes = passMinutes
        self.cooldownMinutes = cooldownMinutes
        self.entriesUsedToday = entriesUsedToday
        self.dailyEntryLimit = dailyEntryLimit
        self.groupName = groupName
        self.groupEntriesUsedToday = groupEntriesUsedToday
        self.groupDailyLimit = groupDailyLimit
        self.overtimeAlertMinutes = overtimeAlertMinutes
        self.launchURLString = launchURLString
        self.activeScheduleName = activeScheduleName
        self.mode = mode
        self.isPreview = isPreview
        self.startedAt = startedAt
    }

    public var isHardBlocked: Bool {
        if case .hardBlocked = mode { return true }
        return false
    }

    public var isEmergency: Bool {
        if case .emergency = mode { return true }
        return false
    }
}

@Observable
@MainActor
public final class FrictionRouter {
    public static let shared = FrictionRouter()

    public private(set) var activeSession: PauseSession?
    public private(set) var isActionLocked: Bool = false
    public private(set) var passesRevision: Int = 0
    public private(set) var configRevision: Int = 0
    public private(set) var metricsRevision: Int = 0

    private struct BreathingCueKey: Equatable {
        let sessionID: UUID
        let phaseIndex: Int
    }

    private let passStore: PassStore
    private let configStore: ConfigStore
    private let usageLogStore: UsageLogStore
    private let exitCoordinator: any AppExitCoordinating
    private let haptics: any HapticsFeedback
    private let overtimeAlerts: any OvertimeAlertScheduling
    private let clock: @Sendable () -> Date
    private let calendar: Calendar
    @ObservationIgnored private var readyHapticSessionID: UUID?
    @ObservationIgnored private var lastBreathingCueKey: BreathingCueKey?
    @ObservationIgnored private var activeBreathingSessionID: UUID?

    public init(
        passStore: PassStore = .shared,
        configStore: ConfigStore = .shared,
        usageLogStore: UsageLogStore = .shared,
        exitCoordinator: any AppExitCoordinating = AppExitCoordinator(),
        haptics: any HapticsFeedback = SystemHaptics(),
        overtimeAlerts: any OvertimeAlertScheduling = OvertimeNotificationManager.shared,
        clock: @escaping @Sendable () -> Date = Date.init,
        calendar: Calendar = .current
    ) {
        self.passStore = passStore
        self.configStore = configStore
        self.usageLogStore = usageLogStore
        self.exitCoordinator = exitCoordinator
        self.haptics = haptics
        self.overtimeAlerts = overtimeAlerts
        self.clock = clock
        self.calendar = calendar
        self.haptics.setIntensityPercent(configStore.load().hapticIntensityPercent)
    }

    // MARK: - Policy Evaluation & Presentation

    public func evaluateAndResolve(appName: String, autoRegister: Bool = true) -> PolicyDecision {
        let now = clock()
        let key = AppNameSanitizer.passKey(for: appName)

        var config = configStore.load()
        var existingRule = config.apps.first(where: { $0.passKey == key })
        if existingRule == nil, autoRegister, config.defaults.autoRegisterUnknownApps {
            existingRule = configStore.ensureAppRegistered(appName: appName)
            config = configStore.load()
            configRevision += 1
        }

        if let existingRule, !existingRule.isEnabled {
            return .allowSilently
        }

        if passStore.hasActivePass(for: appName, at: now) {
            return .allowSilently
        }

        let cooldownUntil = passStore.activeCooldownEnd(for: appName, at: now)

        let todayCounts = usageLogStore.todayEntriesByPassKey(on: now)
        let appEntries = todayCounts[key] ?? 0
        let groupEntries: Int
        if let gid = existingRule?.groupID {
            let memberKeys = config.apps.filter { $0.groupID == gid }.map(\.passKey)
            groupEntries = memberKeys.reduce(0) { $0 + (todayCounts[$1] ?? 0) }
        } else {
            groupEntries = 0
        }

        return PolicyEngine.evaluate(
            appName: appName,
            config: config,
            hasActivePass: false,
            cooldownUntil: cooldownUntil,
            entriesTodayForApp: appEntries,
            entriesTodayForGroup: groupEntries,
            now: now,
            calendar: calendar
        )
    }

    @discardableResult
    public func present(decision: PolicyDecision, isPreview: Bool = false) -> PauseSession? {
        let now = clock()
        switch decision {
        case .allowSilently:
            return nil
        case let .pause(plan):
            stopActiveBreathingIfNeeded()
            isActionLocked = false
            readyHapticSessionID = nil
            lastBreathingCueKey = nil
            let mode: PauseSessionMode = plan.isEmergency
                ? .emergency(capLabel: plan.capContextLabel ?? "Cupo diario alcanzado")
                : .normal
            let session = PauseSession(
                id: UUID(),
                appName: plan.appName,
                passKey: plan.passKey,
                groupID: plan.groupID,
                holdSeconds: plan.holdSeconds,
                passMinutes: plan.passMinutes,
                cooldownMinutes: plan.cooldownMinutes,
                entriesUsedToday: plan.entriesUsedToday,
                dailyEntryLimit: plan.dailyEntryLimit,
                groupName: plan.groupName,
                groupEntriesUsedToday: plan.groupEntriesUsedToday,
                groupDailyLimit: plan.groupDailyLimit,
                overtimeAlertMinutes: plan.overtimeAlertMinutes,
                launchURLString: plan.launchURLString,
                activeScheduleName: plan.activeScheduleName,
                mode: mode,
                isPreview: isPreview,
                startedAt: now
            )
            activeSession = session
            return session
        case let .blocked(context):
            stopActiveBreathingIfNeeded()
            isActionLocked = false
            readyHapticSessionID = nil
            lastBreathingCueKey = nil
            let session = PauseSession(
                id: UUID(),
                appName: context.appName,
                passKey: context.passKey,
                groupID: context.groupID,
                holdSeconds: 0,
                passMinutes: 0,
                mode: .hardBlocked(context),
                isPreview: isPreview,
                startedAt: now
            )
            activeSession = session
            return session
        }
    }

    @discardableResult
    public func startPreviewPause(for appName: String) -> PauseSession {
        let now = clock()
        let config = configStore.load()
        let key = AppNameSanitizer.passKey(for: appName)
        let appEntries = usageLogStore.entriesToday(for: key, on: now)
        let groupEntries = entriesTodayForAppGroup(passKey: key, config: config, on: now)
        let cooldownUntil = passStore.activeCooldownEnd(for: appName, at: now)

        let decision = PolicyEngine.evaluate(
            appName: appName,
            config: config,
            hasActivePass: false,
            cooldownUntil: cooldownUntil,
            entriesTodayForApp: appEntries,
            entriesTodayForGroup: groupEntries,
            now: now,
            calendar: calendar
        )

        if let session = present(decision: decision, isPreview: true) {
            return session
        }

        // Fallback if app rule is currently disabled: preview with defaults
        let sanitized = AppNameSanitizer.sanitize(appName)
        let normDefaults = config.defaults.normalized()
        let fallback = PauseSession(
            id: UUID(),
            appName: sanitized,
            passKey: key,
            holdSeconds: normDefaults.baseHoldSeconds,
            passMinutes: normDefaults.passMinutes,
            cooldownMinutes: normDefaults.cooldownMinutes,
            mode: .normal,
            isPreview: true,
            startedAt: now
        )
        stopActiveBreathingIfNeeded()
        isActionLocked = false
        readyHapticSessionID = nil
        lastBreathingCueKey = nil
        activeSession = fallback
        return fallback
    }

    /// Clears a pending session without logging any event (used when `continueInForeground` throws).
    public func clearSession(id: UUID) {
        guard activeSession?.id == id else { return }
        haptics.stopBreathingSession()
        activeBreathingSessionID = nil
        activeSession = nil
        isActionLocked = false
        readyHapticSessionID = nil
        lastBreathingCueKey = nil
    }

    // MARK: - User Actions & Lifecycle

    public func handleBreathingSessionAppear(sessionID: UUID) {
        handleBreathingSessionActive(sessionID: sessionID, elapsedSeconds: 0)
    }

    public func handleBreathingSessionActive(
        sessionID: UUID,
        elapsedSeconds: Double = 0
    ) {
        let config = configStore.load()
        let intensity = syncHapticIntensity(from: config)
        guard let session = activeSession,
              session.id == sessionID,
              !session.isHardBlocked,
              config.guidedBreathingEnabled,
              intensity > 0
        else {
            return
        }
        guard activeBreathingSessionID != sessionID else { return }
        let clampedElapsed = max(0, elapsedSeconds)
        guard Double(session.holdSeconds) - clampedElapsed > 0.15 else { return }
        activeBreathingSessionID = sessionID
        haptics.startBreathingSession(
            durationSeconds: session.holdSeconds,
            initialElapsedSeconds: clampedElapsed
        )
    }

    public func handleBreathingSessionInactive(sessionID: UUID) {
        guard activeBreathingSessionID == sessionID else { return }
        activeBreathingSessionID = nil
        haptics.stopBreathingSession()
    }

    public func handleBreathingSessionDisappear(sessionID: UUID) {
        handleBreathingSessionInactive(sessionID: sessionID)
    }

    public func handleBreathingPhaseChanged(
        sessionID: UUID,
        phaseIndex: Int,
        phase: BreathingPhase
    ) {
        let config = configStore.load()
        let intensity = syncHapticIntensity(from: config)
        guard let session = activeSession,
              session.id == sessionID,
              !session.isHardBlocked,
              config.guidedBreathingEnabled,
              intensity > 0
        else {
            return
        }
        if let last = lastBreathingCueKey,
           last.sessionID == sessionID,
           last.phaseIndex == phaseIndex
        {
            return
        }
        lastBreathingCueKey = BreathingCueKey(sessionID: sessionID, phaseIndex: phaseIndex)
        haptics.playBreathingCue(for: phase)
    }

    public func handleReadyReached() {
        guard let session = activeSession,
              !session.isHardBlocked,
              readyHapticSessionID != session.id
        else {
            return
        }
        readyHapticSessionID = session.id
        activeBreathingSessionID = nil
        _ = syncHapticIntensity()
        haptics.playReadyTick()
    }

    public func handleCancel() {
        guard !isActionLocked, let session = activeSession else { return }
        isActionLocked = true
        activeBreathingSessionID = nil
        _ = syncHapticIntensity()
        haptics.playCancelImpact()
        activeSession = nil
        lastBreathingCueKey = nil

        if !session.isPreview {
            recordDismissOutcome(for: session)
            exitCoordinator.exitOnCancel()
        }
    }

    public func handleEnter() async {
        guard !isActionLocked, let session = activeSession, !session.isHardBlocked else {
            return
        }
        isActionLocked = true
        activeBreathingSessionID = nil
        _ = syncHapticIntensity()
        haptics.playEnterSuccess()
        activeSession = nil
        lastBreathingCueKey = nil

        guard !session.isPreview else { return }

        let now = clock()
        passStore.grantPass(
            for: session.appName,
            minutes: session.passMinutes,
            cooldownMinutes: session.cooldownMinutes,
            at: now
        )
        passesRevision += 1

        let eventKind: UsageEventKind = session.isEmergency ? .emergencyEntered : .entered
        let waited = Int(max(0, now.timeIntervalSince(session.startedAt)))
        let event = usageLogStore.record(
            UsageEvent(
                timestamp: now,
                dayKey: UsageLogStore.dayKey(for: now, calendar: calendar),
                passKey: session.passKey,
                appName: session.appName,
                groupID: session.groupID,
                kind: eventKind,
                holdSecondsWaited: waited,
                passMinutesGranted: session.passMinutes
            )
        )
        metricsRevision += 1

        usageLogStore.startActiveSession(passKey: session.passKey, eventID: event.id, at: now)

        if let alertMinutes = session.overtimeAlertMinutes, alertMinutes > 0 {
            let repeatFollowUps = configStore.load().repeatOvertimeAlerts
            await overtimeAlerts.scheduleOvertimeAlert(
                appName: session.appName,
                passKey: session.passKey,
                afterSeconds: TimeInterval(alertMinutes * 60),
                repeatFollowUps: repeatFollowUps
            )
        }

        await exitCoordinator.exitOnEnter(
            appName: session.appName,
            launchURLString: session.launchURLString
        )
    }

    public func handleSceneBackground() {
        activeBreathingSessionID = nil
        haptics.stopBreathingSession()
        if let session = activeSession, !session.isPreview, !isActionLocked {
            recordDismissOutcome(for: session)
        }
        activeSession = nil
        isActionLocked = false
        readyHapticSessionID = nil
        lastBreathingCueKey = nil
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
        let rawApp = items.first(where: { $0.name == "app" })?.value ?? AppNameSanitizer.defaultAppName
        let explicitHold = items.first(where: { $0.name == "hold" })?.value.flatMap(Int.init)
        let explicitPass = items.first(where: { $0.name == "pass" })?.value.flatMap(Int.init)

        if explicitHold != nil || explicitPass != nil {
            let sanitized = AppNameSanitizer.sanitize(rawApp)
            let key = AppNameSanitizer.passKey(for: sanitized)
            let rule = configStore.rule(for: sanitized)?.normalized()
            let defaults = configStore.load().defaults.normalized()
            stopActiveBreathingIfNeeded()
            isActionLocked = false
            readyHapticSessionID = nil
            lastBreathingCueKey = nil
            activeSession = PauseSession(
                id: UUID(),
                appName: sanitized,
                passKey: key,
                groupID: rule?.groupID,
                holdSeconds: CountdownModel.clampSeconds(explicitHold ?? rule?.baseHoldSeconds ?? defaults.baseHoldSeconds),
                passMinutes: PassStore.clampMinutes(explicitPass ?? rule?.passMinutes ?? defaults.passMinutes),
                cooldownMinutes: rule?.cooldownMinutes ?? defaults.cooldownMinutes,
                overtimeAlertMinutes: (rule?.overtimeAlertEnabled ?? defaults.overtimeAlertEnabled)
                    ? PassStore.clampMinutes(rule?.overtimeAlertMinutes ?? defaults.overtimeAlertMinutes)
                    : nil,
                launchURLString: rule?.launchURLString ?? AppLaunchCatalog.preset(for: sanitized)?.launchURLString,
                mode: .normal,
                isPreview: false,
                startedAt: clock()
            )
            return
        }

        let decision = evaluateAndResolve(appName: rawApp)
        _ = present(decision: decision, isPreview: false)
    }

    /// Called when an app reopens while an active pass is still valid (silent background path).
    public func handleSilentAppOpen(appName: String) async {
        let now = clock()
        guard passStore.hasActivePass(for: appName, at: now) else { return }

        passStore.restoreCooldownOnSilentReopen(for: appName, at: now)

        let key = AppNameSanitizer.passKey(for: appName)
        guard let session = usageLogStore.resumeActiveSessionSegment(passKey: key, at: now) else {
            return
        }

        let config = configStore.load()
        let rule = config.apps.first(where: { $0.passKey == key })?.normalized()
        if let rule, !rule.isEnabled {
            return
        }
        let defaults = config.defaults.normalized()
        let alertEnabled = rule?.overtimeAlertEnabled ?? defaults.overtimeAlertEnabled
        let alertMinutes = rule?.overtimeAlertMinutes ?? defaults.overtimeAlertMinutes

        guard alertEnabled, alertMinutes > 0 else { return }
        let remainingSeconds = TimeInterval(alertMinutes * 60 - session.accumulatedSeconds)
        if remainingSeconds > 0 {
            await overtimeAlerts.scheduleOvertimeAlert(
                appName: rule?.displayName ?? AppNameSanitizer.sanitize(appName),
                passKey: key,
                afterSeconds: remainingSeconds,
                repeatFollowUps: config.repeatOvertimeAlerts
            )
        }
    }

    private static let fastSwitchGraceSeconds: TimeInterval = 2.5

    /// Called by `EndAppSessionIntent` (`When [Apps] is Closed`): keeps pass alive, cancels overtime alerts,
    /// accumulates elapsed duration, and anchors any post-pass cooldown to this close timestamp.
    /// When `appName` is omitted (1-action Shortcut) or carries an unrelated foreground name from `Get Current App`
    /// (such as `"SpringBoard"` or the newly opened app), automatically resolves and closes the active open session(s).
    public func handleAppClosed(appName: String? = nil) {
        let now = clock()
        usageLogStore.recordAutoClose(at: now)
        metricsRevision += 1

        let trimmedExplicit = appName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let explicitKey: String?
        if let trimmedExplicit,
           trimmedExplicit.unicodeScalars.contains(where: { CharacterSet.alphanumerics.contains($0) })
        {
            explicitKey = AppNameSanitizer.passKey(for: trimmedExplicit)
        } else {
            explicitKey = nil
        }

        let openSessions = usageLogStore.openActiveSessions()
        let targetKeys = resolveCloseTargetKeys(
            explicitKey: explicitKey,
            openSessions: openSessions,
            at: now
        )

        if !targetKeys.isEmpty {
            for key in targetKeys {
                let hint = (key == explicitKey) ? trimmedExplicit : nil
                closeSingleAppSession(passKey: key, displayNameHint: hint, at: now)
            }
            return
        }

        // No open live segment exists (e.g. duplicate close or snoozed alert after prior close):
        // cancel lingering overtime notifications across all active/configured/explicit keys
        // without revoking passes or extending cooldowns.
        var fallbackKeys = Set(passStore.activePasses(at: now).map(\.passKey))
            .union(configStore.load().apps.map(\.passKey))
        if let explicitKey {
            fallbackKeys.insert(explicitKey)
        }
        for key in fallbackKeys {
            overtimeAlerts.cancelOvertimeAlert(passKey: key)
        }
    }

    public func lastAutoCloseReceivedAt() -> Date? {
        _ = metricsRevision
        return usageLogStore.lastAutoCloseAt()
    }

    /// Called from interactive notification banner action ("Salir y cerrar pase").
    public func handleNotificationEndSession(passKey: String) {
        let now = clock()
        let normalized = passKey.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return }
        overtimeAlerts.cancelOvertimeAlert(passKey: normalized)
        if usageLogStore.endActiveSessionSegment(passKey: normalized, at: now) != nil {
            metricsRevision += 1
        }
        usageLogStore.clearActiveSession(passKey: normalized)
        passStore.revokePass(key: normalized, at: now)
        passesRevision += 1
    }

    /// Called from interactive notification banner action ("Recordar en 5 min").
    public func handleNotificationSnooze(appName: String, passKey: String, minutes: Int = 5) async {
        let clamped = max(1, min(60, minutes))
        let repeatFollowUps = configStore.load().repeatOvertimeAlerts
        await overtimeAlerts.scheduleOvertimeAlert(
            appName: appName,
            passKey: passKey,
            afterSeconds: TimeInterval(clamped * 60),
            repeatFollowUps: repeatFollowUps
        )
    }

    // MARK: - Passes, Cooldowns, Config & Metrics APIs for UI

    public func activePasses(at now: Date? = nil) -> [ActivePass] {
        _ = passesRevision
        return passStore.activePasses(at: now ?? clock())
    }

    public func activeCooldowns(at now: Date? = nil) -> [ActiveCooldown] {
        _ = passesRevision
        return passStore.activeCooldowns(at: now ?? clock())
    }

    public func revokePass(key: String) {
        let normalized = key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        passStore.revokePass(key: normalized, at: clock())
        overtimeAlerts.cancelOvertimeAlert(passKey: normalized)
        usageLogStore.clearActiveSession(passKey: normalized)
        passesRevision += 1
    }

    public func revokeAllPasses() {
        let now = clock()
        let revokedPassKeys = passStore.revokeAllPasses(at: now)
        let clearedSessionKeys = usageLogStore.clearAllActiveSessions()
        for key in Set(revokedPassKeys).union(clearedSessionKeys) {
            overtimeAlerts.cancelOvertimeAlert(passKey: key)
        }
        passesRevision += 1
    }

    public func saveAppearance(_ appearance: AppAppearance) {
        configStore.updateAppearance(appearance)
        configRevision += 1
    }

    public func saveGuidedBreathingEnabled(_ enabled: Bool) {
        configStore.updateGuidedBreathingEnabled(enabled)
        if !enabled {
            activeBreathingSessionID = nil
            haptics.stopBreathingSession()
        }
        configRevision += 1
    }

    public func saveBreathingStyle(_ style: BreathingAnimationStyle) {
        configStore.updateBreathingStyle(style)
        configRevision += 1
    }

    public func saveHapticIntensityPercent(_ percent: Int) {
        let clamped = ScreenFrictionConfig.clampHapticIntensityPercent(percent)
        haptics.setIntensityPercent(clamped)
        if clamped == 0 {
            activeBreathingSessionID = nil
            haptics.stopBreathingSession()
        }
        guard configStore.load().hapticIntensityPercent != clamped else { return }
        configStore.updateHapticIntensityPercent(clamped)
        configRevision += 1
    }

    public func playHapticLevelPreview() {
        _ = syncHapticIntensity()
        haptics.playLevelPreviewPulse()
    }

    public func saveRepeatOvertimeAlerts(_ enabled: Bool) {
        configStore.updateRepeatOvertimeAlerts(enabled)
        configRevision += 1
    }

    @discardableResult
    public func resetStoredActivityData() -> Bool {
        guard canModifyExistingRules() else { return false }
        let sessionKeys = usageLogStore.resetAll()
        let passKeys = passStore.revokeAllPasses(at: clock())
        let cooldownKeys = passStore.clearAllCooldowns()
        let configuredKeys = configStore.load().apps.map(\.passKey)
        let allKeys = Set(sessionKeys)
            .union(passKeys)
            .union(cooldownKeys)
            .union(configuredKeys)
        for key in allKeys {
            overtimeAlerts.cancelOvertimeAlert(passKey: key)
        }
        passesRevision += 1
        metricsRevision += 1
        return true
    }

    public func currentConfig() -> ScreenFrictionConfig {
        _ = configRevision
        return configStore.load()
    }

    public func todayEntriesByPassKey() -> [String: Int] {
        _ = metricsRevision
        return usageLogStore.todayEntriesByPassKey(on: clock())
    }

    public func entriesToday(for passKey: String) -> Int {
        _ = metricsRevision
        return usageLogStore.entriesToday(for: passKey, on: clock())
    }

    public func entriesToday(forGroup groupID: UUID) -> Int {
        _ = metricsRevision
        let config = configStore.load()
        let memberKeys = Set(config.apps.filter { $0.groupID == groupID }.map(\.passKey))
        return usageLogStore.entriesToday(forGroupMemberPassKeys: memberKeys, on: clock())
    }

    public func settingsLockState(at now: Date? = nil) -> SettingsLockState {
        _ = configRevision
        let config = configStore.load()
        return SettingsLockEngine.state(
            for: config.settingsLock,
            at: now ?? clock(),
            calendar: calendar
        )
    }

    public func canModifyExistingRules(at now: Date? = nil) -> Bool {
        settingsLockState(at: now).isModificationAllowed
    }

    @discardableResult
    public func saveSettingsLock(_ lock: SettingsLockConfig) -> Bool {
        let now = clock()
        let config = configStore.load()
        guard SettingsLockEngine.state(for: config.settingsLock, at: now, calendar: calendar).isModificationAllowed else {
            return false
        }
        var sanitized = lock
        sanitized.pendingUnlockAt = nil
        sanitized.unlockedUntil = nil
        configStore.updateSettingsLock(sanitized.normalized())
        overtimeAlerts.cancelSettingsUnlockReadyAlert()
        configRevision += 1
        return true
    }

    public func requestSettingsUnlock() async {
        let now = clock()
        var lock = configStore.load().settingsLock.normalized()
        guard lock.isEnabled, lock.supportsCooldown else { return }
        guard case .locked(_, pendingUnlockAt: nil) = SettingsLockEngine.state(
            for: lock,
            at: now,
            calendar: calendar
        ) else {
            return
        }
        let delaySeconds = TimeInterval(lock.cooldownDelayMinutes * 60)
        let requestedAt = now.addingTimeInterval(delaySeconds)
        lock.pendingUnlockAt = requestedAt
        lock.unlockedUntil = nil
        configStore.updateSettingsLock(lock)
        configRevision += 1
        await overtimeAlerts.scheduleSettingsUnlockReadyAlert(afterSeconds: delaySeconds)
        if configStore.load().settingsLock.pendingUnlockAt != requestedAt {
            overtimeAlerts.cancelSettingsUnlockReadyAlert()
        }
    }

    public func cancelPendingSettingsUnlock() {
        var lock = configStore.load().settingsLock.normalized()
        guard lock.pendingUnlockAt != nil else { return }
        lock.pendingUnlockAt = nil
        configStore.updateSettingsLock(lock)
        overtimeAlerts.cancelSettingsUnlockReadyAlert()
        configRevision += 1
    }

    public func activateCooldownUnlock() {
        let now = clock()
        var lock = configStore.load().settingsLock.normalized()
        guard SettingsLockEngine.state(for: lock, at: now, calendar: calendar) == .cooldownReady else {
            return
        }
        lock.pendingUnlockAt = nil
        lock.unlockedUntil = now.addingTimeInterval(TimeInterval(lock.unlockWindowMinutes * 60))
        configStore.updateSettingsLock(lock)
        overtimeAlerts.cancelSettingsUnlockReadyAlert()
        configRevision += 1
    }

    public func lockSettingsNow() {
        let now = clock()
        var lock = configStore.load().settingsLock.normalized()
        guard case .unlocked(.cooldownWindow) = SettingsLockEngine.state(
            for: lock,
            at: now,
            calendar: calendar
        ) else {
            return
        }
        lock.unlockedUntil = nil
        lock.pendingUnlockAt = nil
        configStore.updateSettingsLock(lock)
        overtimeAlerts.cancelSettingsUnlockReadyAlert()
        configRevision += 1
    }

    @discardableResult
    public func saveApp(_ rule: AppRule) -> Bool {
        let normalized = rule.normalized()
        let config = configStore.load()
        if !SettingsLockEngine.state(for: config.settingsLock, at: clock(), calendar: calendar).isModificationAllowed {
            let exists = config.apps.contains { $0.id == normalized.id || $0.passKey == normalized.passKey }
            guard !exists, normalized.isEnabled else { return false }
        }
        let previousPassKey = config.apps.first(where: { $0.id == normalized.id })?.passKey
        configStore.upsertApp(normalized)
        var clearedAnyCooldown = false
        if let previousPassKey, previousPassKey != normalized.passKey {
            passStore.clearCooldown(key: previousPassKey)
            clearedAnyCooldown = true
        }
        if !normalized.isEnabled || normalized.cooldownMinutes == 0 {
            passStore.clearCooldown(key: normalized.passKey)
            clearedAnyCooldown = true
        }
        if clearedAnyCooldown {
            passesRevision += 1
        }
        configRevision += 1
        return true
    }

    @discardableResult
    public func deleteApp(id: UUID) -> Bool {
        guard canModifyExistingRules() else { return false }
        if let existing = configStore.load().apps.first(where: { $0.id == id }) {
            passStore.clearCooldown(key: existing.passKey)
            passesRevision += 1
        }
        configStore.deleteApp(id: id)
        configRevision += 1
        return true
    }

    @discardableResult
    public func saveGroup(_ group: AppGroup, memberAppIDs: Set<UUID>) -> Bool {
        let normalized = group.normalized()
        let config = configStore.load()
        let effectiveMembers: Set<UUID>
        if !SettingsLockEngine.state(for: config.settingsLock, at: clock(), calendar: calendar).isModificationAllowed {
            let exists = config.groups.contains { $0.id == normalized.id }
            guard !exists else { return false }
            let unassignedIDs = Set(config.apps.filter { $0.groupID == nil }.map(\.id))
            effectiveMembers = memberAppIDs.intersection(unassignedIDs)
        } else {
            effectiveMembers = memberAppIDs
        }
        configStore.upsertGroup(normalized, memberAppIDs: effectiveMembers)
        configRevision += 1
        return true
    }

    @discardableResult
    public func deleteGroup(id: UUID) -> Bool {
        guard canModifyExistingRules() else { return false }
        configStore.deleteGroup(id: id)
        configRevision += 1
        return true
    }

    @discardableResult
    public func saveSchedule(_ schedule: ProtectedSchedule) -> Bool {
        let normalized = schedule.normalized()
        let config = configStore.load()
        if !SettingsLockEngine.state(for: config.settingsLock, at: clock(), calendar: calendar).isModificationAllowed {
            let exists = config.schedules.contains { $0.id == normalized.id }
            guard !exists else { return false }
        }
        configStore.upsertSchedule(normalized)
        configRevision += 1
        return true
    }

    @discardableResult
    public func deleteSchedule(id: UUID) -> Bool {
        guard canModifyExistingRules() else { return false }
        configStore.deleteSchedule(id: id)
        configRevision += 1
        return true
    }

    @discardableResult
    public func saveDefaults(_ defaults: GlobalRuleDefaults) -> Bool {
        guard canModifyExistingRules() else { return false }
        configStore.updateDefaults(defaults)
        configRevision += 1
        return true
    }

    public func activeSchedulesNow(at now: Date? = nil) -> [ProtectedSchedule] {
        _ = configRevision
        return PolicyEngine.activeSchedules(
            in: configStore.load(),
            at: now ?? clock(),
            calendar: calendar
        )
    }

    public func todaySummary(at now: Date? = nil) -> (resisted: Int, entered: Int) {
        _ = metricsRevision
        let todayKey = UsageLogStore.dayKey(for: now ?? clock(), calendar: calendar)
        var resisted = 0
        var entered = 0
        for event in usageLogStore.allEvents() where event.dayKey == todayKey {
            if event.kind.countsAsResisted { resisted += 1 }
            if event.kind.countsAsEntry { entered += 1 }
        }
        return (resisted, entered)
    }

    public func metricsSummary(period: MetricsPeriod, anchorDate: Date? = nil) -> MetricsSummary {
        _ = metricsRevision
        return MetricsCalculator.summarize(
            events: usageLogStore.allEvents(),
            period: period,
            anchorDate: anchorDate ?? clock(),
            calendar: calendar
        )
    }

    public func streakSummary(at now: Date? = nil) -> StreakSummary {
        _ = metricsRevision
        return MetricsCalculator.streakSummary(
            events: usageLogStore.allEvents(),
            today: now ?? clock(),
            calendar: calendar
        )
    }

    public func monthlyCalendar(monthAnchor: Date, today: Date? = nil) -> MonthlyCalendarData {
        _ = metricsRevision
        return MetricsCalculator.monthlyCalendar(
            events: usageLogStore.allEvents(),
            monthAnchor: monthAnchor,
            today: today ?? clock(),
            calendar: calendar
        )
    }

    public func notificationAuthStatus() async -> NotificationAuthState {
        await overtimeAlerts.authorizationStatus()
    }

    public func notificationDiagnostics() async -> NotificationDiagnostics {
        await overtimeAlerts.diagnostics()
    }

    public func requestNotificationPermission() async -> Bool {
        await overtimeAlerts.requestAuthorization()
    }

    public func sendTestNotification(afterSeconds: TimeInterval = 3) async -> Bool {
        await overtimeAlerts.scheduleTestBannerAlert(afterSeconds: afterSeconds)
    }

    @discardableResult
    public func runHapticDiagnosticPulse() -> HapticDiagnosticResult {
        _ = syncHapticIntensity()
        return haptics.runDiagnosticPulse()
    }

    // MARK: - Private Helpers

    private func resolveCloseTargetKeys(
        explicitKey: String?,
        openSessions: [OpenAppSession],
        at now: Date
    ) -> [String] {
        guard !openSessions.isEmpty else { return [] }

        let olderSessions = openSessions.filter { session in
            guard let startedAt = session.segmentStartedAt else { return false }
            return now.timeIntervalSince(startedAt) >= Self.fastSwitchGraceSeconds
        }

        let oldestSessionKey: String? = openSessions
            .sorted { lhs, rhs in
                let lDate = lhs.segmentStartedAt ?? .distantFuture
                let rDate = rhs.segmentStartedAt ?? .distantFuture
                if lDate != rDate { return lDate < rDate }
                return lhs.passKey < rhs.passKey
            }
            .first?.passKey

        if let explicitKey,
           let matched = openSessions.first(where: { $0.passKey == explicitKey }),
           let matchedStart = matched.segmentStartedAt
        {
            let isJustOpened = now.timeIntervalSince(matchedStart) < Self.fastSwitchGraceSeconds
            if isJustOpened, openSessions.count > 1 {
                if !olderSessions.isEmpty {
                    return olderSessions.map(\.passKey)
                }
                if let oldestSessionKey, oldestSessionKey != explicitKey {
                    return [oldestSessionKey]
                }
            }
            return [explicitKey]
        }

        if openSessions.count > 1 {
            if !olderSessions.isEmpty {
                return olderSessions.map(\.passKey)
            }
            if let oldestSessionKey {
                return [oldestSessionKey]
            }
        }
        return openSessions.map(\.passKey)
    }

    private func closeSingleAppSession(
        passKey key: String,
        displayNameHint: String?,
        at now: Date
    ) {
        overtimeAlerts.cancelOvertimeAlert(passKey: key)

        let existingSession = usageLogStore.activeSession(for: key)
        let hadActivePass = passStore.hasActivePass(for: key, at: now)
        let hadOpenSegment = existingSession?.segmentStartedAt != nil

        if hadActivePass, hadOpenSegment {
            passStore.adjustCooldownOnEarlyClose(for: key, at: now)
        } else if !hadActivePass, hadOpenSegment {
            let config = configStore.load()
            let rule = config.apps.first(where: { $0.passKey == key })?.normalized()
            if rule?.isEnabled != false {
                let cooldownMinutes = rule?.cooldownMinutes ?? config.defaults.normalized().cooldownMinutes
                if cooldownMinutes > 0 {
                    let eventAppName = existingSession.flatMap { usageLogStore.appName(forEventID: $0.eventID) }
                    let displayName = rule?.displayName
                        ?? eventAppName
                        ?? displayNameHint.map(AppNameSanitizer.sanitize)
                        ?? key
                    passStore.startCooldown(for: displayName, minutes: cooldownMinutes, at: now)
                    passesRevision += 1
                }
            }
        }

        if usageLogStore.endActiveSessionSegment(passKey: key, at: now) != nil {
            metricsRevision += 1
        }
    }

    @discardableResult
    private func syncHapticIntensity(from config: ScreenFrictionConfig? = nil) -> Int {
        let percent = (config ?? configStore.load()).hapticIntensityPercent
        haptics.setIntensityPercent(percent)
        if percent == 0, activeBreathingSessionID != nil {
            activeBreathingSessionID = nil
            haptics.stopBreathingSession()
        }
        return percent
    }

    private func stopActiveBreathingIfNeeded() {
        guard activeBreathingSessionID != nil else { return }
        activeBreathingSessionID = nil
        haptics.stopBreathingSession()
    }

    private func entriesTodayForAppGroup(
        passKey: String,
        config: ScreenFrictionConfig,
        on now: Date
    ) -> Int {
        guard let rule = config.apps.first(where: { $0.passKey == passKey }),
              let gid = rule.groupID
        else {
            return 0
        }
        let memberKeys = Set(config.apps.filter { $0.groupID == gid }.map(\.passKey))
        return usageLogStore.entriesToday(forGroupMemberPassKeys: memberKeys, on: now)
    }

    private func recordDismissOutcome(for session: PauseSession) {
        let now = clock()
        let kind: UsageEventKind
        switch session.mode {
        case .normal, .emergency:
            kind = .resisted
        case let .hardBlocked(context):
            switch context.reason {
            case .schedule:
                kind = .blockedBySchedule
            case .appDailyCap, .groupDailyCap:
                kind = .blockedByCap
            case .cooldown:
                kind = .blockedByCooldown
            }
        }

        let waited = session.isHardBlocked ? 0 : Int(max(0, now.timeIntervalSince(session.startedAt)))
        usageLogStore.record(
            UsageEvent(
                timestamp: now,
                dayKey: UsageLogStore.dayKey(for: now, calendar: calendar),
                passKey: session.passKey,
                appName: session.appName,
                groupID: session.groupID,
                kind: kind,
                holdSecondsWaited: waited
            )
        )
        metricsRevision += 1
    }
}
