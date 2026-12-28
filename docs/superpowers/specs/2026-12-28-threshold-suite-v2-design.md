# `screen-friction` — v2 Threshold Suite Design (Multi-App, Groups, Schedules, Overtime Alerts & Metrics)

**Date:** 2026-12-28  
**Repo:** `/home/lucho/Projects/screen-friction` (`https://github.com/LMHV/screen-friction`, public)  
**Size:** Full project (expands the native SwiftUI iOS app from single-app Binance into a configurable multi-app Threshold-inspired suite on \$0/year Shortcuts)

---

## 1. Intent & Why

Expand **ScreenFriction** beyond a hardcoded Binance pause screen into a full personal **Threshold-inspired** app on iOS at **\$0/year** (no \$99/year Apple Developer account, no `FamilyControls` entitlement, 1 single sideloaded `.ipa` slot via `iloader`).

With iOS 27's native **`Get Current App`** action in Shortcuts, the user only needs **one single Shortcuts trigger** (`When [App1, App2, ...] is Opened` → `Get Current App` → `Check Friction`), while **all rules, groups, progressive friction, daily entry limits, protected schedules, overtime alerts, and weekly/monthly metrics** are configured and viewed directly inside the native SwiftUI app.

---

## 2. Goals, Non-Goals & Anti-Goals

### Goals
- **Per-app rules & shared groups (fully configurable in-app):**
  - Manage any number of protected apps (quick presets + custom app names) with per-app enable toggle, base hold duration (`HOLD`), progressive friction step + cap, pass duration (`PASS`), optional daily entry limit, cap-exhausted behavior, overtime alert minutes, optional group membership, and optional direct launch URL (falling back to `ScreenFrictionReturn`).
  - Create shared **Groups** (e.g. *Redes*) that pool a shared daily entry limit across member apps (and optionally share progressive friction count).
- **Progressive friction & cap-exhausted behavior:**
  - Automatically increase wait seconds with each entry used today (`min(maxHold, baseHold + step * entriesToday)`).
  - When a daily entry cap (app or group) is reached, enforce the configured behavior: either **Hard Block** (fullscreen Threshold block screen with only **"No entrar"**) or **Emergency Hold** (longer configurable wait, e.g. 60 s, logged separately as an emergency entry).
- **Overtime local alerts (`UNUserNotificationCenter`):**
  - Schedule a local offline notification when the user has been past `X` minutes since entering an app (`overtimeAlertMinutes`, configurable per app).
  - Expose an optional background intent **`End App Session`** (`When [Apps] is Closed`) that cancels the pending overtime alert early if the user already left the app and records actual elapsed session duration in metrics. Works seamlessly even if the user skips the `Is Closed` trigger and runs only 1 Shortcut.
- **Protected schedules (configurable in-app):**
  - Create named time windows (e.g. *Trabajo*, *Noche*) with weekday selection, start/end times (including overnight ranges like `23:00 → 07:00`), target scope (all apps or selected apps/groups), and enforcement (**Hard Block** or **Strict Hold** of `N` seconds).
- **Weekly & Monthly metrics (`Swift Charts`):**
  - Track every pause outcome locally (`resisted`, `entered`, `emergencyEntered`, `blockedByCap`, `blockedBySchedule`) for up to 365 days.
  - Display **Semana (7d)** and **Mes (30d)** dashboards with previous/next period navigation, total resisted impulses vs entries, resistance rate %, daily stacked bar chart, days respecting limits, and per-app breakdown.
- **Keep v1's core strengths:** zero Shortcuts flash via iOS 26 `AppIntents`, faithful Threshold olive-charcoal visual language, native haptics, 100% offline execution, zero third-party packages, zero paid entitlements, and automated `xcodebuild test` + unsigned `.ipa` CI on GitHub Actions `macos-latest`.

### Non-Goals (v2)
- Check-in de intención / reflection prompts or AI Gatekeeper chat (explicitly deferred by user).
- Manual Focus/Pomodoro timer mode (not requested for v2).
- `FamilyControls` / `DeviceActivity` mid-session forced app eviction (requires paid \$99/year account).
- Settings lock / PIN to prevent editing own rules while tempted (free editing in v2; confirmable agent call).
- Widgets / Live Activities extensions (would consume extra free Apple ID App ID slots).
- Cloud sync or accounts.

