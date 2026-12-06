# Japan Gate

A country exit IP on Windows with no install and no admin: it creates a native
L2TP/IPsec profile pointing at a public **VPN Gate** relay (University of
Tsukuba). The window is the switch: **open = tunnel on, close = off.**

One file to double-click. Everything else waits inside `engine\`.

![Japan Gate session window: ASCII art on the left, state/country/server/exit IP/uptime on the right](docs/screenshot.png)

## Quick guide

1. Download or clone this folder anywhere (USB stick works too).
2. Double-click **`japangate.bat`**. The first run creates the VPN profile and the
   desktop shortcuts by itself; no admin, no questions.
3. The window comes up with the panel: state, country, server, exit IP, uptime.
   **Leave it open while you browse.**
4. Close the window and the tunnel goes down within a couple of seconds.

Stuck connection? Double-click **Japan Gate - Turn off** (or `engine\disconnect.bat`).
Check where you are: `engine\vpngate.bat status`. Something broken:
`engine\vpngate.bat doctor`.

## How it works

- `japangate.bat` calls `engine\session.ps1`, which picks the best relay for the
  configured country, connects and stays alive holding the window.
- `engine\guardian.ps1` runs hidden: it reconnects if the tunnel drops and
  disconnects when the window goes away.
- `engine\ui.ps1` draws the panel. `engine\vpngate-lib.ps1` is the shared core
  (config, relay list, rasdial, public IP).
- State (relay cache, `guardian.log`) stays in `engine\`, or in
  `%LOCALAPPDATA%\JapanGate` when that folder is read-only.

## Configuration

`engine\config.psd1` is optional. Precedence: **env var > file > defaults**.

| Key | Default | Meaning |
|---|---|---|
| `ProfileName` | `VPN Gate JP` | Windows VPN profile |
| `CountryCode` | `JP` | ISO-2 exit country (`KR`, `TW`, `US`…) |
| `CacheMinutes` | `10` | Relay list freshness |
| `MaxCandidates` | `3` | Relays tried per session |
| `MaxReconnectAttempts` | `5` | Retries before giving up |
| `StateDir` | `''` | State folder (empty = `engine\`) |

```powershell
$env:JAPANGATE_COUNTRY = 'KR'    # also PROFILE, STATE_DIR, API_URL
```

## About the encryption warning

`install.ps1` and every node switch may print:

> the currently selected encryption level requires EAP or MS-CHAPv2 ... data
> encryption will not occur for Pap or Chap

That is about **MPPE**, the PPP-layer cipher, which needs EAP/MS-CHAPv2 and
VPN Gate does not offer (it uses PAP). The tunnel itself is encrypted by
**IPsec ESP** — Windows will not bring L2TP up without a successful IPsec
association (you would get rasdial 789). Forcing `NoEncryption` to silence the
warning breaks the tunnel, so the profile stays on `Optional` and the message is
suppressed in the console. The PSK is public (`vpn`), so this protects against a
passive sniffer but not against the relay operator: no banking through it.

## Limits

- The exit relay is a volunteer's PC and keeps logs (2 weeks to 3 months): no
  banking, cards or work email through it.
- No kill switch: if the process is killed, clear it with **Turn off**.
- Streaming (Netflix, TVer, ABEMA) blocks these ranges; shops, games and
  region-locked sites work.
- From South America to Japan: around 8 Mbps and ~250 ms.

## Files

```
japangate.bat        double-click this. Nothing else.
engine\
  session.ps1        connect + hold the window
  guardian.ps1       watchdog: reconnect / disconnect on close
  ui.ps1             animated panel and artwork
  vpngate-lib.ps1    core: config, relay list, rasdial, IP
  vpngate.ps1        CLI (status, list, doctor, best, disconnect)
  install.ps1        profile + shortcuts (called on first run)
  disconnect.bat     cut the tunnel by hand
  vpngate.bat        CLI entry point
  config.psd1        optional settings
```

## Uninstall

```powershell
Remove-VpnConnection -Name 'VPN Gate JP' -Force   # your configured name
```

Then delete the folder (and `%LOCALAPPDATA%\JapanGate` if the state fallback was
used).

---

Artwork: **"Nabiki"**, ASCII art by **Dov Sherman** (`alt.ascii-art`, 1990s),
reproduced verbatim with the author's signature; only the blink is animated.
