import Foundation

public enum CapBehavior: Codable, Equatable, Sendable {
    case hardBlock
    case emergencyHold(seconds: Int)

    public static let minEmergencySeconds = 10
    public static let maxEmergencySeconds = 600
    public static let defaultEmergencySeconds = 60

    public static func clampedEmergencySeconds(_ value: Int) -> Int {
        min(maxEmergencySeconds, max(minEmergencySeconds, value))
    }

    public func normalized() -> CapBehavior {
        switch self {
        case .hardBlock:
            return .hardBlock
        case let .emergencyHold(seconds):
            return .emergencyHold(seconds: Self.clampedEmergencySeconds(seconds))
        }
    }
}

public struct GlobalRuleDefaults: Codable, Equatable, Sendable {
    public static let minCooldownMinutes = 0
    public static let maxCooldownMinutes = 240
    public static let cooldownStops: [Int] = [0, 1, 2, 3, 5, 10, 15, 20, 30, 45, 60, 90, 120, 180, 240]

    public var baseHoldSeconds: Int
    public var progressiveStepSeconds: Int
    public var maxHoldSeconds: Int
    public var passMinutes: Int
    public var cooldownMinutes: Int
    public var dailyEntryLimit: Int?
    public var capBehavior: CapBehavior
    public var overtimeAlertEnabled: Bool
    public var overtimeAlertMinutes: Int
    public var autoRegisterUnknownApps: Bool

    private enum CodingKeys: String, CodingKey {
        case baseHoldSeconds
        case progressiveStepSeconds
        case maxHoldSeconds
        case passMinutes
        case cooldownMinutes
        case dailyEntryLimit
        case capBehavior
        case overtimeAlertEnabled
        case overtimeAlertMinutes
        case autoRegisterUnknownApps
    }

    public static func clampCooldownMinutes(_ value: Int) -> Int {
        min(maxCooldownMinutes, max(minCooldownMinutes, value))
    }

    public init(
        baseHoldSeconds: Int = CountdownModel.defaultHoldSeconds,
        progressiveStepSeconds: Int = 5,
        maxHoldSeconds: Int = 60,
        passMinutes: Int = PassStore.defaultPassMinutes,
        cooldownMinutes: Int = 0,
        dailyEntryLimit: Int? = nil,
        capBehavior: CapBehavior = .hardBlock,
        overtimeAlertEnabled: Bool = true,
        overtimeAlertMinutes: Int = 5,
        autoRegisterUnknownApps: Bool = true
    ) {
        self.baseHoldSeconds = baseHoldSeconds
        self.progressiveStepSeconds = progressiveStepSeconds
        self.maxHoldSeconds = maxHoldSeconds
        self.passMinutes = passMinutes
        self.cooldownMinutes = cooldownMinutes
        self.dailyEntryLimit = dailyEntryLimit
        self.capBehavior = capBehavior
        self.overtimeAlertEnabled = overtimeAlertEnabled
        self.overtimeAlertMinutes = overtimeAlertMinutes
        self.autoRegisterUnknownApps = autoRegisterUnknownApps
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.baseHoldSeconds = try container.decodeIfPresent(Int.self, forKey: .baseHoldSeconds) ?? CountdownModel.defaultHoldSeconds
        self.progressiveStepSeconds = try container.decodeIfPresent(Int.self, forKey: .progressiveStepSeconds) ?? 5
        self.maxHoldSeconds = try container.decodeIfPresent(Int.self, forKey: .maxHoldSeconds) ?? 60
        self.passMinutes = try container.decodeIfPresent(Int.self, forKey: .passMinutes) ?? PassStore.defaultPassMinutes
        self.cooldownMinutes = try container.decodeIfPresent(Int.self, forKey: .cooldownMinutes) ?? 0
        self.dailyEntryLimit = try container.decodeIfPresent(Int.self, forKey: .dailyEntryLimit)
        self.capBehavior = try container.decodeIfPresent(CapBehavior.self, forKey: .capBehavior) ?? .hardBlock
        self.overtimeAlertEnabled = try container.decodeIfPresent(Bool.self, forKey: .overtimeAlertEnabled) ?? true
        self.overtimeAlertMinutes = try container.decodeIfPresent(Int.self, forKey: .overtimeAlertMinutes) ?? 5
        self.autoRegisterUnknownApps = try container.decodeIfPresent(Bool.self, forKey: .autoRegisterUnknownApps) ?? true
    }

