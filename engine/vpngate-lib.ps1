#Requires -Version 5.1
<#
  vpngate-lib.ps1 - shared core of Japan Gate.

  Project rule: no user paths, ports, countries or profile names are written by
  hand here. Everything comes from, in this order:
    1) defaults (below)
    2) config.psd1 next to the scripts (optional)
    3) JAPANGATE_* environment variables
#>

$script:Defaults = [ordered]@{
    ProfileName          = 'VPN Gate JP'                     # Windows VPN profile name
    CountryCode          = 'JP'                              # ISO code of the exit country
    HostDomain           = 'opengw.net'                      # domain of the VPN Gate relays
    ApiUrl               = 'https://www.vpngate.net/api/iphone/'
    ApiTimeoutSec        = 45
    CacheMinutes         = 10
    MaxSessions          = 200                               # skips crowded relays
    MaxCandidates        = 3                                 # relays tried per session
    PollSeconds          = 2                                 # how often the watchdog polls
    ReconnectEveryTicks  = 10                                # * PollSeconds = 20 s
    MaxReconnectAttempts = 5
    FallbackServer       = 'public-vpn-1.opengw.net'         # only if the API is down at install time
    ShortcutSessionName  = 'Japan Gate'
    ShortcutOffName      = 'Japan Gate - Turn off'
    StateDir             = ''                                # empty = next to the scripts or LOCALAPPDATA
}

function Get-JgConfig {
    $cfg = @{}
    $file = Join-Path $PSScriptRoot 'config.psd1'
    if (Test-Path -LiteralPath $file) {
        try {
            $data = Import-PowerShellDataFile -LiteralPath $file -ErrorAction Stop
            if ($data) { $cfg = $data }
        } catch {
            Write-Warning ('config.psd1 is invalid; using defaults: ' + $_.Exception.Message)
        }
    }
    $merged = @{}
    foreach ($k in $script:Defaults.Keys) {
        $merged[$k] = $script:Defaults[$k]
        if ($cfg.ContainsKey($k) -and $null -ne $cfg[$k] -and "$($cfg[$k])" -ne '') { $merged[$k] = $cfg[$k] }
    }
    # Environment variables: they win over the file (useful for CI or for trying
# things out without editing anything)
    if ($env:JAPANGATE_PROFILE)   { $merged.ProfileName = $env:JAPANGATE_PROFILE }
    if ($env:JAPANGATE_COUNTRY)   { $merged.CountryCode = $env:JAPANGATE_COUNTRY }
    if ($env:JAPANGATE_STATE_DIR) { $merged.StateDir    = $env:JAPANGATE_STATE_DIR }
    if ($env:JAPANGATE_API_URL)   { $merged.ApiUrl      = $env:JAPANGATE_API_URL }
    return $merged
}

function Test-JgDirWritable {
    param([string]$Path)
    if (-not $Path) { return $false }
    try {
        $probe = Join-Path $Path ('.jg-probe-' + [guid]::NewGuid().ToString('N'))
        Set-Content -LiteralPath $probe -Value 'x' -ErrorAction Stop
        Remove-Item -LiteralPath $probe -Force -ErrorAction SilentlyContinue
        return $true
    } catch { return $false }
}

function Resolve-JgStateDir {
    param([hashtable]$Config)
    $dir = $Config.StateDir
    if (-not $dir) {
        if (Test-JgDirWritable -Path $PSScriptRoot) { $dir = $PSScriptRoot }
        elseif ($env:LOCALAPPDATA)                  { $dir = Join-Path $env:LOCALAPPDATA 'JapanGate' }
        else                                        { $dir = Join-Path ([IO.Path]::GetTempPath()) 'JapanGate' }
    }
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    return $dir
}

$script:C        = Get-JgConfig
$script:StateDir = Resolve-JgStateDir -Config $script:C
$script:CacheFile = Join-Path $script:StateDir 'servers.csv'
$script:PidFile   = Join-Path $script:StateDir 'guardian.pid'
$script:LogFile   = Join-Path $script:StateDir 'guardian.log'

# --------------------------- environment ---------------------------

function Assert-JgWindows {
    if (-not (Get-Command rasdial.exe -ErrorAction SilentlyContinue)) {
        throw 'Japan Gate needs Windows: rasdial.exe was not found.'
    }
}

