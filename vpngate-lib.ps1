#Requires -Version 5.1
<#
  vpngate-lib.ps1 - nucleo compartido de Japan Gate.

  Regla del proyecto: aqui no hay rutas de usuario, puertos, paises ni nombres
  de perfil escritos a mano. Todo sale de, en este orden:
    1) valores por defecto (abajo)
    2) config.psd1 junto a los scripts (opcional)
    3) variables de entorno JAPANGATE_*
#>

$script:Defaults = [ordered]@{
    ProfileName          = 'VPN Gate JP'                     # nombre del perfil VPN de Windows
    CountryCode          = 'JP'                              # codigo ISO del pais de salida
    HostDomain           = 'opengw.net'                      # dominio de los nodos de VPN Gate
    ApiUrl               = 'https://www.vpngate.net/api/iphone/'
    ApiTimeoutSec        = 45
    CacheMinutes         = 10
    MaxSessions          = 200                               # descarta nodos saturados
    MaxCandidates        = 3                                 # nodos a probar por sesion
    PollSeconds          = 2                                 # cada cuanto vigila la ventana
    ReconnectEveryTicks  = 10                                # * PollSeconds = 20 s
    MaxReconnectAttempts = 5
    FallbackServer       = 'public-vpn-1.opengw.net'         # solo si la API no responde al instalar
    ShortcutSessionName  = 'VPN Gate Japon (ventana)'
    ShortcutOffName      = 'VPN Gate Japon - Apagar'
    StateDir             = ''                                # vacio = junto a los scripts o LOCALAPPDATA
}

function Get-JgConfig {
    $cfg = @{}
    $file = Join-Path $PSScriptRoot 'config.psd1'
    if (Test-Path -LiteralPath $file) {
        try {
            $data = Import-PowerShellDataFile -LiteralPath $file -ErrorAction Stop
            if ($data) { $cfg = $data }
        } catch {
            Write-Warning ('config.psd1 invalido; uso los valores por defecto: ' + $_.Exception.Message)
        }
    }
    $merged = @{}
    foreach ($k in $script:Defaults.Keys) {
        $merged[$k] = $script:Defaults[$k]
        if ($cfg.ContainsKey($k) -and $null -ne $cfg[$k] -and "$($cfg[$k])" -ne '') { $merged[$k] = $cfg[$k] }
    }
    # Variables de entorno: mandan sobre el archivo (util para CI o para probar sin editar nada)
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

# --------------------------- entorno ---------------------------

function Assert-JgWindows {
    if (-not (Get-Command rasdial.exe -ErrorAction SilentlyContinue)) {
        throw 'Japan Gate necesita Windows: no hay rasdial.exe en este sistema.'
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

# --------------------------- servidores ---------------------------

function Get-JgServers {
    param([string]$Country, [switch]$Force)

    if (-not $Country) { $Country = $script:C.CountryCode }
    $fresh = $false
    if (Test-Path -LiteralPath $script:CacheFile) {
        $age = (Get-Date) - (Get-Item -LiteralPath $script:CacheFile).LastWriteTime
        if ($age.TotalMinutes -lt [double]$script:C.CacheMinutes) { $fresh = $true }
    }
    if (-not $fresh -or $Force) {
        if ($env:JAPANGATE_VERBOSE) { Write-Host 'Actualizando lista de servidores...' -ForegroundColor DarkGray }
        try {
            Invoke-WebRequest -Uri $script:C.ApiUrl -OutFile $script:CacheFile `
                -UseBasicParsing -TimeoutSec ([int]$script:C.ApiTimeoutSec) -ErrorAction Stop
        } catch {
            if (-not (Test-Path -LiteralPath $script:CacheFile)) {
                throw ('No pude descargar la lista de servidores: ' + $_.Exception.Message)
            }
            Write-Host 'Aviso: no pude actualizar la lista; uso la cache.' -ForegroundColor Yellow
        }
    }

    $raw  = Get-Content -LiteralPath $script:CacheFile -Encoding UTF8
    $body = $raw | Where-Object { $_ -notmatch '^\*' -and $_.Trim() -ne '' }
    if (-not $body -or $body.Count -lt 2) { throw 'La lista de servidores llego vacia o corrupta.' }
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
    $list = Get-JgServers -Country $Country -Force
    $best = $list | Where-Object { $_.Sessions -lt $maxSessions -and $_.Log -eq '2weeks' } | Select-Object -First $Max
    if (-not $best) { $best = $list | Select-Object -First $Max }
    return $best
}

# --------------------------- estado / IP ---------------------------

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
    if (-not $c) { throw "No existe el perfil VPN '$Profile'. Corre install.ps1 primero." }
    if ($c.ConnectionStatus -eq 'Connected') { Disconnect-JgVpn -Profile $Profile; Start-Sleep -Seconds 2 }
    if ($ServerHost -and $c.ServerAddress -ne $ServerHost) {
        Set-VpnConnection -Name $Profile -ServerAddress $ServerHost -ErrorAction Stop
    }
    $out = & (Get-JgRasdial) $Profile vpn vpn 2>&1
    if ($LASTEXITCODE -ne 0) { throw "Fallo la conexion a '$ServerHost' (rasdial $LASTEXITCODE)." }
    Start-Sleep -Seconds 3
}

function Show-JgStatus {
    param([string]$Profile)
    if (-not $Profile) { $Profile = $script:C.ProfileName }
    $c = Get-VpnConnection -Name $Profile -ErrorAction SilentlyContinue
    if (-not $c) {
        Write-Host ("Perfil    : {0}  (no existe; corre install.ps1)" -f $Profile) -ForegroundColor Red
        return
    }
    $color = 'DarkGray'; if ($c.ConnectionStatus -eq 'Connected') { $color = 'Green' }
    Write-Host ("Perfil    : {0}" -f $Profile)
    Write-Host ("Servidor  : {0}" -f $c.ServerAddress)
    Write-Host ("Estado    : {0}" -f $c.ConnectionStatus) -ForegroundColor $color
    $info = Get-JgPublicInfo
    if ($info) {
        Write-Host ("IP publica: {0}  pais={1}  ciudad={2}" -f $info.IP, $info.Country, $info.City) -ForegroundColor Cyan
    } else {
        Write-Host 'IP publica: no disponible (sin salida a internet)' -ForegroundColor Yellow
    }
}

# --------------------------- vigilante ---------------------------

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
