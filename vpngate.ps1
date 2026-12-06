#Requires -Version 5.1
<#
  vpngate.ps1 - interfaz de linea de comandos (modo manual).

  Uso:
    vpngate.bat list [PAIS]     lista los mejores nodos del pais (por defecto el de config)
    vpngate.bat best [PAIS]     conecta al mejor nodo disponible y verifica la salida
    vpngate.bat connect         conecta al ultimo servidor configurado
    vpngate.bat disconnect      corta el tunel y mata al vigilante
    vpngate.bat status          estado del perfil + IP publica
    vpngate.bat doctor          diagnostico del entorno

  PAIS es un codigo ISO de 2 letras: JP, KR, TW, US...
#>
param(
    [Parameter(Position = 0)]
    [ValidateSet('best','connect','disconnect','status','list','doctor')]
    [string]$Action = 'status',

    [Parameter(Position = 1)]
    [string]$Country,

    [int]$Count = 10,
    [string]$Profile
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'vpngate-lib.ps1')

if ($Profile) { $script:C.ProfileName = $Profile }
if ($Country) { $script:C.CountryCode  = $Country }

function Show-Doctor {
    Write-Host ''
    Write-Host '  Japan Gate - diagnostico' -ForegroundColor Cyan
    Write-Host '  ------------------------' -ForegroundColor DarkCyan
    $ps = $PSVersionTable.PSVersion.ToString()
    Write-Host ("  PowerShell      : {0}" -f $ps)
    $win = $null -ne (Get-Command rasdial.exe -ErrorAction SilentlyContinue)
    Write-Host ("  Windows/rasdial : {0}" -f $(if ($win) { 'ok' } else { 'FALTA' })) -ForegroundColor $(if ($win) { 'Green' } else { 'Red' })
    Write-Host ("  Perfil VPN      : {0}  ({1})" -f $script:C.ProfileName, (Get-JgVpnState))
    Write-Host ("  Pais de salida  : {0}" -f $script:C.CountryCode)
    Write-Host ("  Carpeta estado  : {0}" -f $script:StateDir)
    Write-Host ("  Config          : {0}" -f $(if (Test-Path (Join-Path $PSScriptRoot 'config.psd1')) { 'config.psd1' } else { 'valores por defecto' }))
    if ($win) {
        try {
            $n = (Get-JgServers -Force).Count
            Write-Host ("  API VPN Gate    : ok ({0} nodos en {1})" -f $n, $script:C.CountryCode) -ForegroundColor Green
        } catch {
            Write-Host ("  API VPN Gate    : error - {0}" -f $_.Exception.Message) -ForegroundColor Red
        }
    }
    Write-Host ''
}

function Invoke-Best {
    $ok = $false
    $candidates = Select-JgServers -Country $script:C.CountryCode
    if (-not $candidates) { Write-Host ("No hay nodos para '{0}' ahora mismo." -f $script:C.CountryCode) -ForegroundColor Red; return }
    foreach ($cand in $candidates) {
        try {
            Write-Host ("Conectando a {0} ..." -f $cand.Host) -ForegroundColor DarkGray
            Connect-JgVpn -ServerHost $cand.Host
            $info = Get-JgPublicInfo
            if ($info -and $info.Country -eq $script:C.CountryCode) { $ok = $true; break }
            Write-Host 'La salida no coincide con el pais pedido; probando el siguiente...' -ForegroundColor Yellow
        } catch {
            Write-Host $_.Exception.Message -ForegroundColor Yellow
        }
    }
    Show-JgStatus
    if (-not $ok) { Write-Host 'No logre una salida estable con ese pais.' -ForegroundColor Red }
}

switch ($Action) {
    'list' {
        Get-JgServers -Country $script:C.CountryCode -Force |
            Select-Object -First $Count Host, IP, Country, Score, Ping, SpeedMbs, Sessions, Days, Log |
            Format-Table -AutoSize | Out-String -Width 200 | Write-Host
    }
    'status'   { Show-JgStatus }
    'doctor'   { Show-Doctor }
    'disconnect' {
        Stop-JgGuardian
        Disconnect-JgVpn
        Write-Host 'Desconectado.' -ForegroundColor Yellow
        Show-JgStatus
    }
    'connect' {
        Connect-JgVpn -ServerHost $null
        Show-JgStatus
    }
    'best'     { Invoke-Best }
}
