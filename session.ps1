<#
  session.ps1 - sesion "de vida corta": conecta el VPN y lanza un vigilante
  que lo desconecta en cuanto se cierra la ventana que la inicio.
#>
param([switch]$NoColor)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'vpngate-lib.ps1')

Write-Host ''
Write-Host '  VPN Gate - sesion con IP de Japon' -ForegroundColor Cyan
Write-Host '  ================================' -ForegroundColor DarkCyan
Write-Host ''

# 1. Limpiar cualquier sesion anterior
Stop-Guardian
if ((Get-VpnState) -eq 'Connected') {
    Write-Host '  Desconectando una sesion anterior...' -ForegroundColor DarkGray
    Disconnect-Vpn
    Start-Sleep -Seconds 2
}

# 2. Elegir y conectar
$candidates = Select-BestServers -Max 3
if (-not $candidates) { Write-Host '  No hay servidores JP disponibles ahora.' -ForegroundColor Red; exit 1 }

$connected = $false
foreach ($cand in $candidates) {
    try {
        Write-Host ("  Conectando a {0}  ({1} Mbps, {2} sesiones)..." -f $cand.Host, $cand.SpeedMbs, $cand.Sessions) -ForegroundColor DarkGray
        Connect-Vpn -ServerHost $cand.Host
        $info = Get-PublicInfo
        if ($info -and $info.Country -eq 'JP') {
            $connected = $true
            break
        }
        Write-Host '  Ese nodo no reporto Japon, probando el siguiente...' -ForegroundColor Yellow
    } catch {
        Write-Host ('  ' + $_.Exception.Message) -ForegroundColor Yellow
    }
}

if (-not $connected) {
    Write-Host ''
    Write-Host '  No logre una salida japonesa estable.' -ForegroundColor Red
    exit 1
}

# 3. Lanzar el vigilante desacoplado de esta consola
$parentPid   = (Get-CimInstance Win32_Process -Filter "ProcessId=$PID").ParentProcessId
$parent      = Get-Process -Id $parentPid -ErrorAction SilentlyContinue
$parentStart = ''
if ($parent) { $parentStart = $parent.StartTime.ToString('yyyyMMddHHmmss') }

$g = Start-Process -FilePath 'powershell.exe' `
     -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File',('"' + (Join-Path $PSScriptRoot 'guardian.ps1') + '"'),'-ParentPid',$parentPid,'-ParentStart',$parentStart) `
     -WindowStyle Hidden -PassThru
$g.Id | Set-Content (Join-Path $PSScriptRoot 'guardian.pid')
Write-Host ''
Write-Host ("  Vigilante activo (pid {0}): cerrar esta ventana = desconectar." -f $g.Id) -ForegroundColor DarkGray

# 4. Estado final
Write-Host ''
Show-Status
Write-Host ''
Write-Host '  ---------------------------------------------------------------' -ForegroundColor DarkCyan
Write-Host '  ESTA VENTANA ES EL INTERRUPTOR.' -ForegroundColor Yellow
Write-Host '  Dejala abierta (puedes minimizarla) mientras quieras IP de Japon.' -ForegroundColor Gray
Write-Host '  Al cerrarla, el VPN se desconecta automaticamente.' -ForegroundColor Gray
Write-Host '  Ctrl+C y luego "N" tambien la cierra.' -ForegroundColor DarkGray
Write-Host '  ---------------------------------------------------------------' -ForegroundColor DarkCyan
Write-Host ''
