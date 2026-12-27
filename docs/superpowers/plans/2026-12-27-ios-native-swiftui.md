# ScreenFriction Native iOS SwiftUI Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace MVP v1 (Astro + Scriptable) with a 100% native Swift + SwiftUI iOS app (`ScreenFriction.ipa`) featuring iOS 26 `AppIntents`, `UserDefaults` temporary passes, Threshold-styled Pause and Home screens, native haptics, and automated `$0/year` GitHub Actions `.ipa` builds.

**Architecture:** An XcodeGen-generated iOS SwiftUI project (`project.yml`) containing pure, unit-tested domain logic (`AppNameSanitizer`, `PassStore`, `CountdownModel`, `AppExitCoordinator`, `FrictionRouter`), three in-process iOS 26 `AppIntents` (`CheckFrictionIntent`, `HasActivePassIntent`, `OpenFrictionScreenIntent`) sharing `UserDefaults.standard` with zero paid entitlements, and two Threshold-styled SwiftUI views (`PauseView`, `HomeView`). All compilation, `XCTest` execution on iOS Simulator, and unsigned Release `.ipa` packaging run on GitHub Actions `macos-latest`.

**Tech Stack:** Swift 6.0, SwiftUI, AppIntents (iOS 26 SDK), UIKit (haptics, `UIApplication.shared.open`, `suspend`), XCTest, XcodeGen (`project.yml`), GitHub Actions (`macos-latest`), Python Pillow (one-time 1024×1024 AppIcon generation).

**Spec:** [docs/superpowers/specs/2026-12-27-ios-native-swiftui-design.md](../specs/2026-12-27-ios-native-swiftui-design.md)

## Global Constraints

- **Platform & toolchain:** Deployment target `iOS 26.0`, Swift `6.0` (strict concurrency clean), bundle ID `com.lmhv.screenfriction`, portrait-only (`UIInterfaceOrientationPortrait`), zero third-party Swift packages, zero paid-only entitlements (no App Groups, iCloud, Push, or FamilyControls).
- **Build & test environment:** Local machine is Linux without `swift`/`xcodebuild`; local steps perform static/asset validation, while full compilation, `xcodebuild test`, and unsigned `.ipa` packaging are verified live on GitHub Actions `macos-latest` (`CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=""`).
- **Threshold visual tokens (exact):** Canvas `#11120E`, card `#1C1E19`, elevated `#22251F`, hairline border `rgba(234,232,223,0.08)`, perforation `rgba(234,232,223,0.14)`, primary ink `#EAE8DF`, secondary `#8D8E84`, muted `#6D6F65`, sage CTA `#9CAF88` (bright `#B4C6A0`, ink `#141612`), terracotta `HOLD` `#C87D66`, ochre `PASS` `#C9A762`, native New York serif (`Font.system(..., design: .serif)`), dark launch screen `UILaunchScreen.UIColorName = LaunchBackground` (`#11120E`).
- **Copy & localization:** In-app UI copy in Spanish matching MVP v1 (`BINANCE · PAUSA`, `HOLD · 10 s`, `PASS · 5 min`, `¿Realmente necesitás abrir <App> ahora?`, `Listo. ¿Seguís queriendo entrar?`, `No entrar`, `Esperá Xs para entrar`, `Entrar a <App> (5 min) →`, `Una pausa breve antes de decidir.`, `SCREEN FRICTION`, `PASES ACTIVOS`, `Sin pases activos`, `Revocar`, `Probar pausa`); Shortcuts `AppIntent` titles and parameter labels in English (`Check Friction`, `Has Active Pass`, `Open Friction Screen`, `App Name`, `Hold Seconds`, `Pass Minutes`).
- **URL & exit policy:** `Info.plist` `LSApplicationQueriesSchemes` contains `shortcuts` only. Live **"No entrar"** minimizes via `UIControl().sendAction(#selector(NSXPCConnection.suspend), to: UIApplication.shared, for: nil)`. Live **"Entrar"** attempts `https://app.binance.com/` with `[.universalLinksOnly: true]` for `"binance"`, falling back to `shortcuts://run-shortcut?name=ScreenFrictionReturn&input=text&text=enter:<SanitizedApp>`.
- **Repo cleanup:** Remove legacy Astro/Node/Vitest/Scriptable files; preserve `docs/superpowers/` specs and plans.

## Review Focus

