# `screen-friction` — MVP v1 Design (Short)

**Date:** 2026-12-27
**Repo:** `/home/lucho/Projects/screen-friction` (`https://github.com/LMHV/screen-friction`, public)
**Size:** Small (focused MVP v1 to validate the full Linux → GitHub → Scriptable → iOS Shortcuts loop)

---

## 1. Intent & Why

Build a personal iOS "screen friction" pause screen for the user's own iPhone, developed from Linux at $0/year (no Apple Developer Program, no App Store, no 7-day sideloading). MVP v1 validates the complete end-to-end flow on a single target app (**Binance**) with a calm, editorial aesthetic inspired by **Threshold: AI App Blocker** (`id6825605820`).

## 2. Goals, Non-Goals & Anti-Goals

- **Goals:**
  - Intercept opening **Binance** on iPhone and show a fullscreen, Threshold-styled **10-second** friction pause.
  - Let the user tap **"No entrar"** at any time (1 tap → Home Screen) or **"Entrar a Binance (5 min)"** after 10 seconds (1 tap → opens Binance with a temporary pass and no re-trigger loop).
  - Run **100% offline** and near-instantly inside Scriptable's `WKWebView` from a single compiled file (`dist/screen-friction.js`).
  - Provide a smooth local dev loop on Linux (`astro dev` with a browser mock bridge) and one-tap updates on iPhone via a small Scriptable updater pulling from public `raw.githubusercontent.com`.
- **Non-Goals (MVP v1):**
  - Multi-app settings UI, configurable pass duration picker, AI Gatekeeper reflection chat, usage history/streaks, light/dark toggle, widgets, or Screen Time API (`FamilyControls`).
- **Anti-Goals:**
  - Infinite automation loop when returning to Binance after granting a pass.
  - Visible Scriptable flash when an active pass already exists.
  - Requiring a second tap on Scriptable's native `×` / Done button.
  - Any network dependency during daily app opens.

## 3. Constraints

- **Stack:** Astro + vanilla TypeScript (no UI framework runtime) so the compiled HTML/CSS/JS stays tiny (~5–20 KB) inside `WKWebView`.
- **Offline assets:** No external CDN fonts, scripts, or images at runtime.
- **Scriptable `WebView` limitation:** `WebView` has no programmatic `window.close()` and cannot present fullscreen reliably from a background Shortcut runner.
- **Public repo:** `LMHV/screen-friction` is public, so the updater fetches directly from `raw.githubusercontent.com` without tokens or secrets.

## 4. Approaches Considered

1. **Approach 1 (Selected) — Non-blocking URL Scheme + minimal `ScreenFrictionReturn` shortcut:**
   - The *"Al abrir Binance"* automation checks the pass file in iCloud Drive (`yyyyMMddHHmmss`). If active, it stops silently (zero flash). If expired/missing, it runs `Open URL: scriptable:///run/screen-friction?app=Binance` and exits immediately.
   - Inside Scriptable's fullscreen `WebView`, UI buttons trigger `friction://enter` or `friction://cancel`. `shouldAllowRequest` intercepts them, writes the pass file (on `enter`), and calls `Safari.open("shortcuts://run-shortcut?name=ScreenFrictionReturn&input=text&text=...")`.
   - `ScreenFrictionReturn` (4 blocks) opens Binance on `enter:Binance` or goes to the Home Screen otherwise.
   - *Tradeoff:* 2 tiny Shortcuts pieces instead of 1, but gives true 1-tap UX, zero Shortcut timeouts, and cleanly decouples UI from iOS plumbing.
2. **Approach 2 (Not selected) — Native `Run Script` (`Run In App: ON`) + `Script.setShortcutOutput`:**
   - Everything inside one automation, but `WebView.present(true)` cannot dismiss itself without tapping Scriptable's native `×` / Done button (always 2 taps) and risks iOS Shortcut timeouts / stuck Dynamic Island indicator.
3. **Approach 3 (Dropped) — Host HTML on GitHub Pages via `WebView.loadURL`:**
   - Breaks the 100% offline and instant-open requirement.

## 5. Design & Decisions