### Anti-Goals
- Infinite automation loop when returning to a target app after granting a pass.
- Losing existing pass protection or crashing on corrupt/missing local JSON files.
- Prompting for Notification permission inside a Shortcuts pause intercept (permission is requested only from interactive in-app controls).
- Blocking the main thread or exceeding ~5 ms during background `AppIntent` pass checks.
- Adding third-party SPM dependencies or paid-only entitlements.

---

## 3. Constraints

- **Platform & build:** `iOS 26.0`, Swift `6.0` (strict concurrency clean), portrait-only iPhone (`UIDeviceFamily: [1]`), bundle ID `com.lmhv.screenfriction`, zero external packages, Apple first-party frameworks only (`SwiftUI`, `AppIntents`, `Charts`, `UserNotifications`, `UIKit`, `Observation`).
- **No local macOS toolchain:** Developed on Linux; compilation, `XCTest` on iOS Simulator, and unsigned Release `.ipa` verification run on GitHub Actions `macos-latest`.
- **Single-target sideloading:** All intents, stores, notifications, and views remain in the single `ScreenFriction` target sharing local files and `UserDefaults.standard` in-process.
- **Shortcuts reality:** iOS requires selecting protected apps once in Shortcuts (`When [Apps] is Opened` → `Get Current App` → `Check Friction`). No programmatic way exists on a free Apple ID to register Shortcuts triggers from Swift.

---

## 4. Approaches Considered

1. **Approach 1 (Selected) — Modular JSON (`Codable` in `Application Support`) + Pure `PolicyEngine` + 3 Threshold Tabs + `Swift Charts` + Optional `EndAppSessionIntent`:**
   - Atomic JSON persistence (`config.json`, `events.json`), 100% `Sendable` pure decision/metrics engines (`PolicyEngine`, `MetricsCalculator`), deterministic `XCTest` coverage in CI, 3 focused tabs (`Hoy`, `Reglas`, `Métricas`), and optional `EndAppSessionIntent` for early overtime-alert cancellation.
   - *Tradeoff:* Retains 365 days of event history in JSON (~20–50 KB/year) rather than a SQLite/SwiftData database; vastly simpler and more reliable under Swift 6 strict concurrency without local Xcode debugging.
2. **Approach 2 (Not selected) — `SwiftData` (`@Model` / `@Query`) + 4 Dedicated Tabs:**
   - Native reactive queries, but `SwiftData` + Swift 6 `ModelActor` + background `AppIntents` adds migration and concurrency failure modes that are expensive to debug over CI, and 4 tabs add unnecessary chrome.
3. **Approach 3 (Not selected) — Phased v2A (Rules/Groups/Schedules/Alerts) → v2B (Metrics):**
   - Same architecture as Approach 1 split into two release cycles; declined because `MetricsCalculator` + `Swift Charts` is small and clean enough to ship cohesively in one cycle.

---

## 5. Architecture & Design Decisions

### Decisions Confirmed With the User
- Continue on **\$0/year Shortcuts + `AppIntents`** (Approach 1).
- Scope locked to the 5 selected capabilities:
  1. Per-app rules & shared groups (configurable in-app).
  2. Progressive friction & cap-exhausted behavior (configurable in-app).
  3. Local overtime alert after `X` minutes in an app (configurable in-app).
  4. Protected schedules (configurable in-app).
  5. Weekly & monthly metrics (in-app).
- **Check-in de intención** excluded for v2.

### Agent Calls (confirm or override)

#### 1. Domain Models & Persistence (`ConfigStore`, `UsageLogStore`, `PassStore`)
Store JSON files atomically in `Application Support/ScreenFriction/` (directory URL injectable for unit tests), synchronized via `NSLock` (`@unchecked Sendable`):

- **`CapBehavior: Codable, Equatable, Sendable`**
  - `.hardBlock` — only *"No entrar"* available until midnight reset.
  - `.emergencyHold(seconds: Int)` — clamped `10...180` (default `60`); allows an emergency pass after the longer hold and records `.emergencyEntered`.
