# screen-friction

App nativa personal para iOS (**Swift + SwiftUI + iOS 26 `AppIntents`**) que agrega una pausa consciente de **10 segundos** con estética editorial inspirada en *Threshold* antes de abrir apps distractoras (como Binance), con pases temporales de **5 minutos** almacenados en `UserDefaults` y hápticos nativos.

Compilada por **$0/año** desde Linux usando runners gratuitos `macos-latest` de GitHub Actions y sideloaded por USB con `iloader` / SideStore.

## Cómo funciona

- **Intercepción sin flash de Shortcuts:** expone `Check Friction` (`.background` + `.foreground(.dynamic)`) y el par atómico `Has Active Pass` (`.background`) + `Open Friction Screen` (`.foreground(.immediate)`) para responder en ~1 ms cuando ya hay un pase activo o abrir directo la pausa cuando venció.
- **Pausa de 10 s (estética Threshold):** lienzo `#11120E`, tarjeta tipo ticket con muescas y perforación, emblema split-circle animado, contador serif nativo (`New York`), CTA primario *"No entrar"* (minimiza directo al Home Screen) y acción secundaria *"Entrar a \<App\> (5 min) →"* (guarda pase y abre Binance vía Universal Link con fallback a `ScreenFrictionReturn`).
- **Pantalla Home minimalista:** al abrir la app manualmente muestra los pases activos con cuenta regresiva en vivo, botón **Revocar** y **Probar pausa** (modo preview).

## Estructura del proyecto

- `project.yml` — definición XcodeGen para generar `ScreenFriction.xcodeproj` (iOS 26.0, Swift 6.0).
- `ScreenFriction/Core/` — lógica pura de dominio (`AppNameSanitizer`, `PassStore`, `CountdownModel`, `Haptics`, `AppExitCoordinator`, `FrictionRouter`).
- `ScreenFriction/Intents/` — `AppIntents` (`CheckFrictionIntent`, `HasActivePassIntent`, `OpenFrictionScreenIntent`, `ScreenFrictionShortcuts`).
- `ScreenFriction/UI/` — vistas SwiftUI (`Theme`, `ThresholdEmblem`, `TicketCard`, `PauseView`, `HomeView`).
- `ScreenFrictionTests/` — suite `XCTest` ejecutada en simulador iOS en CI.
- `.github/workflows/build-ipa.yml` — genera el proyecto con `xcodegen`, corre `xcodebuild test`, compila el `.app` Release sin firma y publica `ScreenFriction.ipa`.

## Instalación y configuración en iPhone

Ver la guía paso a paso en [docs/ios-setup.md](docs/ios-setup.md).
