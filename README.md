# screen-friction (v2 — Threshold Suite)

App nativa personal para iOS (**Swift 6 + SwiftUI + iOS 26 `AppIntents` + `Swift Charts`**) inspirada en *Threshold* para agregar pausas conscientes, límites diarios de ingresos, grupos compartidos, horarios protegidos, avisos locales y métricas semanales/mensuales — todo configurable desde la app por **\$0/año** desde Linux usando runners gratuitos `macos-26-intel` de GitHub Actions y sideloading por USB con `iloader`.

## Funcionalidades principales

- **Reglas por app, enfriamiento y grupos compartidos:** configurá desde la pestaña **Reglas** apps del catálogo (incluyendo **Binance** y **Lemon Cash** con fallback automático de Universal Links directos) o personalizadas mediante sliders de pausa base (`1 s – 2 min`), incremento progresivo (`0 s – 5 min`), tope máximo (`hasta 10 min`), duración de pase (`1 – 60 min`), **enfriamiento entre ingresos** (`0 – 4 h`, bloqueo total automático al terminar el pase o cerrar la app), cupo diario (`1 – 100`) y grupos compartidos.
- **Respiración guiada 3D (60–120 fps) + `CoreHaptics` continuo:** 4 animaciones geométricas abstractas seleccionables en **Ajustes** (o rotación **Aleatoria**) con vista previa en vivo — **Hoberman**, **Fluida**, **Fibonacci** y **Toroide 3D** — estrictamente acotadas a su marco arriba del contador, acompañadas por una onda táctil continua `CoreHaptics` (`4–2–4 s`) en una pantalla de pausa minimalista.
- **4 pestañas dedicadas (`Hoy`, `Reglas`, `Métricas`, `Ajustes`):** **Hoy** muestra pases activos (**Revocar todos**), apps en enfriamiento con cuenta regresiva y tu racha actual; **Reglas** queda enfocada en apps, grupos y horarios; **Métricas** suma rachas y calendario mensual interactivo; y **Ajustes** centraliza Modo Estricto, Defaults globales, Apariencia, Respiración guiada, Diagnóstico de notificaciones, Probar pausa y Restablecer datos.
- **Tema Light / Dark / Sistema:** paleta Threshold adaptativa (papel editorial cálido en modo claro y olivo oscuro en modo oscuro) configurable desde **Ajustes** en toda la app incluida la pantalla de pausa.
- **Horarios protegidos (Schedules):** selector visual con **slider de 2 extremos (`00:00 – 24:00`)** con soporte de horarios nocturnos (`22:00 → 07:00`), modo 24 h, y guía `(i)` para **Bloqueo total** vs **Pausa estricta** (hasta `10 min`).
- **Bloqueo de configuración (Modo Estricto):** configurable desde **Ajustes**, impide editar, desactivar, borrar reglas existentes o restablecer métricas por impulso mediante una **ventana semanal programada** (con slider de 2 extremos y cálculo seguro ante DST), una **espera diferida** (`5 min – 72 h` con aviso local al cumplirse y activación explícita) o **ambos**; siguiendo la Regla C, mientras esté bloqueado podés seguir agregando apps, grupos (solo apps sin grupo) y horarios nuevos en **Reglas**, cambiar el tema o respiración guiada, probar pausas o revocar pases en **Hoy**.
- **Avisos locales visibles e insistentes:** notifica localmente (`UNUserNotificationCenter`, `1 – 60 min`) con recordatorios insistentes opcionales (`+3`, `+6` y `+9 min`), acciones rápidas en la tira (*Salir y cerrar pase* / *Recordar en 5 min*), detección del estilo de tira en iOS (**Tira fija / Temporal / Sin tiras**), botón **Probar aviso en 3 s** y estado de cierre automático en **Ajustes**; con el atajo de 1 acción **`When [Apps] is Closed` → `End App Session`** (sin `Get Current App`) cancela todos los avisos al salir, registra tiempo real y ancla el enfriamiento al cierre.
- **Métricas, rachas y calendario mensual (`Swift Charts`):** vista **Semana (7d)** / **Mes (30d)**, tarjeta de **Rachas y calendario mensual** navegable mes a mes (días limpios, en límite y emergencias con detalle al tocar cada fecha), gráfico diario apilado y desglose por app.
- **Atajos simples en iOS 27:** conectá `When [Apps] is Opened` → `Get Current App` → `Check Friction` (y opcionalmente el atajo de 1 acción `When [Apps] is Closed` → `End App Session` para cortar avisos al salir) y gestioná toda la configuración desde adentro de ScreenFriction.

## Estructura del proyecto

- `project.yml` — definición XcodeGen (`iOS 26.0`, Swift `6.0`, iPhone-only portrait, `v2.8.0`).
- `ScreenFriction/Core/` — `DomainModels`, `AppNameSanitizer`, `AppLaunchCatalog`, `ConfigStore`, `UsageLogStore`, `PassStore`, `PolicyEngine`, `SettingsLockEngine`, `MetricsCalculator`, `CountdownModel`, `BreathingModel`, `KineticBreathingGeometry`, `OvertimeNotificationManager`, `Haptics`, `AppExitCoordinator`, `FrictionRouter`.
- `ScreenFriction/Intents/` — `CheckFrictionIntent`, `HasActivePassIntent`, `OpenFrictionScreenIntent`, `EndAppSessionIntent`, `ScreenFrictionShortcuts`.
- `ScreenFriction/UI/` — `Theme`, `ThresholdControls`, `ThresholdEmblem`, `KineticBreathingCanvasView`, `TicketCard`, `PauseView`, `MainTabView`, `TodayView`, `RulesView`, `MetricsView`, `MonthlyCalendarCard`, `SettingsView`, `AppRuleEditorView`, `GroupEditorView`, `ScheduleEditorView`, `SettingsLockEditorView`, `GlobalDefaultsEditorView`.
- `ScreenFrictionTests/` — suite `XCTest` ejecutada en simulador iOS 26 en CI.
- `.github/workflows/build-ipa.yml` — genera el proyecto con `xcodegen`, corre `xcodebuild test`, compila el `.app` Release sin firma, verifica `Info.plist` + `Metadata.appintents/` y publica `ScreenFriction.ipa`.

## Instalación y configuración en iPhone

Ver la guía paso a paso en [docs/ios-setup.md](docs/ios-setup.md).
