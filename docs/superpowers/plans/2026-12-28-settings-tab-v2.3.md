# ScreenFriction v2.3.0 — 4ª Pestaña «Ajustes» (Implementation Plan)

**Spec:** [2026-12-28-settings-tab-v2.3-design.md](../specs/2026-12-28-settings-tab-v2.3-design.md)
**Ejecución:** Native directamente sobre `main`.

---

## Task 1 — Helper de resumen de defaults + extracción de `GlobalDefaultsEditorView`
- Agregar `ThresholdFormatting.defaultsSummary(for defaults: GlobalRuleDefaults) -> String` en `ScreenFriction/UI/Theme.swift`.
- Crear `ScreenFriction/UI/GlobalDefaultsEditorView.swift` extrayendo `GlobalDefaultsEditorSheet` desde `RulesView.swift` como `public struct GlobalDefaultsEditorView: View` (manteniendo exacto comportamiento, sliders, límites v2.2 y alerta de rechazo si el bloqueo se activa mid-edit).
- Agregar `ScreenFrictionTests/ThresholdFormattingTests.swift` cubriendo `defaultsSummary`, `durationSeconds` y `countdownDisplay`.

## Task 2 — Crear `SettingsView` y conectar 4ª pestaña en `MainTabView`
- Crear `ScreenFriction/UI/SettingsView.swift` con las 4 secciones:
  1. `Bloqueo de configuración` (Modo Estricto completo + `SettingsLockEditorView`).
  2. `Defaults globales` (resumen compacto + acceso a `GlobalDefaultsEditorView` + toggle `Auto-registrar apps nuevas`).
  3. `Preferencias` (`Apariencia` + `Notificaciones locales` con refresh en `.task` y `scenePhase == .active`).
  4. `Herramientas` (`Probar pantalla de pausa` + `Restablecer datos` con alertas de confirmación y bloqueo).
- Actualizar `ScreenFriction/UI/MainTabView.swift` con `MainTab` (`today`, `rules`, `metrics`, `settings`), `TabView(selection: $selectedTab)`, callback `onOpenSettings` hacia `RulesView`, y 4ª pestaña `Ajustes` (`gearshape`).

## Task 3 — Limpiar `RulesView` (con banner compacto de bloqueo) y `MetricsView`
- Actualizar `ScreenFriction/UI/RulesView.swift`:
  - Remover `GlobalDefaultsEditorSheet`, sección `Herramientas`, tarjeta completa de Modo Estricto, estado de notificaciones y alertas de reset.
  - Agregar `onOpenSettings: (() -> Void)?` y banner compacto de Modo Estricto (solo visible cuando `lockState != .disabled`) que salta a **Ajustes** en 1 tap.
- Actualizar `ScreenFriction/UI/MetricsView.swift`:
  - Remover el botón duplicado `Restablecer` de la toolbar, sus alertas y el `TimelineView` asociado, conservando `let _ = router.configRevision` para recalcular `daysWithinLimits`.

## Task 4 — Bump de versión (`2.3.0` / build `6`), CI y documentación
- Actualizar `project.yml` (`MARKETING_VERSION: "2.3.0"`, `CURRENT_PROJECT_VERSION: "6"`).
- Actualizar `.github/workflows/build-ipa.yml` para verificar `CFBundleShortVersionString == "2.3.0"`.
- Actualizar `README.md` y `docs/ios-setup.md` reflejando las 4 pestañas (`Hoy`, `Reglas`, `Métricas`, `Ajustes`) y `v2.3.0`.

## Task 5 — Revisión completa y verificación CI + descarga `.ipa`
- Revisión whole-branch con subagente `Senior iOS Code Reviewer` y corrección de hallazgos.
- Push a `origin/main`, esperar GitHub Actions (`macos-26-intel`): verificar 0 errores, 0 Swift warnings, todos los `XCTest` pasando y `Info.plist` verificado.
- Descargar el artefacto final a `/home/lucho/Projects/screen-friction/ScreenFriction.ipa`.
