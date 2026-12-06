<#
  vpngate-lib.ps1 - funciones compartidas del cliente VPN Gate.
  No se ejecuta directo: se importa con ". .\vpngate-lib.ps1"
#>

$script:Profile    = 'VPN Gate JP'
$script:CsvUrl     = 'https://www.vpngate.net/api/iphone/'
$script:Cache      = Join-Path $PSScriptRoot 'servers.csv'
$script:PidFile    = Join-Path $PSScriptRoot 'guardian.pid'
$script:GuardianLog= Join-Path $PSScriptRoot 'guardian.log'

function Get-Servers {
    param([switch]$Force)
    $fresh = $false
    if (Test-Path $script:Cache) {
        $age = (Get-Date) - (Get-Item $script:Cache).LastWriteTime
        if ($age.TotalMinutes -lt 10) { $fresh = $true }
    }
    if (-not $fresh -or $Force) {
        Write-Host 'Descargando lista de servidores VPN Gate...' -ForegroundColor DarkGray
        try {
            Invoke-WebRequest -Uri $script:CsvUrl -OutFile $script:Cache -UseBasicParsing -TimeoutSec 45
        } catch {
            if (-not (Test-Path $script:Cache)) { throw "No pude descargar la lista: $($_.Exception.Message)" }
            Write-Host 'Aviso: sin red para actualizar, uso la lista en cache.' -ForegroundColor Yellow
        }
    }
    $lines = Get-Content $script:Cache
    $body  = $lines | Where-Object { $_ -notmatch '^\*' -and $_.Trim() -ne '' }
    $body[0] = $body[0] -replace '^#', ''
    $all = $body | ConvertFrom-Csv
    $all | Where-Object { $_.CountryShort -eq 'JP' -and $_.HostName -ne '' } | ForEach-Object {
        [pscustomobject]@{
            Host     = if ($_.HostName -like '*.opengw.net') { $_.HostName } else { "$($_.HostName).opengw.net" }
            IP       = $_.IP
            Score    = [int]$_.Score
            Ping     = [int]$_.Ping
            SpeedMbs = [math]::Round([double]$_.Speed / 1e6, 1)
            Sessions = [int]$_.NumVpnSessions
            Days     = [math]::Round([double]$_.Uptime / 86400, 1)
            Log      = $_.LogType
        }
    } | Sort-Object -Property Score -Descending
}

function Select-BestServers {
    param([int]$Max = 3)
    $s = Get-Servers -Force | Where-Object { $_.Sessions -lt 200 -and $_.Log -eq '2weeks' } | Select-Object -First $Max
    if (-not $s) { $s = Get-Servers -Force | Select-Object -First $Max }
    return $s
}

function Get-PublicInfo {
    foreach ($u in @('https://ifconfig.co/json','https://ipinfo.io/json','https://api.ipify.org?format=json')) {
        try {
            $r = Invoke-RestMethod -Uri $u -TimeoutSec 20 -Headers @{ 'User-Agent' = 'Mozilla/5.0' }
            if ($r.ip) {
                $country = $null
                if ($r.country_iso) { $country = $r.country_iso } elseif ($r.country) { $country = $r.country }
                return [pscustomobject]@{ IP = $r.ip; Country = $country; City = $r.city; Source = $u }
            }
        } catch { }
    }
    return $null
}

function Get-VpnState {
    $c = Get-VpnConnection -Name $script:Profile -ErrorAction SilentlyContinue
    if (-not $c) { return 'Missing' }
    return $c.ConnectionStatus
}

function Disconnect-Vpn {
    & rasdial.exe $script:Profile /disconnect 2>&1 | Out-Null
    Start-Sleep -Milliseconds 800
}

function Connect-Vpn {
    param([string]$ServerHost)
    $c = Get-VpnConnection -Name $script:Profile -ErrorAction SilentlyContinue
    if (-not $c) { throw "No existe el perfil '$($script:Profile)'." }
    if ($c.ConnectionStatus -eq 'Connected') { Disconnect-Vpn; Start-Sleep -Seconds 2 }
    if ($ServerHost -and $c.ServerAddress -ne $ServerHost) {
        Set-VpnConnection -Name $script:Profile -ServerAddress $ServerHost | Out-Null
    }
    $out = & rasdial.exe $script:Profile vpn vpn 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "Fallo la conexion a $ServerHost (codigo $LASTEXITCODE)."
    }
    Start-Sleep -Seconds 3
}

function Show-Status {
    $c = Get-VpnConnection -Name $script:Profile -ErrorAction SilentlyContinue
    if (-not $c) { Write-Host "No existe el perfil '$($script:Profile)'." -ForegroundColor Red; return }
    $color = 'DarkGray'; if ($c.ConnectionStatus -eq 'Connected') { $color = 'Green' }
    Write-Host ("Perfil    : {0}" -f $script:Profile)
    Write-Host ("Servidor  : {0}" -f $c.ServerAddress)
    Write-Host ("Estado    : {0}" -f $c.ConnectionStatus) -ForegroundColor $color
    $info = Get-PublicInfo
    if ($info) {
        Write-Host ("IP publica: {0}  pais={1}  ciudad={2}" -f $info.IP, $info.Country, $info.City) -ForegroundColor Cyan
    } else {
        Write-Host 'IP publica: no disponible (sin salida a internet)' -ForegroundColor Yellow
    }
}

function Stop-Guardian {
    if (Test-Path $script:PidFile) {
        $gpid = (Get-Content $script:PidFile -ErrorAction SilentlyContinue | Select-Object -First 1)
        if ($gpid) {
            $p = Get-Process -Id ([int]$gpid) -ErrorAction SilentlyContinue
            if ($p -and $p.ProcessName -like 'powershell*') { & taskkill.exe /PID $p.Id /F 2>&1 | Out-Null }
        }
        Remove-Item $script:PidFile -ErrorAction SilentlyContinue
    }
}
