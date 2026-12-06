#Requires -Version 5.1
<#
  session.ps1 - short-lived session.

  Connects to the configured country, starts a watchdog and keeps this process
  alive: while it runs the tunnel is up. Closing the window (or Ctrl+C) kills the
  process and the watchdog disconnects.

  Then it hands the console over to the animated panel in ui.ps1.
#>
param(
    [string]$Profile,
    [string]$Country
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'vpngate-lib.ps1')
. (Join-Path $PSScriptRoot 'ui.ps1')

if ($Profile) { $script:C.ProfileName = $Profile }
if ($Country) { $script:C.CountryCode  = $Country }

Assert-JgWindows

# First run (or a wiped profile): set everything up without asking anything.
$profileExists = Get-VpnConnection -Name $script:C.ProfileName -ErrorAction SilentlyContinue
if (-not $profileExists) {
    Write-Host '  First run: creating the VPN profile and the shortcuts...' -ForegroundColor Yellow
    & (Join-Path $PSScriptRoot 'install.ps1')
    Write-Host ''
}

Write-Host ''
Write-Host ('  Japan Gate  -  connecting to a {0} exit node' -f $script:C.CountryCode) -ForegroundColor Cyan
Write-Host ''

# 0. Publish our pid so `disconnect` can close this window later.
Set-Content -LiteralPath (Join-Path $script:StateDir 'session.pid') -Value $PID -Encoding ASCII

# 1. Clean up any previous session
Stop-JgGuardian
if ((Get-JgVpnState) -eq 'Connected') {
    Write-Host '  Closing the previous tunnel...' -ForegroundColor DarkGray
    Disconnect-JgVpn
    Start-Sleep -Seconds 2
}

# 2. Pick a node and connect
$candidates = Select-JgServers -Country $script:C.CountryCode
if (-not $candidates) {
    Write-Host ('  No nodes available for {0} right now.' -f $script:C.CountryCode) -ForegroundColor Red
    exit 1
}

$connected = $false
$exitIp = ''
foreach ($cand in $candidates) {
    try {
        Write-Host ('  Connecting to {0}  ({1} Mbps, {2} sessions)...' -f $cand.Host, $cand.SpeedMbs, $cand.Sessions) -ForegroundColor DarkGray
        Connect-JgVpn -ServerHost $cand.Host
        $public = Get-JgPublicInfo
        if ($public -and $public.Country -eq $script:C.CountryCode) {
            $connected = $true
            $exitIp = $public.IP
            break
        }
        Write-Host '  That node does not report the requested country; trying the next one...' -ForegroundColor Yellow
    } catch {
        Write-Host ('  ' + $_.Exception.Message) -ForegroundColor Yellow
    }
}

if (-not $connected) {
    Write-Host ''
    Write-Host ('  Could not get a stable {0} exit node.' -f $script:C.CountryCode) -ForegroundColor Red
    exit 1
}

# 3. Watchdog: it watches THIS process, not the console host that spawned it.
$ownStart     = (Get-Process -Id $PID).StartTime.ToString('yyyyMMddHHmmss')
$guardianPath = Join-Path $PSScriptRoot 'guardian.ps1'

# Arguments go as ONE string with explicit quotes: an array is joined with
# spaces by Start-Process and any value containing a space (a profile named
# 'VPN Gate JP') would arrive split and kill the child.
$argLine = '-NoProfile -ExecutionPolicy Bypass -File "{0}" -ParentPid {1} -ParentStart "{2}" -Profile "{3}" -StateDir "{4}" -PollSeconds {5} -ReconnectEveryTicks {6} -MaxAttempts {7}' -f `
    $guardianPath, $PID, $ownStart, $script:C.ProfileName, $script:StateDir,
    [int]$script:C.PollSeconds, [int]$script:C.ReconnectEveryTicks, [int]$script:C.MaxReconnectAttempts

$g = Start-Process -FilePath 'powershell.exe' -ArgumentList $argLine -WindowStyle Hidden -PassThru
Start-Sleep -Seconds 2
if (-not (Get-Process -Id $g.Id -ErrorAction SilentlyContinue)) {
    Write-Host '  The watchdog failed to start: disconnecting instead of leaving an unguarded tunnel.' -ForegroundColor Red
    Disconnect-JgVpn
    exit 1
}
$g.Id | Set-Content -LiteralPath $script:PidFile

# 4. Hand over to the panel. It never returns: the process itself is the switch.
$serverAddress = (Get-VpnConnection -Name $script:C.ProfileName).ServerAddress
$uiInfo = @{
    Profile = $script:C.ProfileName
    Country = $script:C.CountryCode
    Server  = $serverAddress
    IP      = $exitIp
    Start   = (Get-Date)
}

Start-JgUi -Info $uiInfo
