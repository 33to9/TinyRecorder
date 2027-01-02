<p align="center">
<img src="../img/tinyrecorder-header.png" alt="TinyRecorder" width="800">
</p>
<h3 align="center">Grabador de pantalla y audio del sistema gratuito, ligero y de código abierto para macOS (12.3–27)</h3>
<p align="center">
<a href="https://github.com/33to9/TinyRecorder/releases/latest"><img src="https://img.shields.io/github/v/release/33to9/TinyRecorder?style=flat" alt="Latest release"></a> <a href="https://github.com/33to9/TinyRecorder/releases"><img src="https://img.shields.io/github/downloads/33to9/TinyRecorder/total?style=flat" alt="Total downloads"></a> <a href="https://github.com/33to9/TinyRecorder/releases/latest"><img src="https://img.shields.io/github/downloads/33to9/TinyRecorder/latest/total?style=flat" alt="Downloads of the latest release"></a> <a href="https://github.com/33to9/TinyRecorder/blob/main/LICENSE"><img src="https://img.shields.io/github/license/33to9/TinyRecorder?style=flat" alt="License"></a> <a href="https://buymeacoffee.com/tinyrecorder"><img src="https://img.shields.io/badge/Buy%20Me%20a%20Coffee-Support-FFDD00?style=flat&logo=buy-me-a-coffee&logoColor=black" alt="Buy Me a Coffee"></a>
</p>
<p align="center">
<a href="https://www.tinyrecorder.app/es/"><b>Sitio web: www.tinyrecorder.app</b></a> · <a href="https://x.com/TinyRecorderapp"><b>X: @TinyRecorderapp</b></a> · <a href="https://www.tinyrecorder.app/es/#video"><b>▶ Vídeo de inicio rápido (en inglés)</b></a>
</p>
<p align="center">
<a href="../README.md">English</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.it.md">Italiano</a> · <a href="README.ja.md">日本語</a> · <a href="README.de.md">Deutsch</a> · <b>Español</b>
</p>

> **TinyRecorder** es un grabador de pantalla nativo, gratuito y de código abierto (~3,3 MB de descarga) para macOS basado en ScreenCaptureKit, pensado para demos diarias, reuniones, clases y entrevistas — con audio interno del sistema (sin BlackHole), grabación solo audio, medidores de micrófono en directo, ganancia del 200 % y cambio automático ante desconexión, vista previa flotante para arrastrar y compartir, exportación a GIF integrada, compresión en un clic por debajo de `<10 MB`, escudo de privacidad, grabación en segmentos de 10 segundos a prueba de fallos, pistas de audio separadas para editores de vídeo, además de CLI, enlaces opcionales `tinyrecorder://`, acciones tras grabar (Atajos/scripts) y AppleScript para lanzadores y agentes de IA. Sin bots en tu llamada, sin cuenta, sin marcas de agua, sin anuncios.


https://github.com/user-attachments/assets/bf8c2512-a823-40e2-bb89-748e7202bd74

## Aspectos destacados