1. **Case, whitespace, and punctuation variants of the same app name** (`"binance"`, `"  BINANCE!! "`, `"Binance"`, `"!!!"`): must resolve to the same `passKey` (`"binance"`) so passes never miss due to Shortcuts casing differences, and invalid/empty input defaults to `"Binance"`. *(Pinned in Task 2: `AppNameSanitizerTests`, `PassStoreTests`.)*
2. **Exact boundary & clock-skew cases on pass expiry and countdown** (`now == expiresAt`, `now < startedAt`, out-of-range `holdSeconds`/`passMinutes` such as `0`, `-5`, `999`): `hasActivePass` must treat `now >= expiresAt` as expired; `CountdownModel` must clamp progress to `0...1` and never report `remainingSeconds > durationSeconds`; durations clamp to `1...120`. *(Pinned in Task 2: `PassStoreTests`, `CountdownModelTests`.)*
3. **Rapid double-tap, re-triggered pause, and background dismissal**: double-tapping Enter/Cancel must execute exit side effects only once; re-triggering a pause while one is visible must generate a fresh `PauseSession.id`; moving to `.background` must clear `activeSession` so tapping the app icon later shows `HomeView`. *(Pinned in Task 3: `FrictionRouterTests`.)*
4. **Universal Link refusal, percent-encoded fallback, and preview isolation**: when `.universalLinksOnly` returns `false` or the app has no Universal Link mapping (including names with spaces like `"Tik Tok"`), `AppExitCoordinator` must fall back to a properly percent-encoded `ScreenFrictionReturn` URL without opening Safari; preview mode must never persist a pass, open a URL, or call `suspend`. *(Pinned in Task 3: `AppExitCoordinatorTests`, `FrictionRouterTests`.)*
5. **XcodeGen / Info.plist conflict and CI simulator drift**: `GENERATE_INFOPLIST_FILE: NO` with `info.path` must never trigger Xcode's duplicate `Info.plist` error, `Assets.xcassets` must define valid `LaunchBackground` and 1024×1024 `AppIcon`, and `.github/workflows/build-ipa.yml` must dynamically discover an available iPhone simulator and verify `ScreenFriction.ipa` contents. *(Pinned in Task 1 & Task 6 verification checks.)*

---

### Task 1: Repo Cleanup, XcodeGen Project, Launch Color & AppIcon

**Files:**
- Delete: `src/`, `scripts/`, `scriptable/`, `dist/`, `tests/`, `package.json`, `pnpm-lock.yaml`, `pnpm-workspace.yaml`, `astro.config.mjs`, `tsconfig.json`, `vitest.config.ts` (preserve `docs/superpowers/`)
- Modify: `.gitignore`
- Create: `project.yml`
- Create: `ScreenFriction/Resources/Assets.xcassets/Contents.json`
- Create: `ScreenFriction/Resources/Assets.xcassets/LaunchBackground.colorset/Contents.json`
- Create: `ScreenFriction/Resources/Assets.xcassets/AppIcon.appiconset/Contents.json`
- Create: `ScreenFriction/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png`

**Interfaces:**
- Produces: XcodeGen targets `ScreenFriction` (`type: application`, bundle ID `com.lmhv.screenfriction`, deployment target `iOS 26.0`, Swift `6.0`, `GENERATE_INFOPLIST_FILE: NO`, `info.path: ScreenFriction/Info.plist`, `ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon`) and `ScreenFrictionTests` (`type: bundle.unit-test`, depends on `ScreenFriction`, `GENERATE_INFOPLIST_FILE: YES`), plus scheme `ScreenFriction` configured with `ScreenFrictionTests` in its test action.

- [ ] **Step 1: Remove legacy Astro/Node/Scriptable files and update `.gitignore`**

Remove all legacy files (`git rm -rf` for tracked files, `rm -rf` for untracked `node_modules/`, `dist-web/`, `.astro/`). Update `.gitignore` to ignore `ScreenFriction.xcodeproj/`, `ScreenFriction/Info.plist`, `build/`, `DerivedData/`, `*.ipa`, `.superpowers/`, `.worktrees/`, `.DS_Store`, `*.log`.

- [ ] **Step 2: Create `project.yml`**

Define `name: ScreenFriction`, `options.deploymentTarget.iOS: "26.0"`, base settings `SWIFT_VERSION: "6.0"`, `MARKETING_VERSION: "1.0.0"`, `CURRENT_PROJECT_VERSION: "1"`, `TARGETED_DEVICE_FAMILY: "1"` (iPhone).
- Target `ScreenFriction`: `sources: [path: ScreenFriction]`, `settings.base`: `PRODUCT_BUNDLE_IDENTIFIER: com.lmhv.screenfriction`, `ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon`, `GENERATE_INFOPLIST_FILE: NO`, `SWIFT_EMIT_LOC_STRINGS: YES`; `info`: `path: ScreenFriction/Info.plist`, `properties`:
  - `CFBundleDisplayName: ScreenFriction`
  - `UIUserInterfaceStyle: Dark`
  - `UILaunchScreen: { UIColorName: LaunchBackground }`
  - `UISupportedInterfaceOrientations: [UIInterfaceOrientationPortrait]`
  - `LSApplicationQueriesSchemes: [shortcuts]`
  - `CFBundleURLTypes`: one scheme `screenfriction` (`CFBundleURLName: com.lmhv.screenfriction`)
- Target `ScreenFrictionTests`: `type: bundle.unit-test`, `platform: iOS`, `sources: [path: ScreenFrictionTests]`, `dependencies: [target: ScreenFriction]`, `settings.base`: `PRODUCT_BUNDLE_IDENTIFIER: com.lmhv.screenfriction.tests`, `GENERATE_INFOPLIST_FILE: YES`.
- Explicit `schemes.ScreenFriction` attaching `ScreenFriction` (build/run) and `ScreenFrictionTests` (test).

