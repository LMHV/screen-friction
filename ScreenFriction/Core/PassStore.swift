import Foundation

public struct ActivePass: Identifiable, Equatable, Sendable {
    public let passKey: String
    public let displayName: String
    public let expiresAt: Date

    public var id: String { passKey }

    public init(passKey: String, displayName: String, expiresAt: Date) {
        self.passKey = passKey
        self.displayName = displayName
        self.expiresAt = expiresAt
    }
}

public struct ActiveCooldown: Identifiable, Equatable, Sendable {
    public let passKey: String
    public let displayName: String
    public let endsAt: Date

    public var id: String { passKey }

    public init(passKey: String, displayName: String, endsAt: Date) {
        self.passKey = passKey
        self.displayName = displayName
        self.endsAt = endsAt
    }
}

public final class PassStore: @unchecked Sendable {
    public static let shared = PassStore()
    public static let defaultPassMinutes = 5
    public static let minPassMinutes = 1
    public static let maxPassMinutes = 60

    private struct StoredPass: Codable {
        let displayName: String
        let expiresAt: TimeInterval
        var cooldownMinutes: Int

        private enum CodingKeys: String, CodingKey {
            case displayName
            case expiresAt
            case cooldownMinutes
        }

        init(displayName: String, expiresAt: TimeInterval, cooldownMinutes: Int = 0) {
            self.displayName = displayName
            self.expiresAt = expiresAt
            self.cooldownMinutes = cooldownMinutes
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self.displayName = try container.decode(String.self, forKey: .displayName)
            self.expiresAt = try container.decode(TimeInterval.self, forKey: .expiresAt)
            self.cooldownMinutes = try container.decodeIfPresent(Int.self, forKey: .cooldownMinutes) ?? 0
        }
    }

    private struct StoredCooldown: Codable {
        let displayName: String
        let endsAt: TimeInterval
    }

    private let defaults: UserDefaults
    private let storageKey: String
    private let cooldownStorageKey: String
    private let clock: @Sendable () -> Date
    private let lock = NSLock()

    public init(
        defaults: UserDefaults = .standard,
        storageKey: String = "screen_friction.passes.v1",
        clock: @escaping @Sendable () -> Date = Date.init
    ) {
        self.defaults = defaults
        self.storageKey = storageKey
        self.cooldownStorageKey = "\(storageKey).cooldowns"
        self.clock = clock
    }

    public static func clampMinutes(_ value: Int) -> Int {
        min(maxPassMinutes, max(minPassMinutes, value))
    }

    public func hasActivePass(for appName: String, at now: Date? = nil) -> Bool {
        let referenceTime = (now ?? clock()).timeIntervalSince1970
        let key = AppNameSanitizer.passKey(for: appName)

        return withLock {
            let map = loadMapLocked()
            guard let entry = map[key] else {
                return false
            }
            return entry.expiresAt > referenceTime
        }
    }

    public func grantPass(
        for appName: String,
        minutes: Int = PassStore.defaultPassMinutes,
        cooldownMinutes: Int = 0,
        at now: Date? = nil
    ) {
        let referenceDate = now ?? clock()
        let clampedMinutes = Self.clampMinutes(minutes)
        let clampedCooldown = GlobalRuleDefaults.clampCooldownMinutes(cooldownMinutes)
        let sanitizedName = AppNameSanitizer.sanitize(appName)
        let key = AppNameSanitizer.passKey(for: sanitizedName)
        let expiresAt = referenceDate.addingTimeInterval(TimeInterval(clampedMinutes * 60))

        withLock {
            var map = loadMapLocked()
            map[key] = StoredPass(
                displayName: sanitizedName,
                expiresAt: expiresAt.timeIntervalSince1970,
                cooldownMinutes: clampedCooldown
            )
            saveMapLocked(map)

            var cooldowns = loadCooldownMapLocked()
            if clampedCooldown > 0 {
                let endsAt = expiresAt.addingTimeInterval(TimeInterval(clampedCooldown * 60))
                cooldowns[key] = StoredCooldown(
                    displayName: sanitizedName,
                    endsAt: endsAt.timeIntervalSince1970
                )
            } else {
                cooldowns.removeValue(forKey: key)
            }
            saveCooldownMapLocked(cooldowns)
        }
    }

    /// Adjusts an active pass's post-pass cooldown to count from early app close (`EndAppSessionIntent`)
    /// while leaving the active pass alive for brief switches (e.g. 2FA).
    public func adjustCooldownOnEarlyClose(for appName: String, at now: Date? = nil) {
        let referenceTime = (now ?? clock()).timeIntervalSince1970
        let key = AppNameSanitizer.passKey(for: appName)

        withLock {
            let map = loadMapLocked()
            guard let entry = map[key],
                  entry.expiresAt > referenceTime,
                  entry.cooldownMinutes > 0
            else {
                return
            }

            let cooldownSeconds = TimeInterval(entry.cooldownMinutes * 60)
            let adjustedEnd = min(entry.expiresAt + cooldownSeconds, referenceTime + cooldownSeconds)
            var cooldowns = loadCooldownMapLocked()
            cooldowns[key] = StoredCooldown(
                displayName: entry.displayName,
                endsAt: adjustedEnd
            )
            saveCooldownMapLocked(cooldowns)
        }
    }

