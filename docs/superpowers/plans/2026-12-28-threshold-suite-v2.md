# ScreenFriction v2 Threshold Suite Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Expand the native Swift 6 + SwiftUI iOS 26 app (`ScreenFriction.ipa`) into a fully configurable multi-app Threshold-inspired suite with per-app rules, shared groups, progressive friction, cap-exhausted blocking/emergency hold, protected schedules, local overtime alerts (`UNUserNotificationCenter` + optional `EndAppSessionIntent`), and weekly/monthly `Swift Charts` metrics.

**Architecture:** Atomic JSON persistence in `Application Support/ScreenFriction/` (`ConfigStore`, `UsageLogStore`) paired with `PassStore` (`UserDefaults.standard`), pure `Sendable` evaluation and analytics engines (`PolicyEngine`, `MetricsCalculator`), protocol-backed local notifications and exits (`OvertimeNotificationManager`, `AppExitCoordinator`), an `@Observable @MainActor` `FrictionRouter` coordinating fullscreen pauses/blocks and a 3-tab Threshold UI (`Hoy`, `Reglas`, `Métricas`), and simplified `AppIntents` (`Check Friction`, `Has Active Pass`, `Open Friction Screen`, `End App Session`) driven by iOS 27's `Get Current App`.

**Tech Stack:** Swift 6.0, SwiftUI, Charts (`Swift Charts`), AppIntents (iOS 26 SDK), UserNotifications, UIKit, Observation, XCTest, XcodeGen (`project.yml`), GitHub Actions (`macos-latest`).

**Spec:** [docs/superpowers/specs/2026-12-28-threshold-suite-v2-design.md](../specs/2026-12-28-threshold-suite-v2-design.md)

## Global Constraints

- **Platform & build:** Deployment target `iOS 26.0`, Swift `6.0` (strict concurrency clean, zero compiler warnings), portrait-only iPhone (`UIDeviceFamily: [1]`), bundle ID `com.lmhv.screenfriction`, version `2.0.0` (build `2`), single app target + unit test target, zero third-party packages, zero paid entitlements (no App Groups, iCloud, Push, or FamilyControls).
- **Build & test environment:** Local machine is Linux without `swift`/`xcodebuild`; each task writes tests before production Swift code and runs local structural checks, while full `xcodegen generate`, `xcodebuild test` (iOS Simulator), and unsigned Release `.ipa` verification run on GitHub Actions `macos-latest`.
- **Threshold visual tokens (exact):** Preserve `#11120E` canvas, `#1C1E19` card, `#22251F` elevated, `rgba(234,232,223,0.08)` hairline, `rgba(234,232,223,0.14)` perforation, `#EAE8DF` primary ink, `#8D8E84` secondary, `#6D6F65` muted, `#9CAF88` sage CTA (`#141612` ink), `#C87D66` terracotta (`HOLD`/`BLOQUEADO`), `#C9A762` ochre (`PASS`), native New York serif (`Font.system(..., design: .serif)`), and `.preferredColorScheme(.dark)`.
- **Copy & localization:** In-app UI copy in Spanish; Shortcuts `AppIntent` titles and parameter labels in English (`Check Friction`, `Has Active Pass`, `Open Friction Screen`, `End App Session`, `App Name`).
- **Permissions & URL policy:** Never prompt for Notification permission inside a Shortcuts pause intercept (only via interactive control in **Reglas**). `http`/`https` launch URLs open strictly with `[.universalLinksOnly: true]` (never Safari); custom schemes open with `[:]`; any failure falls back to `ScreenFrictionReturn`. Live cancel/block dismiss uses `NSSelectorFromString("suspend")`.

## Review Focus

1. **Unicode & localized app names from `Get Current App`** (`"Música"`, `"Mercado Libre"`, `"  MÚSICA!! "`, `"---"`): `sanitize(_:)` preserves Unicode alphanumerics/spaces without garbling, `passKey(for:)` folds diacritics/case (`"musica"`, `"mercado-libre"`), and presets match real iOS display names without spawning duplicate rules. *(Pinned in Task 1: `AppNameSanitizerTests`, `ConfigStoreTests`.)*
2. **Overnight schedule weekday math & dual app+group cap precedence** (`23:00 → 07:00` on Mon–Fri evaluated Saturday `02:00` vs Monday `02:00`; `start == end` 24h schedule; app `.emergencyHold(45)` inside a group `.hardBlock` when both are exhausted; active pass during hard-block schedule): overnight early-morning checks yesterday's weekday, `.hardBlock` beats `.emergencyHold`, and active pass returns `.allowSilently` to prevent infinite loops. *(Pinned in Task 2: `PolicyEngineTests`.)*
3. **Corrupt JSON recovery, cascade deletion, 365-day pruning & clock-skew clamping**: corrupt `config.json` recovers cleanly to seeded defaults; deleting an `AppGroup` clears member `AppRule.groupID` and schedule `groupIDs`; `UsageLogStore` prunes events >365 days old and clamps `measuredDurationSeconds` to `0...14_400`. *(Pinned in Task 1: `ConfigStoreTests`, `UsageLogStoreTests`.)*
4. **1-to-1 outcome logging on swipe-home, failed `continueInForeground`, and multi-hop `EndAppSessionIntent`**: swiping home during a live pause/block logs `.resisted`/`.blockedBy*` once; `clearSession(id:)` and previews log zero events; `EndAppSessionIntent` keeps the pass alive, cancels the pending overtime alert, accumulates elapsed duration, and silent re-open re-arms overtime alert only for remaining seconds `< overtimeAlertMinutes * 60`. *(Pinned in Task 3 & Task 4: `OvertimeNotificationManagerTests`, `FrictionRouterTests`, `FrictionIntentsTests`.)*
5. **Metrics range boundaries & zero-activity days**: 7d/30d windows populate zero-activity days in `dailySeries`, exclude zero-activity days from `activeDaysCount`, treat `.blockedByCap`/`.blockedBySchedule` without `.emergencyEntered` as `daysWithinLimits`, and return `resistanceRate == nil` when total attempts == `0`. *(Pinned in Task 2: `MetricsCalculatorTests`.)*