- [ ] **Step 3: Create `Assets.xcassets` (`LaunchBackground` and 1024×1024 Threshold `AppIcon`)**

Create `Assets.xcassets/Contents.json`, `LaunchBackground.colorset/Contents.json` (`#11120E` sRGB: `red: 0.067, green: 0.071, blue: 0.055, alpha: 1.0`), `AppIcon.appiconset/Contents.json` (universal iOS 1024×1024 referencing `AppIcon.png`), and render `AppIcon.png` via Python Pillow (supersampled 2048→1024 with `#11120E` background, subtle top sage radial wash, and the Threshold split-circle emblem: left sage-gradient filled semicircle `#B1C29D`→`#879976`, center rounded divider `#BCCAA8`, right open rounded arc `#BCCAA8`).

- [ ] **Step 4: Verify assets and manifest locally**

Run:
```bash
python3 -c "
import json
from PIL import Image
for p in [
  'ScreenFriction/Resources/Assets.xcassets/Contents.json',
  'ScreenFriction/Resources/Assets.xcassets/LaunchBackground.colorset/Contents.json',
  'ScreenFriction/Resources/Assets.xcassets/AppIcon.appiconset/Contents.json',
]:
  json.load(open(p))
img = Image.open('ScreenFriction/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png')
assert img.size == (1024, 1024) and img.mode in ('RGB', 'RGBA')
print('Assets OK:', img.size, img.mode)
" && test ! -e package.json && test -f docs/superpowers/specs/2026-12-27-ios-native-swiftui-design.md
```
Expected: `Assets OK: (1024, 1024) RGB` (or `RGBA`) and exit code `0`.

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "chore: replace Astro/Scriptable scaffold with native XcodeGen iOS project"
```

---

### Task 2: Pure Domain Core (`AppNameSanitizer`, `PassStore`, `CountdownModel`) + Tests

**Files:**
- Create: `ScreenFriction/Core/AppNameSanitizer.swift`
- Create: `ScreenFriction/Core/PassStore.swift`
- Create: `ScreenFriction/Core/CountdownModel.swift`
- Create: `ScreenFrictionTests/AppNameSanitizerTests.swift`
- Create: `ScreenFrictionTests/PassStoreTests.swift`
- Create: `ScreenFrictionTests/CountdownModelTests.swift`

**Interfaces:**
- Produces:
  - `enum AppNameSanitizer: Sendable`
    - `static let defaultAppName = "Binance"`
    - `static let maxLength = 40`
    - `static func sanitize(_ raw: String?) -> String`
    - `static func passKey(for appName: String) -> String`
  - `struct ActivePass: Identifiable, Equatable, Sendable` (`let passKey: String`, `let displayName: String`, `let expiresAt: Date`, `var id: String { passKey }`)
  - `final class PassStore: @unchecked Sendable` (synchronized with `NSLock`)
    - `static let shared: PassStore`
    - `static let defaultPassMinutes = 5`, `static let minPassMinutes = 1`, `static let maxPassMinutes = 120`
    - `static func clampMinutes(_ value: Int) -> Int`
    - `init(defaults: UserDefaults = .standard, storageKey: String = "screen_friction.passes.v1", clock: @escaping @Sendable () -> Date = Date.init)`
    - `func hasActivePass(for appName: String, at now: Date? = nil) -> Bool`
    - `func grantPass(for appName: String, minutes: Int = PassStore.defaultPassMinutes, at now: Date? = nil)`
    - `func revokePass(for appName: String)`
    - `func revokePass(key: String)`
    - `func activePasses(at now: Date? = nil) -> [ActivePass]`
  - `struct CountdownSnapshot: Equatable, Sendable` (`let remainingSeconds: Int`, `let progress: Double`, `let isReady: Bool`)
  - `enum CountdownModel: Sendable`
    - `static let defaultHoldSeconds = 10`, `static let minHoldSeconds = 1`, `static let maxHoldSeconds = 120`
    - `static func clampSeconds(_ value: Int) -> Int`
    - `static func snapshot(startedAt: Date, now: Date, durationSeconds: Int) -> CountdownSnapshot`

- [ ] **Step 1: Write unit tests for `AppNameSanitizer`, `PassStore`, and `CountdownModel`**

Create `ScreenFrictionTests/AppNameSanitizerTests.swift`, `PassStoreTests.swift`, and `CountdownModelTests.swift` (using isolated `UserDefaults(suiteName:)` cleaned in `tearDown`) covering:
- `AppNameSanitizerTests`:
  - `nil`, `""`, whitespace-only, and symbols-only (`"!!!"`) all return `"Binance"`.
  - Strips disallowed punctuation, collapses whitespace, preserves `[A-Za-z0-9 _-]`, and caps at 40 chars (`"  Tik   Tok!! "` → `"Tik Tok"`).
  - `passKey(for:)` normalizes `"Binance"`, `"binance"`, `"  BINANCE!! "` to `"binance"`, and `"Tik Tok"` to `"tik-tok"`.
- `PassStoreTests`:
  - `hasActivePass` returns `false` when empty; `grantPass(for: "Binance", minutes: 5, at: t0)` makes `hasActivePass` `true` for `"binance"` and `"  BINANCE "` at `t0 + 299s`, and **`false` at exact boundary `t0 + 300s`** and `t0 + 301s`.
  - `grantPass` clamps `minutes` (`0` → `1`, `-5` → `1`, `999` → `120`).
  - `revokePass(for:)` and `revokePass(key:)` immediately expire the pass.
  - `activePasses(at:)` prunes expired entries from `UserDefaults` and returns remaining passes sorted by soonest `expiresAt`.
- `CountdownModelTests`:
  - At `t0` (`elapsed = 0`, `duration = 10`): `remainingSeconds == 10`, `progress == 0`, `isReady == false`.
  - Mid-hold (`elapsed = 3.2`, `duration = 10`): `remainingSeconds == 7` (`ceil(6.8)`), `progress == 0.32` (within `0.001`), `isReady == false`.
  - Exact completion (`elapsed = 10`) and overshoot (`elapsed = 15`): `remainingSeconds == 0`, `progress == 1.0`, `isReady == true`.
  - Clock skew (`now < startedAt`, e.g. `elapsed = -2`): `remainingSeconds == 10`, `progress == 0`, `isReady == false`.
  - `clampSeconds` clamps `0`/`-5` to `1` and `999` to `120`.

- [ ] **Step 2: Implement `AppNameSanitizer.swift`, `PassStore.swift`, and `CountdownModel.swift`**

- `AppNameSanitizer.swift`: implement `sanitize(_:)` and `passKey(for:)` using ASCII character filtering matching MVP v1 (`A-Z`, `a-z`, `0-9`, space, `_`, `-`).
- `PassStore.swift`: encode/decode a small private `Codable` dictionary `[String: StoredPass]` (`displayName: String`, `expiresAt: TimeInterval`) in `UserDefaults` under `storageKey`, protected by `NSLock`. Strict `expiresAt > referenceDate.timeIntervalSince1970`.
- `CountdownModel.swift`: clamp `durationSeconds` via `clampSeconds`, compute monotonic elapsed `max(0, now.timeIntervalSince(startedAt))`, remaining `max(0, Double(clamped) - elapsed)`, `remainingSeconds = Int(ceil(remaining))`, `progress = min(1, max(0, elapsed / Double(clamped)))`, `isReady = remaining <= 0`.

- [ ] **Step 3: Commit**

```bash
git add ScreenFriction/Core/AppNameSanitizer.swift ScreenFriction/Core/PassStore.swift ScreenFriction/Core/CountdownModel.swift ScreenFrictionTests/AppNameSanitizerTests.swift ScreenFrictionTests/PassStoreTests.swift ScreenFrictionTests/CountdownModelTests.swift
git commit -m "feat: add AppNameSanitizer, PassStore, and CountdownModel with unit tests"
```

---

### Task 3: Haptics, Exit Coordination & Session Router (`Haptics`, `AppExitCoordinator`, `FrictionRouter`) + Tests

**Files:**
- Create: `ScreenFriction/Core/Haptics.swift`
- Create: `ScreenFriction/Core/AppExitCoordinator.swift`
- Create: `ScreenFriction/Core/FrictionRouter.swift`
- Create: `ScreenFrictionTests/AppExitCoordinatorTests.swift`
- Create: `ScreenFrictionTests/FrictionRouterTests.swift`

**Interfaces:**
- Consumes: `AppNameSanitizer`, `PassStore`, `ActivePass`, `CountdownModel` (Task 2).
- Produces:
  - `protocol HapticsFeedback: Sendable` (`@MainActor func playReadyTick()`, `@MainActor func playCancelImpact()`, `@MainActor func playEnterSuccess()`)
  - `struct SystemHaptics: HapticsFeedback`
  - `protocol URLOpening: Sendable` (`@MainActor func open(_ url: URL, options: [UIApplication.OpenExternalURLOptionsKey: Any]) async -> Bool`)
  - `protocol AppSuspending: Sendable` (`@MainActor func suspend()`)
  - `protocol AppExitCoordinating: Sendable` (`@MainActor func exitOnCancel()`, `@MainActor func exitOnEnter(appName: String) async`)
  - `struct AppExitCoordinator: AppExitCoordinating`
    - `static let returnShortcutName = "ScreenFrictionReturn"`
    - `static func universalLink(for passKey: String) -> URL?` (`"binance"` → `https://app.binance.com/`)
    - `static func returnShortcutURL(for appName: String) -> URL?` (`shortcuts://run-shortcut?name=ScreenFrictionReturn&input=text&text=enter:<SanitizedApp>` built via `URLComponents` so spaces/characters are percent-encoded)
    - `init(urlOpener: any URLOpening = SystemURLOpener(), suspender: any AppSuspending = SystemAppSuspender())`
  - `struct PauseSession: Identifiable, Equatable, Sendable` (`let id: UUID`, `let appName: String`, `let holdSeconds: Int`, `let passMinutes: Int`, `let isPreview: Bool`, `let startedAt: Date`)
  - `@Observable @MainActor final class FrictionRouter`
    - `static let shared: FrictionRouter`
    - `private(set) var activeSession: PauseSession?`
    - `private(set) var isActionLocked: Bool`
    - `private(set) var passesRevision: Int`
    - `init(passStore: PassStore = .shared, exitCoordinator: any AppExitCoordinating = AppExitCoordinator(), haptics: any HapticsFeedback = SystemHaptics(), clock: @escaping @Sendable () -> Date = Date.init)`
    - `func startPause(appName: String?, holdSeconds: Int = CountdownModel.defaultHoldSeconds, passMinutes: Int = PassStore.defaultPassMinutes, isPreview: Bool = false)`
    - `func handleReadyReached()`
    - `func handleCancel()`
    - `func handleEnter() async`
    - `func handleSceneBackground()`
    - `func handleDeepLink(_ url: URL)` (`screenfriction://pause?app=...&hold=...&pass=...`)
    - `func activePasses(at now: Date? = nil) -> [ActivePass]`
    - `func revokePass(key: String)`

