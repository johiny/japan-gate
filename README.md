# Japan Gate

IP de salida de otro país en Windows, sin instalar software ni pedir permisos de
administrador: usa el cliente **L2TP/IPsec** que ya trae el sistema y los nodos
públicos de **VPN Gate** (proyecto académico de la Universidad de Tsukuba).

La ventana es el interruptor: **abierta = túnel encendido, cerrada = apagado.**

---

## Requisitos

- Windows 10 u 11 (cualquier edición), PowerShell 5.1 o superior.
- Salida a internet la primera vez (para leer la lista de nodos).
- Nada más: sin admin, sin drivers, sin instalador.

## Instalación

```powershell
git clone https://github.com/johiny/japan-gate.git
cd japan-gate
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

`install.ps1` crea el perfil VPN con el nombre de la configuración, elige un nodo
vivo en ese momento y deja dos accesos directos en el escritorio. Es idempotente:
si el perfil ya existe, no lo toca.

Opciones: `-Profile "<nombre>"` para usar otro perfil, `-NoShortcuts` para no
tocar el escritorio.

## Uso

| Quiero… | Doble clic | Línea de comandos |
|---|---|---|
| Encender mientras la ventana esté abierta | **VPN Gate Japon (ventana)** | `vpngate-sesion.bat` |
| Apagar ya | **VPN Gate Japon - Apagar** | `vpngate.bat disconnect` |
| Conectar sin ventana atada | `conectar.bat` | `vpngate.bat best` |
| Ver estado + IP pública | — | `vpngate.bat status` |
| Ver los mejores nodos | — | `vpngate.bat list` |
| Cambiar de país por una vez | — | `vpngate.bat best KR` |
| Diagnóstico del entorno | — | `vpngate.bat doctor` |

### Modo sesión (recomendado)

`session.ps1` conecta, imprime la IP y se queda viva sosteniendo la ventana.
Un proceso vigilante (`guardian.ps1`) corre oculto y desacoplado de la consola:

- vigila el **PID + hora de arranque** de la sesión (no el nombre del proceso, así
  funciona igual lanzada desde el `.bat` o desde PowerShell);
- si el túnel se cae, lo levanta solo (hasta `MaxReconnectAttempts` seguidos);
- cuando la sesión desaparece —X, Alt+F4 o Ctrl+C— desconecta el perfil.

Todo queda registrado en `guardian.log`.

## Configuración

Los valores viven en `config.psd1` (opcional: si lo borras, se usan los defaults
internos). Precedencia: **variable de entorno > config.psd1 > defaults**.

| Clave | Default | Qué hace |
|---|---|---|
| `ProfileName` | `VPN Gate JP` | Nombre del perfil en Windows |
| `CountryCode` | `JP` | País de salida (ISO-2: `KR`, `TW`, `US`…) |
| `HostDomain` | `opengw.net` | Dominio de los nodos |
| `ApiUrl` | API oficial de VPN Gate | Fuente de la lista |
| `ApiTimeoutSec` | `45` | Timeout de descarga |
| `CacheMinutes` | `10` | Vigencia de la lista |
| `MaxSessions` | `200` | Descarta nodos más saturados |
| `MaxCandidates` | `3` | Nodos que prueba por sesión |
| `PollSeconds` | `2` | Ritmo del vigilante |
| `ReconnectEveryTicks` | `10` | Revisa el túnel cada `Poll × Ticks` |
| `MaxReconnectAttempts` | `5` | Reintentos antes de rendirse |
| `FallbackServer` | `public-vpn-1.opengw.net` | Solo si no hay lista al instalar |
| `ShortcutSessionName` / `ShortcutOffName` | … | Nombres de los atajos |
| `StateDir` | `''` | Carpeta de estado (vacío = junto a los scripts) |

### Variables de entorno

Para no editar archivos (CI, pruebas, portabilidad):

```powershell
$env:JAPANGATE_PROFILE   = 'Otro Perfil'
$env:JAPANGATE_COUNTRY   = 'KR'
$env:JAPANGATE_STATE_DIR = 'D:\datos\japan-gate'
$env:JAPANGATE_API_URL   = 'https://...'
```

También se puede pasar el país como argumento: `vpngate.bat list TW`.

## Portabilidad

- **Sin rutas absolutas**: todo se resuelve con `$PSScriptRoot` / `%~dp0`.
- **Sin nombres ni países fijos** en el código: salen de la configuración.
- **Carpeta de estado adaptativa**: escribe junto a los scripts si puede; si no
  (Program Files, unidad de solo lectura), cae a `%LOCALAPPDATA%\JapanGate`.
- **Rutas con espacios, acentos o UNC**: funciona (probado en
  `...\Temp\Japan Gate prueba ñ`; los `.bat` usan `pushd`).
- **Puerto/USB**: copia la carpeta completa y corre; el estado queda junto si la
  unidad es escribible.
- Los `.bat` van con CRLF (`.gitattributes`), así que un clon en otra máquina no
  se rompe por saltos de línea.

## Límites (leer)

- El nodo de salida es la PC de un voluntario: la política Anti-Abuse guarda logs
  (2 semanas a 3 meses). No es un servicio anónimo.
- **No** lo uses para banca, tarjetas, compras con datos sensibles ni correo de
  trabajo.
- **No hay kill switch**: si el proceso muere de golpe (Administrador de tareas),
  el túnel puede quedar arriba. Usa el atajo **Apagar** o `vpngate.bat disconnect`.
- Streaming (Netflix, TVer, ABEMA) bloquea estos rangos. Para el resto — tiendas,
  juegos, foros, sitios con restricción regional — funciona.
- La velocidad depende del nodo y de la distancia: desde Sudamérica hacia Japón,
  del orden de 8 Mbps y ~250 ms de ida y vuelta.

## Verificación rápida

```powershell
vpngate.bat doctor      # PowerShell, rasdial, perfil, carpeta de estado, API
vpngate.bat status      # estado + IP pública + país
```

## Estructura

```
config.psd1          configuración (opcional)
install.ps1          perfil VPN + atajos (idempotente)
vpngate-lib.ps1      núcleo: config, lista de nodos, estado, IP pública
vpngate.ps1          CLI: best | connect | disconnect | status | list | doctor
session.ps1          modo sesión (sostiene la ventana)
guardian.ps1         vigilante: reconecta y desconecta al cerrar
vpngate.bat          puerta de entrada a la CLI
vpngate-sesion.bat   interruptor de sesión
conectar.bat         atajo de modo manual
desconectar.bat      atajo de apagado
```

## Desinstalar

```powershell
Remove-VpnConnection -Name 'VPN Gate JP' -Force   # usa el nombre de tu config
```

Y borra la carpeta del proyecto (y `%LOCALAPPDATA%\JapanGate` si usaste el
fallback de estado).
