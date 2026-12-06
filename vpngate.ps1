<#
  vpngate.ps1 - Cliente de linea de comandos para VPN Gate (Universidad de Tsukuba)
  Uso:
    vpngate.bat best        -> elige el mejor servidor de Japon ahora y conecta
    vpngate.bat connect     -> conecta al servidor ya configurado
    vpngate.bat disconnect  -> desconecta
    vpngate.bat status      -> estado + IP publica y pais
    vpngate.bat list        -> muestra los mejores servidores JP del momento
#>
param(
    [ValidateSet('best','connect','disconnect','status','list')]
    [string]$Action = 'status',
    [int]$Count = 10
)

$ErrorActionPreference = 'Stop'
$Profile = 'VPN Gate JP'
$CsvUrl  = 'https://www.vpngate.net/api/iphone/'
$Cache   = Join-Path $PSScriptRoot 'servers.csv'

function Get-Servers {
    param([switch]$Force)
    $fresh = $false
    if (Test-Path $Cache) {
        $age = (Get-Date) - (Get-Item $Cache).LastWriteTime
        if ($age.TotalMinutes -lt 10) { $fresh = $true }
    }
    if (-not $fresh -or $Force) {
        Write-Host 'Descargando lista de servidores VPN Gate...' -ForegroundColor DarkGray
        try {
            Invoke-WebRequest -Uri $CsvUrl -OutFile $Cache -UseBasicParsing -TimeoutSec 45
        } catch {
            if (-not (Test-Path $Cache)) { throw "No pude descargar la lista: $($_.Exception.Message)" }
            Write-Host 'Aviso: sin red para actualizar, uso la lista en cache.' -ForegroundColor Yellow
        }
    }
    # La API antepone '*vpn_servers'; el encabezado real empieza con '#HostName'
    $lines = Get-Content $Cache
    $body  = $lines | Where-Object {
        $_ -notmatch '^\*' -and $_ -ne '' -and -not ($_ -match '^\*?$')
    }
    $body[0] = $body[0] -replace '^#', ''
    $all = $body | ConvertFrom-Csv
    $jp  = $all | Where-Object { $_.CountryShort -eq 'JP' -and $_.HostName -ne '' }
    $jp | ForEach-Object {
        [pscustomobject]@{
            Host     = if ($_.HostName -like '*.opengw.net') { $_.HostName } else { "$($_.HostName).opengw.net" }
            IP       = $_.IP
            Score    = [int]$_.Score
            Ping     = [int]$_.Ping
            SpeedMbs = [math]::Round([double]$_.Speed / 1e6, 1)
            Sessions = [int]$_.NumVpnSessions
            Days     = [math]::Round([double]$_.Uptime / 86400, 1)
            Log      = $_.LogType
            Msg      = $_.Message
        }
    } | Sort-Object -Property Score -Descending
}

function Get-PublicInfo {
    foreach ($u in @('https://ifconfig.co/json','https://ipinfo.io/json','https://api.ipify.org?format=json')) {
        try {
            $r = Invoke-RestMethod -Uri $u -TimeoutSec 20 -Headers @{ 'User-Agent' = 'Mozilla/5.0' }
            $ip = $null; $country = $null; $city = $null
            if ($r.ip) { $ip = $r.ip }
            if ($r.country) { $country = $r.country }
            if ($r.country_iso) { $country = $r.country_iso }
            if ($r.city) { $city = $r.city }
            if ($ip) { return [pscustomobject]@{ IP = $ip; Country = $country; City = $city; Source = $u } }
        } catch { }
    }
    return $null
}