- [ ] **Step 1: Write unit tests for `AppExitCoordinator` and `FrictionRouter`**

Create `ScreenFrictionTests/AppExitCoordinatorTests.swift` and `FrictionRouterTests.swift` with lightweight in-memory mock implementations of `URLOpening`, `AppSuspending`, `AppExitCoordinating`, and `HapticsFeedback` covering:
- `AppExitCoordinatorTests`:
  - `exitOnCancel()` invokes `suspender.suspend()` once and opens zero URLs.
  - `exitOnEnter(appName: "Binance")` calls `urlOpener.open(https://app.binance.com/, options: [.universalLinksOnly: true])`; when that returns `true`, does **not** fall back to `shortcuts://`.
  - `exitOnEnter(appName: "Binance")` when `.universalLinksOnly` returns `false`, automatically falls back to `shortcuts://run-shortcut?name=ScreenFrictionReturn&input=text&text=enter:Binance` (percent-encoded query) with empty options `[:]`.
  - `exitOnEnter(appName: "Tik Tok")` skips Universal Link (no mapping) and opens `shortcuts://run-shortcut?name=ScreenFrictionReturn&input=text&text=enter%3ATik%20Tok` (verified via `URLComponents` query items `name == "ScreenFrictionReturn"`, `input == "text"`, `text == "enter:Tik Tok"`).
