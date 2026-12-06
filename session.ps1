#Requires -Version 5.1
<#
  session.ps1 - sesion "de vida corta".

  Conecta al pais configurado, lanza un vigilante y se queda viva sosteniendo la
  ventana: mientras este proceso exista el tunel esta arriba. Al cerrar la
  ventana (o Ctrl+C) el proceso muere y el vigilante desconecta.

  Funciona igual lanzada desde el .bat o directamente desde PowerShell.
#>
param(
    [string]$Profile,
    [string]$Country
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'vpngate-lib.ps1')

if ($Profile) { $script:C.ProfileName = $Profile }
if ($Country) { $script:C.CountryCode  = $Country }

Assert-JgWindows

Write-Host ''
Write-Host ('  Japan Gate - salida por {0}' -f $script:C.CountryCode) -ForegroundColor Cyan
Write-Host '  ================================' -ForegroundColor DarkCyan
Write-Host ''

# 1. Limpiar cualquier sesion anterior
Stop-JgGuardian
if ((Get-JgVpnState) -eq 'Connected') {
    Write-Host '  Desconectando una sesion anterior...' -ForegroundColor DarkGray
    Disconnect-JgVpn
    Start-Sleep -Seconds 2
}

# 2. Elegir y conectar
$candidates = Select-JgServers -Country $script:C.CountryCode
if (-not $candidates) {
    Write-Host ('  No hay nodos disponibles para {0} ahora mismo.' -f $script:C.CountryCode) -ForegroundColor Red
    exit 1
}

$connected = $false
foreach ($cand in $candidates) {
    try {
        Write-Host ('  Conectando a {0}  ({1} Mbps, {2} sesiones)...' -f $cand.Host, $cand.SpeedMbs, $cand.Sessions) -ForegroundColor DarkGray
        Connect-JgVpn -ServerHost $cand.Host
        $info = Get-JgPublicInfo
        if ($info -and $info.Country -eq $script:C.CountryCode) { $connected = $true; break }
        Write-Host '  Ese nodo no reporta el pais pedido; probando el siguiente...' -ForegroundColor Yellow
    } catch {
        Write-Host ('  ' + $_.Exception.Message) -ForegroundColor Yellow
    }
}

if (-not $connected) {
    Write-Host ''
    Write-Host ('  No logre una salida estable por {0}.' -f $script:C.CountryCode) -ForegroundColor Red
    exit 1
}

# 3. Vigilante: vigila ESTE proceso, no la consola que lo hospeda.
$ownStart     = (Get-Process -Id $PID).StartTime.ToString('yyyyMMddHHmmss')
$guardianPath = Join-Path $PSScriptRoot 'guardian.ps1'

# Los argumentos van como UNA sola cadena con comillas explicitas: si se pasa un
# array, Start-Process une por espacios y rompe cualquier valor con espacios
# (por ejemplo un nombre de perfil como 'VPN Gate JP').
$argLine = '-NoProfile -ExecutionPolicy Bypass -File "{0}" -ParentPid {1} -ParentStart "{2}" -Profile "{3}" -StateDir "{4}" -PollSeconds {5} -ReconnectEveryTicks {6} -MaxAttempts {7}' -f `
    $guardianPath, $PID, $ownStart, $script:C.ProfileName, $script:StateDir,
    [int]$script:C.PollSeconds, [int]$script:C.ReconnectEveryTicks, [int]$script:C.MaxReconnectAttempts

$g = Start-Process -FilePath 'powershell.exe' -ArgumentList $argLine -WindowStyle Hidden -PassThru
Start-Sleep -Seconds 2
if (-not (Get-Process -Id $g.Id -ErrorAction SilentlyContinue)) {
    Write-Host '  El vigilante no arranco: desconecto para no dejar un tunel sin control.' -ForegroundColor Red
    Disconnect-JgVpn
    exit 1
}
$g.Id | Set-Content -LiteralPath $script:PidFile
Write-Host ''
Write-Host ('  Vigilante activo (pid {0}).' -f $g.Id) -ForegroundColor DarkGray

# 4. Estado + instrucciones
Write-Host ''
Show-JgStatus
Write-Host ''
Write-Host '  ---------------------------------------------------------------' -ForegroundColor DarkCyan
Write-Host '  ESTA VENTANA ES EL INTERRUPTOR.' -ForegroundColor Yellow
Write-Host '  Dejala abierta (puedes minimizarla) mientras quieras esa salida.' -ForegroundColor Gray
Write-Host '  Al cerrarla, el VPN se desconecta automaticamente.' -ForegroundColor Gray
Write-Host '  ---------------------------------------------------------------' -ForegroundColor DarkCyan
Write-Host ''

# 5. Sostener la ventana (y con ella el tunel)
while ($true) {
    Start-Sleep -Seconds 5
}
