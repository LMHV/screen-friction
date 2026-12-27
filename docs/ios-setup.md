# Configuración en iPhone (Scriptable + Atajos)

Guía paso a paso para conectar `screen-friction` con **Binance** en iOS usando **Scriptable** (100% offline en el uso diario, \$0/año).

> **Requisito previo:** Asegurate de haber hecho `git push` de `main` a `LMHV/screen-friction` (repositorio público) para que `dist/screen-friction.js` esté disponible en GitHub.

---

## Paso 1 — Instalar `screen-friction` en Scriptable (una sola vez)

1. Abrí **Scriptable** en tu iPhone y tocá **`+`** (arriba a la derecha).
2. Tocá el título arriba y nombralo **`screen-friction-updater`**.
3. Pegá el contenido de [`scriptable/updater.js`](../scriptable/updater.js).
4. Tocá **▶** (Play) abajo a la derecha.
   - Debería aparecer una alerta **"Actualizado — screen-friction.js guardado correctamente"**.
   - Si volvés a la lista de scripts, vas a ver el nuevo script **`screen-friction`**.

> **Nota:** Asegurate de tener **iCloud Drive** activado para Scriptable (*Ajustes → tu nombre → iCloud → Drive → Scriptable*) para que los pases temporales se compartan con Atajos.

---

## Paso 2 — Crear el atajo auxiliar `ScreenFrictionReturn`

Este atajo de 4 bloques permite que los botones **"No entrar"** y **"Entrar a Binance"** te lleven en **1 solo toque** al Home o a Binance sin tener que cerrar Scriptable manualmente.

1. Abrí la app **Atajos** → pestaña **Atajos** → tocá **`+`**.
2. Renombralo exactamente a **`ScreenFrictionReturn`** *(respetando mayúsculas)*.
3. Agregá estos bloques:
   1. **Si**: tocá *Entrada* → elegí **Entrada del atajo** → condición **es** → texto **`enter:Binance`**
   2. *(Adentro del Si)* **Abrir app** → tocá *App* y elegí **Binance**
   3. *(Adentro de De lo contrario)* **Ir a la pantalla de inicio**
   4. **Fin de si**
4. Tocá **Listo**.

**Prueba rápida:** Abrí **Scriptable** y tocá **`screen-friction`**. Debería mostrarse la pantalla oscura de 10 segundos y, al tocar **"No entrar"**, devolverte a la pantalla de inicio *(probá primero "No entrar" para no crear un pase de 5 minutos antes del Paso 4)*.

---

## Paso 3 — Crear la automatización *"Al abrir Binance"*

1. En **Atajos**, andá a la pestaña **Automatización** → tocá **`+`**.
2. Elegí **App**.
3. Configurá el disparador así:
   - **App:** tocá *Elegir* y seleccioná **Binance**.
   - Marcá **Se abre** *(desmarcá "Se cierra")*.
   - Elegí **Ejecutar de inmediato**.
   - Dejá **Notificar al ejecutar** en **Desactivado**.
4. Tocá **Siguiente** → **Nueva automatización vacía**.
5. Agregá los bloques en este orden exacto:

   1. **Obtener archivo de carpeta**
      - Tocá *Atajos* (carpeta) → elegí **`iCloud Drive` → `Scriptable`**.
      - En *Ruta* escribí exactamente: `screen-friction/passes/Binance.txt`
      - Tocá la flechita **`>`** del bloque y **desactivá** *Error si no se encuentra*.
   2. **Si** `Archivo` **tiene algún valor**
      - *(Adentro del Si)* **Obtener texto de la entrada** → entrada: **`Archivo`**
      - *(Adentro del Si)* **Dar formato a fecha**
        - Fecha: **Fecha actual**
        - Tocá **`>`** → *Formato de fecha*: **Personalizado**
        - *Cadena de formato*: `yyyyMMddHHmmss`
      - *(Adentro del Si)* **Si**:
        - Tocá el primer valor → elegí **`Texto`** *(la salida de "Obtener texto de la entrada")* → tocá de nuevo sobre **`Texto`** y cambiá *Tipo* a **Número**.
        - Condición: **es mayor que**.
        - Segundo valor: elegí **`Fecha formateada`** *(tocá sobre ella y cambiá Tipo a **Número** si te lo pide)*.
      - *(Adentro del Si interno)* **Detener este atajo**
      - **Fin de si** *(del Si interno)*
   3. **Fin de si** *(del Si externo)*
   4. **URL**: pegá exactamente:
      ```text
      scriptable:///run/screen-friction?app=Binance
      ```
   5. **Abrir URL** *(debe tomar automáticamente la URL del bloque anterior)*
6. Tocá **Listo**.

---

## Paso 4 — Probar el flujo completo

1. Volvé a la pantalla de inicio y tocá **Binance**.
   - La primera vez iOS puede pedirte confirmación para abrir Scriptable o Atajos: tocá **Permitir siempre**.
2. **Test de salida rápida (y corridas seguidas):** Tocá **"No entrar"** durante la cuenta regresiva → deberías volver al Home en 1 toque. Volvé a abrir **Binance** inmediatamente para confirmar que Scriptable arranca una pausa nueva limpia desde `10`.
3. **Test de entrada con pase (5 min):** Esperá los **10 segundos** y tocá **"Entrar a Binance (5 min) →"**.
   - Debería abrir Binance sin volver a mostrar la pausa.
   - Si cerrás y volvés a abrir Binance dentro de esos 5 minutos, entra directo sin parpadear.
   - Pasados los 5 minutos, vuelve a pedirte la pausa de 10 segundos.

---

## Paso 5 — Cómo actualizar después de editar en Linux

Cada vez que cambies el diseño o la lógica en Linux:

```bash
pnpm build
git add -A
git commit -m "feat: ..."
git push
```

En tu iPhone solo abrís **Scriptable** y tocás **`screen-friction-updater`** (▶): en 1 segundo queda actualizada tu copia offline sin volver a tocar Atajos.

---

## Cómo agregar otra app más adelante (ej. Instagram)

1. En **`ScreenFrictionReturn`**, agregá una rama **Si** `Entrada del atajo` `es` `enter:Instagram` → **Abrir app Instagram**.
2. Duplicá la automatización del Paso 3 cambiando `Binance` por `Instagram` en:
   - el disparador (*Al abrir Instagram*),
   - la ruta del pase (`screen-friction/passes/Instagram.txt`), y
   - la URL (`scriptable:///run/screen-friction?app=Instagram`).
