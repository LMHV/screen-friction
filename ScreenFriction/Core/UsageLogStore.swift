import Foundation

public final class UsageLogStore: @unchecked Sendable {
    public static let shared = UsageLogStore()
    public static let maxRetentionDays = 365
    public static let maxSessionSegmentSeconds = 14_400

    private struct PersistedLog: Codable {
        var events: [UsageEvent]
        var activeSessions: [String: OpenAppSession]
        var lastAutoCloseAt: Date?

        init(
            events: [UsageEvent],
            activeSessions: [String: OpenAppSession],
            lastAutoCloseAt: Date? = nil
        ) {
            self.events = events
            self.activeSessions = activeSessions
            self.lastAutoCloseAt = lastAutoCloseAt
        }

        private enum CodingKeys: String, CodingKey {
            case events
            case activeSessions
            case lastAutoCloseAt
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self.events = try container.decodeIfPresent([UsageEvent].self, forKey: .events) ?? []
            self.activeSessions = try container.decodeIfPresent([String: OpenAppSession].self, forKey: .activeSessions) ?? [:]
            self.lastAutoCloseAt = try container.decodeIfPresent(Date.self, forKey: .lastAutoCloseAt)
        }
    }

    private let fileURL: URL
    private let clock: @Sendable () -> Date
    private let calendar: Calendar
    private let lock = NSLock()

    public init(
        directoryURL: URL = ConfigStore.defaultDirectoryURL(),
        clock: @escaping @Sendable () -> Date = Date.init,
        calendar: Calendar = .current
    ) {
        self.fileURL = directoryURL.appendingPathComponent("events.json", isDirectory: false)
        self.clock = clock
        self.calendar = calendar
    }

    public static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let year = comps.year ?? 1970
        let month = comps.month ?? 1
        let day = comps.day ?? 1
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    public func allEvents() -> [UsageEvent] {
        withLock {
            loadLocked().events
        }
    }

    @discardableResult
    public func record(_ event: UsageEvent) -> UsageEvent {
        withLock {
            var state = loadLocked()
            state.events.append(event)
            pruneLocked(&state, referenceDate: clock())
            saveLocked(state)
            return event
        }
    }

    public func entriesToday(for passKey: String, on date: Date? = nil) -> Int {
        let key = passKey.lowercased()
        let todayKey = Self.dayKey(for: date ?? clock(), calendar: calendar)
        return withLock {
            loadLocked().events.reduce(into: 0) { count, event in
                if event.dayKey == todayKey, event.passKey == key, event.kind.countsAsEntry {
                    count += 1
                }
            }
        }
    }

    public func entriesToday(forGroupMemberPassKeys passKeys: Set<String>, on date: Date? = nil) -> Int {
        guard !passKeys.isEmpty else { return 0 }
        let normalized = Set(passKeys.map { $0.lowercased() })
        let todayKey = Self.dayKey(for: date ?? clock(), calendar: calendar)
        return withLock {
            loadLocked().events.reduce(into: 0) { count, event in
                if event.dayKey == todayKey, normalized.contains(event.passKey), event.kind.countsAsEntry {
                    count += 1
                }
            }
        }
    }

    public func todayEntriesByPassKey(on date: Date? = nil) -> [String: Int] {
        let todayKey = Self.dayKey(for: date ?? clock(), calendar: calendar)
        return withLock {
            var counts: [String: Int] = [:]
            for event in loadLocked().events where event.dayKey == todayKey && event.kind.countsAsEntry {
                counts[event.passKey, default: 0] += 1
            }
            return counts
        }
    }

    public func startActiveSession(passKey: String, eventID: UUID, at now: Date? = nil) {
        let key = passKey.lowercased()
        let referenceDate = now ?? clock()
        withLock {
            var state = loadLocked()
            state.activeSessions[key] = OpenAppSession(
                passKey: key,
                eventID: eventID,
                segmentStartedAt: referenceDate,
                accumulatedSeconds: 0
            )
            saveLocked(state)
        }
    }

