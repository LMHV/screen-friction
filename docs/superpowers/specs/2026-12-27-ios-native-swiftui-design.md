# `screen-friction` — Phase 2 Native iOS SwiftUI App Design

**Date:** 2026-12-27  
**Repo:** `/home/lucho/Projects/screen-friction` (`https://github.com/LMHV/screen-friction`, public)  
**Size:** Compact project (full rewrite of the runtime from Scriptable + Astro into a 100% native iOS SwiftUI app with `AppIntents` and GitHub Actions `.ipa` builds)

---

## 1. Intent & Why

Replace MVP v1 (Scriptable + Astro `WKWebView`) with a **100% native Swift + SwiftUI iOS app (`ScreenFriction.ipa`)**, compiled for **$0/year** from Linux on GitHub Actions `macos-latest` runners and sideloaded onto the user's iPhone via **`iloader`** (USB) / SideStore.

MVP v1 validated the 10-second Threshold pause and 5-minute pass loop on Binance, but hit fundamental Scriptable limitations on device:
- Launching Scriptable via URL scheme or legacy `Run Script` always flashes the **Shortcuts** app first.
- Checking temporary passes in Shortcuts required fragile iCloud Drive file-reading boilerplate per app.
- Scriptable adds native chrome/top bar and `WKWebView` startup latency, and lacks native SwiftUI haptics.

Moving to a native SwiftUI app with modern iOS `AppIntents` eliminates the Shortcuts flash on entry, shrinks active-pass checks to ~1 ms in `UserDefaults`, removes the Scriptable/Astro/Node toolchain completely, gives instant native cold launch (<50 ms) with matching dark launch screen, and adds native haptics.

---

## 2. Goals, Non-Goals & Anti-Goals

### Goals
- Intercept opening **Binance** (and any app name passed as an intent parameter) via iOS Shortcuts and show a fullscreen, Threshold-styled **10-second** native SwiftUI pause screen with zero Shortcuts app flash on entry and zero UI switch when an active pass exists.
- Port the Threshold visual aesthetic from MVP v1 faithfully into native SwiftUI (warm olive-charcoal `#11120E`, elevated card `#1C1E19`, breathing split-circle emblem, ticket-stub card with semicircular side notches and dashed perforation, native New York serif countdown, sage primary **"No entrar"** CTA, ochre unlocked **"Entrar a <App> (5 min) →"** secondary action, and Spanish UI copy).
- 1-tap **"No entrar"** at any time → haptic feedback and return directly to the iOS Home Screen without bouncing through Shortcuts.
- 1-tap **"Entrar a <App> (5 min) →"** once unlocked → haptic feedback, persist 5-minute pass in `UserDefaults`, and open the target app cleanly (attempting Universal Link for Binance with automatic fallback to `ScreenFrictionReturn`).
- When launched manually from the Home Screen icon, show a minimal Threshold-styled **Home** screen displaying active passes (live remaining time + 1-tap **Revocar**) and a **"Probar pausa"** preview button.
- Replace the Astro/Node/Scriptable files in the repo with a clean Swift/XcodeGen project (preserving historical specs/plans under `docs/superpowers/`).
- Automate unit testing (`xcodebuild test` on iOS Simulator) and unsigned `.ipa` packaging (`ScreenFriction.ipa`) on free GitHub Actions `macos-latest` runners.

### Non-Goals (Phase 2)
- `FamilyControls` / Screen Time API (requires paid $99/year Apple Developer account + Apple entitlement approval).
- Keeping the legacy Scriptable build (`dist/screen-friction.js`) or Astro web preview in parallel.
- In-app Settings screen, per-app timer/scheme editor, usage history/streaks, AI reflection chat, widgets, light mode, or App Store distribution.

### Anti-Goals
- Infinite automation loop when returning to Binance after granting a pass.
- Visible Shortcuts app flash when opening Binance (with or without an active pass) or when tapping **"No entrar"**.
- White launch screen flash before SwiftUI renders.
- System confirmation prompts interrupting daily app launches.
- Runtime network calls, third-party Swift package dependencies, or paid-only entitlements (App Groups, iCloud, Push).

---

## 3. Constraints

- **No local macOS machine:** Development happens on Linux; compilation, simulator unit tests, and `.ipa` packaging run on GitHub Actions `macos-latest` (macOS 26 / Xcode 26.x / iOS 26 SDK).
- **Target device:** User's iPhone running **iOS 27** with system language set to **English** (Shortcuts has inline trigger blocks `When [Binance] is [Opened] >` at the top of regular Shortcuts; `ScreenFrictionReturn` already exists on device).
- **Deployment target:** `iOS 26.0`, Swift 6 concurrency clean.
- **Free Apple ID sideloading (`iloader` / SideStore):** CI produces an **unsigned** Release `.ipa` (`CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO`). `iloader` signs on install with a free secondary Apple ID. All `AppIntent` types live inside the main app target so intents and SwiftUI share `UserDefaults.standard` and `@MainActor` state in-process with **zero** extra entitlements.
- **Personal sideloading exit API:** Using `UIControl().sendAction(#selector(NSXPCConnection.suspend), to: UIApplication.shared, for: nil)` on **"No entrar"** is acceptable because this app is strictly personal/sideloaded and never submitted to the App Store.

