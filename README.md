# Japan Gate

Get an exit IP in another country on Windows without installing software or
asking for administrator rights: it uses the **L2TP/IPsec** client that ships
with the OS and the public relays of **VPN Gate** (an academic project from the
University of Tsukuba).

The window is the switch: **open = tunnel on, closed = off.**

---

## Requirements

- Windows 10 or 11 (any edition), PowerShell 5.1 or newer.
- Internet access the first time (to fetch the relay list).
- Nothing else: no admin, no drivers, no installer.

## Install

```powershell
git clone https://github.com/johiny/japan-gate.git
cd japan-gate
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

`install.ps1` creates the VPN profile using the configured name, picks a relay
that is alive at that moment and drops two desktop shortcuts. It is idempotent:
if the profile already exists, it is left alone.

Options: `-Profile "<name>"` to use another profile, `-NoShortcuts` to keep the
desktop untouched.

## Usage

| Goal | Double-click | Command line |
|---|---|---|
| On while the window stays open | **VPN Gate Japon (ventana)** | `vpngate-sesion.bat` |
| Off right now | **VPN Gate Japon - Apagar** | `vpngate.bat disconnect` |
| Connect without a window holding it | `conectar.bat` | `vpngate.bat best` |
| Show state + public IP | — | `vpngate.bat status` |
| List the best relays | — | `vpngate.bat list` |
| Change country for one run | — | `vpngate.bat best KR` |
| Diagnose the environment | — | `vpngate.bat doctor` |

Shortcut names come from the configuration (`ShortcutSessionName`,
`ShortcutOffName`), so they follow whatever you set there.

### Session mode (recommended)

`session.ps1` connects, prints the IP and stays alive to hold the window.
A watchdog process (`guardian.ps1`) runs hidden and detached from the console:

- it watches the **PID + start time** of the session (not the process name, so it
  works the same when launched from the `.bat` or from PowerShell);
- if the tunnel drops it brings it back (up to `MaxReconnectAttempts` in a row);
- when the session disappears — X, Alt+F4 or Ctrl+C — it disconnects the profile.

Everything is logged to `guardian.log`.

## Configuration

Values live in `config.psd1` (optional: delete it and the internal defaults are
used). Precedence: **environment variable > config.psd1 > defaults**.

| Key | Default | What it does |
|---|---|---|
| `ProfileName` | `VPN Gate JP` | Name of the Windows VPN profile |
| `CountryCode` | `JP` | Exit country (ISO-2: `KR`, `TW`, `US`…) |
| `HostDomain` | `opengw.net` | Domain of the relays |
| `ApiUrl` | official VPN Gate API | Source of the relay list |
| `ApiTimeoutSec` | `45` | Download timeout |
| `CacheMinutes` | `10` | How long the list stays valid |
| `MaxSessions` | `200` | Discards more crowded relays |
| `MaxCandidates` | `3` | Relays tried per session |
| `PollSeconds` | `2` | Watchdog tempo |
| `ReconnectEveryTicks` | `10` | Checks the tunnel every `Poll x Ticks` |
| `MaxReconnectAttempts` | `5` | Retries before giving up |
| `FallbackServer` | `public-vpn-1.opengw.net` | Only when no list is available at install time |
| `ShortcutSessionName` / `ShortcutOffName` | … | Shortcut names |
| `StateDir` | `''` | State folder (empty = next to the scripts) |

### Environment variables

For setups where editing files is not an option (CI, tests, portability):

```powershell
$env:JAPANGATE_PROFILE   = 'Other Profile'
$env:JAPANGATE_COUNTRY   = 'KR'
$env:JAPANGATE_STATE_DIR = 'D:\data\japan-gate'
$env:JAPANGATE_API_URL   = 'https://...'
```

The country can also be passed as an argument: `vpngate.bat list TW`.

## Portability

- **No absolute paths**: everything resolves through `$PSScriptRoot` / `%~dp0`.
- **No hardcoded names or countries** in the code: they come from configuration.
- **Adaptive state folder**: writes next to the scripts when possible; otherwise
  (Program Files, read-only drive) it falls back to `%LOCALAPPDATA%\JapanGate`.
- **Paths with spaces, accents or UNC**: they work (tested in
  `...\Temp\Japan Gate prueba ñ`; the `.bat` files use `pushd`).
- **USB stick**: copy the whole folder and run it; state stays next to it when
  the drive is writable.
- The `.bat` files are stored with CRLF (`.gitattributes`), so a clone on another
  machine does not break on line endings.

## Limits (read this)

- The exit relay is a volunteer's PC: the Anti-Abuse policy keeps logs (2 weeks
  to 3 months). This is not an anonymity service.
- **Do not** use it for banking, cards, purchases with sensitive data or work
  email.
- **There is no kill switch**: if the process is killed abruptly (Task Manager)
  the tunnel may stay up. Use the **Apagar** shortcut or `vpngate.bat disconnect`.
- Streaming (Netflix, TVer, ABEMA) blocks these ranges. Everything else — shops,
  games, forums, region-locked sites — works.
- Speed depends on the relay and the distance: from South America to Japan it is
  around 8 Mbps and ~250 ms round trip.

## Quick verification

```powershell
vpngate.bat doctor      # PowerShell, rasdial, profile, state folder, API
vpngate.bat status      # state + public IP + country
```

## Layout

```
config.psd1          configuration (optional)
install.ps1          VPN profile + shortcuts (idempotent)
vpngate-lib.ps1      core: config, relay list, state, public IP
vpngate.ps1          CLI: best | connect | disconnect | status | list | doctor
session.ps1          session mode (holds the window)
ui.ps1               animated panel for the session window
guardian.ps1         watchdog: reconnects and disconnects on close
vpngate.bat          entry point for the CLI
vpngate-sesion.bat   session switch
conectar.bat         manual-mode shortcut
desconectar.bat      shutdown shortcut
```

## Uninstall

```powershell
Remove-VpnConnection -Name 'VPN Gate JP' -Force   # use your configured name
```

Then delete the project folder (and `%LOCALAPPDATA%\JapanGate` if the state
fallback was used).

## Artwork credits

The drawing in the session window is **"Nabiki"**, ASCII art by **Dov Sherman**
(public `alt.ascii-art` archive, 1990s). It is reproduced unmodified, including
the author's signature; the only variation is the blink, which swaps two
characters on the eye line and restores them on the next frame.
