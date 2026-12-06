# Japan Gate

A country exit IP on Windows with no install and no admin: it creates a native
L2TP/IPsec profile pointing at a public **VPN Gate** relay (University of
Tsukuba). The window is the switch: **open = tunnel on, close = off.**

## Quick guide

```powershell
git clone https://github.com/johiny/japan-gate.git
cd japan-gate
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

1. Double-click **VPN Gate Japan (window)**. The tunnel comes up and the panel
   shows state, country, server, exit IP and uptime.
2. Leave that window open while you browse. Close it and the watchdog disconnects
   within a couple of seconds.
3. Need it off right now? **VPN Gate Japan - Turn off**.
4. Check where you are: `vpngate.bat status`.
5. Something looks broken: `vpngate.bat doctor`.

CLI: `vpngate.bat best | connect | disconnect | status | list | doctor`.
Append a country to try another exit: `vpngate.bat best KR`.

## How it works

- `session.ps1` picks the best relay for the configured country, connects and
  stays alive; `guardian.ps1` runs hidden, reconnects if the tunnel drops and
  disconnects when the window goes away.
- State (relay cache, `guardian.log`) stays next to the scripts, or in
  `%LOCALAPPDATA%\JapanGate` when that folder is read-only.
- Nothing is hardcoded: profile name, country, API and paths come from
  `config.psd1` or `JAPANGATE_*` environment variables.

## Configuration

`config.psd1` is optional. Precedence: **env var > file > defaults**.

| Key | Default | Meaning |
|---|---|---|
| `ProfileName` | `VPN Gate JP` | Windows VPN profile |
| `CountryCode` | `JP` | ISO-2 exit country (`KR`, `TW`, `US`…) |
| `CacheMinutes` | `10` | Relay list freshness |
| `MaxCandidates` | `3` | Relays tried per session |
| `MaxReconnectAttempts` | `5` | Retries before giving up |
| `StateDir` | `''` | State folder (empty = next to the scripts) |

```powershell
$env:JAPANGATE_COUNTRY = 'KR'    # also PROFILE, STATE_DIR, API_URL
```

## Limits

- The exit relay is a volunteer's PC and keeps logs (2 weeks to 3 months): no
  banking, cards or work email through it.
- No kill switch: if the process is killed, clear it with **Turn off**.
- Streaming (Netflix, TVer, ABEMA) blocks these ranges; shops, games and
  region-locked sites work.
- From South America to Japan: around 8 Mbps and ~250 ms.

## Files

```
install.ps1      profile + shortcuts     session.ps1     session mode
vpngate.ps1      CLI                     guardian.ps1    watchdog
vpngate-lib.ps1  core                    ui.ps1          panel + art
*.bat            entry points (cli, session, connect, disconnect)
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
