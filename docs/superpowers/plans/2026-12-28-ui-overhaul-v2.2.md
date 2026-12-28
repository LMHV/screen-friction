# ScreenFriction v2.2.0 Visual Overhaul, Sliders, Light Theme, Limits & Reset Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Deliver a comprehensive UI & ergonomics upgrade for ScreenFriction: adaptive Light/Dark/System Threshold theme (including `PauseView` and `LaunchBackground`), slider-first duration/count controls (`ThresholdSliderRow`, `ThresholdStopSliderRow`) eliminating label/value wrapping, pure-SwiftUI 24h dual-thumb `TimeRangeSlider` (with overnight & 24h support) in `ScheduleEditorView` and `SettingsLockEditorView`, interactive `(i)` enforcement guide in `ScheduleEditorView`, updated limits (`300 s` step, `600 s` max/emergency/strict hold, `60 min` pass/overtime, `100` daily cap), `"Revocar todos"` in `TodayView`, `"Probar pausa"` + Appearance + Activity Reset in `RulesView` & `MetricsView` (respecting Modo Estricto), Universal Link fallback for legacy rules (`Lemon Cash`), and fast prebuilt `XcodeGen 2.49.1` CI.

**Architecture:** Extend `ScreenFrictionConfig` with leniently decoded `appearance: AppAppearance = .system`, update domain bounds and normalization uniformly across `DomainModels`, `CountdownModel`, `PassStore`, `UsageLogStore`, `PolicyEngine`, and `FrictionRouter`, migrate all 16 `ThresholdTheme` colors to WCAG-verified adaptive Light/Dark dynamic `UIColor` tokens, extract `ThresholdSliderRow`, `ThresholdStopSliderRow`, and `TimeRangeSlider` (+ pure `TimeRangeSliderMath`) into `ThresholdControls.swift`, propagate `appearance.colorScheme` through `ScreenFrictionApp` and every modal sheet, and verify 100% of `XCTest` suites + 0 Swift warnings + `ScreenFriction.ipa` (`2.2.0`) on GitHub Actions `macos-26-intel`.

**Tech Stack:** Swift 6.0, SwiftUI, UIKit (`UIColor` dynamic provider), Swift Charts, UserNotifications, Observation, XCTest, XcodeGen (`project.yml`), GitHub Actions (`macos-26-intel`).

**Spec:** [docs/superpowers/specs/2026-12-28-ui-overhaul-v2.2-design.md](../specs/2026-12-28-ui-overhaul-v2.2-design.md)

## Global Constraints

- **Platform & build:** `iOS 26.0`, Swift `6.0` (0 compiler warnings), portrait-only iPhone (`UIDeviceFamily: [1]`), NO forced `UIUserInterfaceStyle` in `Info.plist`, bundle ID `com.lmhv.screenfriction`, version `2.2.0` (`CURRENT_PROJECT_VERSION: "5"`), single app target, zero external dependencies, zero paid entitlements.
- **Upgrade safety:** Legacy `v2.0.1` / `v2.1.0` `config.json` files lacking `"appearance"` or carrying unknown strings must decode cleanly to `.system` without resetting `config.json`; legacy `passMinutes`/`overtimeAlertMinutes > 60` must normalize cleanly to `60` across models, editors, display, and runtime paths.
- **Modo Estricto (Rule C) invariants:** `saveAppearance` and `revokeAllPasses` remain allowed while locked; `resetStoredActivityData` MUST be rejected (`return false`) while locked so daily entry caps cannot be bypassed.
- **No local macOS toolchain:** Write `XCTest` updates before production Swift changes per task; verify full `xcodegen generate`, `xcodebuild test` (iOS 26 Simulator), 0 warnings, and `ScreenFriction.ipa` (`2.2.0`) on GitHub Actions `macos-26-intel`.

## Review Focus