    public func normalized() -> GlobalRuleDefaults {
        let base = min(120, max(1, baseHoldSeconds))
        let step = min(300, max(0, progressiveStepSeconds))
        let maxHold = max(base, min(600, maxHoldSeconds))
        let pass = PassStore.clampMinutes(passMinutes)
        let cooldown = Self.clampCooldownMinutes(cooldownMinutes)
        let limit = dailyEntryLimit.map { min(100, max(1, $0)) }
        let overtime = PassStore.clampMinutes(overtimeAlertMinutes)
        return GlobalRuleDefaults(
            baseHoldSeconds: base,
            progressiveStepSeconds: step,
            maxHoldSeconds: maxHold,
            passMinutes: pass,
            cooldownMinutes: cooldown,
            dailyEntryLimit: limit,
            capBehavior: capBehavior.normalized(),
            overtimeAlertEnabled: overtimeAlertEnabled,
            overtimeAlertMinutes: overtime,
            autoRegisterUnknownApps: autoRegisterUnknownApps
        )
    }
}

public struct AppRule: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var displayName: String
    public var passKey: String
    public var isEnabled: Bool
    public var groupID: UUID?
    public var baseHoldSeconds: Int
    public var progressiveStepSeconds: Int
    public var maxHoldSeconds: Int
    public var passMinutes: Int
    public var cooldownMinutes: Int
    public var dailyEntryLimit: Int?
    public var capBehavior: CapBehavior
    public var overtimeAlertEnabled: Bool
    public var overtimeAlertMinutes: Int
    public var launchURLString: String?

    private enum CodingKeys: String, CodingKey {
        case id
        case displayName
        case passKey
        case isEnabled
        case groupID
        case baseHoldSeconds
        case progressiveStepSeconds
        case maxHoldSeconds
        case passMinutes
        case cooldownMinutes
        case dailyEntryLimit
        case capBehavior
        case overtimeAlertEnabled
        case overtimeAlertMinutes
        case launchURLString
    }

    public init(
        id: UUID = UUID(),
        displayName: String,
        passKey: String? = nil,
        isEnabled: Bool = true,
        groupID: UUID? = nil,
        baseHoldSeconds: Int = CountdownModel.defaultHoldSeconds,
        progressiveStepSeconds: Int = 5,
        maxHoldSeconds: Int = 60,
        passMinutes: Int = PassStore.defaultPassMinutes,
        cooldownMinutes: Int = 0,
        dailyEntryLimit: Int? = nil,
        capBehavior: CapBehavior = .hardBlock,
        overtimeAlertEnabled: Bool = true,
        overtimeAlertMinutes: Int = 5,
        launchURLString: String? = nil
    ) {
        let sanitized = AppNameSanitizer.sanitize(displayName)
        self.id = id
        self.displayName = sanitized
        self.passKey = passKey ?? AppNameSanitizer.passKey(for: sanitized)
        self.isEnabled = isEnabled
        self.groupID = groupID
        self.baseHoldSeconds = baseHoldSeconds
        self.progressiveStepSeconds = progressiveStepSeconds
        self.maxHoldSeconds = maxHoldSeconds
        self.passMinutes = passMinutes
        self.cooldownMinutes = cooldownMinutes
        self.dailyEntryLimit = dailyEntryLimit
        self.capBehavior = capBehavior
        self.overtimeAlertEnabled = overtimeAlertEnabled
        self.overtimeAlertMinutes = overtimeAlertMinutes
        self.launchURLString = launchURLString
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rawName = try container.decodeIfPresent(String.self, forKey: .displayName) ?? AppNameSanitizer.defaultAppName
        let sanitized = AppNameSanitizer.sanitize(rawName)
        self.id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        self.displayName = sanitized
        self.passKey = try container.decodeIfPresent(String.self, forKey: .passKey) ?? AppNameSanitizer.passKey(for: sanitized)
        self.isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        self.groupID = try container.decodeIfPresent(UUID.self, forKey: .groupID)
        self.baseHoldSeconds = try container.decodeIfPresent(Int.self, forKey: .baseHoldSeconds) ?? CountdownModel.defaultHoldSeconds
        self.progressiveStepSeconds = try container.decodeIfPresent(Int.self, forKey: .progressiveStepSeconds) ?? 5
        self.maxHoldSeconds = try container.decodeIfPresent(Int.self, forKey: .maxHoldSeconds) ?? 60
        self.passMinutes = try container.decodeIfPresent(Int.self, forKey: .passMinutes) ?? PassStore.defaultPassMinutes
        self.cooldownMinutes = try container.decodeIfPresent(Int.self, forKey: .cooldownMinutes) ?? 0
        self.dailyEntryLimit = try container.decodeIfPresent(Int.self, forKey: .dailyEntryLimit)
        self.capBehavior = try container.decodeIfPresent(CapBehavior.self, forKey: .capBehavior) ?? .hardBlock
        self.overtimeAlertEnabled = try container.decodeIfPresent(Bool.self, forKey: .overtimeAlertEnabled) ?? true
        self.overtimeAlertMinutes = try container.decodeIfPresent(Int.self, forKey: .overtimeAlertMinutes) ?? 5
        self.launchURLString = try container.decodeIfPresent(String.self, forKey: .launchURLString)
    }

    public static func fromDefaults(
        appName: String,
        defaults: GlobalRuleDefaults,
        launchURLString: String? = nil
    ) -> AppRule {
        let norm = defaults.normalized()
        let sanitized = AppNameSanitizer.sanitize(appName)
        return AppRule(
            displayName: sanitized,
            passKey: AppNameSanitizer.passKey(for: sanitized),
            isEnabled: true,
            groupID: nil,
            baseHoldSeconds: norm.baseHoldSeconds,
            progressiveStepSeconds: norm.progressiveStepSeconds,
            maxHoldSeconds: norm.maxHoldSeconds,
            passMinutes: norm.passMinutes,
            cooldownMinutes: norm.cooldownMinutes,
            dailyEntryLimit: norm.dailyEntryLimit,
            capBehavior: norm.capBehavior,
            overtimeAlertEnabled: norm.overtimeAlertEnabled,
            overtimeAlertMinutes: norm.overtimeAlertMinutes,
            launchURLString: launchURLString
        ).normalized()
    }

    public func normalized() -> AppRule {
        let sanitized = AppNameSanitizer.sanitize(displayName)
        let base = min(120, max(1, baseHoldSeconds))
        let step = min(300, max(0, progressiveStepSeconds))
        let maxHold = max(base, min(600, maxHoldSeconds))
        let pass = PassStore.clampMinutes(passMinutes)
        let cooldown = GlobalRuleDefaults.clampCooldownMinutes(cooldownMinutes)
        let limit = dailyEntryLimit.map { min(100, max(1, $0)) }
        let overtime = PassStore.clampMinutes(overtimeAlertMinutes)
        let trimmedURL = launchURLString?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanURL = (trimmedURL?.isEmpty == false) ? trimmedURL : nil

        return AppRule(
            id: id,
            displayName: sanitized,
            passKey: AppNameSanitizer.passKey(for: sanitized),
            isEnabled: isEnabled,
            groupID: groupID,
            baseHoldSeconds: base,
            progressiveStepSeconds: step,
            maxHoldSeconds: maxHold,
            passMinutes: pass,
            cooldownMinutes: cooldown,
            dailyEntryLimit: limit,
            capBehavior: capBehavior.normalized(),
            overtimeAlertEnabled: overtimeAlertEnabled,
            overtimeAlertMinutes: overtime,
            launchURLString: cleanURL
        )
    }
}