- **`GlobalRuleDefaults: Codable, Equatable, Sendable`**
  - `baseHoldSeconds: Int = 10` (`1...120`)
  - `progressiveStepSeconds: Int = 5` (`0...60`)
  - `maxHoldSeconds: Int = 60` (`1...180`, always `>= baseHoldSeconds`)
  - `passMinutes: Int = 5` (`1...120`)
  - `dailyEntryLimit: Int? = nil` (`nil` = unlimited, or `1...99`)
  - `capBehavior: CapBehavior = .hardBlock`
  - `overtimeAlertEnabled: Bool = true`
  - `overtimeAlertMinutes: Int = 5` (`1...120`)
  - `autoRegisterUnknownApps: Bool = true` — if Shortcuts invokes `Check Friction` for an unconfigured app, automatically saves a new `AppRule` using `defaults` (plus preset URL if matched in `AppLaunchCatalog`) so it immediately appears under **Reglas** for editing.
- **`AppRule: Codable, Identifiable, Equatable, Sendable`**
  - `id: UUID`, `displayName: String`, `passKey: String` (unique normalized key via `AppNameSanitizer`), `isEnabled: Bool = true`, `groupID: UUID? = nil` (at most one group per app), `baseHoldSeconds: Int`, `progressiveStepSeconds: Int`, `maxHoldSeconds: Int`, `passMinutes: Int`, `dailyEntryLimit: Int?`, `capBehavior: CapBehavior`, `overtimeAlertEnabled: Bool`, `overtimeAlertMinutes: Int`, `launchURLString: String?`.
  - **Initial seed (empty install):** seeds **Binance** (`10s` base, `+5s` step, `60s` max, `5 min` pass, `3/día` limit, `.hardBlock`, `5 min` overtime alert, `https://app.binance.com/`).
- **`AppGroup: Codable, Identifiable, Equatable, Sendable`**
  - `id: UUID`, `name: String`, `isEnabled: Bool = true`, `dailyEntryLimit: Int` (`1...99`), `capBehavior: CapBehavior`, `shareProgressiveFriction: Bool = false`.
- **`ProtectedSchedule: Codable, Identifiable, Equatable, Sendable`**
  - `id: UUID`, `name: String`, `isEnabled: Bool = true`, `weekdays: Set<Int>` (`1 = Sunday ... 7 = Saturday`), `startMinuteOfDay: Int` (`0...1439`), `endMinuteOfDay: Int` (`0...1439`), `targetScope: ScheduleTarget` (`.allApps` | `.selection(appIDs: Set<UUID>, groupIDs: Set<UUID>)`), `enforcement: ScheduleEnforcement` (`.hardBlock` | `.strictHold(seconds: Int)` clamped `5...180`).
  - **Overnight window rule:** when `startMinuteOfDay > endMinuteOfDay` (e.g., `23:00 → 07:00`), active on `nowMinute >= start && weekdays.contains(today)` OR `nowMinute < end && weekdays.contains(yesterday)`. When `start == end`, active all 24 hours on matching weekdays.
- **`UsageEvent: Codable, Identifiable, Equatable, Sendable`** (`events.json`, pruned to last 365 days)
  - `id: UUID`, `timestamp: Date`, `dayKey: String` (`"yyyy-MM-dd"` local calendar day), `passKey: String`, `appName: String`, `groupID: UUID?`, `kind: UsageEventKind` (`.resisted`, `.entered`, `.emergencyEntered`, `.blockedByCap`, `.blockedBySchedule`), `holdSecondsWaited: Int`, `passMinutesGranted: Int?`, `measuredDurationSeconds: Int?`.
- **`PassStore` (existing, retained):** keeps active temporary passes in `UserDefaults.standard` for ~1 ms checks.
- **Free in-app editing (agent call):** Users can freely edit rules, groups, and schedules at any time without a PIN/cooldown lock in v2.
- **Curated presets (`AppLaunchCatalog`):** Built-in editable presets using real iOS display names for quick-add (`Binance`, `Instagram`, `X`, `YouTube`, `TikTok`, `Reddit`, `Threads`, `WhatsApp`, `Mercado Libre`) with verified HTTPS Universal Links where supported (opened strictly with `[.universalLinksOnly: true]` so Safari never opens) and automatic fallback to `ScreenFrictionReturn`.
- **Unicode-safe `AppNameSanitizer` upgrade:** Widen `sanitize(_:)` to preserve Unicode letters and digits (`CharacterSet.alphanumerics`, spaces, `_`, `-`) so localized iOS names from `Get Current App` (e.g. `"Música"`, `"Mercado Libre"`) display cleanly without garbling. `passKey(for:)` performs POSIX case + diacritic folding (`"Música"` → `"musica"`, `"Mercado Libre"` → `"mercado-libre"`) so matching is reliable across casing and accents.
- **Event logging & swipe-home accuracy (`UsageLogStore`):** Every live pause or hard-blocked presentation tracks `hasLoggedOutcome: Bool` so it records **exactly one** `UsageEvent`:
  - Tapping **"Entrar"** logs `.entered` (or `.emergencyEntered`).
  - Tapping **"No entrar"** **or** swiping home / locking the phone (`scenePhase == .background` while `activeSession != nil` and `!isPreview`) logs `.resisted` (for normal/emergency pause) or `.blockedByCap` / `.blockedBySchedule` (for hard-blocked screens).
  - Clearing a session via `clearSession(id:)` when `continueInForeground` fails logs **nothing** (the user never saw the screen).
  - Preview sessions (`isPreview == true`) log **nothing**.

