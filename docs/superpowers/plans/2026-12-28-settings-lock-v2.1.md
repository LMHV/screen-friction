# ScreenFriction v2.1.0 Settings Lock (Modo Estricto) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add configurable Settings Lock (scheduled weekly window, delayed cooldown with explicit unlock activation, or both combined) enforcing Rule C (allowing new apps/groups/schedules while locking modifications/deletions/toggles of existing rules and defaults) plus add **Lemon Cash** (`https://lemon.me/app/`) to `AppLaunchCatalog`.

**Architecture:** Persist `SettingsLockConfig` inside `ScreenFrictionConfig` (`config.json`) with backwards-compatible `decodeIfPresent`, evaluate lock state purely in `SettingsLockEngine`, enforce Rule C at both `FrictionRouter` (single source of truth) and `RulesView`/`GroupEditorView`, schedule an optional local notification when a cooldown finishes, and verify everything with `XCTest` + unsigned `.ipa` CI on GitHub Actions `macos-latest`.

**Tech Stack:** Swift 6.0, SwiftUI, UserNotifications, Observation, XCTest, XcodeGen (`project.yml`), GitHub Actions (`macos-latest`).

**Spec:** [docs/superpowers/specs/2026-12-28-settings-lock-v2.1-design.md](../specs/2026-12-28-settings-lock-v2.1-design.md)

## Global Constraints

- **Platform & build:** `iOS 26.0`, Swift `6.0` (0 compiler warnings), portrait-only iPhone (`UIDeviceFamily: [1]`), bundle ID `com.lmhv.screenfriction`, version `2.1.0` (`CURRENT_PROJECT_VERSION: "4"`), single app target, zero external dependencies, zero paid entitlements.
- **Upgrade safety:** Existing v2.0.1 `config.json` files without `"settingsLock"` must decode without data loss (`settingsLock = SettingsLockConfig()`, disabled).
- **Threshold UI & localization:** Exact Threshold palette (`#11120E`, `#1C1E19`, `#9CAF88`, `#C87D66`, `#C9A762`, serif headings) and Spanish UI copy.
- **No local macOS toolchain:** Write `XCTest` before production Swift code per task; verify full `xcodegen generate`, `xcodebuild test` (iOS 26 Simulator), 0 warnings, and `ScreenFriction.ipa` (`2.1.0`) on GitHub Actions `macos-latest`.

## Review Focus

1. **Backwards-compatible `config.json` upgrade from v2.0.1** (JSON lacking `"settingsLock"`): must decode cleanly preserving all existing apps/groups/schedules/defaults with lock disabled. *(Task 1: `ConfigStoreTests`.)*
2. **Overnight weekly unlock windows & next-window calculation** (`23:00 → 01:00` Sun checked Mon `00:30` vs Sun `00:30`; `start == end` 24h; `nextScheduledWindowStart` crossing week boundary): must match `ProtectedSchedule`'s overnight math and compute the exact next opening date. *(Task 1: `SettingsLockEngineTests`.)*
3. **Cooldown state transitions without missed windows** (`locked` → `requestUnlock` → `pendingUnlockAt` → `cooldownReady` (still locked!) → explicit `activateCooldownUnlock` → `unlocked(until:)` → strict `now >= unlockedUntil` re-lock, plus early `lockNow()` and `cancelPendingUnlock()`): modifications must remain blocked during pending and ready-but-unactivated states. *(Task 1 & Task 2: `SettingsLockEngineTests`, `FrictionRouterTests`.)*
4. **Rule C enforcement without loopholes in `FrictionRouter`**: while locked, new app/group/schedule creation succeeds, new groups strip any member apps that already belong to another group (`groupID != nil`), edits/toggles/deletes of existing apps/groups/schedules and `saveDefaults`/`saveSettingsLock` are rejected, and `revokePass` still succeeds. *(Task 2: `FrictionRouterTests`.)*
5. **Cooldown local notification lifecycle & Lemon Cash catalog preset**: `requestSettingsUnlock` schedules `"screenfriction.settingslock.ready"` when authorized; `cancelPendingSettingsUnlock`/`lockSettingsNow` cancel it; `AppLaunchCatalog.preset(for: "Lemon Cash")?.launchURLString == "https://lemon.me/app/"`. *(Task 1 & Task 2: `OvertimeNotificationManagerTests`, `FrictionRouterTests`, `ConfigStoreTests`.)*

---

### Task 1: `SettingsLockConfig`, Lemon Cash Preset & Pure `SettingsLockEngine` + Tests

**Files:**
- Modify: `ScreenFriction/Core/DomainModels.swift`
- Modify: `ScreenFriction/Core/AppLaunchCatalog.swift`
- Create: `ScreenFriction/Core/SettingsLockEngine.swift`
- Modify: `ScreenFrictionTests/ConfigStoreTests.swift`
- Create: `ScreenFrictionTests/SettingsLockEngineTests.swift`