1. **Backwards-compatible `config.json` decode & limit clamping (`300s`/`600s`/`60m`/`100`)**: missing or unknown `"appearance"` decodes to `.system` without data loss; legacy `passMinutes`/`overtimeAlertMinutes == 120` clamps to `60` in models, `PolicyEngine`, `FrictionRouter` (`handleDeepLink`, `handleSilentAppOpen`), `RulesView`, and editors; `600s` holds work end-to-end without premature `180s` truncation. *(Task 1 & Task 3: `ConfigStoreTests`, `CountdownModelTests`, `PassStoreTests`, `PolicyEngineTests`.)*
2. **Activity reset & bulk revoke under Modo Estricto**: `revokeAllPasses()` clears all passes + active sessions (including orphaned active sessions) and cancels all overtime alerts even while locked; `resetStoredActivityData()` wipes `events.json` + passes + overtime alerts while preserving every rule/group/schedule/default/settingsLock/appearance when unlocked, and returns `false` without mutating anything when locked; `saveAppearance` always succeeds. *(Task 1 & Task 4: `PassStoreTests`, `UsageLogStoreTests`, `FrictionRouterTests`.)*
3. **Adaptive Light/Dark palette & live color-scheme propagation**: all 16 `ThresholdTheme` tokens + `LaunchBackground.colorset` + `TicketCard` shadow + `ThresholdEmblem` (`Canvas` reading `@Environment(\.colorScheme)`) render cleanly in Light & Dark modes with WCAG contrast; `ScreenFrictionApp` and all 5 modal sheets respect `appearance.colorScheme` with no hardcoded `.preferredColorScheme(.dark)` or `UIUserInterfaceStyle: Dark`. *(Task 2, Task 3, Task 5.)*
4. **`TimeRangeSlider` & `TimeRangeSliderMath` safety**: fraction snapping stays in `0...1425` (never wrapping `1440 -> 0`), dragging one thumb onto the other skips `start == end` so 24h mode cannot be triggered accidentally during drag, `"Todo el día (24 h)"` toggle sets/restores range cleanly, and overnight (`start > end`) paints both `[start...1440]` and `[0...end]` segments. *(Task 2 & Task 3: `TimeRangeSliderMathTests`.)*
5. **Legacy Universal Link fallback & fast CI**: existing `"Lemon Cash"` rule with `launchURLString == nil` resolves `"https://lemon.me/app/"` in `PolicyEngine.evaluate`; `.github/workflows/build-ipa.yml` installs pinned `XcodeGen 2.49.1` via `xcodegen.zip` (`install.sh` with `SettingPresets`) and verifies `2.2.0` + no `UIUserInterfaceStyle`. *(Task 1 & Task 5: `PolicyEngineTests`, CI logs.)*

---

### Task 1: Updated Limits, `AppAppearance`, Activity Reset / Bulk Revoke, Legacy URL Fallback & Tests

**Files:**
- Modify: `ScreenFriction/Core/DomainModels.swift`
- Modify: `ScreenFriction/Core/CountdownModel.swift`
- Modify: `ScreenFriction/Core/PassStore.swift`
- Modify: `ScreenFriction/Core/UsageLogStore.swift`
- Modify: `ScreenFriction/Core/ConfigStore.swift`
- Modify: `ScreenFriction/Core/PolicyEngine.swift`
- Modify: `ScreenFriction/Core/FrictionRouter.swift`
- Modify: `ScreenFrictionTests/CountdownModelTests.swift`
- Modify: `ScreenFrictionTests/PassStoreTests.swift`
- Modify: `ScreenFrictionTests/ConfigStoreTests.swift`
- Modify: `ScreenFrictionTests/PolicyEngineTests.swift`
- Modify: `ScreenFrictionTests/UsageLogStoreTests.swift`
- Modify: `ScreenFrictionTests/FrictionRouterTests.swift`

**Interfaces:**
- Produces:
  - `public enum AppAppearance: String, Codable, CaseIterable, Identifiable, Equatable, Sendable` (`.system`, `.light`, `.dark`, with `var label: String`)
  - `ScreenFrictionConfig.appearance: AppAppearance = .system` (leniently decoded in `init(from:)` via `decodeIfPresent(String.self).flatMap(AppAppearance.init(rawValue:)) ?? .system`)
  - Updated limits: `CountdownModel.maxHoldSeconds = 600`, `CapBehavior.maxEmergencySeconds = 600`, `ScheduleEnforcement.maxStrictHoldSeconds = 600`, `PassStore.maxPassMinutes = 60`, `progressiveStepSeconds` `0...300`, `maxHoldSeconds` `base...600`, `dailyEntryLimit` `1...100`.
  - `ConfigStore.updateAppearance(_ appearance: AppAppearance)`
  - `@discardableResult PassStore.revokeAllPasses() -> [String]`
  - `@discardableResult UsageLogStore.clearAllActiveSessions() -> [String]`
  - `@discardableResult UsageLogStore.resetAll() -> [String]`
  - `PolicyEngine.evaluate`: `launchURLString` falls back to `AppLaunchCatalog.preset(for: resolvedRule.displayName)?.launchURLString` when `resolvedRule.launchURLString == nil`.
  - `FrictionRouter`:
    - `func saveAppearance(_ appearance: AppAppearance)` (always allowed)
    - `func revokeAllPasses()` (always allowed; revokes passes, clears all active sessions, cancels overtime alerts for union of keys, bumps `passesRevision`)
    - `@discardableResult func resetStoredActivityData() -> Bool` (requires `canModifyExistingRules()`; clears `UsageLogStore` + `PassStore` + overtime alerts for affected keys without touching `config.json` or settings-lock alerts; bumps `metricsRevision` + `passesRevision`)
    - Normalizes `overtimeAlertMinutes` via `PassStore.clampMinutes` in `handleDeepLink` and `handleSilentAppOpen`.