#### 2. Pure Policy Engine (`PolicyEngine`) — Exact Precedence
`PolicyEngine.evaluate(appName:config:hasActivePass:entriesTodayForApp:entriesTodayForGroup:now:calendar:) -> PolicyDecision`

1. **Resolve rule:** Find `AppRule` by `passKey`. If found and `!rule.isEnabled` → `.allowSilently`. If not found → use `config.defaults` snapshot.
2. **Active pass bypass:** If `hasActivePass == true` → `.allowSilently` (prevents infinite automation loops and lets an active pass finish).
3. **Active Protected Schedules:** Collect enabled schedules targeting this app (directly, via its `groupID`, or `.allApps`) and active at `now`.
   - If any active schedule uses `.hardBlock` → `.blocked(BlockedContext(appName, passKey, groupID, reason: .schedule(name: schedule.name), detailText: ...))`.
   - Else track `scheduleHold = max(strictHoldSeconds)` and the winning schedule name.
4. **Daily Entry Caps (App & Group):**
   - `appExhausted = rule.dailyEntryLimit.map { entriesTodayForApp >= $0 } ?? false`
   - `groupExhausted = activeGroup.map { entriesTodayForGroup >= $0.dailyEntryLimit } ?? false`
   - If either is exhausted:
     - Resolve effective `CapBehavior` (if both exhausted: `.hardBlock` overrides `.emergencyHold`; if both are `.emergencyHold`, pick the larger seconds).
     - If `.hardBlock` → `.blocked(BlockedContext(..., reason: .dailyCap(...)))`.
     - If `.emergencyHold(let emergencySeconds)` → `.pause(PausePlan(..., holdSeconds: max(emergencySeconds, scheduleHold ?? 0), isEmergency: true, ...))`.
5. **Normal Pause with Progressive Friction:**
   - `progressionCount = (activeGroup?.shareProgressiveFriction == true) ? entriesTodayForGroup : entriesTodayForApp`
   - `progressiveHold = min(rule.maxHoldSeconds, rule.baseHoldSeconds + rule.progressiveStepSeconds * progressionCount)`
   - `finalHold = max(progressiveHold, scheduleHold ?? 0)`
   - Return `.pause(PausePlan(...))` including `entriesUsedToday`, `dailyEntryLimit`, optional `groupName`/`groupUsed`/`groupLimit`, `passMinutes`, `overtimeAlertMinutes`, `launchURLString`, and optional `scheduleName`.

#### 3. Overtime Local Notifications (`OvertimeNotificationManager`) & `AppIntents`
- **`OvertimeNotificationManager`** (protocol-backed for unit testing):
  - Identifier per app: `"screenfriction.overtime.\(passKey)"`.
  - On live **Enter**: if `overtimeAlertMinutes != nil`, replaces any existing pending notification for that app with a `UNTimeIntervalNotificationTrigger(timeInterval: minutes * 60, repeats: false)` displaying `"\(appName) · \(minutes) min"` / `"Llevás más de \(minutes) min en \(appName). ¿Cerrás ahora?"`, and records an active in-app session segment start timestamp for `passKey`.
  - On **Revocar** (in `Hoy`): revokes the active pass, removes pending notification `"screenfriction.overtime.\(passKey)"`, and closes any open session segment.
  - On **`EndAppSessionIntent`** (`When [Apps] is Closed`):
    - **Keeps the active temporary pass alive** until its normal expiration (so switching to 2FA/Messages or briefly locking the screen never burns another daily entry!).
    - Cancels pending notification `"screenfriction.overtime.\(passKey)"` immediately so the user isn't nudged after already leaving.
    - Accumulates elapsed seconds (`min(elapsed, 4 hours)`) into `measuredDurationSeconds` on the pass's `.entered`/`.emergencyEntered` event and closes the open segment.
    - If the user reopens the same app while the pass is still active (`Check Friction` hits active pass bypass), it stays silent in background, starts a new segment timestamp, and re-arms the overtime alert only if total accumulated time is still below `overtimeAlertMinutes` (for the remaining overtime seconds).
  - Permission is requested only interactively from an explicit button/toggle in **Reglas → Defaults y Avisos** (never during a Shortcuts pause). If unauthorized, scheduling silently no-ops without failing app launch.
