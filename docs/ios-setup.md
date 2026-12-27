# Guía de instalación en iPhone (`.ipa` nativo + Shortcuts iOS 27)

Esta guía instala **ScreenFriction** (app nativa SwiftUI con `AppIntents`) compilada gratis en GitHub Actions (`$0/año`) y firmada con tu cuenta Apple gratuita desde Linux con **`iloader`**.

---

## 1. Descargar e instalar `ScreenFriction.ipa`

1. Bajá el artefacto **`ScreenFriction-ipa`** desde la última corrida verde en GitHub Actions (pestaña **Actions → Build iOS IPA → Artifacts**), o desde terminal en Linux:
   ```bash
   gh run download -R LMHV/screen-friction -n ScreenFriction-ipa -D /tmp/screen-friction-ipa
   ```
   Eso deja `/tmp/screen-friction-ipa/ScreenFriction.ipa`.
2. Conectá el iPhone por USB, abrí **`iloader`** (`~/Applications/iloader-linux-amd64.AppImage`), elegí `/tmp/screen-friction-ipa/ScreenFriction.ipa` e instalalo.
3. Si es la primera vez que usás esa app/certificado, abrí **ScreenFriction** una vez desde el Home Screen para que iOS registre sus `AppIntents` en Shortcuts.
   - Al abrirla a mano vas a ver la pantalla minimalista Threshold con **Pases activos** y el botón **Probar pausa** para probar los 10 segundos y los hápticos en el momento.

---

## 2. Configurar el Shortcut de Binance en iOS 27

En iOS 27 los disparadores de automatización viven como encabezados arriba de un Shortcut normal.

1. Abrí **Shortcuts** y editá tu Shortcut disparado por **`When [Binance] is [Opened] >`**:
   - Verificá que esté en **`Run Immediately`** y **`Notify When Run: OFF`**.
   - Borrá todas las acciones viejas de Scriptable / lectura de archivos en iCloud.

### Opción 1 (recomendada — 1 sola acción)
Agregá una única acción de **ScreenFriction**:
- **`Check Friction`**
  - `App Name`: `Binance`
  - `Hold Seconds`: `10`
  - `Pass Minutes`: `5`

> **Cómo funciona:** si existe un pase de 5 min vigente en `UserDefaults`, `Check Friction` termina en ~1 ms en segundo plano (cero flash, cero cambio de app). Si no hay pase, pasa directo de Binance a la pantalla de pausa de 10 s sin abrir Shortcuts.

### Opción 2 (respaldo 100% sin prompts)
Si iOS 27 llegara a mostrar un cartel de confirmación al pasar a primer plano con `Check Friction`, reemplazá esa acción por estas 3 líneas (ya incluidas en el mismo `.ipa`, sin recompilar):
1. **`Has Active Pass`** (`App Name`: `Binance`)
2. **`If`** `Has Active Pass` **is** `No`:
   - **`Open Friction Screen`** (`App Name`: `Binance`, `Hold Seconds`: `10`, `Pass Minutes`: `5`)
3. **`End If`**

---

## 3. Volver a la app o al Home Screen

- **Al tocar *"No entrar"*:** ScreenFriction dispara un háptico suave y se minimiza directo al **Home Screen** sin pasar por Shortcuts.
- **Al tocar *"Entrar a Binance (5 min) →"*:** guarda un pase de 5 minutos en `UserDefaults` y abre **Binance directo vía Universal Link** (`https://app.binance.com/`).
- **Respaldo para otras apps (`ScreenFrictionReturn`):** si protegés otra app que no esté en la tabla de Universal Links (o si el Universal Link falla), ScreenFriction cae automáticamente en tu Shortcut existente **`ScreenFrictionReturn`** pasándole `enter:<App>`:
  - `If Shortcut Input is enter:<App>` → `Open <App>`
  - `Otherwise` → `Go to Home Screen`

---

## 4. Probar el flujo completo

1. Abrí **ScreenFriction** desde el ícono y asegurate de no tener un pase activo para Binance (si hay uno, tocá **Revocar**).
2. Abrí **Binance** → debería aparecer directo la pantalla de pausa Threshold de 10 segundos sin flash de Shortcuts.
3. Probá **No entrar** → vuelve al Home Screen al instante.
4. Volvé a abrir **Binance**, esperá los 10 segundos (vas a sentir un toque háptico al llegar a `00`), y tocá **Entrar a Binance (5 min) →** → entra a Binance sin bucle infinito.
5. Cerrá y reabrí **Binance** dentro de los 5 minutos → entra directo sin pausa.