- [ ] **Step 1: Update & add unit tests across all 6 core test suites first (TDD)**
- [ ] **Step 2: Implement core model, store, engine, and router changes in Swift 6**
- [ ] **Step 3: Commit**

```bash
git add ScreenFriction/Core/DomainModels.swift ScreenFriction/Core/CountdownModel.swift ScreenFriction/Core/PassStore.swift ScreenFriction/Core/UsageLogStore.swift ScreenFriction/Core/ConfigStore.swift ScreenFriction/Core/PolicyEngine.swift ScreenFriction/Core/FrictionRouter.swift ScreenFrictionTests/CountdownModelTests.swift ScreenFrictionTests/PassStoreTests.swift ScreenFrictionTests/ConfigStoreTests.swift ScreenFrictionTests/PolicyEngineTests.swift ScreenFrictionTests/UsageLogStoreTests.swift ScreenFrictionTests/FrictionRouterTests.swift
git commit -m "feat: add AppAppearance, update v2.2 limits, activity reset, bulk revoke, and legacy URL fallback"
```

---

### Task 2: Adaptive Light/Dark `ThresholdTheme`, `LaunchBackground`, `ThresholdControls` & Math Tests

**Files:**
- Modify: `ScreenFriction/UI/Theme.swift`
- Modify: `ScreenFriction/UI/TicketCard.swift`
- Modify: `ScreenFriction/UI/ThresholdEmblem.swift`
- Modify: `ScreenFriction/Resources/Assets.xcassets/LaunchBackground.colorset/Contents.json`
- Modify: `ScreenFriction/App/ScreenFrictionApp.swift`
- Create: `ScreenFriction/UI/ThresholdControls.swift`
- Create: `ScreenFrictionTests/TimeRangeSliderMathTests.swift`

**Interfaces:**
- Consumes: `AppAppearance`, `ThresholdFormatting` (Task 1).
- Produces:
  - `AppAppearance.colorScheme: ColorScheme?` extension in `Theme.swift` (`.system -> nil`, `.light -> .light`, `.dark -> .dark`).
  - Adaptive Light/Dark tokens for all 16 colors in `ThresholdTheme` (`import UIKit`).
  - `ThresholdFormatting.durationSeconds(_ seconds: Int) -> String` (`0 s`, `45 s`, `1 min`, `1 min 30 s`, `5 min`, `10 min`) and `ThresholdFormatting.countdownDisplay(seconds: Int) -> String` (`09` when `< 60`, `MM:SS` when `>= 60`).
  - `TimeRangeSliderMath` (`enum`, `Sendable`): `maxSliderMinute = 1425`, `snapMinute(_:stepMinutes:)`, `minute(forFraction:stepMinutes:)`, `fraction(forMinute:)`, `resolvedDraggedMinute(candidate:otherMinute:stepMinutes:)`, `segments(startMinute:endMinute:) -> [ClosedRange<Double>]`.
  - `ThresholdSliderRow`: label left + non-wrapping `.monospacedDigit()` value badge right + `Slider` below (clamping setter defensively).
  - `ThresholdStopSliderRow`: discrete stop array mapped to integer index slider (used for `cooldownDelayMinutes` `5m...72h`).
  - `TimeRangeSlider`: linear `00:00–24:00` dual-thumb slider with overnight dual-segment fill, `"Todo el día (24 h)"` toggle preserving prior range, nearest-thumb + drag-direction tie breaking, `minimumDistance: 6`, and VoiceOver adjustable actions.
  - Adaptive `TicketCard` shadow, `@Environment(\.colorScheme)`-aware `ThresholdEmblem`, Light+Dark `LaunchBackground.colorset`, and dynamic `.preferredColorScheme` in `ScreenFrictionApp`.

