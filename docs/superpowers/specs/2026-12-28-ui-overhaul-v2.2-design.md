# ScreenFriction v2.2.0 — Visual Polish, Sliders, Light Theme, Higher Limits & Activity Reset

**Date:** 2026-12-28  
**Branch:** `main` (direct native execution per user preference)  
**Platform:** iOS 26.0+, Swift 6.0, SwiftUI, Observation, XCTest, XcodeGen (`project.yml`), GitHub Actions (`macos-26-intel`)  
**Target Version:** `MARKETING_VERSION: "2.2.0"`, `CURRENT_PROJECT_VERSION: "5"`

---

## 1. Goals

Upgrade ScreenFriction's visual craft, controls, and ergonomics without breaking existing `v2.0` / `v2.1` saved data or violating Modo Estricto (Rule C):

1. **Slider-first controls & anti-wrap layout:**
   - Replace all duration and numeric steppers with a reusable `ThresholdSliderRow` (fixed left label + right-aligned non-wrapping `.monospacedDigit()` value badge + `Slider` below) and a discrete-stop slider (`ThresholdStopSliderRow`) for `SettingsLockEditorView.cooldownDelayMinutes` (`5m...72h`).
   - Audit card/pill paddings and line-wrapping across *Hoy*, *Reglas*, *Métricas*, *Pausa*, and all editor sheets so numeric values never wrap onto a second line under their label.
2. **Updated domain limits (backwards-compatible across models, editors, display & runtime):**
   - `progressiveStepSeconds` (incremento por ingreso): `0...300 s` (`0 s` to **5 min**, step `5 s`; previously `60 s`).
   - `maxHoldSeconds`, `CountdownModel.maxHoldSeconds`, `CapBehavior.maxEmergencySeconds`, `ScheduleEnforcement.maxStrictHoldSeconds`: up to **`600 s` (10 min)** (previously `180 s`). `baseHoldSeconds` remains `1...120 s` (with `maxHoldSeconds >= baseHoldSeconds`).
   - `passMinutes` (`PassStore.maxPassMinutes`) and `overtimeAlertMinutes`: reduced from `120 min` to **`60 min`** (`1...60 min`).
     - All editors (`AppRuleEditorView`, `GroupEditorView`, `ScheduleEditorView`, `GlobalDefaultsEditorSheet`, `SettingsLockEditorView`), display formatters (`RulesView.appSubtitle`), and runtime paths (`PolicyEngine`, `FrictionRouter.handleDeepLink`, `FrictionRouter.handleSilentAppOpen`) normalize via `.normalized()` / `PassStore.clampMinutes` so legacy `> 60m` configs clamp safely to `60m` everywhere without out-of-range slider state or stale 120m alerts.
   - `SettingsLockConfig.maxUnlockWindowMinutes` stays `120 min` (only app pass / overtime alert max is reduced to `60 min`).
   - `dailyEntryLimit` (app, group, and defaults): raised from `99` to **`100`** (`1...100`).
   - Human-readable duration labels everywhere (`0 s`, `45 s`, `1 min 30 s`, `5 min`, `10 min`) instead of raw `300s`/`600s` strings, and `MM:SS` countdown display in `PauseView` when `remainingSeconds >= 60` (`10:00`, `05:30`) paired with `.lineLimit(1).minimumScaleFactor(0.75)`.
