# screen-friction (v2 — Threshold Suite)

App nativa personal para iOS (**Swift 6 + SwiftUI + iOS 26 `AppIntents` + `Swift Charts`**) inspirada en *Threshold* para agregar pausas conscientes, límites diarios de ingresos, grupos compartidos, horarios protegidos, avisos locales y métricas semanales/mensuales — todo configurable desde la app por **\$0/año** desde Linux usando runners gratuitos `macos-latest` de GitHub Actions y sideloading por USB con `iloader`.

## Funcionalidades principales

- **Reglas por app y grupos compartidos:** configurá desde la pestaña **Reglas** apps del catálogo (incluyendo **Binance** y **Lemon Cash** con Universal Links directos) o personalizadas con pausa base (`HOLD`), duración de pase (`PASS`), cupo diario de ingresos, enlace directo de retorno y grupos compartidos (ej. *Redes*: 5 ingresos compartidos entre varias apps).
- **Bloqueo de configuración (Modo Estricto):** impide editar, desactivar o borrar reglas existentes por impulso mediante una **ventana semanal programada** (con soporte overnight), una **espera diferida** (5 min a 72 h con aviso local al cumplirse y activación explícita) o **ambos**; siguiendo la Regla C, mientras esté bloqueado podés seguir agregando apps, grupos (solo apps sin grupo) y horarios nuevos, o revocar pases en **Hoy**.
- **Fricción progresiva + comportamiento al agotar el cupo:** cada ingreso del día escala la pausa hasta un tope configurable (`base + incremento * ingresosHoy`), y al agotar el cupo elige entre **Bloqueo total hasta mañana** o **Pase de emergencia** (espera extendida).
- **Horarios protegidos (Schedules):** franjas configurables por días de la semana (con soporte de horarios nocturnos que cruzan medianoche, ej. `23:00 → 07:00`) en modo **Bloqueo total** o **Pausa estricta**.
- **Aviso local tras X minutos:** notifica localmente (`UNUserNotificationCenter`) cuando superás tu tiempo configurado en una app; con el intent opcional **`End App Session`** (`When [Apps] is Closed`) cancela el aviso al salir y registra tiempo real de sesión manteniendo vivo el pase.
- **Métricas semanales y mensuales (`Swift Charts`):** vista **Semana (7d)** / **Mes (30d)** con impulsos frenados vs ingresos, tasa de resistencia %, días respetados, tiempo estimado, gráfico diario apilado y desglose por app.
- **Un único Shortcut en iOS 27:** conectá `When [Apps] is Opened` → `Get Current App` → `Check Friction` y gestioná toda la configuración desde adentro de ScreenFriction.

## Estructura del proyecto

- `project.yml` — definición XcodeGen (`iOS 26.0`, Swift `6.0`, iPhone-only portrait, `v2.1.0`).
- `ScreenFriction/Core/` — `DomainModels`, `AppNameSanitizer`, `AppLaunchCatalog`, `ConfigStore`, `UsageLogStore`, `PassStore`, `PolicyEngine`, `SettingsLockEngine`, `MetricsCalculator`, `CountdownModel`, `OvertimeNotificationManager`, `Haptics`, `AppExitCoordinator`, `FrictionRouter`.
- `ScreenFriction/Intents/` — `CheckFrictionIntent`, `HasActivePassIntent`, `OpenFrictionScreenIntent`, `EndAppSessionIntent`, `ScreenFrictionShortcuts`.
- `ScreenFriction/UI/` — `Theme`, `ThresholdEmblem`, `TicketCard`, `PauseView`, `MainTabView`, `TodayView`, `RulesView`, `AppRuleEditorView`, `GroupEditorView`, `ScheduleEditorView`, `SettingsLockEditorView`, `MetricsView`.
- `ScreenFrictionTests/` — suite `XCTest` ejecutada en simulador iOS 26 en CI.
- `.github/workflows/build-ipa.yml` — genera el proyecto con `xcodegen`, corre `xcodebuild test`, compila el `.app` Release sin firma, verifica `Info.plist` + `Metadata.appintents/` y publica `ScreenFriction.ipa`.

## Instalación y configuración en iPhone

Ver la guía paso a paso en [docs/ios-setup.md](docs/ios-setup.md).