- `FrictionRouterTests`:
  - `startPause` sanitizes app name, clamps `holdSeconds`/`passMinutes` to `1...120`, and assigns a brand-new `UUID` on every call (including re-trigger while a pause is already active).
  - Live `handleCancel()` plays cancel haptic, clears `activeSession`, invokes `exitOnCancel()` once, and ignores a second rapid tap (double-tap guard).
  - Live `handleEnter()` plays enter haptic, grants pass in `PassStore`, bumps `passesRevision`, clears `activeSession`, invokes `exitOnEnter(appName:)` once, and ignores a second rapid tap.
  - Preview `handleCancel()` and preview `handleEnter()` play haptics and clear `activeSession`, but write **zero** passes and invoke **zero** `exitCoordinator` methods.
  - `handleSceneBackground()` clears `activeSession` and unlocks actions.
  - `revokePass(key:)` removes the pass from `PassStore` and increments `passesRevision`.
  - `handleDeepLink(URL(string: "screenfriction://pause?app=Instagram&hold=15&pass=3")!)` starts a live pause for `"Instagram"`, `holdSeconds: 15`, `passMinutes: 3`; unrelated URLs are ignored.

- [ ] **Step 2: Implement `Haptics.swift`, `AppExitCoordinator.swift`, and `FrictionRouter.swift`**

- `Haptics.swift`: `UIImpactFeedbackGenerator(style: .soft)` for ready tick, `.light` for cancel, `UINotificationFeedbackGenerator().notificationOccurred(.success)` for enter.
- `AppExitCoordinator.swift`:
  - `SystemAppSuspender`: `UIControl().sendAction(#selector(NSXPCConnection.suspend), to: UIApplication.shared, for: nil)`.
  - `SystemURLOpener`: `await UIApplication.shared.open(url, options: options)`.
  - `AppExitCoordinator`: strict 2-step enter chain (verified Universal Link `"binance"` → `https://app.binance.com/` with `[.universalLinksOnly: true]` → fallback to `returnShortcutURL(for:)` with `[:]`).
- `FrictionRouter.swift`: `@Observable @MainActor` coordinator implementing all session lifecycle, locking, preview isolation, and deep-link rules. Ensure `handleReadyReached()` fires `playReadyTick()` at most once per `PauseSession.id`.