---

## 4. Approaches Considered

1. **Approach 1 (Selected) — 100% Native Swift + SwiftUI (drop Astro, Node, and Scriptable):**
   - Port the already-finalized Threshold UI into native SwiftUI with `xcodegen` (`project.yml`), native `XCTest` unit tests in CI, and a single toolchain.
   - *Tradeoff:* Loses instant Linux browser preview (`astro dev`); UI polish is validated via GitHub Actions (~1–2 min) + USB install with `iloader` (~5 s). Chosen because the visual design is already locked from v1 and instant native launch (<50 ms) with shared Threshold tokens across Pause + Home directly serves the goal.
2. **Approach 2 (Not selected) — Hybrid Swift shell + Astro `WKWebView` (drop Scriptable only):**
   - Kept Linux browser preview (`pnpm dev`) and Vitest tests, but carried two toolchains (Node/Astro + Swift), a JS↔Swift bridge, and `WKWebView` cold-start warm-up overhead.

---

## 5. Architecture & Design Decisions

### Decisions Confirmed With the User
- **No parallel Scriptable build:** Remove Astro, Node, Vitest, and Scriptable files from the repo; keep `docs/superpowers/` history.
- **100% Native Swift + SwiftUI** (Approach 1).
- **Manual launch behavior (Option A):** Minimal Threshold-styled Home screen showing active passes (with 1-tap revoke) + a **"Probar pausa"** preview button; no Settings screen yet.
- **Direct Home Screen exit on "No entrar":** Minimize directly via `suspend` selector without bouncing through Shortcuts.

### Agent Calls (confirm or override)

#### 1. Repository Layout & XcodeGen
Keep the Xcode project generated from `project.yml` so `.pbxproj` XML is never hand-edited or committed (`ScreenFriction.xcodeproj/` in `.gitignore`):

```text
.
├── .github/workflows/build-ipa.yml
├── project.yml
├── ScreenFriction/
│   ├── App/
│   │   └── ScreenFrictionApp.swift
│   ├── Core/
│   │   ├── AppExitCoordinator.swift
│   │   ├── AppNameSanitizer.swift
│   │   ├── CountdownModel.swift
│   │   ├── FrictionRouter.swift
│   │   ├── Haptics.swift
│   │   └── PassStore.swift
│   ├── Intents/
│   │   └── FrictionIntents.swift
│   ├── UI/
│   │   ├── HomeView.swift
│   │   ├── PauseView.swift
│   │   ├── Theme.swift
│   │   ├── ThresholdEmblem.swift
│   │   └── TicketCard.swift
│   └── Resources/
│       └── Assets.xcassets/
│           ├── AppIcon.appiconset/
│           └── LaunchBackground.colorset/
├── ScreenFrictionTests/
│   └── ... (XCTest unit test suite)
├── docs/
│   ├── ios-setup.md                  # Updated Spanish guide for native .ipa + iOS 27 Shortcuts
│   └── superpowers/                  # Historical specs & plans preserved
└── README.md
```

- **Bundle ID:** `com.lmhv.screenfriction` (re-signed automatically by `iloader` on install).
- **Orientation:** Portrait only (`UIInterfaceOrientationPortrait`).
- **Launch Screen:** `UILaunchScreen` with `UIColorName: LaunchBackground` (`#11120E`) so cold start is seamlessly dark olive-charcoal with zero white flash.
- **App Icon:** Minimal 1024×1024 Threshold split-circle emblem on `#11120E` in `AppIcon.appiconset`.

#### 2. Core Domain Logic (Pure & Unit-Tested)
- **`AppNameSanitizer`:** Mirrors MVP v1 sanitization — keeps `[A-Za-z0-9 _-]`, collapses runs of whitespace to single space, trims, caps at 40 chars, defaults empty input to `"Binance"`. Normalization key (`passKey`) lowercases and replaces spaces with `-` (e.g. `"Binance"` → `"binance"`), so case differences in Shortcuts parameters never create duplicate passes.
- **`PassStore`:** Stores `[String: TimeInterval]` (pass key → Unix expiry timestamp) plus display name in `UserDefaults` (injectable `UserDefaults` and `clock: () -> Date` for deterministic unit tests).
  - `hasActivePass(for appName: String, at now: Date) -> Bool` — strict `expiry > now`.
  - `grantPass(for appName: String, minutes: Int, at now: Date)` — clamps minutes to `1...120` (default `5`), saves expiry `now + minutes * 60`.
  - `revokePass(for appName: String)` — removes key immediately.
  - `activePasses(at now: Date) -> [ActivePass]` — prunes expired entries and returns remaining passes sorted by soonest expiry.