---

### Task 1: Unicode `AppNameSanitizer`, Domain Models, `AppLaunchCatalog`, `ConfigStore` & `UsageLogStore` + Tests

**Files:**
- Modify: `ScreenFriction/Core/AppNameSanitizer.swift`
- Create: `ScreenFriction/Core/DomainModels.swift`
- Create: `ScreenFriction/Core/AppLaunchCatalog.swift`
- Create: `ScreenFriction/Core/ConfigStore.swift`
- Create: `ScreenFriction/Core/UsageLogStore.swift`
- Modify: `ScreenFrictionTests/AppNameSanitizerTests.swift`
- Create: `ScreenFrictionTests/ConfigStoreTests.swift`
- Create: `ScreenFrictionTests/UsageLogStoreTests.swift`

**Interfaces:**
- Produces:
  - `AppNameSanitizer.sanitize(_ raw: String?) -> String` (Unicode letters/digits/space/`_`/`-`, collapsed whitespace, max 40 chars, fallback `"Binance"` if empty or punctuation/hyphens-only) and `AppNameSanitizer.passKey(for appName: String) -> String` (POSIX diacritic+case folded, hyphen-joined, fallback `"binance"`).
  - `DomainModels.swift` (all `Codable, Equatable, Sendable`):
    - `enum CapBehavior` (`.hardBlock`, `.emergencyHold(seconds: Int)`) with `static func clampedEmergencySeconds(_ value: Int) -> Int` (`10...180`)
    - `struct GlobalRuleDefaults` (`baseHoldSeconds: Int = 10`, `progressiveStepSeconds: Int = 5`, `maxHoldSeconds: Int = 60`, `passMinutes: Int = 5`, `dailyEntryLimit: Int? = nil`, `capBehavior: CapBehavior = .hardBlock`, `overtimeAlertEnabled: Bool = true`, `overtimeAlertMinutes: Int = 5`, `autoRegisterUnknownApps: Bool = true`, `func normalized() -> GlobalRuleDefaults`)
    - `struct AppRule: Identifiable` (`id: UUID`, `displayName: String`, `passKey: String`, `isEnabled: Bool`, `groupID: UUID?`, `baseHoldSeconds: Int`, `progressiveStepSeconds: Int`, `maxHoldSeconds: Int`, `passMinutes: Int`, `dailyEntryLimit: Int?`, `capBehavior: CapBehavior`, `overtimeAlertEnabled: Bool`, `overtimeAlertMinutes: Int`, `launchURLString: String?`, `func normalized() -> AppRule`)
    - `struct AppGroup: Identifiable` (`id: UUID`, `name: String`, `isEnabled: Bool`, `dailyEntryLimit: Int`, `capBehavior: CapBehavior`, `shareProgressiveFriction: Bool`, `func normalized() -> AppGroup`)
    - `enum ScheduleTarget` (`.allApps`, `.selection(appIDs: Set<UUID>, groupIDs: Set<UUID>)`)
    - `enum ScheduleEnforcement` (`.hardBlock`, `.strictHold(seconds: Int)`)
    - `struct ProtectedSchedule: Identifiable` (`id: UUID`, `name: String`, `isEnabled: Bool`, `weekdays: Set<Int>`, `startMinuteOfDay: Int`, `endMinuteOfDay: Int`, `targetScope: ScheduleTarget`, `enforcement: ScheduleEnforcement`, `func normalized() -> ProtectedSchedule`)
    - `struct ScreenFrictionConfig` (`schemaVersion: Int`, `defaults: GlobalRuleDefaults`, `apps: [AppRule]`, `groups: [AppGroup]`, `schedules: [ProtectedSchedule]`, `static func initialSeed() -> ScreenFrictionConfig`)
    - `enum UsageEventKind: String` (`.resisted`, `.entered`, `.emergencyEntered`, `.blockedByCap`, `.blockedBySchedule`)
    - `struct UsageEvent: Identifiable` (`id: UUID`, `timestamp: Date`, `dayKey: String`, `passKey: String`, `appName: String`, `groupID: UUID?`, `kind: UsageEventKind`, `holdSecondsWaited: Int`, `passMinutesGranted: Int?`, `measuredDurationSeconds: Int?`)
    - `struct OpenAppSession` (`passKey: String`, `eventID: UUID`, `segmentStartedAt: Date?`, `accumulatedSeconds: Int`)
  - `enum AppLaunchCatalog: Sendable`
    - `struct AppPreset: Identifiable, Equatable, Sendable` (`id: String`, `displayName: String`, `launchURLString: String?`)
    - `static let presets: [AppPreset]` (real iOS names: `Binance`, `Instagram`, `X`, `YouTube`, `TikTok`, `Reddit`, `Threads`, `WhatsApp`, `Mercado Libre`)
    - `static func preset(for appName: String) -> AppPreset?`
  - `final class ConfigStore: @unchecked Sendable` (synchronized with `NSLock`, atomic JSON at `<dir>/config.json`)
    - `static let shared: ConfigStore`
    - `init(directoryURL: URL = ConfigStore.defaultDirectoryURL())`
    - `func load() -> ScreenFrictionConfig`
    - `func save(_ config: ScreenFrictionConfig)`
    - `func rule(for appName: String) -> AppRule?`
    - `@discardableResult func ensureAppRegistered(appName: String) -> AppRule` (if missing and `defaults.autoRegisterUnknownApps`, persists new `AppRule` from `defaults` + `AppLaunchCatalog` preset URL; else returns synthesized rule without saving)
    - `func upsertApp(_ rule: AppRule)` / `func deleteApp(id: UUID)` (also strips `id` from schedule selections)
    - `func upsertGroup(_ group: AppGroup, memberAppIDs: Set<UUID>)` / `func deleteGroup(id: UUID)` (clears `groupID` on member apps and strips `id` from schedule selections)
    - `func upsertSchedule(_ schedule: ProtectedSchedule)` / `func deleteSchedule(id: UUID)`
    - `func updateDefaults(_ defaults: GlobalRuleDefaults)`
  - `final class UsageLogStore: @unchecked Sendable` (synchronized with `NSLock`, atomic JSON at `<dir>/events.json`, 365-day retention)
    - `static let shared: UsageLogStore`
    - `static let maxRetentionDays = 365`, `static let maxSessionSegmentSeconds = 14_400`
    - `static func dayKey(for date: Date, calendar: Calendar = .current) -> String`
    - `init(directoryURL: URL = ConfigStore.defaultDirectoryURL(), clock: @escaping @Sendable () -> Date = Date.init, calendar: Calendar = .current)`
    - `func allEvents() -> [UsageEvent]`
    - `@discardableResult func record(_ event: UsageEvent) -> UsageEvent` (prunes >365d old events atomically)
    - `func entriesToday(for passKey: String, on date: Date? = nil) -> Int` (counts `.entered` + `.emergencyEntered` on local `dayKey`)
    - `func entriesToday(forGroupMemberPassKeys passKeys: Set<String>, on date: Date? = nil) -> Int`
    - `func startActiveSession(passKey: String, eventID: UUID, at now: Date? = nil)`
    - `func resumeActiveSessionSegment(passKey: String, at now: Date? = nil) -> OpenAppSession?` (sets `segmentStartedAt = now` if an open session exists and `segmentStartedAt == nil`)
    - `func endActiveSessionSegment(passKey: String, at now: Date? = nil) -> OpenAppSession?` (accumulates clamped `0...14_400` elapsed seconds onto `UsageEvent.measuredDurationSeconds`, clears `segmentStartedAt`, keeps `OpenAppSession` alive for multi-hop re-opens)
    - `func clearActiveSession(passKey: String)` (called on pass revoke or pass expiry)