- **Audio del sistema nativo y micrófono a prueba de fallos**: Graba el audio del Mac y tu micrófono al instante en macOS 13+ sin BlackHole, o solo audio en AAC, MP3, Opus, ALAC o FLAC. Comprueba el nivel de tu micrófono antes de empezar y en la barra de menús para no grabar en silencio, amplifica voces bajas hasta el 200 % con limitación suave y sigue grabando si un micrófono externo se desconecta pasando automáticamente al predeterminado. Por defecto se mezclan en una sola pista para reproducción normal; desactiva **Ajustes → Salida → «Grabar el micrófono en la pista principal»** para pistas separadas en Final Cut Pro, Premiere, DaVinci Resolve o CapCut.
- **Grabación local de reuniones, clases y entrevistas**: Graba la app de reuniones, su ventana o solo audio (AAC, MP3, Opus, ALAC o FLAC) con pistas separadas de micrófono y audio del sistema, escudo de privacidad contra notificaciones y apps elegidas, segmentos de 10 segundos a prueba de fallos para llamadas largas y acciones tras grabar (Atajos/scripts) para subir o transcribir automáticamente. Ningún bot entra en tu llamada ni se sube nada: la grabación se queda en tu Mac.
- **Arrastra para compartir, GIF integrado y MP4 compacto**: Arrastra las grabaciones desde la vista previa flotante directamente a Slack, GitHub, Finder o tu editor de vídeo — exporta GIFs animados sin apps extra o comprime a menos de 10 MB en un clic manteniendo intacto el archivo original.
- **Escudo de privacidad**: Excluye automáticamente apps sensibles (incluso si se abren durante la grabación), avisos de notificaciones del sistema (y widgets en macOS 14+), archivos del escritorio, iconos del Centro de control y el propio TinyRecorder.
- **A prueba de fallos y listo para editar**: Guarda archivos MP4/MOV fragmentados cada 10 segundos con control de espacio en disco para que un cierre inesperado o corte eléctrico nunca arruine la toma, con soporte de H.265, H.264, HDR (macOS 15+) y canal alfa.
- **Lanzadores, acciones tras grabar y agentes de IA**: Inicia y copia grabaciones en un toque desde Raycast, Alfred, Atajos o Stream Deck mediante enlaces opcionales `tinyrecorder://` (`tinyrecorder://toggle-copy`), ejecuta un atajo de macOS o un script personalizado en segundo plano al terminar (subir, transcribir, archivar), o usa la CLI `tinyrecorder` (`skill`, `completion zsh|bash`, `frames --sheet`) y AppleScript con Claude Code o Codex.
- **Ligero, nativo y pensado para demos y reuniones diarias (macOS 12.3–27)**: Descarga universal de ~3,3 MB para Apple Silicon e Intel: recuerda tu última pantalla externa y área por pantalla, ajusta ventanas a preajustes limpios de 1080p / 720p en un clic, graba iPhone/iPad por USB y se mantiene activamente para macOS 27 («Golden Gate»).

## Qué graba

- La pantalla completa (recuerda la última pantalla), un área seleccionada (recordada por pantalla), una o varias ventanas (con tamaños preajustados 1280×720 / 1440×900 / 1600×900 / 1920×1080 / 800×600), o una sola app
- Solo el audio del sistema, con o sin el micrófono
- **Un iPhone o iPad conectado**: consulta más abajo
- Superposición de cámara y Superposición del presentador (macOS 14 y posterior) durante la grabación
- Control durante la grabación desde la barra de menús, el menú **Grabación** (`⌘.` para detener), el menú del Dock o el controlador flotante

### Grabar un iPhone o iPad

TinyRecorder puede grabar la pantalla de un iPhone o iPad conectado a tu Mac. Se ejecuta en el Mac; no es una app de iOS.

1. Conecta el dispositivo con un cable USB, desbloquéalo y toca **Confiar** si te lo pide.
2. En la barra de herramientas de grabación de TinyRecorder, haz clic en **Dispositivo móvil**. Aparecerá la lista de dispositivos conectados.
3. Activa **Silenciar** si lo necesitas y elige un **Preajuste** (calidad); después, haz clic en el nombre del dispositivo para empezar a grabar.

macOS trata el dispositivo como una cámara externa, por lo que se necesita el permiso de **Cámara** (no el de Grabación de pantalla). Si el dispositivo no aparece en la lista, vuelve a conectar el cable y comprueba que esté desbloqueado.

## Requisitos del sistema

- macOS 12.3 o posterior

## Instalación

### Opción 1: instalación en una línea (recomendada, sin aviso de Gatekeeper)

Abre Terminal, pega esto y pulsa Intro:

```bash
curl -fsSL https://dl.tinyrecorder.app/install.sh | bash
```

El script descarga la última versión directamente (sin cuenta de GitHub; si falla, recurre automáticamente a GitHub), comprueba su SHA-256 y firma de código, la instala en Aplicaciones y la abre. Los archivos descargados con curl no llevan el atributo de cuarentena, así que macOS no bloquea el primer inicio. El script es breve: si quieres, puedes [leerlo](../install.sh) antes.

### Opción 2: Homebrew

```bash
brew install --cask 33to9/tap/tinyrecorder
```