- **`CountdownModel`:** Pure monotonic snapshot computed from `(startedAt: Date, now: Date, durationSeconds: Int)`:
  - `remainingSeconds = max(0, Int(ceil(remaining)))`
  - `progress = clamp(elapsed / duration, 0...1)`
  - `isReady = remaining <= 0`
  - Immune to background timer throttling or frame drops.
- **`FrictionRouter` (`@Observable @MainActor` singleton):**
  - Holds `activeSession: PauseSession?` (`id: UUID`, `appName: String`, `holdSeconds: Int` clamped `1...120` default `10`, `passMinutes: Int` clamped `1...120` default `5`, `isPreview: Bool`).
  - Starting a new pause creates a fresh `UUID` so re-triggering the intent always resets the 10-second countdown cleanly.
  - **Background reset rule:** When `scenePhase` transitions to `.background` while a pause is open, `FrictionRouter` clears `activeSession = nil` so manually opening the app later always lands cleanly on `HomeView` (not a stale pause).
  - **Double-tap guard:** Each pause session locks exit actions after the first tap on Cancel or Enter so duplicate URL opens or duplicate pass writes cannot happen.

#### 3. iOS 26 `AppIntents` Strategy (Zero-Flash + Zero-Prompt Safety Net)
Expose **three** clean intents in `FrictionIntents.swift` (with English titles/parameters matching the user's English iOS 27 Shortcuts UI, and Swift 6 `nonisolated` static metadata):

1. **`CheckFrictionIntent`** (`title: "Check Friction"`):
   - `supportedModes = [.background, .foreground(.dynamic)]`
   - Parameters: `appName: String = "Binance"`, `holdSeconds: Int = 10`, `passMinutes: Int = 5`.
   - Checks `PassStore.shared.hasActivePass(for: appName)`.
   - If active → returns immediately in background (zero UI, zero flash).
   - If not active → configures `FrictionRouter.shared.startPause(...)` and calls `try await continueInForeground(alwaysConfirm: false)` (catching foreground denial gracefully without crashing).
2. **`HasActivePassIntent`** (`title: "Has Active Pass"`):
   - `supportedModes = .background`
   - Parameter: `appName: String = "Binance"`.
   - Returns `Bool` (`some IntentResult & ReturnsValue<Bool>`) in ~1 ms completely headlessly.
3. **`OpenFrictionScreenIntent`** (`title: "Open Friction Screen"`):
   - `supportedModes = .foreground(.immediate)`
   - Parameters: `appName: String = "Binance"`, `holdSeconds: Int = 10`, `passMinutes: Int = 5`.
   - Configures `FrictionRouter.shared.startPause(...)` and lets iOS launch `ScreenFriction` straight to foreground with **zero** Shortcuts app flash and **zero** confirmation prompt.

*Why ship both patterns?* The user can immediately test the 1-action Shortcut (`Check Friction`). Because iOS occasionally displays a confirmation banner for `.foreground(.dynamic)` inside background automations, having `Has Active Pass` + `Open Friction Screen` already in the same `.ipa` gives an instant, 100% prompt-free 2-action Shortcut without needing a rebuild.

#### 4. Exit Transitions & Haptics (`AppExitCoordinator` & `Haptics`)
- **Preview mode (`isPreview == true`, launched from HomeView's "Probar pausa"):**
  - Tapping **"No entrar"** or **"Entrar"** triggers the corresponding haptic and simply clears `activeSession` back to `HomeView` — never writes a real pass, never suspends the app, and never invokes Binance/Shortcuts.
- **Live mode (`isPreview == false`, launched from Shortcuts):**
  - **"No entrar" (Cancel):** Light impact haptic (`UIImpactFeedbackGenerator(style: .light)`), clears `activeSession`, and minimizes directly to Home Screen via `UIControl().sendAction(#selector(NSXPCConnection.suspend), to: UIApplication.shared, for: nil)`.
  - **"Entrar a <App> (5 min) →" (Enter):** Success notification haptic (`UINotificationFeedbackGenerator().notificationOccurred(.success)`), calls `PassStore.shared.grantPass(for: appName, minutes: passMinutes)`, clears `activeSession`, and launches the target app via a strict 2-step chain (skipping custom third-party URL schemes to avoid iOS confirmation prompts):
    1. If `passKey` has a verified Universal Link (initial mapping: `"binance" -> https://app.binance.com/`, verified live against Binance's AASA `89H83DPVB8.com.czzhao.binance` with `paths: ["*"]`), call `UIApplication.shared.open(url, options: [.universalLinksOnly: true])`. Using `.universalLinksOnly: true` guarantees iOS opens Binance directly with zero Shortcuts flash and will **never** fall back to Safari if the app isn't installed.
    2. If `open` reports `false` (or the app has no Universal Link mapping), automatically fall back to `shortcuts://run-shortcut?name=ScreenFrictionReturn&input=text&text=enter:<SanitizedApp>`.
  - `Info.plist` includes `LSApplicationQueriesSchemes`: `shortcuts` only.
- **Ready transition haptic:** Soft impact haptic (`UIImpactFeedbackGenerator(style: .soft)`) once when countdown crosses from `holding` to `ready`.

#### 5. SwiftUI Views (Threshold Aesthetic)
- **Palette & Typography (`Theme.swift`):** Exact hex tokens from MVP v1 (`#11120E` canvas with subtle top sage radial glow, `#1C1E19` card, `rgba(234,232,223,0.08)` hairline border, `#EAE8DF` primary ink, `#8D8E84` secondary ink, `#6D6F65` muted ink, `#9CAF88` sage primary CTA with `#141612` ink, `#C87D66` terracotta `HOLD`, `#C9A762` ochre `PASS`); `Font.system(..., design: .serif)` with `.monospacedDigit()` for countdown numerals.
- **`PauseView`:**
  - Driven by `TimelineView(.periodic(from: .now, by: 0.1))` reading `CountdownModel` (monotonic `Date`).
  - Header: `ThresholdEmblem` (gentle breathing scale/opacity during `holding`, steady when `ready`, disabled when `accessibilityReduceMotion` is enabled) + `<APP> · PAUSA` (→ `<APP> · PASE`), plus a subtle `PRUEBA` pill when `isPreview == true`.
  - `TicketCard`: top section with status dot + `HOLD · 10 s` / `PASS · 5 min`, app name, 2-digit serif countdown (`10` → `00`), thin animated progress bar, Spanish reflective prompt (`¿Realmente necesitás abrir <App> ahora?` → `Listo. ¿Seguís queriendo entrar?`); notched perforated divider; bottom stub containing full-width sage **"No entrar"** button.
  - Below card: secondary ghost button (disabled muted `Esperá Xs para entrar` during hold → ochre-tinted border `Entrar a <App> (5 min) →` when ready).
  - Footer: whisper line (`Una pausa breve antes de decidir.`).
- **`HomeView` (Option A):**
  - Header: `ThresholdEmblem` + `SCREEN FRICTION`.
  - `TicketCard`:
    - Top section: `PASES ACTIVOS` badge + live-updating list (via `TimelineView(.periodic(from: .now, by: 1))`) of active passes with app name, remaining `mm:ss`, and a compact **"Revocar"** button; when none exist, calm empty state (`Sin pases activos` + short subtitle explaining Shortcuts triggers pauses automatically).
    - Bottom stub: full-width sage **"Probar pausa"** button launching a 10-second preview for `"Binance"`.
  - Footer: minimal whisper line (`Atajos activa la pausa al abrir una app.`).

#### 6. CI Pipeline (`.github/workflows/build-ipa.yml`)
- Triggers: `push` to `main`, `pull_request`, and `workflow_dispatch`.
- Runner: `macos-latest` (public repo → $0/year).
- Steps:
  1. Checkout repo and print Xcode / SDK version (`xcodebuild -version`).
  2. Install `xcodegen` via `brew install xcodegen` if not already present, then run `xcodegen generate`.
  3. Discover an available iPhone Simulator UDID dynamically via `xcrun simctl list devices available -j` and run `xcodebuild test -project ScreenFriction.xcodeproj -scheme ScreenFriction -destination "id=<UDID>"`.
  4. Build unsigned Release `.app` for `iphoneos` (`CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=""`).
  5. Package `Payload/ScreenFriction.app` into `ScreenFriction.ipa`, assert the zip contains `Payload/ScreenFriction.app/Info.plist` and `Payload/ScreenFriction.app/ScreenFriction`, and upload `ScreenFriction.ipa` as a build artifact (`actions/upload-artifact@v4`).

---

## 6. Left to the Builder

- Exact SwiftUI animation timing curves, spacing/padding fine-tuning, and Accessibility labels.
- Asset generation for the 1024×1024 `AppIcon` PNG matching the Threshold split-circle emblem.
- Exact `xcrun simctl` simulator selection command in the GitHub Actions workflow.
- Test suite structure and mock/stub helper design in `ScreenFrictionTests/`.
