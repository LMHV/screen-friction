# ScreenFriction v2.3.0 — 4ª Pestaña «Ajustes» (Design Spec)

**Fecha:** 2026-12-28
**Versión objetivo:** `2.3.0` (build `6`)
**Enfoque elegido:** Enfoque 1 — 4ª pestaña **Ajustes** en la barra inferior con toda la configuración global y herramientas + banner compacto de estado de Modo Estricto en **Reglas**.

---

## 1. Intención y por qué

Hasta `v2.2.0`, la app tenía 3 pestañas (`Hoy`, `Reglas`, `Métricas`) y `RulesView` (~1.100 líneas) acumulaba 5 bloques heterogéneos: Bloqueo de configuración (Modo Estricto), Apps protegidas, Grupos compartidos, Horarios protegidos y la tarjeta Herramientas (Apariencia, Notificaciones, Auto-registro/Defaults, Probar pausa y Restablecer datos). Además, `MetricsView` duplicaba un botón destructivo `Restablecer` en su toolbar.

Separar toda la configuración global y herramientas a su propia 4ª pestaña **Ajustes**:
- Deja **Reglas** limpia y enfocada exclusivamente en las reglas de protección (apps, grupos, horarios).
- Reúne toda la configuración de la app (Modo Estricto, Defaults globales, Preferencias y Herramientas) en una única pantalla organizada en tarjetas temáticas.
- Elimina controles destructivos duplicados en **Métricas**.

---

## 2. Objetivos y no-objetivos

### Objetivos
- Agregar una 4ª pestaña **Ajustes** (`gearshape`) a `MainTabView` con selección programática (`MainTab`).
- Mover a `SettingsView` las 4 secciones de configuración global:
  1. **Bloqueo de configuración (Modo Estricto)** (tarjeta completa + sheet `SettingsLockEditorView`).
  2. **Defaults globales** (resumen compacto de valores vigentes + botón/fila para abrir `GlobalDefaultsEditorView` + toggle `Auto-registrar apps nuevas`).
  3. **Preferencias** (`Apariencia` Sistema/Claro/Oscuro + `Notificaciones locales` con estado y acción de permiso).
  4. **Herramientas** (`Probar pantalla de pausa` + `Restablecer datos` con confirmación y respeto estricto de Modo Estricto).
- Dejar `RulesView` solo con:
  - Un **banner compacto de estado** cuando `settingsLock.isEnabled == true` (oculto cuando está desactivado) que muestra el estado/cuenta regresiva y al tocarlo navega directo a la pestaña **Ajustes**.
  - `Apps protegidas`, `Grupos compartidos` y `Horarios protegidos`.
- Extraer `GlobalDefaultsEditorView` a su propio archivo (`ScreenFriction/UI/GlobalDefaultsEditorView.swift`) siguiendo el patrón de los otros 4 editores.
- Remover el botón `Restablecer` duplicado de la toolbar de `MetricsView`.
- Preservar al 100% las invariantes de Regla C (Modo Estricto) y compatibilidad de `config.json`.

### No-objetivos
- No se modifican modelos de dominio, `FrictionRouter`, `SettingsLockEngine`, `PolicyEngine`, `AppIntents`, ni el formato de persistencia JSON.
- No se agregan nuevas reglas, filtros ni dependencias externas.

---

## 3. Enfoques evaluados

| Enfoque | Descripción | Trade-off | Decisión |
|---|---|---|---|
| **Enfoque 1** | 4ª pestaña **Ajustes** con *toda* la config global (incluyendo Modo Estricto) + banner compacto de estado en **Reglas** con acceso 1-tap a **Ajustes**; sin botón duplicado en **Métricas**. | Requiere 1 tap desde el banner de **Reglas** para gestionar desbloqueos, a cambio de unificar toda la config global en un solo lugar y limpiar **Reglas**. | **Elegido** |
| **Enfoque 2** | 4ª pestaña **Herramientas** solo con preferencias/defaults/utilidades, dejando Modo Estricto completo arriba de **Reglas**. | Evita 1 tap al gestionar desbloqueos desde **Reglas**, pero parte la configuración global en dos pestañas y mantiene una tarjeta permanente en **Reglas**. | Descartado |

---

## 4. Decisiones de diseño e invariantes

- **Navegación (`MainTabView`):** enum `MainTab` (`today`, `rules`, `metrics`, `settings`) con `TabView(selection: $selectedTab)`. `RulesView` recibe un callback opcional `onOpenSettings: (() -> Void)?` para saltar a `.settings` desde el banner de Modo Estricto.
- **Timers 1 Hz:**
  - `RulesView` mantiene `TimelineView(.periodic(from: .now, by: 1.0))` **solo** cuando `config.settingsLock.isEnabled` (necesario para actualizar el banner y destrabar/trabar filas en vivo al cambiar el estado del bloqueo).
  - `SettingsView` usa el mismo patrón condicional (`if config.settingsLock.isEnabled`) para actualizar la tarjeta de Modo Estricto y los botones protegidos por `canModify`.
  - `MetricsView` queda sin `TimelineView` (solo se re-renderiza cuando cambian `metricsRevision` o `configRevision`).
- **Regla C en `SettingsView`:**
  - Permitido siempre (incluso bloqueado): `Apariencia`, pedir/abrir permisos de `Notificaciones locales`, `Probar pantalla de pausa`, solicitar/cancelar espera de desbloqueo y activar espera cumplida.
  - Bloqueado cuando `!canModify`: `Configurar` Modo Estricto, `Editar` Defaults globales, toggle `Auto-registrar apps nuevas`, y `Restablecer datos`.
- **Resumen de Defaults globales:** helper puro `ThresholdFormatting.defaultsSummary(for:)` con tests unitarios en `ScreenFrictionTests`.
- **Release:** `MARKETING_VERSION = 2.3.0`, `CURRENT_PROJECT_VERSION = 6`, verificación CI en `.github/workflows/build-ipa.yml`, y actualización de `README.md` y `docs/ios-setup.md`.
