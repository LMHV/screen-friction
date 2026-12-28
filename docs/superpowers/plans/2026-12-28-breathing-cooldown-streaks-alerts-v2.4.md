# ScreenFriction v2.4.0 Implementation Plan

> **For agentic workers:** Native execution directly on `main` in `/home/lucho/Projects/screen-friction`. Pure Swift 6 + SwiftUI + iOS 26 `AppIntents` + `Swift Charts`, zero external dependencies, `$0/yr` free sideloading via `macos-26-intel` GitHub Actions + `iloader`.

**Goal:** Ship four cohesive improvements in `v2.4.0` (build `7`):
1. Visually elevated **guided breathing + tactile haptics** on `PauseView` (keeping the existing `TicketCard`, countdown, progress bar, prompt, and action buttons).
2. **Per-app cooldown between entries** (Option A: starts when pass expires or on early close/revoke, hard-blocks the app with live remaining timer until cooldown finishes).
3. **Streaks & interactive monthly calendar** in `MetricsView` (plus streak pill in `TodayView`).
4. **High-visibility overtime notifications**: foreground `UNUserNotificationCenterDelegate`, interactive banner actions (`Salir ahora` / `Recordar en 5 min`), repeating follow-up nudges (`+3, +6, +9 min`), iOS banner-style diagnostics (Persistent vs Temporary + Focus guidance), and a 3-second live test button in `Ajustes`.

---

## Chunk 1: Core Models, Cooldowns, Breathing, Haptics, Streaks & Notification Engine
- `ScreenFriction/Core/BreathingModel.swift`: 4s inhale / 2s hold / 4s exhale deterministic cycle (`BreathingPhase`, `BreathingSnapshot`, cosine-eased `expansion`, monotonic `phaseIndex`).
- `ScreenFriction/Core/Haptics.swift`: `playBreathingCue(for:)` alongside existing haptics.
- `ScreenFriction/Core/DomainModels.swift`: backwards-compatible `cooldownMinutes` (`0...240`) on `AppRule` & `GlobalRuleDefaults`, `guidedBreathingEnabled` (`true`) & `repeatOvertimeAlerts` (`true`) on `ScreenFrictionConfig`, and `UsageEventKind.blockedByCooldown`.
- `ScreenFriction/Core/ConfigStore.swift`: preserve `cooldownMinutes` in `upsertApp`, add `updateGuidedBreathingEnabled(_:)` & `updateRepeatOvertimeAlerts(_:)`.
- `ScreenFriction/Core/PassStore.swift`: persist `cooldownMinutes` on active passes and `ActiveCooldown` entries (`<storageKey>.cooldowns`), handling natural pass expiry, `EndAppSession` early-close adjustment, silent reopen restoration, early revoke transition, and full reset.
- `ScreenFriction/Core/PolicyEngine.swift`: `BlockedReason.cooldown(until:)` enforced after hard-block schedules/caps and before emergency/normal pauses.
- `ScreenFriction/Core/MetricsCalculator.swift`: `StreakSummary`, `CalendarDayStatus`, `MonthlyCalendarDay`, `MonthlyCalendarData` (0-opening tracked days keep streaks alive; `.emergencyEntered` breaks streaks).
- `ScreenFriction/Core/OvertimeNotificationManager.swift`: `NotificationDiagnostics`, `NotificationBannerStyle`, `ScreenFrictionNotificationDelegate` (foreground banner + quick actions), repeating follow-up scheduling/cancellation, and 3 s live test banner.
- `ScreenFriction/Core/FrictionRouter.swift`: wire cooldown lifecycle, breathing phase haptic deduplication, streak/calendar queries, notification diagnostics/test/actions, and Rule C invariants.

## Chunk 2: UI Upgrades
- `ScreenFriction/App/ScreenFrictionApp.swift`: install `ScreenFrictionNotificationDelegate` at launch.
- `ScreenFriction/UI/Theme.swift`: `ThresholdFormatting.durationMinutes(_:)` and cooldown segment in `defaultsSummary(for:)`.
- `ScreenFriction/UI/ThresholdEmblem.swift`: `ThresholdBreathingAura` concentric organic halo + radial wash + shimmer ring synced to `BreathingSnapshot.expansion` and respecting `Reduce Motion`.
- `ScreenFriction/UI/PauseView.swift`: integrate `ThresholdBreathingAura`, phase cue pill (`Inhalá` / `Sostené` / `Exhalá`), haptic callback, and live ticking `.cooldown(until:)` view in `HardBlockedContentView`.
- `ScreenFriction/UI/MonthlyCalendarCard.swift`: Monday-first 7-column calendar grid, streak header, month switcher, tappable day detail summary, and legend.
- `ScreenFriction/UI/MetricsView.swift`: render `MonthlyCalendarCard` with independent month navigation.
- `ScreenFriction/UI/TodayView.swift`: streak pill in `RESUMEN DE HOY` + `EN ENFRIAMIENTO` live card when cooldowns are active.
- `ScreenFriction/UI/RulesView.swift`, `AppRuleEditorView.swift`, `GlobalDefaultsEditorView.swift`: per-app and global default cooldown slider (`0` to `4 h` stops) and subtitle indicator.
- `ScreenFriction/UI/SettingsView.swift`: guided breathing toggle, repeating alerts toggle, live iOS banner/Focus diagnostics callout, and `"Probar aviso (3 s)"` button.

## Chunk 3: Tests, Version, Docs, Review & CI Verification
- Unit tests across `BreathingModelTests`, `PolicyEngineTests`, `PassStoreTests`, `MetricsCalculatorTests`, `OvertimeNotificationManagerTests`, `FrictionRouterTests`, `ConfigStoreTests`, `ThresholdFormattingTests`.
- Bump `project.yml` to `2.4.0` (build `7`), update `.github/workflows/build-ipa.yml`, `README.md`, and `docs/ios-setup.md`.
- Run whole-branch `Senior iOS Code Reviewer` subagent, address all findings, push to `origin/main`, verify `macos-26-intel` CI (0 failures, 0 Swift warnings, `Info.plist` + `Metadata.appintents/`), and download `ScreenFriction.ipa`.