- [ ] **Step 1: Update `AppNameSanitizerTests.swift` and write `ConfigStoreTests.swift` & `UsageLogStoreTests.swift`**

Write unit tests using isolated temporary directories (`FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)`) covering:
- `AppNameSanitizerTests`: Unicode preservation (`"Música"` → `"Música"`, `"Mercado Libre"` → `"Mercado Libre"`), diacritic+case folding (`passKey("Música") == "musica"`, `passKey("  MÚSICA!! ") == "musica"`, `passKey("Mercado Libre") == "mercado-libre"`), and hyphens-only (`"---"` → sanitize `"Binance"`, passKey `"binance"`).
- `ConfigStoreTests`: fresh directory seeds `"Binance"` (`10s` base, `+5s` step, `60s` max, `5 min` pass, `3/día`, `.hardBlock`, `5 min` overtime alert, `https://app.binance.com/`); corrupt JSON file gracefully recovers to seed without crashing; `ensureAppRegistered(appName: "Mercado Libre")` persists rule matching `AppLaunchCatalog` preset when `autoRegisterUnknownApps == true` and does not persist when `false`; `deleteGroup(id:)` clears `groupID` on member apps and removes `id` from `ProtectedSchedule.targetScope`; `upsertApp` deduplicates by `passKey`.
- `UsageLogStoreTests`: records events and reloads across store instances; `entriesToday` counts `.entered` + `.emergencyEntered` ONLY (never `.resisted`, `.blockedByCap`, `.blockedBySchedule`) and resets on next local `dayKey`; prunes events older than 365 days on write; multi-hop `startActiveSession` → `endActiveSessionSegment` (+120s) → `resumeActiveSessionSegment` → `endActiveSessionSegment` (+90s) accumulates `measuredDurationSeconds == 210`; negative clock skew clamps elapsed to `0`; 10-hour segment clamps to `14_400`.

- [ ] **Step 2: Update `AppNameSanitizer.swift` and implement `DomainModels.swift`, `AppLaunchCatalog.swift`, `ConfigStore.swift`, and `UsageLogStore.swift`**

Implement all interfaces cleanly under Swift 6 strict concurrency (`Sendable`, `NSLock`, `.atomic` writes, automatic parent directory creation).

- [ ] **Step 3: Commit**

```bash
git add ScreenFriction/Core/AppNameSanitizer.swift ScreenFriction/Core/DomainModels.swift ScreenFriction/Core/AppLaunchCatalog.swift ScreenFriction/Core/ConfigStore.swift ScreenFriction/Core/UsageLogStore.swift ScreenFrictionTests/AppNameSanitizerTests.swift ScreenFrictionTests/ConfigStoreTests.swift ScreenFrictionTests/UsageLogStoreTests.swift
git commit -m "feat: add v2 domain models, Unicode sanitizer, launch catalog, ConfigStore, and UsageLogStore"
```

---

### Task 2: Pure `PolicyEngine` & `MetricsCalculator` + Tests

**Files:**
- Create: `ScreenFriction/Core/PolicyEngine.swift`
- Create: `ScreenFriction/Core/MetricsCalculator.swift`
- Create: `ScreenFrictionTests/PolicyEngineTests.swift`
- Create: `ScreenFrictionTests/MetricsCalculatorTests.swift`