**Interfaces:**
- Produces:
  - `enum SettingsLockMode: String, Codable, CaseIterable, Identifiable, Equatable, Sendable` (`.scheduledWindow`, `.cooldown`, `.windowOrCooldown`)
  - `struct SettingsLockConfig: Codable, Equatable, Sendable` (`isEnabled: Bool = false`, `mode: SettingsLockMode = .scheduledWindow`, `weekdays: Set<Int> = [1]`, `startMinuteOfDay: Int = 10 * 60`, `endMinuteOfDay: Int = 12 * 60`, `cooldownDelayMinutes: Int = 60`, `unlockWindowMinutes: Int = 15`, `pendingUnlockAt: Date? = nil`, `unlockedUntil: Date? = nil`, `func normalized() -> SettingsLockConfig`, `var supportsScheduledWindow: Bool`, `var supportsCooldown: Bool`, `var isOvernight: Bool`)
  - `ScreenFrictionConfig`: adds `public var settingsLock: SettingsLockConfig = SettingsLockConfig()` with custom `init(from decoder: Decoder)` decoding `settingsLock` via `decodeIfPresent` defaulting to `SettingsLockConfig()`.
  - `AppLaunchCatalog.presets`: includes `AppPreset(displayName: "Lemon Cash", launchURLString: "https://lemon.me/app/")`.
  - `enum SettingsUnlockReason: Equatable, Sendable` (`.scheduledWindow(endsAt: Date?)`, `.cooldownWindow(until: Date)`)
  - `enum SettingsLockState: Equatable, Sendable` (`.disabled`, `.unlocked(reason: SettingsUnlockReason)`, `.cooldownReady`, `.locked(nextScheduledWindow: Date?, pendingUnlockAt: Date?)`, with `var isModificationAllowed: Bool`)
  - `enum SettingsLockEngine: Sendable`
    - `static func state(for lock: SettingsLockConfig, at now: Date, calendar: Calendar = .current) -> SettingsLockState`
    - `static func isInScheduledWindow(_ lock: SettingsLockConfig, at now: Date, calendar: Calendar = .current) -> Bool`
    - `static func currentScheduledWindowEnd(_ lock: SettingsLockConfig, at now: Date, calendar: Calendar = .current) -> Date?`
    - `static func nextScheduledWindowStart(_ lock: SettingsLockConfig, from now: Date, calendar: Calendar = .current) -> Date?`

- [ ] **Step 1: Write `SettingsLockEngineTests.swift` and add upgrade/catalog tests to `ConfigStoreTests.swift`**

Cover Review Focus #1, #2, #3, and #5:
- `ConfigStoreTests`: legacy v2.0.1 JSON (no `"settingsLock"` key, custom `"Lemon Cash"` rule) decodes cleanly with `settingsLock.isEnabled == false` and preserves `"Lemon Cash"`; `AppLaunchCatalog.preset(for: "Lemon Cash")?.launchURLString == "https://lemon.me/app/"`.
- `SettingsLockEngineTests`: disabled → `.disabled` (`isModificationAllowed == true`); scheduled window inside/outside including overnight (`23:00 → 01:00` Sun checked Mon `00:30` vs Sun `00:30`) and `start == end` 24h; `nextScheduledWindowStart` crossing week boundary; cooldown states (`locked` with `pendingUnlockAt == nil`, `locked` with future `pendingUnlockAt`, `cooldownReady` when `now >= pendingUnlockAt` with `isModificationAllowed == false`, `unlocked(.cooldownWindow)` while `now < unlockedUntil`, strict re-lock at `now == unlockedUntil`); `.windowOrCooldown` unlocked by either source.

- [ ] **Step 2: Update `DomainModels.swift`, `AppLaunchCatalog.swift`, and implement `SettingsLockEngine.swift`**

Implement all interfaces cleanly in Swift 6 strict concurrency.

- [ ] **Step 3: Commit**

```bash
git add ScreenFriction/Core/DomainModels.swift ScreenFriction/Core/AppLaunchCatalog.swift ScreenFriction/Core/SettingsLockEngine.swift ScreenFrictionTests/ConfigStoreTests.swift ScreenFrictionTests/SettingsLockEngineTests.swift
git commit -m "feat: add SettingsLockConfig, SettingsLockEngine, and Lemon Cash catalog preset with unit tests"
```

---

### Task 2: Cooldown Notification Support, `ConfigStore.updateSettingsLock` & Rule C Guards in `FrictionRouter` + Tests

**Files:**
- Modify: `ScreenFriction/Core/ConfigStore.swift`
- Modify: `ScreenFriction/Core/OvertimeNotificationManager.swift`
- Modify: `ScreenFriction/Core/FrictionRouter.swift`
- Modify: `ScreenFrictionTests/OvertimeNotificationManagerTests.swift`
- Modify: `ScreenFrictionTests/FrictionRouterTests.swift`