function Show-Status {
    $c = Get-VpnConnection -Name $Profile -ErrorAction SilentlyContinue
    if (-not $c) { Write-Host "No existe el perfil '$Profile'." -ForegroundColor Red; return }
    $state = $c.ConnectionStatus
    $color = if ($state -eq 'Connected') { 'Green' } else { 'DarkGray' }
    Write-Host ("Perfil   : {0}" -f $Profile)
    Write-Host ("Servidor : {0}" -f $c.ServerAddress)
    Write-Host ("Estado   : {0}" -f $state) -ForegroundColor $color
    $info = Get-PublicInfo
    if ($info) {
        Write-Host ("IP publica: {0}  pais={1}  ciudad={2}" -f $info.IP, $info.Country, $info.City) -ForegroundColor Cyan
    } else {
        Write-Host 'IP publica: no disponible (sin salida a internet)' -ForegroundColor Yellow
    }
}

function Connect-Vpn {
    param([string]$ServerHost)
    # Si hay una sesion con vigilante, hay que matarlo: si no, reconectaria
    # al nodo anterior 20 s despues de que este comando cambie de servidor.
    $pidFile = Join-Path $PSScriptRoot 'guardian.pid'
    if (Test-Path $pidFile) {
        $gpid = Get-Content $pidFile -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($gpid) { & taskkill.exe /PID ([int]$gpid) /F 2>&1 | Out-Null }
        Remove-Item $pidFile -ErrorAction SilentlyContinue
    }
    $c = Get-VpnConnection -Name $Profile -ErrorAction SilentlyContinue
    if (-not $c) { throw "No existe el perfil '$Profile'. Crealo con: Add-VpnConnection ..." }
    if ($c.ConnectionStatus -eq 'Connected') {
        Write-Host 'Desconectando el tunel anterior...' -ForegroundColor DarkGray
        & rasdial.exe $Profile /disconnect | Out-Null
        Start-Sleep -Seconds 3
    }
    if ($ServerHost -and $c.ServerAddress -ne $ServerHost) {
        Write-Host ("Apuntando el perfil a {0}" -f $ServerHost) -ForegroundColor DarkGray
        Set-VpnConnection -Name $Profile -ServerAddress $ServerHost
    }
    Write-Host ("Conectando a {0} ..." -f $ServerHost) -ForegroundColor DarkGray
    $out = & rasdial.exe $Profile vpn vpn 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-Host ($out | Out-String) -ForegroundColor Red
        throw "Fallo la conexion (codigo $LASTEXITCODE). Prueba: vpngate.bat best"
    }
    Start-Sleep -Seconds 3
    Show-Status
}

switch ($Action) {
    'list' {
        $s = Get-Servers
        $s | Select-Object -First $Count Host, IP, Score, Ping, SpeedMbs, Sessions, Days, Log |
            Format-Table -AutoSize | Out-String -Width 200 | Write-Host
    }
    'status' { Show-Status }
    'disconnect' {
        $pidFile = Join-Path $PSScriptRoot 'guardian.pid'
        if (Test-Path $pidFile) {
            $gpid = Get-Content $pidFile -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($gpid) { & taskkill.exe /PID ([int]$gpid) /F 2>&1 | Out-Null }
            Remove-Item $pidFile -ErrorAction SilentlyContinue
        }
        & rasdial.exe $Profile /disconnect | Out-Null
        Write-Host 'Desconectado.' -ForegroundColor Yellow
        Show-Status
    }
    'connect' { Connect-Vpn }
    'best' {
        $s = Get-Servers -Force |
             Where-Object { $_.Sessions -lt 200 -and $_.Log -eq '2weeks' } |
             Select-Object -First 3
        if (-not $s) { $s = Get-Servers -Force | Select-Object -First 3 }
        $ok = $false
        foreach ($cand in $s) {
            try {
                Connect-Vpn -ServerHost $cand.Host
                $info = Get-PublicInfo
                if ($info -and $info.Country -eq 'JP') { $ok = $true; break }
                Write-Host 'La salida no reporta Japon, probando el siguiente...' -ForegroundColor Yellow
            } catch {
                Write-Host $_.Exception.Message -ForegroundColor Yellow
            }
        }
        if (-not $ok) { Write-Host 'No logre una salida japonesa estable. Revisa la lista con: vpngate.bat list' -ForegroundColor Red }
    }
}