    public func activeSession(for passKey: String) -> OpenAppSession? {
        let key = passKey.lowercased()
        return withLock {
            loadLocked().activeSessions[key]
        }
    }

    public func openActiveSessions() -> [OpenAppSession] {
        withLock {
            loadLocked().activeSessions.values.filter { $0.segmentStartedAt != nil }
        }
    }

    public func appName(forEventID eventID: UUID) -> String? {
        withLock {
            loadLocked().events.first(where: { $0.id == eventID })?.appName
        }
    }

    public func recordAutoClose(at now: Date? = nil) {
        let referenceDate = now ?? clock()
        withLock {
            var state = loadLocked()
            state.lastAutoCloseAt = referenceDate
            saveLocked(state)
        }
    }

    public func lastAutoCloseAt() -> Date? {
        withLock {
            loadLocked().lastAutoCloseAt
        }
    }

    public func resumeActiveSessionSegment(passKey: String, at now: Date? = nil) -> OpenAppSession? {
        let key = passKey.lowercased()
        let referenceDate = now ?? clock()
        return withLock {
            var state = loadLocked()
            guard var session = state.activeSessions[key], session.segmentStartedAt == nil else {
                return nil
            }
            session.segmentStartedAt = referenceDate
            state.activeSessions[key] = session
            saveLocked(state)
            return session
        }
    }

    public func endActiveSessionSegment(passKey: String, at now: Date? = nil) -> OpenAppSession? {
        let key = passKey.lowercased()
        let referenceDate = now ?? clock()
        return withLock {
            var state = loadLocked()
            guard var session = state.activeSessions[key] else {
                return nil
            }
            if let startedAt = session.segmentStartedAt {
                let rawElapsed = referenceDate.timeIntervalSince(startedAt)
                let clampedElapsed = min(Self.maxSessionSegmentSeconds, max(0, Int(rawElapsed)))
                session.accumulatedSeconds = min(
                    Self.maxSessionSegmentSeconds,
                    session.accumulatedSeconds + clampedElapsed
                )
                session.segmentStartedAt = nil
                state.activeSessions[key] = session

                if let idx = state.events.firstIndex(where: { $0.id == session.eventID }) {
                    state.events[idx].measuredDurationSeconds = session.accumulatedSeconds
                }
                saveLocked(state)
            }
            return session
        }
    }

    public func clearActiveSession(passKey: String) {
        let key = passKey.lowercased()
        withLock {
            var state = loadLocked()
            if state.activeSessions.removeValue(forKey: key) != nil {
                saveLocked(state)
            }
        }
    }

    @discardableResult
    public func clearAllActiveSessions() -> [String] {
        withLock {
            var state = loadLocked()
            guard !state.activeSessions.isEmpty else { return [] }
            let keys = Array(state.activeSessions.keys)
            state.activeSessions.removeAll()
            saveLocked(state)
            return keys
        }
    }

    @discardableResult
    public func resetAll() -> [String] {
        withLock {
            let state = loadLocked()
            let activeKeys = Array(state.activeSessions.keys)
            // Preserve `lastAutoCloseAt` telemetry so resetting metrics does not clear Shortcuts setup status.
            saveLocked(PersistedLog(events: [], activeSessions: [:], lastAutoCloseAt: state.lastAutoCloseAt))
            return activeKeys
        }
    }

    private func withLock<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    private func pruneLocked(_ state: inout PersistedLog, referenceDate: Date) {
        guard let cutoff = calendar.date(byAdding: .day, value: -Self.maxRetentionDays, to: referenceDate) else {
            return
        }
        state.events.removeAll(where: { $0.timestamp < cutoff })
    }

    private func loadLocked() -> PersistedLog {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode(PersistedLog.self, from: data)
        else {
            return PersistedLog(events: [], activeSessions: [:])
        }
        return decoded
    }

    private func saveLocked(_ state: PersistedLog) {
        let dir = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        if let data = try? encoder.encode(state) {
            try? data.write(to: fileURL, options: [.atomic])
        }
    }
}
