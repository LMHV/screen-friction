# screen-friction (v2 — Threshold Suite)

App nativa personal para iOS (**Swift 6 + SwiftUI + iOS 26 `AppIntents` + `Swift Charts`**) inspirada en *Threshold* para agregar pausas conscientes, límites diarios de ingresos, grupos compartidos, horarios protegidos, avisos locales y métricas semanales/mensuales — todo configurable desde la app por **\$0/año** desde Linux usando runners gratuitos `macos-26-intel` de GitHub Actions y sideloading por USB con `iloader`.

## Funcionalidades principales

- **Reglas por app y grupos compartidos:** configurá desde la pestaña **Reglas** apps del catálogo (incluyendo **Binance** y **Lemon Cash** con fallback automático de Universal Links directos) o personalizadas mediante sliders de pausa base (`1 s – 2 min`), incremento progresivo (`0 s – 5 min`), tope máximo (`hasta 10 min`), duración de pase (`1 – 60 min`), cupo diario (`1 – 100`) y grupos compartidos.
- **4 pestañas dedicadas (`Hoy`, `Reglas`, `Métricas`, `Ajustes`):** **Reglas** queda enfocada únicamente en tus apps, grupos y horarios (con un banner compacto solo cuando Modo Estricto está activo para saltar a **Ajustes** en un toque), mientras **Ajustes** centraliza Modo Estricto, Defaults globales, Apariencia, Notificaciones locales, Probar pausa y Restablecer datos.
- **Tema Light / Dark / Sistema:** paleta Threshold adaptativa (papel editorial cálido en modo claro y olivo oscuro en modo oscuro) configurable desde **Ajustes** en toda la app incluida la pantalla de pausa.
- **Horarios protegidos (Schedules):** selector visual con **slider de 2 extremos (`00:00 – 24:00`)** con soporte de horarios nocturnos (`22:00 → 07:00`), modo 24 h, y guía `(i)` para **Bloqueo total** vs **Pausa estricta** (hasta `10 min`).
- **Bloqueo de configuración (Modo Estricto):** configurable desde **Ajustes**, impide editar, desactivar, borrar reglas existentes o restablecer métricas por impulso mediante una **ventana semanal programada** (con slider de 2 extremos y cálculo seguro ante DST), una **espera diferida** (`5 min – 72 h` con aviso local al cumplirse y activación explícita) o **ambos**; siguiendo la Regla C, mientras esté bloqueado podés seguir agregando apps, grupos (solo apps sin grupo) y horarios nuevos en **Reglas**, cambiar el tema, probar pausas o revocar pases en **Hoy** (**Revocar todos**).
- **Aviso local tras X minutos:** notifica localmente (`UNUserNotificationCenter`, `1 – 60 min`) cuando superás tu tiempo configurado en una app; con el intent opcional **`End App Session`** (`When [Apps] is Closed`) cancela el aviso al salir y registra tiempo real de sesión manteniendo vivo el pase.
- **Métricas semanales y mensuales (`Swift Charts`):** vista **Semana (7d)** / **Mes (30d)** con impulsos frenados vs ingresos, tasa de resistencia %, días respetados, tiempo estimado, gráfico diario apilado y desglose por app (con opción **Restablecer datos** centralizada en **Ajustes**).
- **Un único Shortcut en iOS 27:** conectá `When [Apps] is Opened` → `Get Current App` → `Check Friction` y gestioná toda la configuración desde adentro de ScreenFriction.

## Estructura del proyecto

- `project.yml` — definición XcodeGen (`iOS 26.0`, Swift `6.0`, iPhone-only portrait, `v2.3.0`).
- `ScreenFriction/Core/` — `DomainModels`, `AppNameSanitizer`, `AppLaunchCatalog`, `ConfigStore`, `UsageLogStore`, `PassStore`, `PolicyEngine`, `SettingsLockEngine`, `MetricsCalculator`, `CountdownModel`, `OvertimeNotificationManager`, `Haptics`, `AppExitCoordinator`, `FrictionRouter`.
- `ScreenFriction/Intents/` — `CheckFrictionIntent`, `HasActivePassIntent`, `OpenFrictionScreenIntent`, `EndAppSessionIntent`, `ScreenFrictionShortcuts`.
- `ScreenFriction/UI/` — `Theme`, `ThresholdControls`, `ThresholdEmblem`, `TicketCard`, `PauseView`, `MainTabView`, `TodayView`, `RulesView`, `MetricsView`, `SettingsView`, `AppRuleEditorView`, `GroupEditorView`, `ScheduleEditorView`, `SettingsLockEditorView`, `GlobalDefaultsEditorView`.
- `ScreenFrictionTests/` — suite `XCTest` ejecutada en simulador iOS 26 en CI.
- `.github/workflows/build-ipa.yml` — genera el proyecto con `xcodegen`, corre `xcodebuild test`, compila el `.app` Release sin firma, verifica `Info.plist` + `Metadata.appintents/` y publica `ScreenFriction.ipa`.

## Instalación y configuración en iPhone

Ver la guía paso a paso en [docs/ios-setup.md](docs/ios-setup.md).
