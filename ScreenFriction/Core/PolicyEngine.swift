import Foundation

public enum BlockedReason: Equatable, Sendable {
    case schedule(name: String, endsAtMinute: Int?)
    case appDailyCap(used: Int, limit: Int)
    case groupDailyCap(groupName: String, used: Int, limit: Int)
    case cooldown(until: Date)
}

public struct BlockedContext: Equatable, Sendable {
    public let appName: String
    public let passKey: String
    public let groupID: UUID?
    public let reason: BlockedReason

    public init(
        appName: String,
        passKey: String,
        groupID: UUID?,
        reason: BlockedReason
    ) {
        self.appName = appName
        self.passKey = passKey
        self.groupID = groupID
        self.reason = reason
    }
}

public struct PausePlan: Equatable, Sendable {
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
    public let isEmergency: Bool
    public let activeScheduleName: String?
    public let capContextLabel: String?

    public init(
        appName: String,
        passKey: String,
        groupID: UUID?,
        holdSeconds: Int,
        passMinutes: Int,
        cooldownMinutes: Int = 0,
        entriesUsedToday: Int,
        dailyEntryLimit: Int?,
        groupName: String?,
        groupEntriesUsedToday: Int?,
        groupDailyLimit: Int?,
        overtimeAlertMinutes: Int?,
        launchURLString: String?,
        isEmergency: Bool,
        activeScheduleName: String?,
        capContextLabel: String?
    ) {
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
        self.isEmergency = isEmergency
        self.activeScheduleName = activeScheduleName
        self.capContextLabel = capContextLabel
    }
}

public enum PolicyDecision: Equatable, Sendable {
    case allowSilently
    case pause(PausePlan)
    case blocked(BlockedContext)
}

public enum PolicyEngine: Sendable {
    public static func isScheduleActive(
        _ schedule: ProtectedSchedule,
        at now: Date,
        calendar: Calendar = .current
    ) -> Bool {
        guard schedule.isEnabled else { return false }

        let weekday = calendar.component(.weekday, from: now)
        let yesterdayWeekday = weekday == 1 ? 7 : weekday - 1
        let minuteOfDay = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)

        if schedule.startMinuteOfDay == schedule.endMinuteOfDay {
            return schedule.weekdays.contains(weekday)
        }

        if schedule.startMinuteOfDay < schedule.endMinuteOfDay {
            return schedule.weekdays.contains(weekday)
                && minuteOfDay >= schedule.startMinuteOfDay
                && minuteOfDay < schedule.endMinuteOfDay
        }