- **`AppIntents` (`FrictionIntents.swift`):**
  - **`CheckFrictionIntent`** (`.background` + `.foreground(.dynamic)`): takes **only** `appName: String = "Binance"` (compatible with `Get Current App`; all timing/limit rules come strictly from in-app `Reglas` / `Defaults` so legacy serialized values can never silently override in-app configuration). Runs `PolicyEngine`: on `.allowSilently` (active pass or disabled rule) handles silent re-open segment tracking if a pass is active and returns in background; on `.pause` or `.blocked` sets `FrictionRouter.shared.present(decision)` and calls `continueInForeground(alwaysConfirm: false)` (calling `clearSession(id:)` in `catch` without logging an event).
  - **`HasActivePassIntent`** (`.background`): takes `appName: String = "Binance"`, returns `Bool` — `true` if `PolicyEngine` evaluates `.allowSilently` (active pass OR disabled rule), `false` if pause/block is needed! *(Preserves the 2-action fallback Shortcut cleanly.)*
  - **`OpenFrictionScreenIntent`** (`.foreground(.immediate)`): takes **only** `appName: String = "Binance"`, evaluates `PolicyEngine`, and presents the pause or blocked screen immediately.
  - **`EndAppSessionIntent`** (`title: "End App Session"`, `supportedModes = .background`, parameter `appName: String = "Binance"`): runs the close-segment + cancel-overtime-alert logic above.
  - **Debug deep link (`screenfriction://pause?app=...&hold=...&pass=...`):** if `hold`/`pass` query params are omitted, evaluates `PolicyEngine`; if explicitly provided, launches a preview/override pause with those values for quick manual testing.

#### 4. Exit Transitions (`AppExitCoordinator`)
- Updated `exitOnEnter(appName: String, launchURLString: String?) async`:
  1. If `launchURLString` parses to a valid `URL`:
     - For `http`/`https` schemes → `urlOpener.open(url, options: [.universalLinksOnly: true])`.
     - For custom app schemes (e.g. `instagram://`) → `urlOpener.open(url, options: [:])`.
     - If `open` returns `true` → done.
  2. Otherwise (or if `open` returns `false`) → fall back to `shortcuts://run-shortcut?name=ScreenFrictionReturn&input=text&text=enter:<SanitizedApp>`.
- Live **Cancel** (including dismissing a hard-blocked screen): light haptic + `NSSelectorFromString("suspend")` directly to Home Screen.

#### 5. Metrics Aggregator (`MetricsCalculator`)
Pure, `Sendable` struct taking `([UsageEvent], range: MetricsPeriod, anchorDate: Date, calendar: Calendar)`:
- **`MetricsPeriod`:** `.week` (7 calendar days ending on anchor day) | `.month` (30 calendar days ending on anchor day).
- **Outputs (`MetricsSummary`):**
  - `resistedCount`: count of `.resisted` + `.blockedByCap` + `.blockedBySchedule`.
  - `enteredCount`: count of `.entered` + `.emergencyEntered` (plus separate `emergencyCount`).
  - `resistanceRate: Double?` (`resisted / total`, `nil` when `total == 0`).
  - `activeDaysCount`: count of calendar days in range with at least 1 recorded event.
  - `daysWithinLimits`: purely event-derived — count of active days in range with `emergencyEntered == 0` (hitting `.blockedByCap` / `.blockedBySchedule` and staying out counts as respecting limits; zero-activity days are excluded; immune to retroactive config edits). Displayed as `"\(daysWithinLimits)/\(activeDaysCount)"`.
  - `estimatedMinutesUsed`: sum of `measuredDurationSeconds / 60` when present, else `passMinutesGranted` for entered events.
  - `dailySeries: [DailyMetricPoint]` (every calendar day in the 7d/30d window with `resisted`, `entered`, so chart bars never skip zero-activity days).
  - `perAppBreakdown: [AppMetricRow]` sorted descending by `(resisted + entered)`.

