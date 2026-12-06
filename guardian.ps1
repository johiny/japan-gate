#Requires -Version 5.1
<#
  guardian.ps1 - session watchdog.

  It is launched hidden and detached from the console, so it survives the window
  closing. It watches the parent process by PID + start time (not by name, so it
  does not matter whether cmd or PowerShell launched it). While the window stays
  open it keeps the tunnel up; when the window goes away it disconnects.
#>
param(
    [Parameter(Mandatory = $true)][int]$ParentPid,
    [string]$ParentStart = '',
    [string]$Profile = '',
    [string]$StateDir = '',
    [int]$PollSeconds = 2,
    [int]$ReconnectEveryTicks = 10,
    [int]$MaxAttempts = 5
)

$ErrorActionPreference = 'SilentlyContinue'

# No dependencies on the rest of the project: this process must start cold.
if (-not $StateDir) { $StateDir = $PSScriptRoot }
$LogFile = Join-Path $StateDir 'guardian.log'
$PidFile = Join-Path $StateDir 'guardian.pid'

$rasdial = Join-Path $env:SystemRoot 'System32\rasdial.exe'
if (-not (Test-Path -LiteralPath $rasdial)) { $rasdial = 'rasdial.exe' }

function Write-JgLog {
    param([string]$Text)
    try {
        Add-Content -LiteralPath $LogFile -Value ('{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Text) -Encoding UTF8
    } catch { }
}

function Get-VpnState {
    $v = Get-VpnConnection -Name $Profile -ErrorAction SilentlyContinue
    if (-not $v) { return 'Missing' }
    return $v.ConnectionStatus
}

function Test-ParentAlive {
    $p = Get-Process -Id $ParentPid -ErrorAction SilentlyContinue
    if (-not $p) { return $false }
    if ($ParentStart) {
        if ($p.StartTime.ToString('yyyyMMddHHmmss') -ne $ParentStart) { return $false }
    }
    return $true
}

Write-JgLog ("session started; watching pid $ParentPid; profile '$Profile'")

$fails = 0
$ticks = 0
$every = [Math]::Max(1, $ReconnectEveryTicks)
while (Test-ParentAlive) {
    Start-Sleep -Seconds ([Math]::Max(1, $PollSeconds))
    $ticks++
    if (($ticks % $every) -eq 0 -and $fails -lt $MaxAttempts) {
        if ((Get-VpnState) -ne 'Connected') {
            Write-JgLog 'tunnel dropped -> reconnecting'
            & $rasdial $Profile vpn vpn 2>&1 | Out-Null
            Start-Sleep -Seconds 2
            if ((Get-VpnState) -eq 'Connected') {
                $fails = 0
                Write-JgLog 'reconnected'
            } else {
                $fails++
                Write-JgLog ("reconnect attempt failed ({0}/{1})" -f $fails, $MaxAttempts)
            }
        }
    }
}

Write-JgLog 'window closed -> disconnecting'
& $rasdial $Profile /disconnect 2>&1 | Out-Null
Start-Sleep -Seconds 1
Write-JgLog ('final state: ' + (Get-VpnState))
Remove-Item -LiteralPath $PidFile -ErrorAction SilentlyContinue
