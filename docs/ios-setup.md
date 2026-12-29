# Guía de instalación en iPhone — ScreenFriction v2 (`.ipa` + Shortcuts iOS 27)

ScreenFriction v2 es una app nativa SwiftUI (`$0/año`, compilada en GitHub Actions y firmada por USB con **`iloader`**) con reglas por app, grupos compartidos, fricción progresiva, horarios protegidos, avisos locales y métricas semanales/mensuales.

---

## 1. Instalar `ScreenFriction.ipa` (v2.8.0)

1. Descargá el artefacto **`ScreenFriction-ipa`** desde GitHub Actions (**Actions → Build iOS IPA → Artifacts**) o por terminal:
   ```bash
   gh run download -R LMHV/screen-friction -n ScreenFriction-ipa -D /tmp/screen-friction-ipa
   ```
2. En **`iloader`** (`~/Applications/iloader-linux-amd64.AppImage`), elegí `ScreenFriction.ipa` e instalalo por USB.
3. Abrí **ScreenFriction** una vez desde el Home Screen:
   - En la pestaña **Ajustes**, elegí tu tema (**Sistema / Claro / Oscuro**), elegí tu animación 3D de respiración (**Hoberman / Fluida / Fibonacci / Toroide 3D / Aleatoria**) con vista previa en vivo y onda háptica continua `CoreHaptics` *(asegurate de tener **System Haptics** activado en Ajustes de iOS → Sonidos y vibración)*, tocá **Permitir notificaciones** y verificá que aparezca **Tira fija** (si figura *Temporal* o *Sin tiras*, tocá **Abrir Ajustes de iOS** y cambiá **Estilo de tira → Persistente**; si usás un Modo Concentración como *Sueño*, agregá ScreenFriction a *Apps permitidas* y validalo con **Probar aviso en 3 s**).
   - Agregá tus apps protegidas (con pausa progresiva y **enfriamiento entre ingresos** de `0` a `4 h`), grupos compartidos y horarios directamente desde **Reglas**.
   - En **Hoy**, ves tus pases activos (**Revocar todos**), tus apps en enfriamiento con cuenta regresiva en vivo y tu racha actual; en **Métricas**, podés recorrer tu **calendario mensual** tocando cada día para ver el detalle.
   - Opcional: activá **Bloqueo de configuración (Modo Estricto)** en **Ajustes** para impedir editar, borrar o restablecer métricas/reglas existentes fuera de tu ventana semanal elegida o tras una espera diferida (5 min a 72 h). Mientras esté activo aparece un banner compacto en **Reglas** para ir directo a **Ajustes**, y seguís pudiendo sumar apps, grupos (solo con apps sin grupo) y horarios nuevos, cambiar el tema o respiración guiada, probar pausas o revocar pases en **Hoy**.

---

## 2. Configurar **1 único Shortcut** para todas tus apps (iOS 27)

En iOS 27 no hace falta crear un Shortcut por cada app: **`Get Current App`** le pasa automáticamente a ScreenFriction cuál abriste.

1. Abrí **Shortcuts** y creá/editá tu Shortcut con disparador **`When [Binance, Instagram, X, ...] is [Opened] >`**:
   - Seleccioná todas las apps que quieras proteger en ese mismo disparador.
   - Verificá **`Run Immediately`** y **`Notify When Run: OFF`**.
2. Agregá solo estas 2 acciones:
   1. **`Get Current App`**
   2. **`Check Friction`** → en `App Name` elegí la variable **`Current App`**

> Todas las reglas (pausa base, fricción progresiva, cupo diario, grupos, horarios, aviso de X min) se leen desde la pestaña **Reglas** de ScreenFriction. Si tildás una app nueva que todavía no agregaste, se evalúa con tus defaults globales y se auto-registra en **Reglas**.

### Respaldo 100% sin prompts (si iOS 27 pide confirmación al abrir)
Reemplazá **`Check Friction`** por:
1. **`Get Current App`**
2. **`Has Active Pass`** (`App Name`: `Current App`)
3. **`If`** `Has Active Pass` **is** `No`:
   - **`Open Friction Screen`** (`App Name`: `Current App`)
4. **`End If`**

---

## 3. Recomendado: 2da automatización al cerrar apps (cancela los avisos `+3/+6/+9` al salir)

Para que los avisos locales (`+3`, `+6` y `+9 min`) **se cancelen automáticamente apenas salís de la app**, **Métricas** mida minutos reales y el **enfriamiento** cuente desde que salís:

1. Abrí **Atajos (Shortcuts)** → pestaña **Automatización** → **`+`** → **App**.
2. Seleccioná las **mismas apps protegidas**, destildá **Al abrirse (Is Opened)** y dejá tildado solo **Al cerrarse (Is Closed)**.
3. Elegí **Ejecutar inmediatamente (Run Immediately)** y dejá **Notificar al ejecutar: OFF**.
4. Agregá **1 sola acción**: **`End App Session`** (dejá `App Name` vacío; **no** agregues `Get Current App`, porque al cerrarse una app iOS ya no la reporta como app activa y ScreenFriction detecta automáticamente la sesión abierta).

> `End App Session` **mantiene vivo tu pase temporal** (así cambiar a buscar un código 2FA o bloquear la pantalla no quema otro ingreso diario), cancela todos los avisos pendientes (`+0/+3/+6/+9 min`) y acumula el tiempo real usado. Apenas salgas una vez de una app protegida, en **Ajustes → Notificaciones locales** vas a ver el tilde verde **Cierre automático activo**.

---

## 4. Respaldo para abrir apps (`ScreenFrictionReturn`)

Al tocar **"Entrar"**, ScreenFriction intenta abrir la app usando el **Enlace directo** configurado en su regla (Universal Link `https://...` con `[.universalLinksOnly: true]` para nunca abrir Safari; por ejemplo `https://app.binance.com/` para Binance y `https://lemon.me/app/` para Lemon Cash). Si una app no tiene enlace o no responde, cae automáticamente en tu Shortcut **`ScreenFrictionReturn`** pasándole `enter:<NombreApp>`.

> Para apps conocidas del catálogo (como Binance o Lemon Cash), si dejás vacío el enlace directo ScreenFriction usa automáticamente el Universal Link del catálogo — incluso para reglas ya creadas antes de `v2.1.0`. Si te aparecía el nombre concatenado `BinanceLemon Cash`, eliminá la acción vieja en Shortcuts y volvé a agregarla para limpiar el texto guardado `"Binance"`.
