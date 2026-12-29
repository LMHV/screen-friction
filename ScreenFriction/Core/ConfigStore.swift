import Foundation

public final class ConfigStore: @unchecked Sendable {
    public static let shared = ConfigStore()

    private let fileURL: URL
    private let lock = NSLock()

    public static func defaultDirectoryURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("ScreenFriction", isDirectory: true)
    }

    public init(directoryURL: URL = ConfigStore.defaultDirectoryURL()) {
        self.fileURL = directoryURL.appendingPathComponent("config.json", isDirectory: false)
    }

    public func load() -> ScreenFrictionConfig {
        withLock {
            loadLocked()
        }
    }

    public func save(_ config: ScreenFrictionConfig) {
        withLock {
            saveLocked(config)
        }
    }

    public func rule(for appName: String) -> AppRule? {
        let key = AppNameSanitizer.passKey(for: appName)
        return withLock {
            loadLocked().apps.first(where: { $0.passKey == key })
        }
    }

    @discardableResult
    public func ensureAppRegistered(appName: String) -> AppRule {
        let sanitized = AppNameSanitizer.sanitize(appName)
        let key = AppNameSanitizer.passKey(for: sanitized)

        return withLock {
            var config = loadLocked()
            if let existing = config.apps.first(where: { $0.passKey == key }) {
                return existing
            }

            let presetURL = AppLaunchCatalog.preset(for: sanitized)?.launchURLString
            let synthesized = AppRule.fromDefaults(
                appName: sanitized,
                defaults: config.defaults,
                launchURLString: presetURL
            )

            if config.defaults.autoRegisterUnknownApps {
                config.apps.append(synthesized)
                saveLocked(config)
            }
            return synthesized
        }
    }

    public func upsertApp(_ rule: AppRule) {
        let normalized = rule.normalized()
        withLock {
            var config = loadLocked()
            let matchingIndices = config.apps.indices.filter {
                config.apps[$0].id == normalized.id || config.apps[$0].passKey == normalized.passKey
            }

            if let firstIdx = matchingIndices.first {
                let existingMatch = config.apps.first(where: { $0.id == normalized.id }) ?? config.apps[firstIdx]
                let survivingID = existingMatch.id
                let replacedIDs = Set(matchingIndices.map { config.apps[$0].id }).subtracting([survivingID])

                let saved = AppRule(
                    id: survivingID,
                    displayName: normalized.displayName,
                    passKey: normalized.passKey,
                    isEnabled: normalized.isEnabled,
                    groupID: normalized.groupID,
                    baseHoldSeconds: normalized.baseHoldSeconds,
                    progressiveStepSeconds: normalized.progressiveStepSeconds,
                    maxHoldSeconds: normalized.maxHoldSeconds,
                    passMinutes: normalized.passMinutes,
                    cooldownMinutes: normalized.cooldownMinutes,
                    dailyEntryLimit: normalized.dailyEntryLimit,
                    capBehavior: normalized.capBehavior,
                    overtimeAlertEnabled: normalized.overtimeAlertEnabled,
                    overtimeAlertMinutes: normalized.overtimeAlertMinutes,
                    launchURLString: normalized.launchURLString
                ).normalized()

                config.apps[firstIdx] = saved
                for idx in matchingIndices.dropFirst().reversed() {
                    config.apps.remove(at: idx)
                }

                if !replacedIDs.isEmpty {
                    config.schedules = config.schedules.map { schedule in
                        var updated = schedule
                        if case .selection(var appIDs, let groupIDs) = updated.targetScope {
                            if !appIDs.isDisjoint(with: replacedIDs) {
                                appIDs.subtract(replacedIDs)
                                appIDs.insert(survivingID)
                                updated.targetScope = .selection(appIDs: appIDs, groupIDs: groupIDs)
                            }
                        }
                        return updated
                    }
                }
            } else {
                config.apps.append(normalized)
            }
            saveLocked(config)
        }
    }

    public func deleteApp(id: UUID) {
        withLock {
            var config = loadLocked()
            config.apps.removeAll(where: { $0.id == id })
            config.schedules = config.schedules.map { schedule in
                var updated = schedule
                if case .selection(var appIDs, let groupIDs) = updated.targetScope {
                    appIDs.remove(id)
                    updated.targetScope = .selection(appIDs: appIDs, groupIDs: groupIDs)
                }
                return updated
            }
            saveLocked(config)
        }
    }

    public func upsertGroup(_ group: AppGroup, memberAppIDs: Set<UUID>) {
        let normalized = group.normalized()
        withLock {
            var config = loadLocked()
            if let idx = config.groups.firstIndex(where: { $0.id == normalized.id }) {
                config.groups[idx] = normalized
            } else {
                config.groups.append(normalized)
            }

            for index in config.apps.indices {
                let appID = config.apps[index].id
                if memberAppIDs.contains(appID) {
                    config.apps[index].groupID = normalized.id
                } else if config.apps[index].groupID == normalized.id {
                    config.apps[index].groupID = nil
                }
            }
            saveLocked(config)
        }
    }

    public func deleteGroup(id: UUID) {
        withLock {
            var config = loadLocked()
            config.groups.removeAll(where: { $0.id == id })
            for index in config.apps.indices where config.apps[index].groupID == id {
                config.apps[index].groupID = nil
            }
            config.schedules = config.schedules.map { schedule in
                var updated = schedule
                if case .selection(let appIDs, var groupIDs) = updated.targetScope {
                    groupIDs.remove(id)
                    updated.targetScope = .selection(appIDs: appIDs, groupIDs: groupIDs)
                }
                return updated
            }
            saveLocked(config)
        }
    }

    public func upsertSchedule(_ schedule: ProtectedSchedule) {
        let normalized = schedule.normalized()
        withLock {
            var config = loadLocked()
            if let idx = config.schedules.firstIndex(where: { $0.id == normalized.id }) {
                config.schedules[idx] = normalized
            } else {
                config.schedules.append(normalized)
            }
            saveLocked(config)
        }
    }

    public func deleteSchedule(id: UUID) {
        withLock {
            var config = loadLocked()
            config.schedules.removeAll(where: { $0.id == id })
            saveLocked(config)
        }
    }

    public func updateDefaults(_ defaults: GlobalRuleDefaults) {
        withLock {
            var config = loadLocked()
            config.defaults = defaults.normalized()
            saveLocked(config)
        }
    }

    public func updateSettingsLock(_ settingsLock: SettingsLockConfig) {
        withLock {
            var config = loadLocked()
            config.settingsLock = settingsLock.normalized()
            saveLocked(config)
        }
    }

    public func updateAppearance(_ appearance: AppAppearance) {
        withLock {
            var config = loadLocked()
            config.appearance = appearance
            saveLocked(config)
        }
    }

    public func updateGuidedBreathingEnabled(_ enabled: Bool) {
        withLock {
            var config = loadLocked()
            config.guidedBreathingEnabled = enabled
            saveLocked(config)
        }
    }

    public func updateBreathingStyle(_ style: BreathingAnimationStyle) {
        withLock {
            var config = loadLocked()
            config.breathingStyle = style
            saveLocked(config)
        }
    }

    public func updateHapticIntensityPercent(_ percent: Int) {
        let clamped = ScreenFrictionConfig.clampHapticIntensityPercent(percent)
        withLock {
            var config = loadLocked()
            config.hapticIntensityPercent = clamped
            saveLocked(config)
        }
    }

    public func updateRepeatOvertimeAlerts(_ enabled: Bool) {
        withLock {
            var config = loadLocked()
            config.repeatOvertimeAlerts = enabled
            saveLocked(config)
        }
    }

    private func withLock<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    private func loadLocked() -> ScreenFrictionConfig {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode(ScreenFrictionConfig.self, from: data)
        else {
            let seeded = ScreenFrictionConfig.initialSeed()
            saveLocked(seeded)
            return seeded
        }
        return decoded
    }

    private func saveLocked(_ config: ScreenFrictionConfig) {
        let dir = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        if let data = try? encoder.encode(config) {
            try? data.write(to: fileURL, options: [.atomic])
        }
    }
}