        // Overnight window (e.g. 23:00 -> 07:00)
        if minuteOfDay >= schedule.startMinuteOfDay {
            return schedule.weekdays.contains(weekday)
        }
        if minuteOfDay < schedule.endMinuteOfDay {
            return schedule.weekdays.contains(yesterdayWeekday)
        }
        return false
    }

    public static func activeSchedules(
        in config: ScreenFrictionConfig,
        at now: Date,
        calendar: Calendar = .current
    ) -> [ProtectedSchedule] {
        config.schedules.filter { isScheduleActive($0, at: now, calendar: calendar) }
    }

    public static func evaluate(
        appName: String,
        config: ScreenFrictionConfig,
        hasActivePass: Bool,
        cooldownUntil: Date? = nil,
        entriesTodayForApp: Int,
        entriesTodayForGroup: Int,
        now: Date,
        calendar: Calendar = .current
    ) -> PolicyDecision {
        let sanitized = AppNameSanitizer.sanitize(appName)
        let key = AppNameSanitizer.passKey(for: sanitized)

        let resolvedRule: AppRule
        if let existing = config.apps.first(where: { $0.passKey == key }) {
            if !existing.isEnabled {
                return .allowSilently
            }
            resolvedRule = existing.normalized()
        } else {
            let presetURL = AppLaunchCatalog.preset(for: sanitized)?.launchURLString
            resolvedRule = AppRule.fromDefaults(
                appName: sanitized,
                defaults: config.defaults,
                launchURLString: presetURL
            )
        }

        if hasActivePass {
            return .allowSilently
        }

        let effectiveLaunchURL = resolvedRule.launchURLString
            ?? AppLaunchCatalog.preset(for: resolvedRule.displayName)?.launchURLString

        let activeGroup = resolvedRule.groupID.flatMap { gid in
            config.groups.first(where: { $0.id == gid && $0.isEnabled })?.normalized()
        }

        // 1. Evaluate active protected schedules matching this app
        let matchingSchedules = config.schedules.filter { schedule in
            guard isScheduleActive(schedule, at: now, calendar: calendar) else { return false }
            return scheduleMatches(schedule, rule: resolvedRule)
        }

        if let hardSchedule = matchingSchedules.first(where: { $0.enforcement == .hardBlock }) {
            let endsAt = hardSchedule.startMinuteOfDay == hardSchedule.endMinuteOfDay
                ? nil
                : hardSchedule.endMinuteOfDay
            return .blocked(
                BlockedContext(
                    appName: resolvedRule.displayName,
                    passKey: resolvedRule.passKey,
                    groupID: activeGroup?.id,
                    reason: .schedule(name: hardSchedule.name, endsAtMinute: endsAt)
                )
            )
        }

        var strictScheduleHold: Int?
        var strictScheduleName: String?
        for schedule in matchingSchedules {
            if case let .strictHold(seconds) = schedule.enforcement {
                if strictScheduleHold == nil || seconds > strictScheduleHold! {
                    strictScheduleHold = seconds
                    strictScheduleName = schedule.name
                }
            }
        }

        // 2. Evaluate daily entry caps (app cap & shared group cap)
        let safeAppEntries = max(0, entriesTodayForApp)
        let safeGroupEntries = max(0, entriesTodayForGroup)

        let appCapExhausted: Bool = {
            guard let limit = resolvedRule.dailyEntryLimit else { return false }
            return safeAppEntries >= limit
        }()
        let groupCapExhausted: Bool = {
            guard let group = activeGroup else { return false }
            return safeGroupEntries >= group.dailyEntryLimit
        }()

        if appCapExhausted || groupCapExhausted {
            // Hard block takes precedence over cooldown and emergency hold if either exhausted cap specifies hard block
            if groupCapExhausted, let group = activeGroup, group.capBehavior == .hardBlock {
                return .blocked(
                    BlockedContext(
                        appName: resolvedRule.displayName,
                        passKey: resolvedRule.passKey,
                        groupID: group.id,
                        reason: .groupDailyCap(
                            groupName: group.name,
                            used: safeGroupEntries,
                            limit: group.dailyEntryLimit
                        )
                    )
                )
            }
            if appCapExhausted, let limit = resolvedRule.dailyEntryLimit, resolvedRule.capBehavior == .hardBlock {
                return .blocked(
                    BlockedContext(
                        appName: resolvedRule.displayName,
                        passKey: resolvedRule.passKey,
                        groupID: activeGroup?.id,
                        reason: .appDailyCap(used: safeAppEntries, limit: limit)
                    )
                )
            }
        }

        // 3. Enforce per-app cooldown hard block (Option A) before emergency or normal pauses
        if let cooldownUntil, cooldownUntil > now {
            return .blocked(
                BlockedContext(
                    appName: resolvedRule.displayName,
                    passKey: resolvedRule.passKey,
                    groupID: activeGroup?.id,
                    reason: .cooldown(until: cooldownUntil)
                )
            )
        }

        if appCapExhausted || groupCapExhausted {
            // Both exhausted caps (or the single exhausted cap) use emergencyHold
            var emergencySeconds = 0
            var capLabelParts: [String] = []
            if appCapExhausted, let limit = resolvedRule.dailyEntryLimit,
               case let .emergencyHold(seconds) = resolvedRule.capBehavior {
                emergencySeconds = max(emergencySeconds, seconds)
                capLabelParts.append("Cupo \(safeAppEntries)/\(limit)")
            }
            if groupCapExhausted, let group = activeGroup,
               case let .emergencyHold(seconds) = group.capBehavior {
                emergencySeconds = max(emergencySeconds, seconds)
                capLabelParts.append("\(group.name) \(safeGroupEntries)/\(group.dailyEntryLimit)")
            }

            let finalHold = max(emergencySeconds, strictScheduleHold ?? 0)
            return .pause(
                PausePlan(
                    appName: resolvedRule.displayName,
                    passKey: resolvedRule.passKey,
                    groupID: activeGroup?.id,
                    holdSeconds: max(1, finalHold),
                    passMinutes: resolvedRule.passMinutes,
                    cooldownMinutes: resolvedRule.cooldownMinutes,
                    entriesUsedToday: safeAppEntries,
                    dailyEntryLimit: resolvedRule.dailyEntryLimit,
                    groupName: activeGroup?.name,
                    groupEntriesUsedToday: activeGroup != nil ? safeGroupEntries : nil,
                    groupDailyLimit: activeGroup?.dailyEntryLimit,
                    overtimeAlertMinutes: resolvedRule.overtimeAlertEnabled ? resolvedRule.overtimeAlertMinutes : nil,
                    launchURLString: effectiveLaunchURL,
                    isEmergency: true,
                    activeScheduleName: strictScheduleName,
                    capContextLabel: capLabelParts.isEmpty ? nil : capLabelParts.joined(separator: " · ")
                )
            )
        }

        // 4. Normal pause with progressive friction
        let progressionCount = (activeGroup?.shareProgressiveFriction == true) ? safeGroupEntries : safeAppEntries
        let rawProgressive = resolvedRule.baseHoldSeconds + resolvedRule.progressiveStepSeconds * progressionCount
        let progressiveHold = min(resolvedRule.maxHoldSeconds, max(resolvedRule.baseHoldSeconds, rawProgressive))
        let finalHold = max(progressiveHold, strictScheduleHold ?? 0)

        return .pause(
            PausePlan(
                appName: resolvedRule.displayName,
                passKey: resolvedRule.passKey,
                groupID: activeGroup?.id,
                holdSeconds: finalHold,
                passMinutes: resolvedRule.passMinutes,
                cooldownMinutes: resolvedRule.cooldownMinutes,
                entriesUsedToday: safeAppEntries,
                dailyEntryLimit: resolvedRule.dailyEntryLimit,
                groupName: activeGroup?.name,
                groupEntriesUsedToday: activeGroup != nil ? safeGroupEntries : nil,
                groupDailyLimit: activeGroup?.dailyEntryLimit,
                overtimeAlertMinutes: resolvedRule.overtimeAlertEnabled ? resolvedRule.overtimeAlertMinutes : nil,
                launchURLString: effectiveLaunchURL,
                isEmergency: false,
                activeScheduleName: strictScheduleName,
                capContextLabel: nil
            )
        )
    }

    private static func scheduleMatches(_ schedule: ProtectedSchedule, rule: AppRule) -> Bool {
        switch schedule.targetScope {
        case .allApps:
            return true
        case let .selection(appIDs, groupIDs):
            if appIDs.contains(rule.id) {
                return true
            }
            if let gid = rule.groupID, groupIDs.contains(gid) {
                return true
            }
            return false
        }
    }
}
