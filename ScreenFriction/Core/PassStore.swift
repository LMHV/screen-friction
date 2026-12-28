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

public final class PassStore: @unchecked Sendable {
    public static let shared = PassStore()
    public static let defaultPassMinutes = 5
    public static let minPassMinutes = 1
    public static let maxPassMinutes = 60

    private struct StoredPass: Codable {
        let displayName: String
        let expiresAt: TimeInterval
    }

    private let defaults: UserDefaults
    private let storageKey: String
    private let clock: @Sendable () -> Date
    private let lock = NSLock()

    public init(
        defaults: UserDefaults = .standard,
        storageKey: String = "screen_friction.passes.v1",
        clock: @escaping @Sendable () -> Date = Date.init
    ) {
        self.defaults = defaults
        self.storageKey = storageKey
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
        at now: Date? = nil
    ) {
        let referenceDate = now ?? clock()
        let clampedMinutes = Self.clampMinutes(minutes)
        let sanitizedName = AppNameSanitizer.sanitize(appName)
        let key = AppNameSanitizer.passKey(for: sanitizedName)
        let expiresAt = referenceDate.addingTimeInterval(TimeInterval(clampedMinutes * 60))

        withLock {
            var map = loadMapLocked()
            map[key] = StoredPass(
                displayName: sanitizedName,
                expiresAt: expiresAt.timeIntervalSince1970
            )
            saveMapLocked(map)
        }
    }

    public func revokePass(for appName: String) {
        revokePass(key: AppNameSanitizer.passKey(for: appName))
    }

    public func revokePass(key: String) {
        let normalizedKey = key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalizedKey.isEmpty else { return }

        withLock {
            var map = loadMapLocked()
            if map.removeValue(forKey: normalizedKey) != nil {
                saveMapLocked(map)
            }
        }
    }

    @discardableResult
    public func revokeAllPasses() -> [String] {
        withLock {
            let map = loadMapLocked()
            guard !map.isEmpty else { return [] }
            let keys = Array(map.keys)
            saveMapLocked([:])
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
}