$script:RasdialPath = $null
function Get-JgRasdial {
    if (-not $script:RasdialPath) {
        $native = Join-Path $env:SystemRoot 'System32\rasdial.exe'
        if (Test-Path -LiteralPath $native) { $script:RasdialPath = $native }
        else { $script:RasdialPath = (Get-Command rasdial.exe).Source }
    }
    return $script:RasdialPath
}

# --------------------------- relays ---------------------------

function Get-JgServers {
    param([string]$Country, [switch]$Force)

    if (-not $Country) { $Country = $script:C.CountryCode }
    $fresh = $false
    if (Test-Path -LiteralPath $script:CacheFile) {
        $age = (Get-Date) - (Get-Item -LiteralPath $script:CacheFile).LastWriteTime
        if ($age.TotalMinutes -lt [double]$script:C.CacheMinutes) { $fresh = $true }
    }
    if (-not $fresh -or $Force) {
        if ($env:JAPANGATE_VERBOSE) { Write-Host 'Refreshing the server list...' -ForegroundColor DarkGray }
        try {
            Invoke-WebRequest -Uri $script:C.ApiUrl -OutFile $script:CacheFile `
                -UseBasicParsing -TimeoutSec ([int]$script:C.ApiTimeoutSec) -ErrorAction Stop
        } catch {
            if (-not (Test-Path -LiteralPath $script:CacheFile)) {
                throw ('Could not download the server list: ' + $_.Exception.Message)
            }
            Write-Host 'Warning: could not refresh the list; using the cached copy.' -ForegroundColor Yellow
        }
    }

    $raw  = Get-Content -LiteralPath $script:CacheFile -Encoding UTF8
    $body = $raw | Where-Object { $_ -notmatch '^\*' -and $_.Trim() -ne '' }
    if (-not $body -or $body.Count -lt 2) { throw 'The server list came back empty or corrupt.' }
    $body[0] = $body[0] -replace '^#', ''
    $all = $body | ConvertFrom-Csv

    $cc = $Country.ToUpperInvariant()
    $all | Where-Object { $_.CountryShort -eq $cc -and $_.HostName -ne '' } | ForEach-Object {
        $hostName = $_.HostName
        if ($hostName -notmatch '\.') { $hostName = "$hostName.$($script:C.HostDomain)" }
        [pscustomobject]@{
            Host     = $hostName
            IP       = $_.IP
            Country  = $_.CountryShort
            Score    = [int]$_.Score
            Ping     = [int]$_.Ping
            SpeedMbs = [math]::Round([double]$_.Speed / 1e6, 1)
            Sessions = [int]$_.NumVpnSessions
            Days     = [math]::Round([double]$_.Uptime / 86400, 1)
            Log      = $_.LogType
        }
    } | Sort-Object -Property Score -Descending
}

function Select-JgServers {
    param([string]$Country, [int]$Max)
    if (-not $Max) { $Max = [int]$script:C.MaxCandidates }
    $maxSessions = [int]$script:C.MaxSessions
    # Use the cache while it is fresh (CacheMinutes); a stale list only costs a
    # download, a needless download costs ~1.3 MB on every single start.
    $list = Get-JgServers -Country $Country
    $pick = {
        param($src)
        $b = $src | Where-Object { $_.Sessions -lt $maxSessions -and $_.Log -eq '2weeks' } | Select-Object -First $Max
        if (-not $b) { $b = $src | Select-Object -First $Max }
        return $b
    }
    $best = & $pick $list
    if (-not $best) {
        # Nothing usable in the cache: refresh once and try again.
        $list = Get-JgServers -Country $Country -Force
        $best = & $pick $list
    }
    return $best
}

# --------------------------- state / IP ---------------------------

function Get-JgPublicInfo {
    foreach ($u in @('https://ifconfig.co/json', 'https://ipinfo.io/json', 'https://api.ipify.org?format=json')) {
        try {
            $r = Invoke-RestMethod -Uri $u -TimeoutSec 20 -Headers @{ 'User-Agent' = 'Mozilla/5.0' } -ErrorAction Stop
            if ($r.ip) {
                $country = $null
                if ($r.country_iso) { $country = $r.country_iso } elseif ($r.country) { $country = $r.country }
                return [pscustomobject]@{ IP = $r.ip; Country = $country; City = $r.city; Source = $u }
            }
        } catch { }
    }
    return $null
}

function Get-JgVpnState {
    param([string]$Profile)
    if (-not $Profile) { $Profile = $script:C.ProfileName }
    $c = Get-VpnConnection -Name $Profile -ErrorAction SilentlyContinue
    if (-not $c) { return 'Missing' }
    return $c.ConnectionStatus
}

function Disconnect-JgVpn {
    param([string]$Profile)
    if (-not $Profile) { $Profile = $script:C.ProfileName }
    & (Get-JgRasdial) $Profile /disconnect 2>&1 | Out-Null
    Start-Sleep -Milliseconds 800
}

function Connect-JgVpn {
    param([string]$ServerHost, [string]$Profile)
    if (-not $Profile) { $Profile = $script:C.ProfileName }
    $c = Get-VpnConnection -Name $Profile -ErrorAction SilentlyContinue
    if (-not $c) { throw "VPN profile '$Profile' does not exist. Run install.ps1 first." }
    if ($c.ConnectionStatus -eq 'Connected') { Disconnect-JgVpn -Profile $Profile; Start-Sleep -Seconds 2 }
    if ($ServerHost -and $c.ServerAddress -ne $ServerHost) {
        # -WarningAction SilentlyContinue: Windows warns that PAP cannot do MPPE
        # at the PPP layer. L2TP is encrypted by IPsec ESP, and forcing
        # NoEncryption to hide the warning breaks the tunnel (rasdial 789).
        Set-VpnConnection -Name $Profile -ServerAddress $ServerHost -WarningAction SilentlyContinue -ErrorAction Stop
    }
    $out = & (Get-JgRasdial) $Profile vpn vpn 2>&1
    if ($LASTEXITCODE -ne 0) { throw "Connection to '$ServerHost' failed (rasdial $LASTEXITCODE)." }
    Start-Sleep -Seconds 3
}

function Show-JgStatus {
    param([string]$Profile)
    if (-not $Profile) { $Profile = $script:C.ProfileName }
    $c = Get-VpnConnection -Name $Profile -ErrorAction SilentlyContinue
    if (-not $c) {
        Write-Host ("Profile   : {0}  (missing; run install.ps1)" -f $Profile) -ForegroundColor Red
        return
    }
    $color = 'DarkGray'; if ($c.ConnectionStatus -eq 'Connected') { $color = 'Green' }
    Write-Host ("Profile   : {0}" -f $Profile)
    Write-Host ("Server    : {0}" -f $c.ServerAddress)
    Write-Host ("State     : {0}" -f $c.ConnectionStatus) -ForegroundColor $color
    $info = Get-JgPublicInfo
    if ($info) {
        Write-Host ("Public IP : {0}  country={1}  city={2}" -f $info.IP, $info.Country, $info.City) -ForegroundColor Cyan
    } else {
        Write-Host 'Public IP : unavailable (no internet egress)' -ForegroundColor Yellow
    }
}

# --------------------------- watchdog ---------------------------

function Stop-JgSessionWindow {
    <# Closes the session window of a running Japan Gate, if there is one. #>
    $pidPath = Join-Path $script:StateDir 'session.pid'
    if (-not (Test-Path -LiteralPath $pidPath)) { return }
    $raw = Get-Content -LiteralPath $pidPath -ErrorAction SilentlyContinue | Select-Object -First 1
    $target = 0
    if ([int]::TryParse($raw, [ref]$target) -and $target -gt 0) {
        $proc = Get-Process -Id $target -ErrorAction SilentlyContinue
        if ($proc -and $proc.ProcessName -eq 'powershell') {
            Stop-Process -Id $target -Force -ErrorAction SilentlyContinue
            Write-Host 'Session window closed.' -ForegroundColor DarkGray
        }
    }
    Remove-Item -LiteralPath $pidPath -Force -ErrorAction SilentlyContinue
}

function Stop-JgGuardian {
    if (Test-Path -LiteralPath $script:PidFile) {
        $gpid = Get-Content -LiteralPath $script:PidFile -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($gpid) {
            $p = Get-Process -Id ([int]$gpid) -ErrorAction SilentlyContinue
            if ($p) { & taskkill.exe /PID $p.Id /F 2>&1 | Out-Null }
        }
        Remove-Item -LiteralPath $script:PidFile -ErrorAction SilentlyContinue
    }
}