Si añadiste el tap por separado con `brew tap 33to9/tap`, Homebrew 7 y posteriores solo leen sus casks después de `brew trust 33to9/tap`. El comando de arriba lo hace por ti.

### Opción 3: DMG

Descarga el último `TinyRecorder_vX.Y.Z.dmg` directamente desde [tinyrecorder.app](https://www.tinyrecorder.app/es/download) (sin cuenta de GitHub) o desde [GitHub Releases](https://github.com/33to9/TinyRecorder/releases/latest), ábrelo y arrastra TinyRecorder a tu carpeta Aplicaciones.

La app no está notarizada por Apple, así que macOS bloquea el primer inicio una vez:
- **macOS 15 y posterior**: haz doble clic en la app (aparecerá un aviso), abre **Ajustes del Sistema → Privacidad y seguridad**, desplázate hacia abajo y haz clic en **Abrir igualmente**
- **macOS 12–14**: haz clic derecho en la app → **Abrir**

### Actualizar

Usa **Buscar actualizaciones…** en la app: no tienes que descargar nada, no aparece el aviso de Gatekeeper y se conservan tus permisos.

## Permisos necesarios

| Permiso | Se usa para |
|---|---|
| Grabación de pantalla | Grabar la pantalla / una ventana / una app / el audio del sistema |
| Micrófono | Grabar tu voz |
| Cámara | Superposición de cámara / Superposición del presentador / grabación de un iPhone o iPad |
| Accesibilidad (opcional) | Solo necesario si usas los tamaños predefinidos de ventana (p. ej. 720p / 1080p) en el selector de ventanas |

### Configuración en el primer inicio

La primera vez que abras la app aparecerá una breve guía paso a paso:

1. **Grabación de pantalla**: haz clic en **Conceder permiso** y activa **TinyRecorder** en **Ajustes del Sistema → Privacidad y seguridad → Grabación de pantalla y audio del sistema**. Cuando la guía muestre una marca de verificación verde, TinyRecorder se reiniciará automáticamente al cabo de 3 segundos (o puedes reiniciarlo en ese momento).
2. **Micrófono** (opcional): si vas a narrar, permítelo ahora para que tu primera grabación no se interrumpa con un aviso del sistema.
3. **Formato predeterminado**: H.265 / H.264 y MP4 / MOV. Puedes cambiarlo más adelante en Ajustes.
4. **Empezar**: te muestra dónde se inicia la grabación (icono de la barra de menús / Dock) y abre la barra de herramientas de grabación.

### La guía de permisos sigue apareciendo después de una actualización

Desde la versión 1.7.15, la app se firma con un certificado fijo, así que las actualizaciones desde la app conservan el permiso. Normalmente solo verás esto al actualizar desde una versión anterior.

Si el interruptor de TinyRecorder ya está activado, no se mantiene activado o todos los botones siguen abriendo la guía de permisos, el registro del permiso en macOS pertenece a una compilación anterior (macOS asocia el permiso a la firma de código de la app, y esa firma cambió). Puedes solucionarlo de cualquiera de estas formas:

- En la guía de permisos, haz clic en **Restablecer permiso y reiniciar** y vuelve a conceder el permiso; o
- **Ajustes → General → Permisos → Permiso de grabación de pantalla → Reparar…**; o
- Sal de TinyRecorder, ejecuta `tccutil reset ScreenCapture com.33to9.TinyRecorder` en Terminal, vuelve a abrir TinyRecorder y concede de nuevo el permiso.

## Privacidad

Tus grabaciones nunca salen de tu Mac. Para mejorar la app, TinyRecorder envía estadísticas de uso anónimas a través de [TelemetryDeck](https://telemetrydeck.com/privacy/): la versión de la app y de macOS, el idioma, el modelo de Mac y, de cada grabación, el tipo (pantalla, ventana, área, audio, etc.), el formato, el codificador, la frecuencia de fotogramas, si el micrófono estaba activado y su nivel de ganancia, si la ocultación de notificaciones del sistema estaba activa, la duración, si se guardó y, si falló, un código de error. Cada grabación recibe su propio ID aleatorio para relacionar estos datos; no está vinculado a ti ni al archivo. También se registra con su propio ID aleatorio cuándo se abre un selector de grabación, se elige un objetivo o se cierra sin empezar, y si la app se cierra o falla durante una grabación o guardado, el siguiente inicio informa del intento incompleto (usando solo ese ID aleatorio, el tipo, el origen y la última fase). También indica qué pasos de la configuración inicial alcanzaste u omitiste, si se solicitó y concedió el acceso a la grabación de pantalla y al micrófono, qué acción usaste en la vista previa flotante (como arrastrar, copiar, recortar o compartir, junto con el tipo de archivo), el resultado de las exportaciones integradas a GIF o MP4 compacto (duración, rango de relación de tamaño o motivo y código de error si falló), si un micrófono externo se desconectó y pasó al predeterminado, qué tamaño preestablecido de ventana se usó y si se ejecutó con éxito un atajo o script tras grabar. De cada grabación indica además desde dónde la iniciaste (barra de herramientas, barra de menús, atajo, script, enlace URL o línea de comandos) y si fue la primera. Nunca envía tus grabaciones, nombres de archivo, carpetas, títulos de ventanas o apps ni mensajes de error. No hay cuentas ni ID de usuario: la app crea un identificador aleatorio que se cifra con hash antes de enviarse, y TelemetryDeck no guarda direcciones IP. Para desactivarlo, abre Ajustes › General › Privacidad y desactiva «Compartir datos de uso anónimos».

Las estadísticas de uso están activadas de forma predeterminada. Todos los detalles: [página de privacidad](https://www.tinyrecorder.app/es/privacy).

## Herramienta de línea de comandos

TinyRecorder incluye el comando `tinyrecorder`. Homebrew lo deja listo al instalar la app, y el instalador de una línea lo enlaza si no hace falta contraseña. Si no, elige **TinyRecorder › Instalar herramienta de línea de comandos…** (también en Ajustes › General, desde la versión 1.8.22) o ejecuta esto una vez:

```bash
sudo mkdir -p /usr/local/bin && sudo ln -sfn /Applications/TinyRecorder.app/Contents/Resources/tinyrecorder /usr/local/bin/tinyrecorder
```

Después, por ejemplo:

```bash
tinyrecorder record screen 1 --duration 10
tinyrecorder list windows --app TextEdit          # IDs, títulos y tamaños de las ventanas
tinyrecorder record window --id 1234 --output ~/Desktop/demo.mp4
tinyrecorder status
tinyrecorder stop
tinyrecorder record area 0,0,1280,720 --duration 5 --quiet
tinyrecorder frames ~/Desktop/demo.mp4 --sheet    # una imagen que muestra lo que se grabó
tinyrecorder screenshot window --id 1234 --output shot.png
tinyrecorder doctor                               # comprueba los permisos y la carpeta de guardado
```

`record` espera a que la grabación haya empezado, `stop` espera a que se guarde el archivo e imprime su ruta, y con `--json` los comandos imprimen JSON (un objeto JSON, o un array JSON en `list`).

- `list displays`, `list windows` y `list apps` muestran lo que se puede grabar, con los números de pantalla y los ID de ventana.
- `record area X,Y,WIDTH,HEIGHT` graba un área indicada en puntos desde la esquina superior izquierda de la pantalla (`--display N` para otra pantalla), sin arrastrar nada.
- `screenshot` guarda un PNG (o JPEG si `--output` termina en `.jpg`/`.jpeg`) de una pantalla, una ventana o un área e imprime su ruta. Usa el permiso de grabación de pantalla de TinyRecorder, así que tu terminal no necesita uno propio (macOS 14 o posterior).
- `--output PATH` guarda la grabación con ese nombre. `config --format mp4|mov --codec h264|h265` define el formato de archivo y el códec.
- `--quiet` empieza de inmediato y no muestra la vista previa después, así que nada estorba la grabación ni la siguiente captura de pantalla (`--no-countdown` y `--no-preview` hacen solo una de esas cosas cada una).
- `frames FILE` guarda imágenes fijas de una grabación (`--every 2`, `--count 8`, o `--sheet` para una sola hoja de contactos con los tiempos), así que un agente puede comprobar lo que grabó sin reproducir el vídeo.
- `doctor` comprueba que todo lo necesario está en su sitio: el permiso de grabación de pantalla, el permiso para controlar TinyRecorder, el comando en el PATH y la carpeta de guardado. `config --show` imprime los ajustes actuales.
- `skill` imprime una guía lista para usar con agentes de IA (`--json` la devuelve en JSON). `completion zsh` y `completion bash` generan scripts de autocompletado para la shell.

Ejecuta `tinyrecorder help` para ver todos los comandos y opciones. `list`, `screenshot`, `record area X,Y,WIDTH,HEIGHT`, `--id`, `--output`, `--format` y `--codec` requieren la versión 1.8.25 o posterior; `doctor`, `frames`, `config --show`, `--quiet`, `--no-countdown` y `--no-preview` requieren la 1.8.26 o posterior; `skill` y `completion` requieren la 1.8.57 o posterior.

### Uso con agentes de IA

Los agentes de programación como Claude Code, Codex o Cursor ejecutan comandos de terminal, así que pueden grabar la pantalla con `tinyrecorder`: por ejemplo, un error que reproducen o una demo de una función que acaban de crear. Ejecuta `tinyrecorder skill` para imprimir la guía actualizada, o añade esto al `CLAUDE.md` o `AGENTS.md` de tu proyecto:

```markdown
## Grabación de pantalla
TinyRecorder está instalado. Usa el comando `tinyrecorder` para grabar la pantalla:
- Si un comando falla, ejecuta `tinyrecorder doctor` y dime lo que indica.
- `tinyrecorder record screen 1 --duration 15 --quiet --json` graba la pantalla principal durante 15 segundos e imprime {"file": "<RUTA>"}.
- `tinyrecorder frames <RUTA> --sheet --json` guarda una imagen con fotogramas de la grabación; mírala para comprobar lo que se grabó.
- `tinyrecorder list windows --json` lista las ventanas con sus ID; `tinyrecorder record window --id <ID>` empieza a grabar una, y `tinyrecorder stop --json` la detiene e imprime el archivo.
- `tinyrecorder screenshot window --id <ID> --json` (o `screenshot screen 1`) guarda un PNG e imprime {"file": "<RUTA>"}.
- `--output <RUTA>` en `record` elige dónde se guarda la grabación.
- `tinyrecorder status --json` indica si hay una grabación en curso.
Los errores van a stderr con un estado de salida distinto de 0. Ejecuta `tinyrecorder help` para ver todas las opciones.
```

macOS sigue pidiéndote una vez el permiso de grabación de pantalla y el permiso para que la terminal controle TinyRecorder, y la barra de menús muestra cuándo hay una grabación en curso, así que no se graba nada sin que lo veas.

## Esquema URL

Para Raycast, Alfred, Atajos y Stream Deck, TinyRecorder también admite enlaces `tinyrecorder://` (versión 1.8.57 o posterior). Activa primero **Permitir automatización por esquema URL** en **Ajustes → General** (desactivado por defecto para que los enlaces web no puedan iniciar grabaciones).

- `tinyrecorder://toggle` — inicia la grabación de la última pantalla usada (o la activa), o detiene la grabación actual
- `tinyrecorder://toggle-copy` — inicia o detiene la grabación y copia el archivo terminado al portapapeles
- `tinyrecorder://record/screen`, `record/area`, `record/window`, `record/app`, `record/audio` — inicia una grabación o abre un selector (`?display=N` para `screen`/`toggle`, `?copy=1` y `?quiet=1` para `screen`/`area`/`audio`/`toggle`)
- `tinyrecorder://stop`, `pause`, `resume`, `mute`, `discard`, `open-folder` — controla la grabación activa o abre la carpeta de guardado

## Acciones tras grabar

En **Ajustes → Grabación → Después de grabar** (versión 1.8.57 o posterior), puedes ejecutar opcionalmente un **atajo de macOS** o un **script personalizado** ejecutable en segundo plano cada vez que se guarda una grabación (se omite en grabaciones con `--quiet` / `?quiet=1`). TinyRecorder pasa la ruta del archivo guardado como entrada del atajo o como `$1` y `TINYRECORDER_FILE` (junto con `TINYRECORDER_TYPE`).

## Automatización (AppleScript)

TinyRecorder se puede controlar con AppleScript, así que puedes iniciar y detener grabaciones desde Terminal, la app Atajos (acción **Ejecutar AppleScript**), Raycast, Alfred, Keyboard Maestro o tus propios scripts.

Desde Terminal:

```bash
osascript -e 'tell application "TinyRecorder" to record screen numbered 1'
osascript -e 'tell application "TinyRecorder" to stop recording'
```

La primera vez, macOS pregunta si la app que ejecuta el script (por ejemplo, Terminal) puede controlar TinyRecorder. Haz clic en **OK**. Puedes cambiarlo más adelante en **Ajustes del Sistema → Privacidad y seguridad → Automatización**.

| Comando | Qué hace |
|---|---|
| `record screen numbered 1` | Graba la pantalla 1 (la numeración empieza en 1). Sin `numbered`, abre el selector de pantalla |
| `record application named "Safari"` | Graba una app por su nombre. Sin `named`, abre el selector de apps |
| `record window titled "Título" in application "Safari"` | Graba una ventana por su título exacto; `in application` es opcional. Sin `titled`, abre el selector de ventanas |
| `record window identified by 1234` | Graba la ventana con este ID (ver `list targets`) |
| `record screen area` | Abre el selector de área; arrastras el área con el ratón |
| `record screen area rectangle "0,0,1280,720"` | Graba esta área: x, y, ancho y alto en puntos desde la esquina superior izquierda de la pantalla. Añade `display number 2` para otra pantalla |
| `record system audio` | Graba solo el audio del sistema. Añade `microphone true` para incluir el micrófono en esta grabación |
| `pause recording` / `resume recording` | Pausa / reanuda la grabación |
| `stop recording` | Detiene y guarda la grabación |
| `stop recording with waiting until saved` | Detiene la grabación, espera a que se guarde el archivo (incluida la mezcla o conversión del audio) y devuelve su ruta. Si no se puede guardar, devuelve un error. |
| `recording status` | Devuelve el estado (idle, countdown, starting, recording o paused) y, mientras se graba, el tipo de grabación y los segundos grabados. |
| `discard recording` | Detiene la grabación y descarta permanentemente el archivo sin guardar |
| `list targets showing "windows"` | Lista las ventanas que se pueden grabar, con sus ID, una por línea. También `"displays"` y `"apps"`; añade `in application "Safari"` para acotar la lista, o `json true` para obtener JSON |
| `diagnose` | Comprueba los permisos de grabación de pantalla y de micrófono y la carpeta de guardado, y lista los ajustes: una línea por elemento (tipo, estado, nombre, valor), o JSON con `json true` |
| `extract frames from file "/path/demo.mp4"` | Guarda imágenes fijas de una grabación y devuelve sus rutas. Añade `interval 2`, `frame count 8`, `contact sheet true`, `maximum width 640` o `saving to "/folder"` |
| `take screenshot` | Guarda un PNG de la pantalla 1 y devuelve su ruta (macOS 14 o posterior). Añade `display number 2`, `window identified by 1234`, `window titled "Título"` o `rectangle "x,y,w,h"`, y `saving to "~/shot.png"` |
| `configure …` | Cambia los ajustes de grabación (ver abajo) |

`configure` acepta cualquiera de estos parámetros. Los cambios se guardan, igual que si los cambiaras en Ajustes, y no se puede usar durante una grabación.

| Parámetro | Valor |
|---|---|
| `fps` | 10, 15, 24, 30, 60, 90, 120, 144 o 240 |
| `quality` | 1 = baja, 2 = media, 3 = alta |
| `hires` | `true` graba en resolución Retina |
| `cursor` | Grabar el puntero del ratón |
| `sound` | Grabar el sonido del sistema / de las apps |
| `microphone` | Grabar el micrófono |
| `mic device` | Nombre del dispositivo de entrada, o `"default"` |
| `hdr` | Grabar en HDR (macOS 15 y posteriores) |
| `save folder` | Carpeta donde guardar las grabaciones; debe existir, se admite `~` |
| `file format` | `"mp4"` o `"mov"` |
| `video codec` | `"h264"` o `"h265"` |
| `countdown` | Retardo antes de grabar, en segundos (de 0 a 99) |
| `show preview` | Mostrar la miniatura de vista previa después de guardar |

Ejemplo: grabar la pantalla 1 durante un minuto.

```applescript
tell application "TinyRecorder"
    configure fps 30 quality 2 cursor true save folder "~/Movies"
    record screen numbered 1
end tell
delay 60
tell application "TinyRecorder" to stop recording
```

Conviene saber:
- Los comandos de grabación vuelven de inmediato. Si tienes configurado **Retardo antes de grabar** (Ajustes → Grabación), la grabación empieza tras la cuenta atrás: suma ese tiempo a `delay`.
- Durante la cuenta atrás, `stop recording` o `discard recording` cancelan la grabación antes de que empiece, y otro comando de grabación se rechaza como si ya se estuviera grabando.
- Todos los comandos de grabación (salvo los que abren un selector) aceptan `showing preview false` para no mostrar después la vista previa, el editor de recorte ni la notificación, y `countdown 0` para empezar de inmediato, solo en esa grabación.
- Todos los comandos de grabación (salvo los que abren un selector) aceptan `saving to "/path/name"`: la grabación se guarda ahí, con la extensión del formato actual. La carpeta debe existir y nunca se reemplaza un archivo existente.
- Si un título coincide con varias ventanas, el comando devuelve un error; usa el ID de la ventana. Si una app tiene ventanas en más de una pantalla, TinyRecorder abre el selector para que elijas tú, y el comando devuelve un error.
- Los errores (ya se está grabando, no se está grabando, falta el permiso de grabación de pantalla) se devuelven al script, así que `osascript` termina con error. Lo mismo ocurre con un número de pantalla no válido o una app o ventana que no se encuentra; no aparece ningún diálogo.
- `pause`, `resume` y `discard` no funcionan con grabaciones de iPhone / iPad; `stop recording` sí.

## Compilar desde el código fuente

Requisitos: Xcode 15 o posterior con el SDK de macOS.

```bash
git clone https://github.com/33to9/TinyRecorder.git
cd TinyRecorder
open TinyRecorder.xcodeproj
# Selecciona el esquema TinyRecorder y compila (⌘B / ⌘R)
```

La integración continua compila con GitHub Actions (`.github/workflows/build.yml`): sube una etiqueta `v*` para publicar una versión.

## Apoyar a TinyRecorder

TinyRecorder es 100 % gratuito y de código abierto: sin cuentas, sin marcas de agua y sin anuncios. Si te resulta útil, puedes [invitarme a un café](https://buymeacoffee.com/tinyrecorder) para ayudar a cubrir la tarifa anual de notarización de Apple ($99/año) y el mantenimiento para nuevas versiones de macOS.

Para informar de errores o proponer funciones, abre una incidencia en [GitHub Issues](https://github.com/33to9/TinyRecorder/issues). Para consultas de privacidad, seguridad, prensa o si no tienes cuenta de GitHub, escribe a [hi@tinyrecorder.app](mailto:hi@tinyrecorder.app).

## Licencia y créditos

Este proyecto se distribuye bajo la licencia **AGPL-3.0** (consulta [LICENSE](../LICENSE)).

TinyRecorder es una continuación mantenida por la comunidad de [QuickRecorder](https://github.com/lihaoyun6/QuickRecorder) de [lihaoyun6](https://github.com/lihaoyun6) (cuyo desarrollo se detuvo a mediados de 2025), e incluye correcciones para los controles de la barra de menús en macOS 27 (incidencias originales [#295](https://github.com/lihaoyun6/QuickRecorder/issues/295) / [#296](https://github.com/lihaoyun6/QuickRecorder/issues/296)) junto con mejoras continuas de funciones y compatibilidad.

- Proyecto original: [QuickRecorder](https://github.com/lihaoyun6/QuickRecorder) — Copyright © 2024 [lihaoyun6](https://github.com/lihaoyun6)
- Motor de grabación de pantalla derivado en parte de [Azayaka](https://github.com/Mnpn/Azayaka) de @Mnpn
- Mantenido por [33to9](https://github.com/33to9) — Copyright © 2026–2027
