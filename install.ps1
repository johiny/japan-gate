<#
  install.ps1 - deja el entorno listo en un Windows nuevo.
  1) crea el perfil VPN nativo "VPN Gate JP" (L2TP, sin instalar software)
  2) crea los accesos directos del escritorio
  No requiere administrador. Uso:  powershell -ExecutionPolicy Bypass -File install.ps1
#>
$ErrorActionPreference = 'Stop'
$root    = $PSScriptRoot
$profile = 'VPN Gate JP'

Write-Host ''
Write-Host '  Instalando Japan Gate (VPN Gate) ...' -ForegroundColor Cyan
Write-Host ''

# --- 1. Perfil VPN ---
$existing = Get-VpnConnection -Name $profile -ErrorAction SilentlyContinue
if ($existing) {
    Write-Host ("  Ya existe el perfil '{0}' ({1}); no lo toco." -f $profile, $existing.TunnelType) -ForegroundColor DarkGray
} else {
    Add-VpnConnection -Name $profile -ServerAddress 'public-vpn-201.opengw.net' `
        -TunnelType L2tp -L2tpPsk 'vpn' -AuthenticationMethod Pap `
        -EncryptionLevel Optional -Force -RememberCredential | Out-Null
    Write-Host ("  Perfil creado: {0} (L2TP/IPsec, usuario vpn / PSK vpn)" -f $profile) -ForegroundColor Green
}

# --- 2. Accesos directos ---
$desktop = [Environment]::GetFolderPath('Desktop')
$shell   = New-Object -ComObject WScript.Shell
$items = @(
    @{ File = 'vpngate-sesion.bat'; Name = 'VPN Gate Japon (ventana)'; Desc = 'Abrir = IP de Japon encendida. Cerrar = apagada.' },
    @{ File = 'desconectar.bat';    Name = 'VPN Gate Japon - Apagar';  Desc = 'Cortar el tunel a mano.' }
)
foreach ($it in $items) {
    $target = Join-Path $root $it.File
    if (-not (Test-Path $target)) { Write-Host ("  Falta {0}, salto el atajo." -f $it.File) -ForegroundColor Yellow; continue }
    $lnk = $shell.CreateShortcut((Join-Path $desktop ($it.Name + '.lnk')))
    $lnk.TargetPath       = $target
    $lnk.WorkingDirectory = $root
    $lnk.IconLocation     = '%SystemRoot%\System32\shell32.dll,13'
    $lnk.Description      = $it.Desc
    $lnk.Save()
    Write-Host ("  Atajo en el escritorio: {0}" -f $it.Name) -ForegroundColor Green
}

Write-Host ''
Write-Host '  Listo. Doble clic en "VPN Gate Japon (ventana)" y deja la ventana abierta.' -ForegroundColor Cyan
Write-Host '  Verifica con:  vpngate.bat status' -ForegroundColor Gray
Write-Host ''