public struct AppGroup: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var name: String
    public var isEnabled: Bool
    public var dailyEntryLimit: Int
    public var capBehavior: CapBehavior
    public var shareProgressiveFriction: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        isEnabled: Bool = true,
        dailyEntryLimit: Int = 5,
        capBehavior: CapBehavior = .hardBlock,
        shareProgressiveFriction: Bool = false
    ) {
        self.id = id
        self.name = name
        self.isEnabled = isEnabled
        self.dailyEntryLimit = dailyEntryLimit
        self.capBehavior = capBehavior
        self.shareProgressiveFriction = shareProgressiveFriction
    }

    public func normalized() -> AppGroup {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let safeName = trimmed.isEmpty ? "Grupo" : String(trimmed.prefix(40))
        return AppGroup(
            id: id,
            name: safeName,
            isEnabled: isEnabled,
            dailyEntryLimit: min(100, max(1, dailyEntryLimit)),
            capBehavior: capBehavior.normalized(),
            shareProgressiveFriction: shareProgressiveFriction
        )
    }
}

public enum ScheduleTarget: Codable, Equatable, Sendable {
    case allApps
    case selection(appIDs: Set<UUID>, groupIDs: Set<UUID>)
}

public enum ScheduleEnforcement: Codable, Equatable, Sendable {
    case hardBlock
    case strictHold(seconds: Int)