    /// Restores the full post-pass cooldown if the user silently reopens the app while its pass is still active.
    public func restoreCooldownOnSilentReopen(for appName: String, at now: Date? = nil) {
        let referenceTime = (now ?? clock()).timeIntervalSince1970
        let key = AppNameSanitizer.passKey(for: appName)

        withLock {
            let map = loadMapLocked()
            guard let entry = map[key],
                  entry.expiresAt > referenceTime,
                  entry.cooldownMinutes > 0
            else {
                return
            }

            let fullEnd = entry.expiresAt + TimeInterval(entry.cooldownMinutes * 60)
            var cooldowns = loadCooldownMapLocked()
            cooldowns[key] = StoredCooldown(
                displayName: entry.displayName,
                endsAt: fullEnd
            )
            saveCooldownMapLocked(cooldowns)
        }
    }

    /// Starts (or refreshes) a standalone cooldown window starting at `now` (e.g. when a live app
    /// session closes after its pass already expired).
    public func startCooldown(
        for appName: String,
        minutes: Int,
        at now: Date? = nil
    ) {
        let clampedCooldown = GlobalRuleDefaults.clampCooldownMinutes(minutes)
        guard clampedCooldown > 0 else { return }
        let referenceDate = now ?? clock()
        let sanitizedName = AppNameSanitizer.sanitize(appName)
        let key = AppNameSanitizer.passKey(for: sanitizedName)
        let endsAt = referenceDate.addingTimeInterval(TimeInterval(clampedCooldown * 60))

        withLock {
            var cooldowns = loadCooldownMapLocked()
            cooldowns[key] = StoredCooldown(
                displayName: sanitizedName,
                endsAt: endsAt.timeIntervalSince1970
            )
            saveCooldownMapLocked(cooldowns)
        }
    }

    public func revokePass(for appName: String, at now: Date? = nil) {
        revokePass(key: AppNameSanitizer.passKey(for: appName), at: now)
    }

    public func revokePass(key: String, at now: Date? = nil) {
        let normalizedKey = key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalizedKey.isEmpty else { return }
        let referenceTime = (now ?? clock()).timeIntervalSince1970

        withLock {
            var map = loadMapLocked()
            guard let removed = map.removeValue(forKey: normalizedKey) else {
                return
            }
            saveMapLocked(map)

            if removed.cooldownMinutes > 0, removed.expiresAt > referenceTime {
                let candidateEnd = referenceTime + TimeInterval(removed.cooldownMinutes * 60)
                var cooldowns = loadCooldownMapLocked()
                let effectiveEnd = cooldowns[normalizedKey].map { min($0.endsAt, candidateEnd) } ?? candidateEnd
                if effectiveEnd > referenceTime {
                    cooldowns[normalizedKey] = StoredCooldown(
                        displayName: removed.displayName,
                        endsAt: effectiveEnd
                    )
                } else {
                    cooldowns.removeValue(forKey: normalizedKey)
                }
                saveCooldownMapLocked(cooldowns)
            }
        }
    }

    @discardableResult
    public func revokeAllPasses(at now: Date? = nil) -> [String] {
        let referenceTime = (now ?? clock()).timeIntervalSince1970

        return withLock {
            let map = loadMapLocked()
            guard !map.isEmpty else { return [] }
            let keys = Array(map.keys)
            saveMapLocked([:])

            var cooldowns = loadCooldownMapLocked()
            var cooldownsChanged = false
            for (key, entry) in map where entry.cooldownMinutes > 0 && entry.expiresAt > referenceTime {
                let candidateEnd = referenceTime + TimeInterval(entry.cooldownMinutes * 60)
                let effectiveEnd = cooldowns[key].map { min($0.endsAt, candidateEnd) } ?? candidateEnd
                if effectiveEnd > referenceTime {
                    cooldowns[key] = StoredCooldown(
                        displayName: entry.displayName,
                        endsAt: effectiveEnd
                    )
                } else {
                    cooldowns.removeValue(forKey: key)
                }
                cooldownsChanged = true
            }
            if cooldownsChanged {
                saveCooldownMapLocked(cooldowns)
            }
            return keys
        }
    }