### Visual Direction (Threshold `id6825605820`)
- **Palette:** Warm olive-charcoal canvas (`#11120E`), elevated card (`#1C1E19`, hairline border `rgba(234, 232, 223, 0.08)`), warm parchment text (`#EAE8DF`), muted stone secondary (`#8D8E84`), muted sage green (`#9CAF88`) for emblem and primary "No entrar" CTA, soft terracotta (`#C87D66`) for `HOLD` state, warm ochre (`#C9A762`) for `PASS` state.
- **Typography (agent call — offline native stack):** Editorial serif (`ui-serif, "New York", Georgia, serif`) for countdown numerals and reflective question; clean system sans (`-apple-system, BlinkMacSystemFont, sans-serif`) for tracked uppercase micro-labels and controls.
- **Layout:** Safe-area-aware fullscreen (`100dvh`), breathing split-circle Threshold emblem at top + `BINANCE · PAUSA`, centered ticket-stub card with semicircular side notches and dashed perforation line:
  - **State 1 (`holding`, 10 → 1s):** Terracotta `HOLD · 10 s` label, large serif countdown + thin progress bar, brief reflective prompt, full-width sage **"No entrar"** button inside the lower stub; muted status line below (*"Esperá Xs para entrar"*).
  - **State 2 (`ready`, 0s):** Ochre `PASS · 5 min` label, calm prompt (*"Listo. ¿Seguís queriendo entrar?"*), **"No entrar"** remains the prominent sage CTA, and a clean secondary action below activates: **"Entrar a Binance (5 min) →"**.

### Architecture & Files (agent call)
- `src/pages/index.astro` — single-screen UI markup + inline SVG split-circle emblem.
- `src/styles/threshold.css` — visual tokens, ticket-stub geometry, breathing animation, safe-area layout.
- `src/lib/timer.ts` — monotonic 10-second countdown logic (`holding` → `ready`) resistant to timer throttling.
- `src/lib/pass.ts` — local `yyyyMMddHHmmss` timestamp formatting/comparison helper (shared/mirrored in Scriptable wrapper).
- `src/lib/bridge.ts` — `enter(app, minutes)` / `cancel(app)` bridge; navigates to `friction://...` inside Scriptable WebView and falls back to an interactive browser mock banner in `astro dev`.
- `src/scriptable/wrapper.template.js` — Scriptable runtime script: parses `args.queryParameters.app` (default `"Binance"`), injects runtime config, loads embedded HTML, presents `WebView` fullscreen, handles `shouldAllowRequest` for `friction://enter` and `friction://cancel` (plus manual dismiss → `cancel`), writes `iCloud Drive/Scriptable/screen-friction/passes/<App>.txt` (`yyyyMMddHHmmss`), and opens `ScreenFrictionReturn`.
- `scripts/build-scriptable.mjs` — bundles Astro's static build (`dist-web/`) by inlining all CSS/JS into a single HTML string and injecting it into `wrapper.template.js` → outputs `dist/screen-friction.js` (committed to `main` so `raw.githubusercontent.com` serves it directly).
- `scriptable/updater.js` — ~20-line Scriptable script (copied once to iPhone) that downloads `https://raw.githubusercontent.com/LMHV/screen-friction/main/dist/screen-friction.js?t=<timestamp>` and saves it locally to Scriptable's iCloud folder as `screen-friction.js`.
- `docs/ios-setup.md` — concise Spanish setup guide for Scriptable updater, `ScreenFrictionReturn`, and the *"Al abrir Binance"* automation.

### Agent Calls (confirm or override)
- **Temporary pass default:** `5` minutes (`DEFAULT_PASS_MINUTES = 5`).
- **Pass file format:** Local 14-digit integer `yyyyMMddHHmmss` in `iCloud Drive/Scriptable/screen-friction/passes/<App>.txt` so iOS Shortcuts compares it as a plain number with zero locale/timezone parsing issues.
- **Package manager & tests:** `pnpm` + `vitest` for unit tests (`timer`, `pass`, `bridge`, and bundler output checks).
- **Committing `dist/screen-friction.js`:** Checked into `main` so iPhone pulls directly from `raw.githubusercontent.com` without needing CI/Releases in v1.

## 6. Left to the Builder

Exact animation timing curves, Spanish micro-copy polish, asset inlining implementation in `scripts/build-scriptable.mjs`, and test structure.