3. **Full Light / Dark / System Theme (`AppAppearance`):**
   - Persist `appearance: AppAppearance` (`.system`, `.light`, `.dark`; default `.system`) inside `ScreenFrictionConfig` (explicitly added to `CodingKeys`, `init`, and decoded leniently via `decodeIfPresent(String.self)` → `AppAppearance(rawValue:) ?? .system` so unknown or missing values never trigger `ConfigStore` fallback reset!).
   - Remove hardcoded `UIUserInterfaceStyle: Dark` from `project.yml` (`Info.plist`) and update `LaunchBackground.colorset/Contents.json` with a universal Light `#F5F3EC` color + `luminosity: dark` `#11120E` entry (preventing a dark flash on Light Mode launch; iOS's pre-launch splash always follows OS appearance).
   - Replace every hardcoded `.preferredColorScheme(.dark)` (`ScreenFrictionApp`, `AppRuleEditorView`, `GroupEditorView`, `ScheduleEditorView`, `SettingsLockEditorView`, `GlobalDefaultsEditorSheet`) with `.preferredColorScheme(appearance.colorScheme)` so the entire app including `PauseView` and modal sheets responds live.
   - Migrate ALL 16 `ThresholdTheme` color tokens (including `borderHairline`, `borderPerforation`, `accentSageBright`, `emblemWashTop`, `emblemWashBottom`, `emblemLine`) to WCAG-verified adaptive Light/Dark `UIColor { traits in ... }` tokens (`import UIKit` in `Theme.swift`), read `@Environment(\.colorScheme)` inside `ThresholdEmblem` (`Canvas`) and `TicketCard` (soft light shadow) so live theme toggling redraws immediately.
   - Expose `Sistema | Claro | Oscuro` picker in **Reglas → Herramientas y apariencia** — always editable even when Modo Estricto is locked.
4. **Dual-Thumb Linear Time Range Slider (`TimeRangeSlider`):**
   - Pure SwiftUI `00:00–24:00` linear dual-thumb range slider (15-min snap, independent start/end handles) used in **both** `ScheduleEditorView` (Horarios protegidos) and `SettingsLockEditorView` (Ventana semanal).
   - Store `@State private var startMinute: Int` and `@State private var endMinute: Int` directly in both editors (removing unnecessary `Date` round-tripping).
   - Explicit edge-case contract:
     - **Range bounds (`0...1425` on slider, `0...1439` in model):** Drag fraction `0.0...1.0` maps to `0...1425` in `15`-minute steps (`00:00` to `23:45`), never wrapping `1440` back to `0`. Existing legacy values (e.g. `23:59`) display faithfully until dragged.
     - **Prevent accidental 24h mode during drag:** Because `start == end` means 24h all-day in `PolicyEngine` & `SettingsLockEngine`, dragging one handle onto the other skips `other` to `other ± stepMinutes` (staying strictly in `0...1425`), reserving `start == end` exclusively for the explicit `"Todo el día (24 h)"` toggle!
     - **`"Todo el día (24 h)"` toggle:** Turning ON caches the previous non-equal `(start, end)` and sets `(0, 0)`; turning OFF restores the cached pair (or `09:00–18:00` / `10:00–12:00` default). `RulesView` displays `"Todo el día (24 h)"` instead of `"00:00 – 00:00"`.
     - **Overnight ranges (`start > end`):** Crossing handles naturally enters overnight mode, painting two active segments `[start...1440]` and `[0...end]` with a `🌙 Cruza medianoche` indicator.
     - **Close/overlapping thumbs & `Form` scroll:** A single horizontal drag gesture on the track chooses the nearest thumb at drag start (breaking ties by drag direction when thumbs are close) using `minimumDistance: 6` so vertical `Form` scrolling remains responsive, plus VoiceOver adjustable accessibility support on both start and end readouts.
5. **Mode info `(i)` disclosure in `ScheduleEditorView`:**
   - Below the `Bloqueo total` / `Pausa estricta` picker, an interactive `(i)` button (`.buttonStyle(.plain)`) toggles a crisp inline card explaining **Bloqueo total** vs **Pausa estricta**.
6. **`"Revocar todos"` in `TodayView` & move `"Probar pausa"` to `RulesView`:**
   - `TodayView`'s `TicketCard` bottom CTA becomes `"Revocar todos"` (or `"Revocar todos (N)"` when `N > 1`), calling `router.revokeAllPasses()`, active when `!passes.isEmpty` and greyed-out/disabled when `passes.isEmpty` (allowed even while Modo Estricto is locked). Drop unused `apps` param from `passesTicket`.
   - `"Probar pausa"` (with app selector menu, keeping `apps.isEmpty` fallback to `AppNameSanitizer.defaultAppName`) moves to **Reglas → Herramientas y apariencia** (also allowed while Modo Estricto is locked).
7. **Reset Stored Activity Data (preserving all rules):**
   - `UsageLogStore.resetAll() -> [String]`, `UsageLogStore.clearAllActiveSessions() -> [String]`, `PassStore.revokeAllPasses() -> [String]`, and `FrictionRouter.resetStoredActivityData() -> Bool`:
     - Clear `events.json` (metrics history + active sessions), revoke all active passes, and cancel all pending overtime alerts (never touching `config.json`: apps, groups, schedules, defaults, settingsLock, appearance, or settings-lock alerts).
     - Enforce Modo Estricto (Rule C): returns `false` without mutating anything when locked.
   - Exposed in **Métricas** (toolbar button, observing `router.configRevision` + live `TimelineView` when `settingsLock.isEnabled`) and **Reglas → Herramientas y apariencia**, gated by a destructive confirmation alert, plus a `"Configuración bloqueada"` alert if the lock activates while the confirmation dialog is open!
8. **Universal Link fallback for legacy rules + Fast CI (`XcodeGen` prebuilt binary):**
   - `PolicyEngine.evaluate` resolves `launchURLString: resolvedRule.launchURLString ?? AppLaunchCatalog.preset(for: resolvedRule.displayName)?.launchURLString` so legacy rules (e.g. `Lemon Cash` saved before v2.1.0) automatically open via Universal Link instead of `ScreenFrictionReturn`.
   - `.github/workflows/build-ipa.yml` downloads pinned `yonaskolb/XcodeGen` release `2.49.1` (`xcodegen.zip`, universal `arm64 + x86_64`) with `curl -fsSL --retry 3` and runs its bundled `install.sh` (which installs both `bin/xcodegen` AND `share/xcodegen/SettingPresets`), falling back to `brew install xcodegen` only if `xcodegen --version` fails.

---

## 2. Adaptive Light & Dark Palette (WCAG Verified)

All 16 tokens in `ThresholdTheme` (`Theme.swift` with `import UIKit`):

| Token | Dark Mode | Light Mode | Light Contrast Notes |
|---|---|---|---|
| `bgCanvas` | `#11120E` | `#F5F3EC` | Warm editorial paper |
| `bgCard` | `#1C1E19` | `#FFFFFF` | Crisp ivory card |
| `bgCardElevated` | `#22251F` | `#ECE9DF` | Subtle tonal inset |
| `borderHairline` | `rgba(234,232,223, 0.08)` | `rgba(26,28,22, 0.10)` | Visible crisp card border on white |
| `borderPerforation` | `rgba(234,232,223, 0.14)` | `rgba(26,28,22, 0.18)` | Crisp ticket tear perforation |
| `inkPrimary` | `#EAE8DF` | `#1A1C16` | >15:1 on card/canvas |
| `inkSecondary` | `#8D8E84` | `#55584D` | >6.5:1 on card/canvas |
| `inkMuted` | `#6D6F65` | `#66695D` | ≥4.6:1 on card/elevated/canvas |
| `accentSage` | `#9CAF88` | `#4E673D` | ≥5.7:1 on white, ≥4.8:1 on 14% pill |
| `accentSageBright` | `#B4C6A0` | `#3F5530` | Darkens on press in Light Mode (high contrast with light ink) |
| `accentSageInk` | `#141612` | `#F7F6F1` | ≥5.5:1 on `#4E673D` / `#3F5530` |
| `accentTerracotta` | `#C87D66` | `#9E472F` | ≥5.7:1 on white, ≥4.7:1 on 14% pill |
| `accentOchre` | `#C9A762` | `#7E5C17` | ≥5.9:1 on white, ≥4.8:1 on elevated & 14% pill |
| `emblemWashTop` | `rgba(177,194,157, 0.92)` | `rgba(78,103,61, 0.88)` | Rich botanical wash on light paper |
| `emblemWashBottom` | `rgba(135,153,118, 0.34)` | `rgba(98,124,78, 0.28)` | Soft gradient depth |
| `emblemLine` | `#BCCAA8` | `#4A6239` | Clear emblem divider & open arc on light paper |

---

## 3. Cooldown Slider Discrete Stop Table (`SettingsLockEditorView`)

`SettingsLockConfig.cooldownDelayMinutes` spans `5...4320` (5 min to 72 hours). Instead of an unusable 863-step linear slider, `SettingsLockEditorView` uses a curated discrete stop table mapped to an integer index slider alongside the quick chips (`15 min`, `1 h`, `6 h`, `24 h`):
- Stops (minutes): `[5, 10, 15, 20, 30, 45, 60, 90, 120, 180, 240, 360, 480, 720, 1080, 1440, 2160, 2880, 3600, 4320]` (20 crisp stops from `5 min` to `72 h`).
- If an existing saved config has a non-stop value (e.g. `75`), it snaps to the nearest stop only when the user drags the slider (preserving exact initial value if untouched).

---

## 4. Verification Strategy

- Update existing bound tests:
  - `CountdownModelTests`: update clamp test to `1...600` + extended `600s` countdown test.
  - `PassStoreTests`: update clamp test to `1...60` + add `revokeAllPasses()` test.
- Add comprehensive new unit tests:
  - `ConfigStoreTests`: new max bounds (`300s` step, `600s` max/emergency/strict hold, `60m` pass/overtime clamping legacy `120m` to `60m`, `100` daily cap), backwards-compatible lenient `appearance` decoding (missing key and unknown string both default to `.system` without wiping `config.json`), `updateAppearance`.
  - `PolicyEngineTests`: legacy `"Lemon Cash"` rule with `launchURLString: nil` falls back to `"https://lemon.me/app/"`; `600s` holds preserved.
  - `UsageLogStoreTests`: `clearAllActiveSessions()` and `resetAll()` persist cleanly and return affected keys.
  - `FrictionRouterTests`: `saveAppearance` allowed while locked; `revokeAllPasses` allowed while locked and cancels all overtime alerts (including orphaned active sessions); `resetStoredActivityData` succeeds when unlocked (wiping events + passes + alerts while preserving all rules/groups/schedules/defaults/settingsLock/appearance) and returns `false` without mutating anything when locked.
  - `TimeRangeSliderMathTests`: snapping (`0...1425`), anti-collision skipping `start == end` during drag, overnight dual-segment geometry, 24h mode, and duration/countdown formatting (`ThresholdFormatting.durationSeconds`, `countdownDisplay`).
- CI verification on `macos-26-intel`:
  - Fast prebuilt `XcodeGen 2.49.1` installation + `xcodegen generate`.
  - 100% passing `xcodebuild test` (0 failures), 0 Swift 6 compiler warnings.
  - `Info.plist` check: `UIDeviceFamily == [1]`, `CFBundleShortVersionString == "2.2.0"`, `"UIUserInterfaceStyle" not in info`, `Metadata.appintents/` present, and fresh `ScreenFriction.ipa` downloaded locally.