**Interfaces:**
- Consumes: `AppNameSanitizer`, `DomainModels` (`ScreenFrictionConfig`, `AppRule`, `AppGroup`, `ProtectedSchedule`, `CapBehavior`, `ScheduleTarget`, `ScheduleEnforcement`, `UsageEvent`, `UsageEventKind`), `UsageLogStore.dayKey` (Task 1).
- Produces:
  - `enum BlockedReason: Equatable, Sendable` (`.schedule(name: String, endsAtMinute: Int?)`, `.appDailyCap(used: Int, limit: Int)`, `.groupDailyCap(groupName: String, used: Int, limit: Int)`)
  - `struct BlockedContext: Equatable, Sendable` (`appName: String`, `passKey: String`, `groupID: UUID?`, `reason: BlockedReason`)
  - `struct PausePlan: Equatable, Sendable` (`appName: String`, `passKey: String`, `groupID: UUID?`, `holdSeconds: Int`, `passMinutes: Int`, `entriesUsedToday: Int`, `dailyEntryLimit: Int?`, `groupName: String?`, `groupEntriesUsedToday: Int?`, `groupDailyLimit: Int?`, `overtimeAlertMinutes: Int?`, `launchURLString: String?`, `isEmergency: Bool`, `activeScheduleName: String?`, `capContextLabel: String?`)
  - `enum PolicyDecision: Equatable, Sendable` (`.allowSilently`, `.pause(PausePlan)`, `.blocked(BlockedContext)`)
  - `enum PolicyEngine: Sendable`
    - `static func isScheduleActive(_ schedule: ProtectedSchedule, at now: Date, calendar: Calendar = .current) -> Bool`
    - `static func activeSchedules(in config: ScreenFrictionConfig, at now: Date, calendar: Calendar = .current) -> [ProtectedSchedule]`
    - `static func evaluate(appName: String, config: ScreenFrictionConfig, hasActivePass: Bool, entriesTodayForApp: Int, entriesTodayForGroup: Int, now: Date, calendar: Calendar = .current) -> PolicyDecision`
  - `enum MetricsPeriod: String, CaseIterable, Identifiable, Sendable` (`.week` = 7 days, `.month` = 30 days)
  - `struct DailyMetricPoint: Identifiable, Equatable, Sendable` (`id: String` == `dayKey`, `dayKey: String`, `date: Date`, `resisted: Int`, `entered: Int`)
  - `struct AppMetricRow: Identifiable, Equatable, Sendable` (`id: String` == `passKey`, `passKey: String`, `appName: String`, `resisted: Int`, `entered: Int`, `emergencyCount: Int`, `resistanceRate: Double?`, `estimatedMinutesUsed: Int`)
  - `struct MetricsSummary: Equatable, Sendable` (`period: MetricsPeriod`, `startDate: Date`, `endDate: Date`, `resistedCount: Int`, `enteredCount: Int`, `emergencyCount: Int`, `resistanceRate: Double?`, `activeDaysCount: Int`, `daysWithinLimits: Int`, `estimatedMinutesUsed: Int`, `dailySeries: [DailyMetricPoint]`, `perAppBreakdown: [AppMetricRow]`)
  - `enum MetricsCalculator: Sendable`
    - `static func summarize(events: [UsageEvent], period: MetricsPeriod, anchorDate: Date, calendar: Calendar = .current) -> MetricsSummary`

- [ ] **Step 1: Write `PolicyEngineTests.swift` and `MetricsCalculatorTests.swift`**

Pin every rule and Review Focus #2 & #5:
- `PolicyEngineTests`:
  - Disabled `AppRule` → `.allowSilently`.
  - Active pass (`hasActivePass == true`) → `.allowSilently` even when a `.hardBlock` schedule is active (no infinite loop).
  - Overnight schedule (`23:00 → 07:00`, Mon–Fri): active Friday `23:30`, active Saturday `02:00` (from Friday night!), inactive Monday `02:00` (Sunday night excluded!), inactive Saturday `23:30`; `start == end` active 24h on matching weekdays.
  - Schedule enforcement: `.hardBlock` returns `.blocked(.schedule(...))`; `.strictHold(30)` raises `holdSeconds` to `max(progressiveHold, 30)` and sets `activeScheduleName`.
  - Progressive friction: `base 10 + step 5 * entriesToday` capped at `maxHold 20` (`entries 0→10`, `1→15`, `2→20`, `3→20`); group `shareProgressiveFriction == true` uses `entriesTodayForGroup`.
  - Daily cap conflicts: app cap exhausted with `.hardBlock` → `.blocked(.appDailyCap)`; app cap `.emergencyHold(45)` + group cap `.hardBlock` both exhausted → `.hardBlock` wins; both `.emergencyHold(45)` and `.emergencyHold(60)` → `60` wins (`isEmergency == true`); `.strictHold(75)` + `.emergencyHold(60)` → `75` wins.