- [ ] **Step 1: Write `TimeRangeSliderMathTests.swift` covering snapping, anti-collision, overnight segments, 24h mode, and duration/countdown formatting**
- [ ] **Step 2: Update `Theme.swift`, `TicketCard.swift`, `ThresholdEmblem.swift`, `LaunchBackground.colorset`, `ScreenFrictionApp.swift`, and create `ThresholdControls.swift`**
- [ ] **Step 3: Commit**

```bash
git add ScreenFriction/UI/Theme.swift ScreenFriction/UI/TicketCard.swift ScreenFriction/UI/ThresholdEmblem.swift ScreenFriction/UI/ThresholdControls.swift ScreenFriction/Resources/Assets.xcassets/LaunchBackground.colorset/Contents.json ScreenFriction/App/ScreenFrictionApp.swift ScreenFrictionTests/TimeRangeSliderMathTests.swift
git commit -m "feat: add adaptive Light/Dark ThresholdTheme, ThresholdSliderRow, and dual-thumb TimeRangeSlider"
```

---

### Task 3: Editor Overhaul — Sliders, `TimeRangeSlider`, `(i)` Mode Info & Normalized Legacy Values

**Files:**
- Modify: `ScreenFriction/UI/AppRuleEditorView.swift`
- Modify: `ScreenFriction/UI/GroupEditorView.swift`
- Modify: `ScreenFriction/UI/ScheduleEditorView.swift`
- Modify: `ScreenFriction/UI/SettingsLockEditorView.swift`

**Interfaces:**
- Consumes: `ThresholdSliderRow`, `ThresholdStopSliderRow`, `TimeRangeSlider`, `AppAppearance.colorScheme`, `ThresholdFormatting.durationSeconds` (Tasks 1–2).
- Produces:
  - All 4 editors accept `appearance: AppAppearance = .system` and replace hardcoded `.preferredColorScheme(.dark)` with `.preferredColorScheme(appearance.colorScheme)`.
  - All 4 editors normalize incoming existing models via `.normalized()` before seeding `@State` (so legacy `passMinutes == 120` initializes safely at `60`).
  - `AppRuleEditorView`: replaces all 6 steppers with `ThresholdSliderRow` using updated limits (`1...120 s` base, `0...300 s` step, `base...600 s` max hold, `1...60 min` pass, `1...100` daily limit, `10...600 s` emergency hold, `1...60 min` overtime alert).
  - `GroupEditorView`: replaces daily limit (`1...100`) and emergency hold (`10...600 s`) steppers with `ThresholdSliderRow`.
  - `ScheduleEditorView`: stores `startMinute`/`endMinute` directly, replaces `DatePicker`s with `TimeRangeSlider`, replaces strict hold stepper (`5...600 s`) with `ThresholdSliderRow`, and adds interactive `(i)` `.buttonStyle(.plain)` info disclosure below the `Bloqueo total` / `Pausa estricta` picker explaining both modes.
  - `SettingsLockEditorView`: stores `startMinute`/`endMinute` directly, replaces `DatePicker`s with `TimeRangeSlider`, replaces cooldown stepper with `ThresholdStopSliderRow` (`5m...72h`, 20 stops) alongside quick chips (`15m`, `1h`, `6h`, `24h`), and replaces unlock window stepper (`5...120 min`) with `ThresholdSliderRow`.

- [ ] **Step 1: Update `AppRuleEditorView.swift`, `GroupEditorView.swift`, `ScheduleEditorView.swift`, and `SettingsLockEditorView.swift`**
- [ ] **Step 2: Commit**

```bash
git add ScreenFriction/UI/AppRuleEditorView.swift ScreenFriction/UI/GroupEditorView.swift ScreenFriction/UI/ScheduleEditorView.swift ScreenFriction/UI/SettingsLockEditorView.swift
git commit -m "feat: upgrade all rule editors to sliders, dual-thumb TimeRangeSlider, mode info, and adaptive theme"
```

---

### Task 4: `TodayView` (`"Revocar todos"`), `RulesView` (Tools, Theme, Reset), `MetricsView` (Live Reset) & `PauseView` (`MM:SS`)