**Interfaces:**
- Consumes: `SettingsLockConfig`, `SettingsLockMode`, `SettingsLockState`, `SettingsLockEngine` (Task 1).
- Produces:
  - `ConfigStore.updateSettingsLock(_ lock: SettingsLockConfig)`
  - `OvertimeAlertScheduling` / `OvertimeNotificationManager`: adds `func scheduleSettingsUnlockReadyAlert(afterSeconds: TimeInterval) async` (ID `"screenfriction.settingslock.ready"`) and `func cancelSettingsUnlockReadyAlert()`.
  - `FrictionRouter`:
    - `func settingsLockState(at now: Date? = nil) -> SettingsLockState`
    - `func canModifyExistingRules(at now: Date? = nil) -> Bool`
    - `func saveSettingsLock(_ lock: SettingsLockConfig)` (permitted only when `canModifyExistingRules()`, clears stale cooldown timestamps when reconfigured)
    - `func requestSettingsUnlock() async` (when locked and lock `supportsCooldown`: sets `pendingUnlockAt = now + delay`, persists, bumps `configRevision`, schedules ready notification)
    - `func cancelPendingSettingsUnlock()` (clears `pendingUnlockAt`, cancels ready notification, bumps `configRevision`)
    - `func activateCooldownUnlock()` (when state is `.cooldownReady`: sets `unlockedUntil = now + unlockWindowMinutes * 60`, clears `pendingUnlockAt`, cancels notification, bumps `configRevision`)
    - `func lockSettingsNow()` (when unlocked via `.cooldownWindow`: clears `unlockedUntil` and `pendingUnlockAt`, cancels notification, bumps `configRevision`)
    - Rule C guards on `saveApp`, `deleteApp`, `saveGroup` (filters `memberAppIDs` to unassigned apps `groupID == nil` when locked!), `deleteGroup`, `saveSchedule`, `deleteSchedule`, `saveDefaults` — all returning silently when blocked by lock while allowing brand-new apps, brand-new groups (with unassigned members only), brand-new schedules, and `revokePass`.

- [ ] **Step 1: Add unit tests to `OvertimeNotificationManagerTests.swift` and `FrictionRouterTests.swift`**

Cover Review Focus #3, #4, and #5:
- `OvertimeNotificationManagerTests`: schedules/cancels `"screenfriction.settingslock.ready"` when authorized and no-ops when unauthorized or `<= 0`.
- `FrictionRouterTests`:
  - While locked under `.scheduledWindow`: `saveApp` allows adding brand-new `"Instagram"`, rejects editing/toggling existing `"Binance"`; `saveGroup` allows new group with unassigned `"Instagram"` and strips `"Binance"` if `"Binance"` already belongs to another group; `saveSchedule` allows new schedule and rejects editing existing schedule; `deleteApp`/`deleteGroup`/`deleteSchedule`/`saveDefaults`/`saveSettingsLock` are all rejected; `revokePass` still succeeds!
  - Full cooldown lifecycle: `requestSettingsUnlock()` sets `pendingUnlockAt` & schedules ready notification → `cancelPendingSettingsUnlock()` clears & cancels notification → re-request, advance clock past delay → state `.cooldownReady` (still rejects existing-rule edits!) → `activateCooldownUnlock()` → state `.unlocked(.cooldownWindow)` (now allows editing `"Binance"` and `saveSettingsLock`!) → `lockSettingsNow()` immediately re-locks and cancels notification.

- [ ] **Step 2: Update `ConfigStore.swift`, `OvertimeNotificationManager.swift`, and `FrictionRouter.swift`**

Implement all interfaces cleanly under Swift 6 strict concurrency.

- [ ] **Step 3: Commit**

```bash
git add ScreenFriction/Core/ConfigStore.swift ScreenFriction/Core/OvertimeNotificationManager.swift ScreenFriction/Core/FrictionRouter.swift ScreenFrictionTests/OvertimeNotificationManagerTests.swift ScreenFrictionTests/FrictionRouterTests.swift
git commit -m "feat: enforce Rule C settings lock guards and cooldown notification lifecycle in FrictionRouter"
```

---

### Task 3: `SettingsLockEditorView`, Live Lock Banner & Rule C UI in `RulesView` / `GroupEditorView`

**Files:**
- Create: `ScreenFriction/UI/SettingsLockEditorView.swift`
- Modify: `ScreenFriction/UI/GroupEditorView.swift`
- Modify: `ScreenFriction/UI/RulesView.swift`