- [ ] **Step 3: Commit**

```bash
git add ScreenFriction/Core/Haptics.swift ScreenFriction/Core/AppExitCoordinator.swift ScreenFriction/Core/FrictionRouter.swift ScreenFrictionTests/AppExitCoordinatorTests.swift ScreenFrictionTests/FrictionRouterTests.swift
git commit -m "feat: add Haptics, AppExitCoordinator, and FrictionRouter with unit tests"
```

---

### Task 4: iOS 26 `AppIntents` (`CheckFrictionIntent`, `HasActivePassIntent`, `OpenFrictionScreenIntent`) + Tests

**Files:**
- Create: `ScreenFriction/Intents/FrictionIntents.swift`
- Create: `ScreenFrictionTests/FrictionIntentsTests.swift`

**Interfaces:**
- Consumes: `AppNameSanitizer`, `PassStore`, `CountdownModel` (Task 2); `FrictionRouter` (Task 3).
- Produces:
  - `struct CheckFrictionIntent: AppIntent`
    - `nonisolated static let title: LocalizedStringResource = "Check Friction"`
    - `nonisolated static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]`
    - `@Parameter(title: "App Name", default: "Binance") var appName: String`
    - `@Parameter(title: "Hold Seconds", default: 10) var holdSeconds: Int`
    - `@Parameter(title: "Pass Minutes", default: 5) var passMinutes: Int`
    - `@MainActor func perform() async throws -> some IntentResult`
  - `struct HasActivePassIntent: AppIntent`
    - `nonisolated static let title: LocalizedStringResource = "Has Active Pass"`
    - `nonisolated static let supportedModes: IntentModes = .background`
    - `@Parameter(title: "App Name", default: "Binance") var appName: String`
    - `func perform() async throws -> some IntentResult & ReturnsValue<Bool>`
  - `struct OpenFrictionScreenIntent: AppIntent`
    - `nonisolated static let title: LocalizedStringResource = "Open Friction Screen"`
    - `nonisolated static let supportedModes: IntentModes = .foreground(.immediate)`
    - `@Parameter(title: "App Name", default: "Binance") var appName: String`
    - `@Parameter(title: "Hold Seconds", default: 10) var holdSeconds: Int`
    - `@Parameter(title: "Pass Minutes", default: 5) var passMinutes: Int`
    - `@MainActor func perform() async throws -> some IntentResult`
  - `struct ScreenFrictionShortcuts: AppShortcutsProvider` exposing `CheckFrictionIntent` so Shortcuts discovers the app immediately on install.

- [ ] **Step 1: Write unit tests for `FrictionIntents`**

Create `ScreenFrictionTests/FrictionIntentsTests.swift` verifying:
- `CheckFrictionIntent.supportedModes == [.background, .foreground(.dynamic)]`
- `HasActivePassIntent.supportedModes == .background`
- `OpenFrictionScreenIntent.supportedModes == .foreground(.immediate)`
- `HasActivePassIntent.perform()` returns `false` when no pass exists in `PassStore.shared` for a unique test app name, and returns `true` immediately after `PassStore.shared.grantPass(...)` (cleaned up via `revokePass` in `tearDown`).
- `OpenFrictionScreenIntent.perform()` configures `FrictionRouter.shared.activeSession` with the sanitized app name, clamped hold/pass values, and `isPreview == false`.
- `CheckFrictionIntent.perform()` when an active pass exists does **not** set `FrictionRouter.shared.activeSession` (returns silently in background).

- [ ] **Step 2: Implement `ScreenFriction/Intents/FrictionIntents.swift`**

Implement all three intents cleanly for Swift 6 + iOS 26 SDK:
- Use `nonisolated static let` for `title`, `description`, and `supportedModes` (plus `parameterSummary` so Shortcuts displays readable sentences like `"Check friction for <App Name>"`, `"Has active pass for <App Name>"`, `"Open friction screen for <App Name>"`).
- Inside `CheckFrictionIntent.perform()`:
  1. If `PassStore.shared.hasActivePass(for: appName)` → return `.result()` immediately without touching `FrictionRouter` or requesting foreground.
  2. Otherwise set `FrictionRouter.shared.startPause(appName: appName, holdSeconds: holdSeconds, passMinutes: passMinutes, isPreview: false)` and call `do { try await continueInForeground(alwaysConfirm: false) } catch { /* system denied foreground continuation */ }`, then return `.result()`.
- Inside `OpenFrictionScreenIntent.perform()`: call `FrictionRouter.shared.startPause(...)` and return `.result()`.
- Add `ScreenFrictionShortcuts: AppShortcutsProvider` with an `AppShortcut` for `CheckFrictionIntent` (remember: AppShortcuts phrases must contain `\(\.applicationName)`).

- [ ] **Step 3: Commit**

```bash
git add ScreenFriction/Intents/FrictionIntents.swift ScreenFrictionTests/FrictionIntentsTests.swift
git commit -m "feat: add iOS 26 AppIntents (CheckFriction, HasActivePass, OpenFrictionScreen)"
```