- `MetricsCalculatorTests`:
  - Empty events → `resistedCount == 0`, `enteredCount == 0`, `resistanceRate == nil`, `activeDaysCount == 0`, `daysWithinLimits == 0`, `dailySeries.count == 7` (for `.week`) / `30` (for `.month`).
  - Mixed events across 7d window spanning month boundary: `.resisted` + `.blockedByCap` + `.blockedBySchedule` sum into `resistedCount`; `.entered` + `.emergencyEntered` sum into `enteredCount`; `resistanceRate` computed accurately.
  - `daysWithinLimits`: day with `.blockedByCap` + `.resisted` (zero `.emergencyEntered`) counts as within limits; day with `.emergencyEntered` does NOT; zero-activity days excluded from both `daysWithinLimits` and `activeDaysCount`.
  - `estimatedMinutesUsed`: prefers `measuredDurationSeconds` (`Int(round(Double(s) / 60.0))` or floor/ceil — let's pin `Int(round(Double(seconds) / 60.0))` when `measuredDurationSeconds != nil`, else `passMinutesGranted ?? 0`).
  - `perAppBreakdown` sorted descending by `resisted + entered`.

- [ ] **Step 2: Implement `PolicyEngine.swift` and `MetricsCalculator.swift`**

Implement pure `Sendable` evaluation and aggregation matching every test assertion.

- [ ] **Step 3: Commit**

```bash
git add ScreenFriction/Core/PolicyEngine.swift ScreenFriction/Core/MetricsCalculator.swift ScreenFrictionTests/PolicyEngineTests.swift ScreenFrictionTests/MetricsCalculatorTests.swift
git commit -m "feat: add pure PolicyEngine and MetricsCalculator with unit tests"
```

---

### Task 3: `OvertimeNotificationManager`, Upgraded `AppExitCoordinator` & `FrictionRouter` + Tests

**Files:**
- Create: `ScreenFriction/Core/OvertimeNotificationManager.swift`
- Modify: `ScreenFriction/Core/AppExitCoordinator.swift`
- Modify: `ScreenFriction/Core/FrictionRouter.swift`
- Create: `ScreenFrictionTests/OvertimeNotificationManagerTests.swift`
- Modify: `ScreenFrictionTests/AppExitCoordinatorTests.swift`
- Modify: `ScreenFrictionTests/FrictionRouterTests.swift`

**Interfaces:**
- Consumes: `AppNameSanitizer`, `PassStore`, `CountdownModel`, `HapticsFeedback`, `DomainModels`, `ConfigStore`, `UsageLogStore`, `PolicyEngine`, `MetricsCalculator` (Tasks 1–2).
- Produces:
  - `enum NotificationAuthState: Equatable, Sendable` (`.notDetermined`, `.authorized`, `.denied`)
  - `protocol OvertimeAlertScheduling: Sendable`
    - `func authorizationStatus() async -> NotificationAuthState`
    - `func requestAuthorization() async -> Bool`
    - `func scheduleOvertimeAlert(appName: String, passKey: String, afterSeconds: TimeInterval) async`
    - `func cancelOvertimeAlert(passKey: String)`
  - `final class OvertimeNotificationManager: OvertimeAlertScheduling` (backed by injectable `NotificationCenterProxy` wrapping `UNUserNotificationCenter.current()`, deterministic ID `"screenfriction.overtime.\(passKey)"`)
  - `AppExitCoordinating`: `@MainActor func exitOnCancel()`, `@MainActor func exitOnEnter(appName: String, launchURLString: String?) async`
  - `enum PauseSessionMode: Equatable, Sendable` (`.normal`, `.emergency(capLabel: String)`, `.hardBlocked(BlockedContext)`)
  - `struct PauseSession: Identifiable, Equatable, Sendable` (`id: UUID`, `appName: String`, `passKey: String`, `groupID: UUID?`, `holdSeconds: Int`, `passMinutes: Int`, `entriesUsedToday: Int`, `dailyEntryLimit: Int?`, `groupName: String?`, `groupEntriesUsedToday: Int?`, `groupDailyLimit: Int?`, `overtimeAlertMinutes: Int?`, `launchURLString: String?`, `activeScheduleName: String?`, `mode: PauseSessionMode`, `isPreview: Bool`, `startedAt: Date`)
  - `@Observable @MainActor final class FrictionRouter`
    - `static let shared: FrictionRouter`
    - `private(set) var activeSession: PauseSession?`, `private(set) var isActionLocked: Bool`, `private(set) var passesRevision: Int`, `private(set) var configRevision: Int`, `private(set) var metricsRevision: Int`
    - `func evaluateAndResolve(appName: String, autoRegister: Bool = true) -> PolicyDecision`
    - `@discardableResult func present(decision: PolicyDecision, isPreview: Bool = false) -> PauseSession?`
    - `@discardableResult func startPreviewPause(for appName: String) -> PauseSession` (evaluates current rule for `appName` without active-pass bypass so the user can preview normal, progressive, emergency, or blocked states; falls back to `defaults`)
    - `func clearSession(id: UUID)` (clears matching session WITHOUT logging any `UsageEvent` — used on failed `continueInForeground`)
    - `func handleReadyReached()`, `func handleCancel()`, `func handleEnter() async`, `func handleSceneBackground()`, `func handleDeepLink(_ url: URL)`
    - `func handleSilentAppOpen(appName: String) async` (if active pass exists & open session segment was closed, resumes segment and re-arms overtime alert for remaining seconds if `accumulatedSeconds < overtimeAlertMinutes * 60`)
    - `func handleAppClosed(appName: String)` (ends active session segment in `UsageLogStore`, cancels pending overtime alert, keeps pass alive!)
    - Config & metrics helpers exposed to UI: `func currentConfig() -> ScreenFrictionConfig`, `func saveApp(_:)`, `func deleteApp(id:)`, `func saveGroup(_:memberAppIDs:)`, `func deleteGroup(id:)`, `func saveSchedule(_:)`, `func deleteSchedule(id:)`, `func saveDefaults(_:)`, `func activePasses(at:) -> [ActivePass]`, `func revokePass(key:)`, `func metricsSummary(period:anchorDate:) -> MetricsSummary`, `func todaySummary() -> (resisted: Int, entered: Int)`, `func activeSchedulesNow() -> [ProtectedSchedule]`, `func notificationAuthStatus() async -> NotificationAuthState`, `func requestNotificationPermission() async -> Bool`

- [ ] **Step 1: Write `OvertimeNotificationManagerTests.swift` and update `AppExitCoordinatorTests.swift` & `FrictionRouterTests.swift`**

Cover all of Review Focus #4:
- `OvertimeNotificationManagerTests`: schedules deterministic ID `"screenfriction.overtime.binance"` with `afterSeconds` when authorized; no-ops silently when `.denied`/`.notDetermined`; replaces prior pending ID on reschedule; `cancelOvertimeAlert` removes identifier; ignores `afterSeconds <= 0`.
- `AppExitCoordinatorTests`: HTTPS `launchURLString` opens with `[.universalLinksOnly: true]` and falls back to `ScreenFrictionReturn` when `false`; custom scheme `instagram://app` opens with `[:]` and falls back when `false`; `nil` or invalid URL jumps straight to `ScreenFrictionReturn`.
- `FrictionRouterTests`:
  - Live `handleCancel()` logs `.resisted` once (normal/emergency) or `.blockedByCap`/`.blockedBySchedule` once (hard-blocked), calls `exitOnCancel()`, blocks double-tap.
  - Swipe-home (`handleSceneBackground()`) while live pause/block is active logs `.resisted`/`.blockedBy*` **exactly once**; calling `handleSceneBackground()` after `handleCancel()` does **not** double-log!
  - `clearSession(id:)` logs **zero** events.
  - Preview sessions log **zero** events, grant **zero** passes, schedule **zero** notifications, and never call exit coordinator.
  - Live `handleEnter()` logs `.entered` (or `.emergencyEntered`), grants pass, schedules overtime alert when enabled, starts active session segment, and passes `rule.launchURLString` to `exitCoordinator.exitOnEnter`.
  - `revokePass(key:)` revokes pass, cancels pending overtime alert, clears active session segment, and bumps `passesRevision`.
  - Multi-hop `handleAppClosed` → keeps pass alive, cancels overtime alert, records elapsed seconds → `handleSilentAppOpen` resumes segment and re-arms overtime alert for remaining seconds only when accumulated `< overtimeAlertMinutes * 60` (does NOT re-arm once accumulated `>= overtimeAlertMinutes * 60`).

- [ ] **Step 2: Implement `OvertimeNotificationManager.swift` and update `AppExitCoordinator.swift` & `FrictionRouter.swift`**

Implement all interfaces cleanly in Swift 6 strict concurrency.

- [ ] **Step 3: Commit**

```bash
git add ScreenFriction/Core/OvertimeNotificationManager.swift ScreenFriction/Core/AppExitCoordinator.swift ScreenFriction/Core/FrictionRouter.swift ScreenFrictionTests/OvertimeNotificationManagerTests.swift ScreenFrictionTests/AppExitCoordinatorTests.swift ScreenFrictionTests/FrictionRouterTests.swift
git commit -m "feat: add OvertimeNotificationManager and upgrade AppExitCoordinator and FrictionRouter for v2"
```

---

### Task 4: Simplified v2 `AppIntents` (`CheckFriction`, `HasActivePass`, `OpenFrictionScreen`, `EndAppSession`) + Tests

**Files:**
- Modify: `ScreenFriction/Intents/FrictionIntents.swift`
- Modify: `ScreenFrictionTests/FrictionIntentsTests.swift`

**Interfaces:**
- Consumes: `ConfigStore`, `PassStore`, `UsageLogStore`, `PolicyEngine`, `FrictionRouter` (Tasks 1–3).
- Produces:
  - `CheckFrictionIntent` (`.background` + `.foreground(.dynamic)`, parameter `appName: String = "Binance"` only)
  - `HasActivePassIntent` (`.background`, parameter `appName: String = "Binance"` only, returns `Bool`: `true` iff `PolicyEngine` returns `.allowSilently`)
  - `OpenFrictionScreenIntent` (`.foreground(.immediate)`, parameter `appName: String = "Binance"` only)
  - `EndAppSessionIntent` (`title: "End App Session"`, `.background`, parameter `appName: String = "Binance"` only)
  - `ScreenFrictionShortcuts` exposing `CheckFrictionIntent` and `EndAppSessionIntent`.

- [ ] **Step 1: Update `FrictionIntentsTests.swift`**

Use `let intent` (resolving v1's minor Swift warnings!) and cover:
- `supportedModes` for all 4 intents (`EndAppSessionIntent.supportedModes == .background`).
- `HasActivePassIntent` returns `false` when enabled app has no pass, `true` when pass is active, and `true` when app rule is disabled.
- `OpenFrictionScreenIntent` evaluates `PolicyEngine` from `ConfigStore.shared` and presents the resulting `PauseSession` (respecting configured `baseHoldSeconds` / `.hardBlock`!).
- `CheckFrictionIntent` skips pause when active pass exists (silently returning), clears session without logging any event when `continueInForeground` throws outside Shortcuts host.
- `EndAppSessionIntent` keeps the active pass intact and completes cleanly in background.

- [ ] **Step 2: Update `ScreenFriction/Intents/FrictionIntents.swift`**

Wire all 4 intents cleanly to `FrictionRouter.shared` (`evaluateAndResolve`, `present(decision:)`, `handleSilentAppOpen`, `handleAppClosed`, `clearSession(id:)`).

- [ ] **Step 3: Commit**

```bash
git add ScreenFriction/Intents/FrictionIntents.swift ScreenFrictionTests/FrictionIntentsTests.swift
git commit -m "feat: update AppIntents for v2 policy engine and add EndAppSessionIntent"
```

---

### Task 5: Enhanced `PauseView`, `MainTabView`, `TodayView` & `ScreenFrictionApp`

**Files:**
- Modify: `ScreenFriction/UI/Theme.swift`
- Modify: `ScreenFriction/UI/PauseView.swift`
- Delete: `ScreenFriction/UI/HomeView.swift`
- Create: `ScreenFriction/UI/TodayView.swift`
- Create: `ScreenFriction/UI/MainTabView.swift`
- Modify: `ScreenFriction/App/ScreenFrictionApp.swift`

**Interfaces:**
- Consumes: `CountdownModel`, `ActivePass`, `ProtectedSchedule`, `PauseSession`, `PauseSessionMode`, `BlockedReason`, `FrictionRouter` (Tasks 1–3); `RulesView`, `MetricsView` (stubbed or wired with Task 6 — note: create minimal placeholder `RulesView`/`MetricsView` only if needed, OR implement Task 6 immediately after in the same CI cycle before pushing!).
- Produces: Complete Threshold `PauseView` (normal, emergency, hard-blocked), `TodayView` (active schedules, active passes + revoke, today's Frenados/Ingresos, preview menu), `MainTabView` (`Hoy` / `Reglas` / `Métricas`), and `ScreenFrictionApp`.

- [ ] **Step 1: Update `Theme.swift` and `PauseView.swift`**

- `Theme.swift`: add Threshold card surface/pill helpers (`ThresholdPill`, `ThresholdSectionHeader`) and dark navigation/tab styling helpers.
- `PauseView.swift`:
  - Handle all three `PauseSessionMode` cases cleanly inside `TicketCard`:
    1. `.normal`: terracotta `HOLD · Xs` → ochre `PASS · Y min`, shows subtle context pill (`Ingreso 2 de 3` / `Redes · 3 de 5` / schedule name if present), sage **"No entrar"**, ghost **"Entrar a \<App\> (Y min) →"**.
    2. `.emergency(let capLabel)`: terracotta `EMERGENCIA · Xs` badge + `capLabel` pill; after hold completes, unlocks **"Entrar de emergencia (Y min) →"**.
    3. `.hardBlocked(let context)`: steady emblem (not breathing), terracotta `BLOQUEADO` badge, reason headline (`"Cupo diario alcanzado (3/3)"`, `"Cupo de Redes alcanzado (5/5)"`, or `"Horario: Trabajo"`), calm serif guidance (`"Volvés a tener cupo mañana."` or `"Disponible a las HH:mm."`), and **only** the sage **"No entrar"** CTA (no enter button rendered).
  - Add `.onChange(of: snapshot.isReady, initial: true)` for ready haptic (on `.normal` and `.emergency` only!).

- [ ] **Step 2: Replace `HomeView.swift` with `TodayView.swift`, create `MainTabView.swift`, and update `ScreenFrictionApp.swift`**

- `TodayView.swift`: tracks `router.passesRevision`, `router.configRevision`, `router.metricsRevision` directly in `body`; renders `ThresholdEmblem` + `SCREEN FRICTION`, active schedules banner pill when non-empty, `TicketCard` with live `mm:ss` active passes + **Revocar**, compact today snapshot (*Frenados hoy*, *Ingresos hoy*), and **Probar pausa** button/menu allowing preview of any configured app.
- `MainTabView.swift`: 3-tab dark Threshold `TabView` (`Hoy` `hourglass`, `Reglas` `slider.horizontal.3`, `Métricas` `chart.bar.xaxis`) tinted with `ThresholdTheme.accentSage`.
- `ScreenFrictionApp.swift`: switches between fullscreen `PauseView(session:).id(session.id)` and `MainTabView(router: router)`.

- [ ] **Step 3: Commit**

```bash
git add ScreenFriction/UI/Theme.swift ScreenFriction/UI/PauseView.swift ScreenFriction/UI/TodayView.swift ScreenFriction/UI/MainTabView.swift ScreenFriction/App/ScreenFrictionApp.swift
git rm ScreenFriction/UI/HomeView.swift
git commit -m "feat: upgrade PauseView for emergency/hard-block states and add TodayView + MainTabView"
```

---

### Task 6: Configurable `RulesView` (+ App, Group, Schedule & Defaults Editors) and `MetricsView` (`Swift Charts`)

**Files:**
- Create: `ScreenFriction/UI/RulesView.swift`
- Create: `ScreenFriction/UI/AppRuleEditorView.swift`
- Create: `ScreenFriction/UI/GroupEditorView.swift`
- Create: `ScreenFriction/UI/ScheduleEditorView.swift`
- Create: `ScreenFriction/UI/MetricsView.swift`

**Interfaces:**
- Consumes: `DomainModels`, `AppLaunchCatalog`, `MetricsPeriod`, `MetricsSummary`, `DailyMetricPoint`, `AppMetricRow`, `NotificationAuthState`, `FrictionRouter` (Tasks 1–3); `Theme`, `TicketCard` (Task 5).
- Produces: Complete in-app Threshold configuration screens (`RulesView` + editors) and weekly/monthly `Swift Charts` analytics (`MetricsView`).

- [ ] **Step 1: Implement `AppRuleEditorView.swift`, `GroupEditorView.swift`, and `ScheduleEditorView.swift`**

- `AppRuleEditorView.swift`: modal dark Threshold sheet for adding/editing an `AppRule`:
  - When creating new: quick-select horizontal preset chips from `AppLaunchCatalog.presets` (hiding already-added apps) + custom app name field.
  - Controls: enable toggle, base hold stepper (`1...120 s`), progressive step (`0...60 s`), max hold (`base...180 s`), pass duration (`1...120 min`), daily entry limit toggle + stepper (`1...99`), cap behavior picker (*Bloqueo total* vs *Emergencia* + emergency hold seconds `10...180 s`), overtime alert toggle + minutes (`1...120 min`), group picker (*Sin grupo* or existing `AppGroup`s), optional launch URL field, Save & Delete actions.
- `GroupEditorView.swift`: modal sheet for adding/editing an `AppGroup`: name, enable toggle, shared daily entry limit (`1...99`), cap behavior (*Bloqueo total* vs *Emergencia* + seconds), `shareProgressiveFriction` toggle, multi-select list of configured `AppRule`s, Save & Delete.
- `ScheduleEditorView.swift`: modal sheet for adding/editing a `ProtectedSchedule`: name, enable toggle, interactive 7-day pills (`L M X J V S D` mapped cleanly to Calendar weekdays `2,3,4,5,6,7,1`), start & end `DatePicker(..., displayedComponents: .hourAndMinute)` with automatic overnight badge (*"Cruza medianoche"*) when `start > end`, target scope (*Todas las apps* vs multi-select apps & groups), enforcement (*Bloqueo total* vs *Pausa estricta* + seconds `5...180 s`), Save & Delete.

- [ ] **Step 2: Implement `RulesView.swift` and `MetricsView.swift`**

- `RulesView.swift`: scrollable Threshold screen with clean sections:
  - **Apps protegidas** (`+ Agregar`): rows showing app name, today's `used/limit` or `Sin límite`, hold/pass/alert subtitle, inline enable toggle, tap to edit.
  - **Grupos compartidos** (`+ Nuevo`): rows showing group name, member count, shared `used/limit`, tap to edit.
  - **Horarios protegidos** (`+ Nuevo`): rows showing schedule name, formatted `HH:mm – HH:mm`, weekday summary, enforcement badge, inline toggle, tap to edit.
  - **Defaults y Avisos**: notification authorization status pill + interactive **"Permitir notificaciones"** button (or deep link to iOS Settings if denied), `autoRegisterUnknownApps` toggle, and quick editor sheet/controls for `GlobalRuleDefaults`.
- `MetricsView.swift` (`import Charts`):
  - Segmented picker **Semana (7d)** / **Mes (30d)** + `<` / `>` window navigation arrows (disabling `>` when already at today) + formatted date span label.
  - Threshold `TicketCard` summary: **Impulsos frenados**, **Ingresos** (with subtle emergency badge if `> 0`), **Resistencia %** (`—` when no attempts), **Días respetados** (`X/Y`), and **Tiempo estimado** (`min`).
  - Daily stacked `Chart` (`BarMark` for `Frenados` in `ThresholdTheme.accentSage` and `Ingresos` in `ThresholdTheme.accentTerracotta`, dark Threshold axis labels).
  - Per-app breakdown cards sorted by total attempts (`Frenados`, `Ingresos`, `%`, `min`), with calm empty state when the window has no events yet.

- [ ] **Step 3: Commit**

```bash
git add ScreenFriction/UI/RulesView.swift ScreenFriction/UI/AppRuleEditorView.swift ScreenFriction/UI/GroupEditorView.swift ScreenFriction/UI/ScheduleEditorView.swift ScreenFriction/UI/MetricsView.swift
git commit -m "feat: add in-app Rules editors (apps, groups, schedules, defaults) and Swift Charts MetricsView"
```

---

### Task 7: Bump Version, Update CI & Docs, Push & Verify Live on GitHub Actions (`macos-latest`)

**Files:**
- Modify: `project.yml`
- Modify: `.github/workflows/build-ipa.yml`
- Modify: `docs/ios-setup.md`
- Modify: `README.md`

**Interfaces:**
- Consumes: All v2 Swift sources and tests (Tasks 1–6).
- Produces: Green GitHub Actions `macos-latest` run passing 100% of `XCTest` suites with zero Swift warnings and verified `ScreenFriction.ipa` (`2.0.0`, `UIDeviceFamily: [1]`, `Metadata.appintents/`) downloaded locally ready for `iloader`.

- [ ] **Step 1: Bump app version to `2.0.0` (`2`) in `project.yml` and `.github/workflows/build-ipa.yml`**

Update `MARKETING_VERSION: "2.0.0"`, `CURRENT_PROJECT_VERSION: "2"` in `project.yml`, and update the CI `Info.plist` assertion in `.github/workflows/build-ipa.yml` to expect `"2.0.0"`.

- [ ] **Step 2: Update `docs/ios-setup.md` and `README.md` for v2 multi-app Shortcuts**

- `docs/ios-setup.md` (Spanish):
  1. Instalar `ScreenFriction.ipa` (`2.0.0`) con `iloader`.
  2. Configurar **1 único Shortcut** en iOS 27: `When [Binance, Instagram, X, ...] is [Opened] >` (`Run Immediately`, `Notify When Run: OFF`) → **`Get Current App`** → **`Check Friction (App Name: [Current App])`** (más el fallback de 2 pasos `Has Active Pass` + `Open Friction Screen`).
  3. Opcional: configurar el 2do Shortcut `When [mismas apps] is [Closed] >` → **`Get Current App`** → **`End App Session (App Name: [Current App])`** para cancelar el aviso local si salís antes de los X min y medir tiempo real de sesión.
  4. Configurar apps, grupos, fricción progresiva, horarios y permiso de notificaciones directo desde la pestaña **Reglas**.
- `README.md`: update feature summary and file layout for v2 Threshold Suite.

- [ ] **Step 3: Commit, push `main`, verify CI green & download `ScreenFriction.ipa`**

```bash
git add project.yml .github/workflows/build-ipa.yml docs/ios-setup.md README.md
git commit -m "chore: bump ScreenFriction to v2.0.0 and update multi-app iOS 27 setup docs"
git push origin main
```

Watch the GitHub Actions run (`gh run list` / `gh run watch --exit-status`), fix any Swift 6 / Xcode 26 compiler warning or test failure until 100% green, inspect logs for exact test count + `Info.plist constraints verified: [1] 2.0.0` + zero Swift warnings, and download `ScreenFriction.ipa` locally to `/home/lucho/Projects/screen-friction/ScreenFriction.ipa`.
