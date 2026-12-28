# `screen-friction` — v2.1.0 Settings Lock (Modo Estricto) Design (Short)

**Date:** 2026-12-28  
**Repo:** `/home/lucho/Projects/screen-friction` (`https://github.com/LMHV/screen-friction`)  
**Size:** Small change (focused addition on top of v2.0.1 Threshold Suite)

---

## 1. Intent & Why

Add an optional **Settings Lock (Modo Estricto)** inside ScreenFriction so existing rules, groups, schedules, and defaults cannot be loosened, toggled off, or deleted on impulse — only edited during a user-configured **scheduled weekly window** (e.g., Sundays 10:00–12:00) and/or after an intentional **delayed cooldown** (e.g., wait 1–24 hours), while still allowing the user to **add new protections** at any time. Also add **Lemon Cash** (`https://lemon.me/app/`) to `AppLaunchCatalog` so it opens directly without calling `ScreenFrictionReturn`.

---

## 2. Goals, Non-Goals & Anti-Goals

- **Goals:**
  - Support three selectable lock modes: **Ventana programada** (weekday(s) + time range, supporting overnight windows), **Espera diferida (cooldown)**, or **Ventana + Cooldown juntos**.
  - Enforce **Rule C** in both UI and `FrictionRouter`: while locked, the user may create **new** apps, **new** groups (using only unassigned apps so existing stricter groups cannot be bypassed), and **new** schedules, and may still revoke passes in *Hoy*, preview pauses, and view *Métricas* — but cannot edit, toggle, or delete existing apps/groups/schedules, edit global defaults, or modify/disable the lock itself.
  - Prevent accidental self-lockout and missed cooldown windows: show a clear confirmation alert before activating a lock that takes effect immediately, use explicit cooldown activation once the wait completes (*"Desbloquear ahora (15 min)"*), and allow **"Bloquear ahora"** early when done editing.
  - Preserve 100% backwards compatibility with existing `config.json` on device (`decodeIfPresent` defaulting to lock disabled).
  - Add `Lemon Cash` → `https://lemon.me/app/` (verified live against `lemon.me`'s AASA) to `AppLaunchCatalog`.
- **Non-Goals:**
  - Anti-clock-tampering via `systemUptime` / remote time server (rejected in Approach 2).
  - PIN/password lock or biometric gate.
- **Anti-Goals:**
  - Wiping existing `config.json` rules on upgrade from v2.0.1.
  - Allowing new-group creation while locked to reassign an app out of an existing stricter group.
  - Auto-expiring a 24h cooldown unlock window before the user actually opens the app.

---

## 3. Constraints

- Same single-target iOS 26.0 / Swift 6.0 / zero third-party packages / zero paid entitlements constraints as v2.0.1.
- Version bump to `2.1.0` (`CURRENT_PROJECT_VERSION: "4"`) in `project.yml` and `.github/workflows/build-ipa.yml`.

---

## 4. Approaches Considered

1. **Approach 1 (Selected) — `SettingsLockConfig` in `config.json` + pure `SettingsLockEngine`:**
   - Persists lock settings and cooldown timestamps atomically inside `config.json`, evaluates lock state purely from `(config, now, calendar)`, and enforces Rule C in both `FrictionRouter` and `RulesView`.
   - *Tradeoff:* Uses local wall-clock `Date()` (manually advancing iOS system clock would unlock it), in exchange for simplicity, reboot resilience, and 100% deterministic `XCTest` coverage.
2. **Approach 2 (Not selected) — Wall-clock + `systemUptime` anti-tamper anchor:**
   - Adds reboot-recovery complexity and still cannot protect calendar-based weekly windows.

---

## 5. Design & Decisions (Agent Calls for Review)

- **`SettingsLockMode` & `SettingsLockConfig`** (in `DomainModels.swift`, backwards-compatible `decodeIfPresent` in `ScreenFrictionConfig`):
  - `isEnabled: Bool = false`
  - `mode: SettingsLockMode = .scheduledWindow` (`.scheduledWindow` | `.cooldown` | `.windowOrCooldown`)
  - `weekdays: Set<Int> = [1]` (default Sunday `1`, valid `1...7`)
  - `startMinuteOfDay: Int = 10 * 60`, `endMinuteOfDay: Int = 12 * 60` (overnight supported identically to `ProtectedSchedule`)
  - `cooldownDelayMinutes: Int = 60` (clamped `5...4320`, i.e., 5 min to 72 h)
  - `unlockWindowMinutes: Int = 15` (clamped `5...120`)
  - `pendingUnlockAt: Date? = nil` (set when user taps *"Solicitar edición"*)
  - `unlockedUntil: Date? = nil` (set when user taps *"Desbloquear ahora"* after cooldown completes)
- **Pure `SettingsLockEngine`:**
  - `SettingsLockState`: `.disabled`, `.unlocked(reason: UnlockReason)` (`.scheduledWindow(endsAt: Date?)` | `.cooldownWindow(until: Date)`), `.cooldownReady`, `.locked(nextScheduledWindow: Date?, pendingUnlockAt: Date?)`.
  - `isModificationAllowed`: `true` iff `.disabled` or `.unlocked`.
  - `nextScheduledWindowStart(from:calendar:) -> Date?` finds the next opening within the upcoming 8 days for clear UI display (e.g. `"Dom 10:00"`).
- **Cooldown lifecycle & optional local notification:**
  - While locked in `.cooldown` or `.windowOrCooldown`: **"Solicitar edición"** sets `pendingUnlockAt = now + delay` and schedules an optional local notification (`"screenfriction.settingslock.ready"`) if notifications are authorized; **"Cancelar solicitud"** clears `pendingUnlockAt` and cancels the notification.
  - Once `now >= pendingUnlockAt`: state becomes `.cooldownReady` → banner offers sage **"Desbloquear ahora (X min)"** (never misses the window!) → sets `unlockedUntil = now + unlockWindowMinutes * 60`, clears `pendingUnlockAt`.
  - While in `.cooldownWindow`: banner offers **"Bloquear ahora"** to re-lock immediately once done editing.
- **Rule C enforcement in `FrictionRouter`:**
  - When `!isModificationAllowed`:
    - `saveApp`: permitted **only** when `passKey` does not already exist in `config.apps` (new app); existing apps rejected.
    - `saveGroup`: permitted **only** when `group.id` does not exist in `config.groups` (new group), filtering `memberAppIDs` to apps with `groupID == nil` (prevents stealing apps from stricter groups).
    - `saveSchedule`: permitted **only** when `schedule.id` does not exist in `config.schedules` (new schedule).
    - `deleteApp`, `deleteGroup`, `deleteSchedule`, `saveDefaults`, `saveSettingsLock`: rejected while locked.
- **UI (`RulesView` + `SettingsLockEditorView`):**
  - Compact Threshold status banner at the top of **Reglas** (when enabled, live-updating via `TimelineView` for cooldown countdown / unlock remaining time; when unlocked/disabled, tappable to configure `SettingsLockEditorView`).
  - Existing rows disable their toggles, hide `.contextMenu` edit/delete, and tapping opens read-only lock feedback (or disabled controls) while `+ Agregar` / `+ Nuevo` remain active (with `GroupEditorView` only showing unassigned apps when locked).
  - Confirmation dialog when activating a lock that immediately enters `.locked`.
- **`AppLaunchCatalog`:** Add `AppPreset(displayName: "Lemon Cash", launchURLString: "https://lemon.me/app/")`.

---

## 6. Left to the Builder

Exact Threshold banner layout, Spanish wording for lock confirmation alert and cooldown presets (`15 min`, `1 h`, `6 h`, `24 h`, custom stepper), and `XCTest` fixtures.
