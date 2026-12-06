# VPN Gate — IP de Japón (Windows)

Conjunto listo para conectarse a los servidores públicos de **VPN Gate** (proyecto
académico de la Universidad de Tsukuba) y salir a internet con IP japonesa.

Sin instalar software de terceros: usa el cliente L2TP que ya trae Windows.
No requiere permisos de administrador.

## Instalación en un equipo nuevo

```powershell
git clone https://github.com/johiny/japan-gate.git
cd japan-gate
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

`install.ps1` crea el perfil VPN `VPN Gate JP` y los dos atajos del escritorio.
Es idempotente: si el perfil ya existe, no lo toca.

## Modo sesión — el interruptor es la ventana ⭐

Doble clic en **VPN Gate Japon (ventana)** (escritorio) o en `vpngate-sesion.bat`.

- Se abre una consola negra, conecta al mejor nodo JP y muestra la IP.
- **Mientras la ventana exista, el VPN está encendido.** Puedes minimizarla.
- **Al cerrarla, se desconecta solo** (2 segundos, vía el vigilante `guardian.ps1`).
- Si el túnel se cae estando abierta, el vigilante lo levanta solo (hasta 5
  reintentos seguidos) y lo anota en `guardian.log`.
- Si quieres cortar ya: doble clic en **VPN Gate Japon - Apagar**.

Cómo funciona: `session.ps1` conecta y lanza un proceso oculto y desacoplado de
la consola que vigila el PID de la ventana. Cuando ese proceso desaparece
—cierre normal, botón X o Ctrl+C— desconecta el perfil.

## Modo manual (el VPN queda hasta que lo apagues)

Cierra la ventana de sesión primero, o `disconnect` mata al vigilante.

| Acción | Forma rápida | Línea de comandos |
|---|---|---|
| Conectar al mejor servidor JP ahora | `conectar.bat` | `vpngate.bat best` |
| Reconectar al servidor ya elegido | — | `vpngate.bat connect` |
| Desconectar | `desconectar.bat` | `vpngate.bat disconnect` |
| Ver estado + IP pública | — | `vpngate.bat status` |
| Ver los mejores servidores JP del momento | — | `vpngate.bat list` |

`best` descarga la lista oficial, filtra Japón, ordena por puntaje de calidad,
evita nodos con más de 200 sesiones y prueba hasta 3 candidatos hasta que la
salida reporte país `JP`.

## Qué hay aquí

- `vpngate-sesion.bat` — el interruptor: abre la sesión y la mantiene viva.
- `install.ps1` — deja el perfil VPN y los atajos en un equipo nuevo (idempotente).
- `session.ps1` — conecta (probando hasta 3 nodos JP) y lanza el vigilante.
- `guardian.ps1` — vigilante oculto: reconecta si cae y desconecta al cerrar la ventana.
- `vpngate-lib.ps1` — funciones compartidas (lista de servidores, estado, IP pública).
- `vpngate.ps1` + `vpngate.bat` — modo manual con acciones `best|connect|disconnect|status|list`.
- `conectar.bat` / `desconectar.bat` — atajos del modo manual.
- `servers.csv` — caché de la lista (se refresca sola cada 10 min).
- `guardian.log` — bitácora: cuándo arrancó, si reconectó, cuándo cerró. Útil para depurar.

## El perfil de Windows

Se creó un perfil VPN nativo llamado **VPN Gate JP**:

```
Tipo        : L2TP/IPsec
Usuario     : vpn
Contraseña  : vpn
Clave PSK   : vpn
Servidor    : se reescribe con el mejor nodo JP disponible
```

Es un perfil **de usuario**: no requiere permisos de administrador ni instalar
software de terceros. Windows ya trae el cliente L2TP.

Para borrarlo por completo:

```powershell
Remove-VpnConnection -Name 'VPN Gate JP' -Force
```

## Advertencias importantes (leer)

- **El nodo de salida es la PC de un voluntario.** La política Anti-Abuse de
  VPN Gate registra logs (2 semanas a 3 meses). No es un servicio anónimo.
- **No lo uses para banca, tarjetas, compras ni logins de trabajo.** Solo
  navegación y contenido. HTTPS protege el transporte, pero el extremo es de
  terceros.
- **No hay kill switch.** Si el túnel se cae, el tráfico vuelve a tu IP real sin
  avisar. Verifica con `vpngate.bat status` si dudas.
- **Streaming bloqueado.** Netflix JP, TVer, ABEMA y similares detectan estos
  rangos. Para Pixiv, Yahoo Japan, Amazon JP, NicoNico, juegos y tiendas funciona.
- **Velocidad variable.** Medido desde Ecuador: ~8 Mbps y ~250 ms de RTT. Depende
  del nodo; si va lento, `vpngate.bat best` rota a otro.
- Windows muestra la advertencia "Data encryption will not occur for Pap or Chap":
  es esperada en L2TP con PAP; el cifrado real lo aporta IPsec (ESP).

## Verificación rápida

```bash
vpngate.bat status
# Perfil   : VPN Gate JP
# Estado   : Connected
# IP publica: 219.100.37.x  pais=JP
```