    public func activePasses(at now: Date? = nil) -> [ActivePass] {
        let referenceTime = (now ?? clock()).timeIntervalSince1970

        return withLock {
            var map = loadMapLocked()
            let expiredKeys = map.compactMap { key, value in
                value.expiresAt <= referenceTime ? key : nil
            }
            if !expiredKeys.isEmpty {
                for key in expiredKeys {
                    map.removeValue(forKey: key)
                }
                saveMapLocked(map)
            }

            return map
                .map { key, value in
                    ActivePass(
                        passKey: key,
                        displayName: value.displayName,
                        expiresAt: Date(timeIntervalSince1970: value.expiresAt)
                    )
                }
                .sorted { lhs, rhs in
                    if lhs.expiresAt != rhs.expiresAt {
                        return lhs.expiresAt < rhs.expiresAt
                    }
                    return lhs.passKey < rhs.passKey
                }
        }
    }

    public func activeCooldownEnd(for appName: String, at now: Date? = nil) -> Date? {
        let referenceTime = (now ?? clock()).timeIntervalSince1970
        let key = AppNameSanitizer.passKey(for: appName)

        return withLock {
            let passes = loadMapLocked()
            if let pass = passes[key], pass.expiresAt > referenceTime {
                return nil
            }
            var cooldowns = loadCooldownMapLocked()
            guard let entry = cooldowns[key] else {
                return nil
            }
            if entry.endsAt <= referenceTime {
                cooldowns.removeValue(forKey: key)
                saveCooldownMapLocked(cooldowns)
                return nil
            }
            return Date(timeIntervalSince1970: entry.endsAt)
        }
    }

    public func activeCooldowns(at now: Date? = nil) -> [ActiveCooldown] {
        let referenceTime = (now ?? clock()).timeIntervalSince1970

        return withLock {
            let passes = loadMapLocked()
            var cooldowns = loadCooldownMapLocked()
            let expiredKeys = cooldowns.compactMap { key, value in
                value.endsAt <= referenceTime ? key : nil
            }
            if !expiredKeys.isEmpty {
                for key in expiredKeys {
                    cooldowns.removeValue(forKey: key)
                }
                saveCooldownMapLocked(cooldowns)
            }

            return cooldowns
                .compactMap { key, value -> ActiveCooldown? in
                    if let pass = passes[key], pass.expiresAt > referenceTime {
                        return nil
                    }
                    return ActiveCooldown(
                        passKey: key,
                        displayName: value.displayName,
                        endsAt: Date(timeIntervalSince1970: value.endsAt)
                    )
                }
                .sorted { lhs, rhs in
                    if lhs.endsAt != rhs.endsAt {
                        return lhs.endsAt < rhs.endsAt
                    }
                    return lhs.passKey < rhs.passKey
                }
        }
    }

    public func clearCooldown(key: String) {
        let normalizedKey = key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalizedKey.isEmpty else { return }

        withLock {
            var cooldowns = loadCooldownMapLocked()
            if cooldowns.removeValue(forKey: normalizedKey) != nil {
                saveCooldownMapLocked(cooldowns)
            }

            var passes = loadMapLocked()
            if var pass = passes[normalizedKey], pass.cooldownMinutes > 0 {
                pass.cooldownMinutes = 0
                passes[normalizedKey] = pass
                saveMapLocked(passes)
            }
        }
    }

    @discardableResult
    public func clearAllCooldowns() -> [String] {
        withLock {
            let existingKeys = Array(loadCooldownMapLocked().keys)
            saveCooldownMapLocked([:])

            var passes = loadMapLocked()
            var passesChanged = false
            for (key, var pass) in passes where pass.cooldownMinutes > 0 {
                pass.cooldownMinutes = 0
                passes[key] = pass
                passesChanged = true
            }
            if passesChanged {
                saveMapLocked(passes)
            }
            return existingKeys
        }
    }

    private func withLock<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    private func loadMapLocked() -> [String: StoredPass] {
        guard let data = defaults.data(forKey: storageKey) else {
            return [:]
        }
        return (try? JSONDecoder().decode([String: StoredPass].self, from: data)) ?? [:]
    }

    private func saveMapLocked(_ map: [String: StoredPass]) {
        if map.isEmpty {
            defaults.removeObject(forKey: storageKey)
            return
        }
        if let data = try? JSONEncoder().encode(map) {
            defaults.set(data, forKey: storageKey)
        }
    }

    private func loadCooldownMapLocked() -> [String: StoredCooldown] {
        guard let data = defaults.data(forKey: cooldownStorageKey) else {
            return [:]
        }
        return (try? JSONDecoder().decode([String: StoredCooldown].self, from: data)) ?? [:]
    }

    private func saveCooldownMapLocked(_ map: [String: StoredCooldown]) {
        if map.isEmpty {
            defaults.removeObject(forKey: cooldownStorageKey)
            return
        }
        if let data = try? JSONEncoder().encode(map) {
            defaults.set(data, forKey: cooldownStorageKey)
        }
    }
}