---

### Task 5: Threshold SwiftUI Views & App Entry Point

**Files:**
- Create: `ScreenFriction/UI/Theme.swift`
- Create: `ScreenFriction/UI/ThresholdEmblem.swift`
- Create: `ScreenFriction/UI/TicketCard.swift`
- Create: `ScreenFriction/UI/PauseView.swift`
- Create: `ScreenFriction/UI/HomeView.swift`
- Create: `ScreenFriction/App/ScreenFrictionApp.swift`

**Interfaces:**
- Consumes: `CountdownModel`, `CountdownSnapshot`, `ActivePass` (Task 2); `FrictionRouter`, `PauseSession` (Task 3).
- Produces: Complete SwiftUI presentation (`ScreenFrictionApp` → switches cleanly between `HomeView` and `PauseView(session:).id(session.id)`, forces `.preferredColorScheme(.dark)`, handles `.onChange(of: scenePhase)` background reset and `.onOpenURL`).

- [ ] **Step 1: Implement `Theme.swift`, `ThresholdEmblem.swift`, and `TicketCard.swift`**

- `Theme.swift`: exact hex colors from Global Constraints, canvas backdrop view modifier (`#11120E` + subtle top radial sage glow `rgba(156,175,136,0.09)`), typography helpers (serif countdown, serif prompt, tracked uppercase micro-label).
- `ThresholdEmblem.swift`: native SwiftUI `Canvas` (72×72 default) faithfully drawing the split-circle emblem (left sage-gradient filled semicircle `#B1C29D`→`#879976`, center vertical rounded divider `#BCCAA8`, right open rounded arc `#BCCAA8`) with optional `isBreathing: Bool` animation (4.6s ease-in-out scale `0.97...1.035`, opacity `0.84...1.0`), respecting `@Environment(\.accessibilityReduceMotion)`.
- `TicketCard.swift`: generic container `@ViewBuilder top` and `@ViewBuilder bottom` on `#1C1E19` with `22pt` corner radius, hairline border, drop shadow, dashed perforation divider (`rgba(234,232,223,0.14)`), and `20pt` semicircular left/right notches cut in `#11120E` canvas color with hairline edge.

- [ ] **Step 2: Implement `PauseView.swift`**

- Driven by `TimelineView(.periodic(from: .now, by: 0.1))` computing `CountdownModel.snapshot(startedAt: session.startedAt, now: context.date, durationSeconds: session.holdSeconds)`.
- Calls `router.handleReadyReached()` once when `snapshot.isReady` flips from `false` to `true` (via `.onChange(of: snapshot.isReady)`).
- Matches MVP v1 layout & exact Spanish copy:
  - Header: `ThresholdEmblem(isBreathing: !snapshot.isReady)` + `"\(session.appName.uppercased()) · \(snapshot.isReady ? "PASE" : "PAUSA")"` + subtle `PRUEBA` pill when `session.isPreview`.
  - `TicketCard` top: status dot + `HOLD · \(session.holdSeconds) s` (terracotta) / `PASS · \(session.passMinutes) min` (ochre), right-aligned `session.appName`, 2-digit tabular New York serif countdown (`String(format: "%02d", snapshot.remainingSeconds)`), `3pt` progress bar (`scaleEffect(x: snapshot.progress, anchor: .leading)`), Spanish prompt (`¿Realmente necesitás abrir \(session.appName) ahora?` → `Listo. ¿Seguís queriendo entrar?`).
  - `TicketCard` bottom: full-width `52pt` sage CTA button **"No entrar"** (`router.handleCancel()`).
  - Below card: full-width `48pt` ghost button disabled during hold (`Esperá \(snapshot.remainingSeconds)s para entrar`) → ochre-tinted enabled button when ready (`Entrar a \(session.appName) (\(session.passMinutes) min) →`, calling `Task { await router.handleEnter() }`).
  - Footer: `Una pausa breve antes de decidir.`

- [ ] **Step 3: Implement `HomeView.swift` and `ScreenFrictionApp.swift`**

- `HomeView.swift` (Option A):
  - Driven by `TimelineView(.periodic(from: .now, by: 1.0))` reading `router.activePasses(at: context.date)` (referencing `router.passesRevision` so revoking updates immediately).
  - Header: `ThresholdEmblem(isBreathing: false)` + `SCREEN FRICTION`.
  - `TicketCard` top: status dot + `PASES ACTIVOS` (ochre when non-empty, muted when empty). When active passes exist: list each pass with `displayName`, tabular `mm:ss` remaining countdown, and compact **"Revocar"** pill calling `router.revokePass(key: pass.passKey)`. When empty: serif `Sin pases activos` + subtle subtitle `Abrí una app protegida para activar la pausa.`
  - `TicketCard` bottom: full-width sage CTA button **"Probar pausa"** calling `router.startPause(appName: "Binance", isPreview: true)`.
  - Footer: `Atajos activa la pausa al abrir una app.`
