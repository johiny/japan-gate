<#
  guardian.ps1 - vigilante de la sesion.
  Se lanza oculto y desacoplado de la consola: sobrevive al cierre de la ventana.
  Cuando el proceso padre (la ventana de cmd) desaparece, desconecta el VPN.
#>
param(
    [Parameter(Mandatory = $true)][int]$ParentPid,
    [Parameter(Mandatory = $true)][string]$ParentStart
)

$ErrorActionPreference = 'SilentlyContinue'
$Profile = 'VPN Gate JP'
$Log     = Join-Path $PSScriptRoot 'guardian.log'

function Write-GuardianLog {
    param([string]$Text)
    $line = '{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Text
    Add-Content -Path $Log -Value $line -Encoding UTF8
}

function Test-ParentAlive {
    $p = Get-Process -Id $ParentPid -ErrorAction SilentlyContinue
    if (-not $p) { return $false }
    if ($p.ProcessName -notlike 'cmd*') { return $false }
    if ($ParentStart) {
        $start = $p.StartTime.ToString('yyyyMMddHHmmss')
        if ($start -ne $ParentStart) { return $false }
    }
    return $true
}

Write-GuardianLog ("sesion iniciada; vigilando pid $ParentPid")

function Get-State {
    $v = Get-VpnConnection -Name $Profile -ErrorAction SilentlyContinue
    if (-not $v) { return 'Missing' }
    return $v.ConnectionStatus
}

# Sondeo cada 2 s mientras la ventana siga abierta.
# Cada ~20 s verifica que el tunel siga arriba y lo levanta si se cayo.
$fails = 0
$ticks = 0
while (Test-ParentAlive) {
    Start-Sleep -Seconds 2
    $ticks++
    if (($ticks % 10) -eq 0 -and $fails -lt 5) {
        if ((Get-State) -ne 'Connected') {
            Write-GuardianLog 'tunel caido -> reintentando'
            & rasdial.exe $Profile vpn vpn 2>&1 | Out-Null
            Start-Sleep -Seconds 2
            if ((Get-State) -eq 'Connected') {
                $fails = 0
                Write-GuardianLog 'reconectado'
            } else {
                $fails++
                Write-GuardianLog ("reintento fallido ({0}/5)" -f $fails)
            }
        }
    }
}

Write-GuardianLog 'la ventana se cerro -> desconectando'
& rasdial.exe $Profile /disconnect 2>&1 | Out-Null
Start-Sleep -Seconds 1

$state = (Get-VpnConnection -Name $Profile -ErrorAction SilentlyContinue).ConnectionStatus
Write-GuardianLog ("estado final: {0}" -f $state)
Remove-Item (Join-Path $PSScriptRoot 'guardian.pid') -ErrorAction SilentlyContinue
