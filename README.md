# Nexo

Controlá tu PC (Linux o Windows) desde el teléfono o la tablet por WiFi:
volumen y música, botones para abrir apps, touchpad y teclado, bloquear,
suspender y apagar, y ver CPU, RAM y temperatura en vivo.

```
[App Android (Flutter)]  ⇄  WebSocket en tu WiFi (con token)  ⇄  [Agente en la PC (Python)]
```

- `app/`: la app Flutter.
- `server/`: el agente que corre en cada PC.

---

## 1. Instalar el agente en la PC

### Linux (Mint / Ubuntu)
```bash
cd server
bash install/linux/instalar.sh
~/.local/bin/nexo-agent &        # arrancarlo ya; después arranca solo con la sesión
sudo apt install playerctl       # opcional: muestra qué tema está sonando
```
El log y el PIN quedan en `~/.cache/nexo.log`.

### Windows 10/11
1. Instalá Python 3.10 o más nuevo desde python.org y marcá **"Add to PATH"**.
2. Copiá la carpeta `server` a la PC.
3. Abrí PowerShell **como Administrador** en esa carpeta y ejecutá:
   ```powershell
   Set-ExecutionPolicy -Scope Process Bypass
   .\install\windows\instalar.ps1
   ```
4. La red WiFi tiene que estar como **Privada**: Configuración > Red > Propiedades.

El agente queda como tarea programada que arranca al iniciar sesión y corre
sin ventana. Cuando el teléfono pide emparejarse, el PIN aparece en una ventana.
Para quitarlo: `.\install\windows\desinstalar.ps1`.
Si querés llevar el agente a otra PC sin instalar Python, generá un `.exe`
con `.\install\windows\crear_exe.ps1`.

### A mano (cualquier sistema, para probar)
```bash
cd server
python -m venv .venv && .venv/bin/pip install -r requirements.txt   # Windows: .venv\Scripts\pip
.venv/bin/python -m nexo_server              # --port 8765  --name "Mi PC"  -v
```
Otros comandos útiles:
- `python -m nexo_server --config`: muestra dónde está `config.yaml`.
- `python -m nexo_server --revoke`: desvincula todos los teléfonos.

## 2. Instalar la app en Android
- Por USB, con la depuración USB activada: `cd app && flutter run --release`.
- O copiá al teléfono el archivo `app/build/app/outputs/flutter-apk/app-release.apk`
  y abrilo (hay que permitir instalar apps de origen desconocido).

Si querés un APK más liviano, compilá con `flutter build apk --split-per-abi`
y usá el `app-arm64-v8a-release.apk`.

## 3. Usarla
1. El teléfono y la PC tienen que estar en la misma WiFi.
2. Abrí Nexo: la PC aparece sola en **"Encontradas en tu WiFi"**. Si no
   aparece, usá **"Agregar por IP"**.
3. Tocala. La PC muestra un PIN de 6 números; escribilo en el teléfono.
   Esto se hace una sola vez por PC.
4. Para olvidar una PC, mantené apretada su tarjeta.

## Personalizar los botones
Editá el `config.yaml` de la PC:
- Linux: `~/.config/nexo/config.yaml`
- Windows: `%APPDATA%\nexo\config.yaml`

Después deslizá hacia abajo en la pestaña **Apps** para refrescar.
```yaml
buttons:
  - id: discord
    name: Discord
    icon: chat              # browser, music, code, terminal, folder, game, chat, video…
    color: "#5865F2"
    command:
      linux: discord
      windows: start discord:
  - id: repo
    name: Mi repo
    icon: code
    open: https://github.com
```
Si un valor tiene `:` (por ejemplo `start discord:`), ponelo entre comillas.

## Seguridad
- Para usar Nexo, el teléfono primero tiene que emparejarse con el PIN que
  muestra la PC. El PIN vence a los 2 minutos y se anula después de 5 intentos fallidos.
- El teléfono solo puede ejecutar los botones de tu `config.yaml`; no puede
  mandar comandos arbitrarios.
- Funciona solo dentro de tu red local. No abras el puerto 8765 a internet.

## Versiones y actualizaciones
Cada versión es un tag `vX.Y.Z` sobre `main`:
```bash
scripts/release.sh 0.2.0
```
El script actualiza los números de versión, hace el commit, crea el tag y lo
sube. Después, GitHub Actions (`.github/workflows/release.yml`):
1. compila el APK firmado,
2. publica un Release con `nexo.apk` y `nexo-server-X.Y.Z.zip`.

La app consulta el último Release cada vez que se abre, o cuando elegís
⋮ > Buscar actualizaciones. Si hay una versión nueva, la descarga, verifica
el SHA-256 y abre el instalador de Android. Android siempre pide confirmar
la instalación (una app común no puede instalarse sin preguntar). La primera
vez también pide permitir "Instalar apps desconocidas" para Nexo.

En cada push a `main`, `.github/workflows/ci.yml` corre los tests del agente
en Linux **y en Windows** y el análisis de la app.

### Firma (importante)
Todas las versiones tienen que firmarse con la **misma clave**. Si no,
Android no deja instalar la actualización encima de la anterior.
- La clave está en `~/.nexo-keys/nexo-release.jks` (fuera del repo).
  **Hacé un backup**: si la perdés, hay que desinstalar la app y empezar de cero.
- Localmente se usa a través de `app/android/key.properties`, que está ignorado por git.
- En GitHub va en *Settings > Secrets and variables > Actions*:
  `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD` y `ANDROID_KEY_ALIAS`
  (los valores están en `~/.nexo-keys/`).

## Tests
```bash
cd server && .venv/bin/python -m pytest -q      # backends de Linux y Windows con llamadas simuladas, y el protocolo
cd app && flutter analyze
# integración de la app contra un agente real (ver test/integration_test.dart):
NEXO_PORT=8765 NEXO_LOG=~/.cache/nexo.log flutter test test/integration_test.dart
```

## Próximas fases
El agente funciona con plugins: un módulo nuevo es una clase en
`server/nexo_server/modules/` registrada en `MODULE_CLASSES`, y la app la usa
con `conn.request('modulo', 'accion', {...})`.

1. **Mascota:** avatar animado (Rive), chat por voz (speech-to-text + TTS),
   el "cerebro" en un módulo `pet` que use la API de Claude, y recordatorios
   con notificaciones.
2. **Domótica:** un módulo `home` que hable con Home Assistant. Así sirven
   enchufes, luces o controles IR (para el aire) de casi cualquier marca.
