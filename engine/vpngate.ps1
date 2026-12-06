#Requires -Version 5.1
<#
  vpngate.ps1 - command line interface (manual mode).

  Uso:
    vpngate.bat list [COUNTRY]  list the best nodes for a country (default: config)
    vpngate.bat best [COUNTRY]  connect to the best node and verify the exit
    vpngate.bat connect         connect to the server already configured
    vpngate.bat disconnect      drop the tunnel and stop the watchdog
    vpngate.bat status          profile state + public IP
    vpngate.bat doctor          environment diagnostics

  COUNTRY is a 2-letter ISO code: JP, KR, TW, US...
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
    Write-Host '  Japan Gate - diagnostics' -ForegroundColor Cyan
    Write-Host '  ------------------------' -ForegroundColor DarkCyan
    $ps = $PSVersionTable.PSVersion.ToString()
    Write-Host ("  PowerShell      : {0}" -f $ps)
    $win = $null -ne (Get-Command rasdial.exe -ErrorAction SilentlyContinue)
    Write-Host ("  Windows/rasdial : {0}" -f $(if ($win) { 'ok' } else { 'MISSING' })) -ForegroundColor $(if ($win) { 'Green' } else { 'Red' })
    Write-Host ("  VPN profile     : {0}  ({1})" -f $script:C.ProfileName, (Get-JgVpnState))
    Write-Host ("  Exit country    : {0}" -f $script:C.CountryCode)
    Write-Host ("  State folder    : {0}" -f $script:StateDir)
    Write-Host ("  Config          : {0}" -f $(if (Test-Path (Join-Path $PSScriptRoot 'config.psd1')) { 'config.psd1' } else { 'built-in defaults' }))
    if ($win) {
        try {
            $n = (Get-JgServers -Force).Count
            Write-Host ("  VPN Gate API    : ok ({0} nodes in {1})" -f $n, $script:C.CountryCode) -ForegroundColor Green
        } catch {
            Write-Host ("  API VPN Gate    : error - {0}" -f $_.Exception.Message) -ForegroundColor Red
        }
    }
    Write-Host ''
}

function Invoke-Best {
    $ok = $false
    $candidates = Select-JgServers -Country $script:C.CountryCode
    if (-not $candidates) { Write-Host ("No nodes for '{0}' right now." -f $script:C.CountryCode) -ForegroundColor Red; return }
    foreach ($cand in $candidates) {
        try {
            Write-Host ("Connecting to {0} ..." -f $cand.Host) -ForegroundColor DarkGray
            Connect-JgVpn -ServerHost $cand.Host
            $info = Get-JgPublicInfo
            if ($info -and $info.Country -eq $script:C.CountryCode) { $ok = $true; break }
            Write-Host 'Exit country does not match; trying the next node...' -ForegroundColor Yellow
        } catch {
            Write-Host $_.Exception.Message -ForegroundColor Yellow
        }
    }
    Show-JgStatus
    if (-not $ok) { Write-Host 'Could not get a stable exit with that country.' -ForegroundColor Red }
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
        Stop-JgSessionWindow
        Disconnect-JgVpn
        Write-Host 'Disconnected.' -ForegroundColor Yellow
        Show-JgStatus
    }
    'connect' {
        Connect-JgVpn -ServerHost $null
        Show-JgStatus
    }
    'best'     { Invoke-Best }
}
