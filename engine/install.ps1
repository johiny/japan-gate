#Requires -Version 5.1
<#
  install.ps1 - gets the environment ready on any Windows box.

  1) creates the native VPN profile (L2TP/IPsec) using the name in config.psd1
  2) creates the desktop shortcuts (when there is a desktop)
  3) prints the state of the environment

  No administrator rights and no software install. It is idempotent: running it
  twice changes nothing. Optional parameters: -Profile <name> -NoShortcuts
#>
param(
    [string]$Profile,
    [switch]$NoShortcuts
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'vpngate-lib.ps1')

if ($Profile) { $script:C.ProfileName = $Profile }
Assert-JgWindows

Write-Host ''
Write-Host '  Installing Japan Gate (VPN Gate) ...' -ForegroundColor Cyan
Write-Host ''

# --- 1. VPN profile ---
$existing = Get-VpnConnection -Name $script:C.ProfileName -ErrorAction SilentlyContinue
if ($existing) {
    Write-Host ("  Profile '{0}' already exists ({1}); leaving it alone." -f $script:C.ProfileName, $existing.TunnelType) -ForegroundColor DarkGray
} else {
    $server = $null
    try {
        $best = Select-JgServers -Country $script:C.CountryCode -Max 1
        if ($best) { $server = $best.Host }
    } catch {
        Write-Host ('  Offline: using the fallback node.') -ForegroundColor Yellow
    }
    if (-not $server) { $server = $script:C.FallbackServer }

    # Keep 'Optional': it only concerns the PPP layer (MPPE), which L2TP never
    # uses - confidentiality comes from IPsec ESP. Setting it to NoEncryption
    # breaks L2TP outright (rasdial 789), so the warning this prints on every
    # connect is expected and harmless.
    Add-VpnConnection -Name $script:C.ProfileName -ServerAddress $server `
        -TunnelType L2tp -L2tpPsk 'vpn' -AuthenticationMethod Pap `
        -EncryptionLevel Optional -Force -RememberCredential -WarningAction SilentlyContinue | Out-Null
    Write-Host ("  Profile created: {0} -> {1} (L2TP, user/pass/PSK 'vpn')" -f $script:C.ProfileName, $server) -ForegroundColor Green
}

# --- 2. Shortcuts ---
if ($NoShortcuts) {
    Write-Host '  Shortcuts: skipped (-NoShortcuts).' -ForegroundColor DarkGray
} else {
    $desktop = [Environment]::GetFolderPath('Desktop')
    if (-not $desktop -or -not (Test-Path -LiteralPath $desktop)) {
        Write-Host '  No desktop folder: shortcuts skipped.' -ForegroundColor Yellow
    } else {
        $shell = New-Object -ComObject WScript.Shell
        $root  = Split-Path -Parent $PSScriptRoot
        $items = @(
            @{ Target = (Join-Path $root 'japangate.bat');           Name = $script:C.ShortcutSessionName; Desc = 'Open = tunnel on. Close = off.' },
            @{ Target = (Join-Path $PSScriptRoot 'disconnect.bat'); Name = $script:C.ShortcutOffName;     Desc = 'Cut the tunnel by hand.' }
        )
        foreach ($it in $items) {
            if (-not (Test-Path -LiteralPath $it.Target)) {
                Write-Host ("  Missing {0}, shortcut skipped." -f (Split-Path -Leaf $it.Target)) -ForegroundColor Yellow
                continue
            }
            $lnk = $shell.CreateShortcut((Join-Path $desktop ($it.Name + '.lnk')))
            $lnk.TargetPath       = $it.Target
            $lnk.WorkingDirectory = $root
            $lnk.IconLocation     = '%SystemRoot%\System32\shell32.dll,13'
            $lnk.Description      = $it.Desc
            $lnk.Save()
            Write-Host ("  Desktop shortcut: {0}" -f $it.Name) -ForegroundColor Green
        }
    }
}

# --- 3. Summary ---
Write-Host ''
Write-Host ("  Profile    : {0}" -f $script:C.ProfileName)
Write-Host ("  Country    : {0}" -f $script:C.CountryCode)
Write-Host ("  State dir  : {0}" -f $script:StateDir)
Write-Host '  Next       : double-click japangate.bat (or the shortcut) and keep the window open.' -ForegroundColor Cyan
Write-Host '  Diagnostics: engine\vpngate.bat doctor' -ForegroundColor Gray
Write-Host ''