- `ScreenFrictionApp.swift`:
  - `@main struct ScreenFrictionApp: App` with `@State private var router = FrictionRouter.shared` and `@Environment(\.scenePhase) private var scenePhase`.
  - Renders `PauseView(session: session).id(session.id)` when `router.activeSession` is non-nil, else `HomeView()`, wrapped in `.preferredColorScheme(.dark)` and `.statusBarHidden(false)`.
  - `.onChange(of: scenePhase)` calls `router.handleSceneBackground()` when `newPhase == .background`.
  - `.onOpenURL { router.handleDeepLink($0) }`.

- [ ] **Step 4: Commit**

```bash
git add ScreenFriction/UI/ ScreenFriction/App/ScreenFrictionApp.swift
git commit -m "feat: add Threshold SwiftUI PauseView, HomeView, and app entry point"
```

---

### Task 6: GitHub Actions `.ipa` Pipeline, Docs & Live macOS CI Verification

**Files:**
- Create: `.github/workflows/build-ipa.yml`
- Modify: `docs/ios-setup.md`
- Modify: `README.md`

**Interfaces:**
- Consumes: `project.yml`, `ScreenFriction/`, `ScreenFrictionTests/` (Tasks 1–5).
- Produces: Green GitHub Actions run on `macos-latest` with passing `xcodebuild test` and verified `ScreenFriction.ipa` artifact ready for `iloader`.

- [ ] **Step 1: Create `.github/workflows/build-ipa.yml`**

Workflow triggered on `push` (`branches: [main]`), `pull_request`, and `workflow_dispatch`, running on `macos-latest`:
1. `actions/checkout@v4`
2. Print `xcodebuild -version` and `xcrun simctl list runtimes`
3. Install `xcodegen` if missing (`command -v xcodegen >/dev/null || brew install xcodegen`) and run `xcodegen generate`
4. Dynamically pick the newest available iPhone simulator UDID via Python parsing `xcrun simctl list devices available -j` and run:
   ```bash
   xcodebuild test \
     -project ScreenFriction.xcodeproj \
     -scheme ScreenFriction \
     -destination "id=$SIMULATOR_UDID" \
     -resultBundlePath build/TestResults.xcresult
   ```
5. Build unsigned Release `.app`:
   ```bash
   xcodebuild build \
     -project ScreenFriction.xcodeproj \
     -scheme ScreenFriction \
     -configuration Release \
     -sdk iphoneos \
     -derivedDataPath build \
     CODE_SIGNING_ALLOWED=NO \
     CODE_SIGNING_REQUIRED=NO \
     CODE_SIGN_IDENTITY=""
   ```
6. Package `build/Build/Products/Release-iphoneos/ScreenFriction.app` into `Payload/ScreenFriction.app` → `zip -qry ScreenFriction.ipa Payload`, then assert `unzip -l ScreenFriction.ipa` contains both `Payload/ScreenFriction.app/Info.plist` and `Payload/ScreenFriction.app/ScreenFriction`.
7. Upload `ScreenFriction.ipa` via `actions/upload-artifact@v4` (`name: ScreenFriction-ipa`, `retention-days: 30`).

- [ ] **Step 2: Rewrite `docs/ios-setup.md` and update `README.md`**

- `docs/ios-setup.md` (Spanish): concise setup guide covering:
  1. Descargar `ScreenFriction.ipa` desde GitHub Actions (o `gh run download`) e instalarlo por USB con `iloader`.
  2. Configurar el Shortcut de Binance en iOS 27 (trigger `When [Binance] is [Opened] >` con `Run Immediately` y `Notify When Run: OFF`):
     - **Opción 1 (1 sola acción):** `Check Friction` (`App Name: Binance`, `Hold Seconds: 10`, `Pass Minutes: 5`).
     - **Opción 2 (fallback 100% sin prompts si iOS pide confirmación):** `Has Active Pass` (`Binance`) → `If [Has Active Pass] is No` → `Open Friction Screen` (`Binance`).
  3. Mantener `ScreenFrictionReturn` como respaldo para otras apps (Binance abre directo por Universal Link).
- `README.md`: reflect the native Swift + SwiftUI architecture, Threshold design, GitHub Actions `$0/year` build pipeline, and link to `docs/ios-setup.md`.

- [ ] **Step 3: Commit, push, and verify live on GitHub Actions (`macos-latest`)**

```bash
git add .github/workflows/build-ipa.yml docs/ios-setup.md README.md
git commit -m "ci: add macOS GitHub Actions test and unsigned .ipa workflow with iOS setup docs"
git push origin main
```

Watch the run with `gh run list --limit 5` and `gh run watch <run-id> --exit-status`.
- If any Swift 6 compiler warning/error or test failure occurs on Xcode 26, inspect with `gh run view <run-id> --log-failed`, fix the root cause cleanly, commit, push, and re-verify until `xcodebuild test` AND `ScreenFriction.ipa` artifact upload both exit `0`!
- Finally verify artifact downloadability (`gh run view <run-id>` shows `ScreenFriction-ipa` artifact).