    public static let minStrictHoldSeconds = 5
    public static let maxStrictHoldSeconds = 600
    public static let defaultStrictHoldSeconds = 30

    public func normalized() -> ScheduleEnforcement {
        switch self {
        case .hardBlock:
            return .hardBlock
        case let .strictHold(seconds):
            return .strictHold(seconds: min(Self.maxStrictHoldSeconds, max(Self.minStrictHoldSeconds, seconds)))
        }
    }
}

public struct ProtectedSchedule: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var name: String
    public var isEnabled: Bool
    /// Calendar weekday integers: 1 = Sunday ... 7 = Saturday
    public var weekdays: Set<Int>
    /// 0...1439
    public var startMinuteOfDay: Int
    /// 0...1439
    public var endMinuteOfDay: Int
    public var targetScope: ScheduleTarget
    public var enforcement: ScheduleEnforcement

    public static let allWeekdays: Set<Int> = [1, 2, 3, 4, 5, 6, 7]

    public init(
        id: UUID = UUID(),
        name: String,
        isEnabled: Bool = true,
        weekdays: Set<Int> = ProtectedSchedule.allWeekdays,
        startMinuteOfDay: Int = 9 * 60,
        endMinuteOfDay: Int = 18 * 60,
        targetScope: ScheduleTarget = .allApps,
        enforcement: ScheduleEnforcement = .hardBlock
    ) {
        self.id = id
        self.name = name
        self.isEnabled = isEnabled
        self.weekdays = weekdays
        self.startMinuteOfDay = startMinuteOfDay
        self.endMinuteOfDay = endMinuteOfDay
        self.targetScope = targetScope
        self.enforcement = enforcement
    }

    public func normalized() -> ProtectedSchedule {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let safeName = trimmed.isEmpty ? "Horario" : String(trimmed.prefix(40))
        let validDays = Set(weekdays.filter { (1...7).contains($0) })
        return ProtectedSchedule(
            id: id,
            name: safeName,
            isEnabled: isEnabled,
            weekdays: validDays.isEmpty ? Self.allWeekdays : validDays,
            startMinuteOfDay: min(1439, max(0, startMinuteOfDay)),
            endMinuteOfDay: min(1439, max(0, endMinuteOfDay)),
            targetScope: targetScope,
            enforcement: enforcement.normalized()
        )
    }

    public var isOvernight: Bool {
        startMinuteOfDay > endMinuteOfDay
    }
}

public enum SettingsLockMode: String, Codable, CaseIterable, Identifiable, Equatable, Sendable {
    case scheduledWindow
    case cooldown
    case windowOrCooldown

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .scheduledWindow: return "Ventana"
        case .cooldown: return "Espera"
        case .windowOrCooldown: return "Ambos"
        }
    }
}

public struct SettingsLockConfig: Codable, Equatable, Sendable {
    public static let minCooldownMinutes = 5
    public static let maxCooldownMinutes = 4320 // 72 hours
    public static let defaultCooldownMinutes = 60
    public static let minUnlockWindowMinutes = 5
    public static let maxUnlockWindowMinutes = 120
    public static let defaultUnlockWindowMinutes = 15

    public var isEnabled: Bool
    public var mode: SettingsLockMode
    /// Calendar weekday integers: 1 = Sunday ... 7 = Saturday
    public var weekdays: Set<Int>
    /// 0...1439
    public var startMinuteOfDay: Int
    /// 0...1439
    public var endMinuteOfDay: Int
    /// 5...4320 (5 min to 72 hours)
    public var cooldownDelayMinutes: Int
    /// 5...120
    public var unlockWindowMinutes: Int
    public var pendingUnlockAt: Date?
    public var unlockedUntil: Date?

