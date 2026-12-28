# Guía de instalación en iPhone — ScreenFriction v2 (`.ipa` + Shortcuts iOS 27)

ScreenFriction v2 es una app nativa SwiftUI (`$0/año`, compilada en GitHub Actions y firmada por USB con **`iloader`**) con reglas por app, grupos compartidos, fricción progresiva, horarios protegidos, avisos locales y métricas semanales/mensuales.

---

## 1. Instalar `ScreenFriction.ipa` (v2.0.0)

1. Descargá el artefacto **`ScreenFriction-ipa`** desde GitHub Actions (**Actions → Build iOS IPA → Artifacts**) o por terminal:
   ```bash
   gh run download -R LMHV/screen-friction -n ScreenFriction-ipa -D /tmp/screen-friction-ipa
   ```
2. En **`iloader`** (`~/Applications/iloader-linux-amd64.AppImage`), elegí `ScreenFriction.ipa` e instalalo por USB.
3. Abrí **ScreenFriction** una vez desde el Home Screen:
   - En la pestaña **Reglas**, tocá **Permitir notificaciones** si querés avisos locales al superar X minutos.
   - Agregá tus apps protegidas, grupos compartidos y horarios directamente desde **Reglas** (Binance ya viene preconfigurada).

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

## 3. Opcional: 2do Shortcut al cerrar apps (avisos exactos y tiempo real)

Si querés que el aviso local de X minutos **se cancele automáticamente cuando salís antes** y que **Métricas** mida minutos reales de sesión:

1. Creá un Shortcut con disparador **`When [mismas apps] is [Closed] >`** (`Run Immediately`, `Notify When Run: OFF`).
2. Agregá:
   1. **`Get Current App`**
   2. **`End App Session`** (`App Name`: `Current App`)

> `End App Session` **mantiene vivo tu pase temporal** (así cambiar a buscar un código 2FA o bloquear la pantalla no quema otro ingreso diario), cancela la notificación pendiente y acumula el tiempo real usado. Si no configurás este 2do Shortcut, todo sigue funcionando normalmente con 1 solo Shortcut.

---

## 4. Respaldo para abrir apps (`ScreenFrictionReturn`)

Al tocar **"Entrar"**, ScreenFriction intenta abrir la app usando el **Enlace directo** configurado en su regla (Universal Link `https://...` con `[.universalLinksOnly: true]` para nunca abrir Safari). Si una app no tiene enlace o no responde, cae automáticamente en tu Shortcut **`ScreenFrictionReturn`** pasándole `enter:<NombreApp>`.