**Files:**
- Modify: `ScreenFriction/UI/TodayView.swift`
- Modify: `ScreenFriction/UI/RulesView.swift`
- Modify: `ScreenFriction/UI/MetricsView.swift`
- Modify: `ScreenFriction/UI/PauseView.swift`

**Interfaces:**
- Consumes: `router.revokeAllPasses()`, `router.saveAppearance(_:)`, `router.resetStoredActivityData()`, `ThresholdSliderRow`, `ThresholdFormatting.durationSeconds`, `ThresholdFormatting.countdownDisplay` (Tasks 1–3).
- Produces:
  - `TodayView`: bottom `TicketCard` button is `"Revocar todos"` (or `"Revocar todos (N)"` when `passes.count > 1`), active when `!passes.isEmpty` and disabled/muted when empty; removes unused `apps` param from `passesTicket`; anti-wrap audit on active schedule pill and today counters.
  - `RulesView`:
    - Normalizes `app` display values in `appSubtitle` (showing `durationSeconds` and clamped `passMinutes`/`overtimeAlertMinutes`) and shows `"Todo el día (24 h)"` when `schedule.startMinuteOfDay == schedule.endMinuteOfDay` plus `durationSeconds` for strict holds.
    - Bottom section **Herramientas y apariencia** adds:
      - `Apariencia` segmented picker (`Sistema` / `Claro` / `Oscuro`, always enabled).
      - `Probar pausa` control/menu (with `apps.isEmpty` fallback to `AppNameSanitizer.defaultAppName`, always enabled).
      - `Restablecer datos` destructive button (disabled with lock icon when `!canModify`, shows confirmation alert + locked-rejection alert if lock engages mid-confirmation).
    - `GlobalDefaultsEditorSheet` upgraded to `ThresholdSliderRow` with new limits and `appearance.colorScheme`; passes `config.appearance` to all presented sheets.
  - `MetricsView`: observes `router.configRevision` (plus live `TimelineView` when `config.settingsLock.isEnabled`), adds toolbar reset button disabled when locked, confirmation alert + locked-rejection alert if lock activates mid-confirmation, and anti-wrap modifiers on footer stats.
  - `PauseView`: displays `ThresholdFormatting.countdownDisplay(seconds: snapshot.remainingSeconds)` with `.lineLimit(1).minimumScaleFactor(0.75)` and `durationSeconds` in status/button labels; ensures header/context pills never wrap awkwardly.

- [ ] **Step 1: Update `TodayView.swift`, `RulesView.swift`, `MetricsView.swift`, and `PauseView.swift`**
- [ ] **Step 2: Commit**

```bash
git add ScreenFriction/UI/TodayView.swift ScreenFriction/UI/RulesView.swift ScreenFriction/UI/MetricsView.swift ScreenFriction/UI/PauseView.swift
git commit -m "feat: add Revocar todos, Light mode switcher, activity reset, Tools section, and MM:SS countdown polish"
```

---

### Task 5: Bump `v2.2.0` (`5`), Remove Forced Dark `Info.plist`, Prebuilt `XcodeGen 2.49.1` Fast CI & Live Verification

**Files:**
- Modify: `project.yml`
- Modify: `.github/workflows/build-ipa.yml`
- Modify: `docs/ios-setup.md`
- Modify: `README.md`

**Interfaces:**
- Consumes: All v2.2.0 sources & tests (Tasks 1–4).
- Produces: Green GitHub Actions `macos-26-intel` run using fast prebuilt `XcodeGen 2.49.1`, passing 100% of `XCTest` suites with 0 Swift warnings, `Info.plist [1] 2.2.0` without forced `UIUserInterfaceStyle`, and fresh `ScreenFriction.ipa` downloaded locally to `/home/lucho/Projects/screen-friction/ScreenFriction.ipa`.

- [ ] **Step 1: Update `project.yml`, `.github/workflows/build-ipa.yml`, `docs/ios-setup.md`, and `README.md`**
- [ ] **Step 2: Commit, push `main`, watch CI, inspect full logs, run final whole-branch review, and download `ScreenFriction.ipa`**

```bash
git add project.yml .github/workflows/build-ipa.yml docs/ios-setup.md README.md
git commit -m "chore: bump ScreenFriction to v2.2.0, enable fast prebuilt XcodeGen CI, and update docs"
git push origin main
```