    public init(
        isEnabled: Bool = false,
        mode: SettingsLockMode = .scheduledWindow,
        weekdays: Set<Int> = [1],
        startMinuteOfDay: Int = 10 * 60,
        endMinuteOfDay: Int = 12 * 60,
        cooldownDelayMinutes: Int = SettingsLockConfig.defaultCooldownMinutes,
        unlockWindowMinutes: Int = SettingsLockConfig.defaultUnlockWindowMinutes,
        pendingUnlockAt: Date? = nil,
        unlockedUntil: Date? = nil
    ) {
        self.isEnabled = isEnabled
        self.mode = mode
        self.weekdays = weekdays
        self.startMinuteOfDay = startMinuteOfDay
        self.endMinuteOfDay = endMinuteOfDay
        self.cooldownDelayMinutes = cooldownDelayMinutes
        self.unlockWindowMinutes = unlockWindowMinutes
        self.pendingUnlockAt = pendingUnlockAt
        self.unlockedUntil = unlockedUntil
    }

    public var supportsScheduledWindow: Bool {
        mode == .scheduledWindow || mode == .windowOrCooldown
    }

    public var supportsCooldown: Bool {
        mode == .cooldown || mode == .windowOrCooldown
    }

    public var isOvernight: Bool {
        startMinuteOfDay > endMinuteOfDay
    }

    public func normalized() -> SettingsLockConfig {
        let validDays = Set(weekdays.filter { (1...7).contains($0) })
        return SettingsLockConfig(
            isEnabled: isEnabled,
            mode: mode,
            weekdays: validDays.isEmpty ? [1] : validDays,
            startMinuteOfDay: min(1439, max(0, startMinuteOfDay)),
            endMinuteOfDay: min(1439, max(0, endMinuteOfDay)),
            cooldownDelayMinutes: min(Self.maxCooldownMinutes, max(Self.minCooldownMinutes, cooldownDelayMinutes)),
            unlockWindowMinutes: min(Self.maxUnlockWindowMinutes, max(Self.minUnlockWindowMinutes, unlockWindowMinutes)),
            pendingUnlockAt: isEnabled && supportsCooldown ? pendingUnlockAt : nil,
            unlockedUntil: isEnabled && supportsCooldown ? unlockedUntil : nil
        )
    }
}

public enum AppAppearance: String, Codable, CaseIterable, Identifiable, Equatable, Sendable {
    case system
    case light
    case dark

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .system: return "Sistema"
        case .light: return "Claro"
        case .dark: return "Oscuro"
        }
    }
}

public struct ScreenFrictionConfig: Codable, Equatable, Sendable {
    public static let defaultHapticIntensityPercent = 75

    public static func clampHapticIntensityPercent(_ value: Int) -> Int {
        min(100, max(0, value))
    }

    public var schemaVersion: Int
    public var defaults: GlobalRuleDefaults
    public var apps: [AppRule]
    public var groups: [AppGroup]
    public var schedules: [ProtectedSchedule]
    public var settingsLock: SettingsLockConfig
    public var appearance: AppAppearance
    public var guidedBreathingEnabled: Bool
    public var breathingStyle: BreathingAnimationStyle
    public var hapticIntensityPercent: Int
    public var repeatOvertimeAlerts: Bool

    private enum CodingKeys: String, CodingKey {
        case schemaVersion
        case defaults
        case apps
        case groups
        case schedules
        case settingsLock
        case appearance
        case guidedBreathingEnabled
        case breathingStyle
        case hapticIntensityPercent
        case repeatOvertimeAlerts
    }