#### 6. SwiftUI Views (3-Tab Threshold Navigation + Enhanced `PauseView`)
- **Fullscreen Overlay (`PauseView`):** handles three states cleanly inside the exact Threshold ticket aesthetic:
  1. **Normal Pause (`HOLD · Xs` → `PASS · Y min`):** shows today's counter pill if capped (e.g. `Ingreso 2 de 3` or `Redes · 3 de 5`) and optional active strict schedule pill.
  2. **Emergency Pause (`EMERGENCIA · 60 s`):** amber/terracotta accent warning that daily cap was reached; after waiting, unlocks **"Entrar de emergencia (Y min) →"**.
  3. **Hard Blocked (`BLOQUEADO`):** terracotta status badge, clear reason headline (e.g. `"Cupo diario alcanzado (3/3)"` or `"Horario protegido: Trabajo"`), calm serif message (`"Volvés a tener cupo mañana."` / `"Disponible a las 18:00."`), and **only** the sage **"No entrar"** button (no enter CTA).
- **`MainTabView` (dark Threshold tab bar when no pause/block is active):**
  1. **Hoy (`TodayView`):** Threshold emblem + `SCREEN FRICTION`, active schedules pill if any schedule is currently enforcing, active passes ticket card (live `mm:ss` + **Revocar**), compact today card (*Frenados hoy*, *Ingresos hoy*), and **Probar pausa** (menu/button to preview any configured app without writing passes or metrics).
  2. **Reglas (`RulesView`):** Sections for **Apps** (`+` sheet with curated presets + custom name, full `AppRuleEditorView`), **Grupos** (`+` sheet with `GroupEditorView`), **Horarios** (`+` sheet with `ScheduleEditorView` supporting weekday pills + start/end pickers + scope + enforcement), and **Defaults y Avisos** (global defaults + notification permission status/button).
  3. **Métricas (`MetricsView`):** `Semana (7d)` / `Mes (30d)` segmented picker + `<` / `>` window navigation, summary Threshold ticket card, `Swift Charts` daily bar chart (`BarMark` sage for Frenados, terracotta for Ingresos), and per-app breakdown rows.

#### 7. File Layout (Extensions to Existing Repo)
- `ScreenFriction/Core/`:
  - Existing: `AppNameSanitizer.swift`, `PassStore.swift`, `CountdownModel.swift`, `Haptics.swift`, `AppExitCoordinator.swift`, `FrictionRouter.swift`
  - New: `DomainModels.swift`, `AppLaunchCatalog.swift`, `ConfigStore.swift`, `UsageLogStore.swift`, `PolicyEngine.swift`, `OvertimeNotificationManager.swift`, `MetricsCalculator.swift`
- `ScreenFriction/Intents/`:
  - Updated: `FrictionIntents.swift` (adds `EndAppSessionIntent` and wires `PolicyEngine` + `ConfigStore` + `UsageLogStore`)
- `ScreenFriction/UI/`:
  - Existing/Updated: `Theme.swift`, `ThresholdEmblem.swift`, `TicketCard.swift`, `PauseView.swift`
  - New: `MainTabView.swift`, `TodayView.swift` (replaces `HomeView.swift`), `RulesView.swift`, `AppRuleEditorView.swift`, `GroupEditorView.swift`, `ScheduleEditorView.swift`, `MetricsView.swift`
- `ScreenFrictionTests/`:
  - Existing updated + new suites: `ConfigStoreTests.swift`, `UsageLogStoreTests.swift`, `PolicyEngineTests.swift`, `OvertimeNotificationManagerTests.swift`, `MetricsCalculatorTests.swift`

---

## 6. Left to the Builder

- Exact SwiftUI form spacing, `TabView` dark tint styling, and `Swift Charts` axis/legend formatting within the Threshold palette.
- Exact Spanish micro-copy for editor field labels, empty states, and notification permission banners.
- Exact curated URL list details in `AppLaunchCatalog` (beyond Binance's verified `https://app.binance.com/`).
- Unit test fixtures and mock implementations for `UNUserNotificationCenter` wrapper and temporary-directory JSON persistence.
