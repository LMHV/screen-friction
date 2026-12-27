# screen-friction

Pantalla personal de fricción consciente para iOS (inspirada en la estética de **Threshold**), desarrollada en **Astro + TypeScript** desde Linux y compilada a un único archivo offline para **Scriptable** (`dist/screen-friction.js`).

## Comandos

```bash
pnpm install      # Instalar dependencias
pnpm dev          # Preview local en navegador (incluye mock del bridge de Scriptable)
pnpm test         # Correr suite de tests unitarios (Vitest)
pnpm typecheck    # Chequeo de tipos (astro check + tsc)
pnpm build        # Compilar Astro + generar dist/screen-friction.js
```

En `pnpm dev` podés probar parámetros directo en la URL del navegador, por ejemplo:

```text
http://localhost:4321/?app=Binance&hold=3&pass=5
```

## Estructura

- `src/pages/index.astro` + `src/styles/threshold.css` — Pantalla fullscreen de pausa (10s) con estética carbón oliva, tipografía serif editorial y tarjeta tipo ticket.
- `src/lib/` — Lógica pura testeada (`pass.ts`, `timer.ts`, `bridge.ts`, `app-controller.ts`).
- `src/scriptable/wrapper.template.js` — Runtime de Scriptable (`WebView`, `shouldAllowRequest`, pase `yyyyMMddHHmmss` en iCloud y retorno vía `ScreenFrictionReturn`).
- `scripts/build-scriptable.mjs` — Post-build que inlinea CSS/JS de Astro en un único `dist/screen-friction.js`.
- `scriptable/updater.js` — Script de actualización en 1 toque para iPhone.
- [`docs/ios-setup.md`](./docs/ios-setup.md) — Guía paso a paso en español para configurar Scriptable y Atajos en iPhone.