    public init(
        schemaVersion: Int = 1,
        defaults: GlobalRuleDefaults = GlobalRuleDefaults(),
        apps: [AppRule] = [],
        groups: [AppGroup] = [],
        schedules: [ProtectedSchedule] = [],
        settingsLock: SettingsLockConfig = SettingsLockConfig(),
        appearance: AppAppearance = .system,
        guidedBreathingEnabled: Bool = true,
        breathingStyle: BreathingAnimationStyle = .hoberman,
        hapticIntensityPercent: Int = ScreenFrictionConfig.defaultHapticIntensityPercent,
        repeatOvertimeAlerts: Bool = true
    ) {
        self.schemaVersion = schemaVersion
        self.defaults = defaults
        self.apps = apps
        self.groups = groups
        self.schedules = schedules
        self.settingsLock = settingsLock
        self.appearance = appearance
        self.guidedBreathingEnabled = guidedBreathingEnabled
        self.breathingStyle = breathingStyle
        self.hapticIntensityPercent = Self.clampHapticIntensityPercent(hapticIntensityPercent)
        self.repeatOvertimeAlerts = repeatOvertimeAlerts
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        self.defaults = try container.decodeIfPresent(GlobalRuleDefaults.self, forKey: .defaults) ?? GlobalRuleDefaults()
        self.apps = try container.decodeIfPresent([AppRule].self, forKey: .apps) ?? []
        self.groups = try container.decodeIfPresent([AppGroup].self, forKey: .groups) ?? []
        self.schedules = try container.decodeIfPresent([ProtectedSchedule].self, forKey: .schedules) ?? []
        self.settingsLock = try container.decodeIfPresent(SettingsLockConfig.self, forKey: .settingsLock) ?? SettingsLockConfig()
        let rawAppearance = try container.decodeIfPresent(String.self, forKey: .appearance)
        self.appearance = rawAppearance.flatMap(AppAppearance.init(rawValue:)) ?? .system
        self.guidedBreathingEnabled = try container.decodeIfPresent(Bool.self, forKey: .guidedBreathingEnabled) ?? true
        let rawStyle = try container.decodeIfPresent(String.self, forKey: .breathingStyle)
        self.breathingStyle = rawStyle.flatMap(BreathingAnimationStyle.init(rawValue:)) ?? .hoberman
        let rawIntensity = try container.decodeIfPresent(Int.self, forKey: .hapticIntensityPercent)
            ?? Self.defaultHapticIntensityPercent
        self.hapticIntensityPercent = Self.clampHapticIntensityPercent(rawIntensity)
        self.repeatOvertimeAlerts = try container.decodeIfPresent(Bool.self, forKey: .repeatOvertimeAlerts) ?? true
    }

    public static func initialSeed() -> ScreenFrictionConfig {
        let binance = AppRule(
            displayName: "Binance",
            isEnabled: true,
            groupID: nil,
            baseHoldSeconds: 10,
            progressiveStepSeconds: 5,
            maxHoldSeconds: 60,
            passMinutes: 5,
            cooldownMinutes: 0,
            dailyEntryLimit: 3,
            capBehavior: .hardBlock,
            overtimeAlertEnabled: true,
            overtimeAlertMinutes: 5,
            launchURLString: "https://app.binance.com/"
        ).normalized()

        return ScreenFrictionConfig(
            schemaVersion: 1,
            defaults: GlobalRuleDefaults().normalized(),
            apps: [binance],
            groups: [],
            schedules: [],
            settingsLock: SettingsLockConfig(),
            appearance: .system,
            guidedBreathingEnabled: true,
            breathingStyle: .hoberman,
            hapticIntensityPercent: Self.defaultHapticIntensityPercent,
            repeatOvertimeAlerts: true
        )
    }
}

public enum UsageEventKind: String, Codable, Equatable, Sendable {
    case resisted
    case entered
    case emergencyEntered
    case blockedByCap
    case blockedBySchedule
    case blockedByCooldown

    public var countsAsEntry: Bool {
        self == .entered || self == .emergencyEntered
    }

    public var countsAsResisted: Bool {
        self == .resisted
            || self == .blockedByCap
            || self == .blockedBySchedule
            || self == .blockedByCooldown
    }
}

public struct UsageEvent: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let dayKey: String
    public let passKey: String
    public let appName: String
    public let groupID: UUID?
    public let kind: UsageEventKind
    public let holdSecondsWaited: Int
    public let passMinutesGranted: Int?
    public var measuredDurationSeconds: Int?

    public init(
        id: UUID = UUID(),
        timestamp: Date,
        dayKey: String,
        passKey: String,
        appName: String,
        groupID: UUID? = nil,
        kind: UsageEventKind,
        holdSecondsWaited: Int,
        passMinutesGranted: Int? = nil,
        measuredDurationSeconds: Int? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.dayKey = dayKey
        self.passKey = passKey
        self.appName = appName
        self.groupID = groupID
        self.kind = kind
        self.holdSecondsWaited = max(0, holdSecondsWaited)
        self.passMinutesGranted = passMinutesGranted
        self.measuredDurationSeconds = measuredDurationSeconds
    }
}

public struct OpenAppSession: Codable, Equatable, Sendable {
    public let passKey: String
    public let eventID: UUID
    public var segmentStartedAt: Date?
    public var accumulatedSeconds: Int

    public init(
        passKey: String,
        eventID: UUID,
        segmentStartedAt: Date?,
        accumulatedSeconds: Int = 0
    ) {
        self.passKey = passKey
        self.eventID = eventID
        self.segmentStartedAt = segmentStartedAt
        self.accumulatedSeconds = max(0, accumulatedSeconds)
    }
}