**Interfaces:**
- Consumes: `SettingsLockConfig`, `SettingsLockMode`, `SettingsLockState`, `SettingsLockEngine`, `FrictionRouter` lock APIs (Tasks 1–2).
- Produces: Complete Threshold UI for configuring and interacting with **Bloqueo de configuración** inside **Reglas**.

- [ ] **Step 1: Create `SettingsLockEditorView.swift`**

Modal dark Threshold sheet for configuring `SettingsLockConfig`:
- Toggle `"Activar bloqueo de configuración"`
- Mode picker: **Ventana programada**, **Espera diferida**, **Ventana + Espera**
- When mode supports scheduled window: 7-day pills (`L M X J V S D`), `Desde`/`Hasta` `DatePicker`s with overnight hint
- When mode supports cooldown: quick preset chips (`15 min`, `1 h`, `6 h`, `24 h`) + stepper (`5 min...72 h`), plus unlock window duration stepper (`5...120 min`)
- Live preview footer summarizing when editing will be allowed
- Confirmation alert (`"¿Activar bloqueo ahora?"` with exact next-unlock summary) whenever saving would immediately lock settings at `Date()`.

- [ ] **Step 2: Update `GroupEditorView.swift` and `RulesView.swift`**

- `GroupEditorView.swift`: accept `isSettingsLocked: Bool = false`; when `isSettingsLocked == true` (new group while locked), filter selectable apps to `app.groupID == nil` with a calm note `"Con el bloqueo activo solo podés sumar apps sin grupo."`.
- `RulesView.swift`:
  - Add a live `TimelineView(.periodic(from: .now, by: 1.0))` **Bloqueo de configuración** banner card at the top of **Reglas**:
    - `.disabled`: compact card `"Modo estricto desactivado"` + `"Configurar"` button.
    - `.locked(nextScheduledWindow, pendingUnlockAt)`: terracotta lock badge, clear status (*"Bloqueado · Próxima ventana Dom 10:00"* and/or live countdown *"Disponible en 00:59:42"*), **"Solicitar edición"** button (if mode supports cooldown and no pending request) or **"Cancelar solicitud"** button (if pending), plus note *"Podés seguir agregando apps, grupos y horarios nuevos."*
    - `.cooldownReady`: ochre badge `"Desbloqueo listo"` + sage **"Desbloquear ahora (X min)"** CTA button.
    - `.unlocked(reason)`: sage badge `"Edición habilitada"` + remaining time / schedule end + **"Configurar"** and (when `.cooldownWindow`) **"Bloquear ahora"** button.
  - When `!canModify`:
    - Keep `+ Agregar` (apps) and `+ Nuevo` (groups, schedules) active!
    - Disable toggles on existing app/schedule rows, disable tapping existing rows/defaults/lock editor (showing subtle lock icon instead of chevron), and omit edit/delete `.contextMenu` on existing rows.

- [ ] **Step 3: Commit**

```bash
git add ScreenFriction/UI/SettingsLockEditorView.swift ScreenFriction/UI/GroupEditorView.swift ScreenFriction/UI/RulesView.swift
git commit -m "feat: add SettingsLockEditorView, live lock banner, and Rule C UI enforcement in RulesView"
```

---

### Task 4: Bump v2.1.0 (`4`), Update CI & Docs, Push & Verify Live on GitHub Actions (`macos-latest`)

**Files:**
- Modify: `project.yml`
- Modify: `.github/workflows/build-ipa.yml`
- Modify: `docs/ios-setup.md`
- Modify: `README.md`

**Interfaces:**
- Consumes: All v2.1.0 sources and tests (Tasks 1–3).
- Produces: Green GitHub Actions `macos-latest` run passing 100% of `XCTest` suites with 0 Swift warnings, `Info.plist [1] 2.1.0`, and fresh `ScreenFriction.ipa` downloaded locally to `/home/lucho/Projects/screen-friction/ScreenFriction.ipa`.

- [ ] **Step 1: Bump version to `2.1.0` (`4`) and update docs**

Update `MARKETING_VERSION: "2.1.0"`, `CURRENT_PROJECT_VERSION: "4"` in `project.yml`, update `.github/workflows/build-ipa.yml` version check to `"2.1.0"`, and document **Bloqueo de configuración (Modo Estricto)** and Lemon Cash preset in `docs/ios-setup.md` and `README.md`.

- [ ] **Step 2: Commit, push `main`, watch CI & download `ScreenFriction.ipa`**

```bash
git add project.yml .github/workflows/build-ipa.yml docs/ios-setup.md README.md
git commit -m "chore: bump ScreenFriction to v2.1.0 and document Settings Lock"
git push origin main
```

Watch GitHub Actions (`gh run list` / `gh run watch --exit-status`), verify exact test count + 0 Swift warnings + `Info.plist constraints verified: [1] 2.1.0`, and download `ScreenFriction.ipa` locally ready for `iloader`.
