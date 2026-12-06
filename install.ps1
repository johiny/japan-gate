#Requires -Version 5.1
<#
  install.ps1 - deja el entorno listo en cualquier Windows.

  1) crea el perfil VPN nativo (L2TP/IPsec) con el nombre de config.psd1
  2) crea los accesos directos del escritorio (si hay escritorio)
  3) imprime el estado del entorno

  No requiere administrador ni instalar software. Es idempotente: correrlo dos
  veces no rompe nada. Parametros opcionales: -Profile <nombre> -NoShortcuts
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
Write-Host '  Instalando Japan Gate (VPN Gate) ...' -ForegroundColor Cyan
Write-Host ''

# --- 1. Perfil VPN ---
$existing = Get-VpnConnection -Name $script:C.ProfileName -ErrorAction SilentlyContinue
if ($existing) {
    Write-Host ("  Ya existe el perfil '{0}' ({1}); no lo toco." -f $script:C.ProfileName, $existing.TunnelType) -ForegroundColor DarkGray
} else {
    $server = $null
    try {
        $best = Select-JgServers -Country $script:C.CountryCode -Max 1
        if ($best) { $server = $best.Host }
    } catch {
        Write-Host ('  Sin lista en linea: uso el nodo de respaldo.' ) -ForegroundColor Yellow
    }
    if (-not $server) { $server = $script:C.FallbackServer }

    Add-VpnConnection -Name $script:C.ProfileName -ServerAddress $server `
        -TunnelType L2tp -L2tpPsk 'vpn' -AuthenticationMethod Pap `
        -EncryptionLevel Optional -Force -RememberCredential | Out-Null
    Write-Host ("  Perfil creado: {0} -> {1} (L2TP, usuario/clave/PSK 'vpn')" -f $script:C.ProfileName, $server) -ForegroundColor Green
}

# --- 2. Accesos directos ---
if ($NoShortcuts) {
    Write-Host '  Atajos: omitidos (-NoShortcuts).' -ForegroundColor DarkGray
} else {
    $desktop = [Environment]::GetFolderPath('Desktop')
    if (-not $desktop -or -not (Test-Path -LiteralPath $desktop)) {
        Write-Host '  Sin escritorio disponible: no creo atajos.' -ForegroundColor Yellow
    } else {
        $shell = New-Object -ComObject WScript.Shell
        $items = @(
            @{ File = 'vpngate-sesion.bat'; Name = $script:C.ShortcutSessionName; Desc = 'Abrir = tunel encendido. Cerrar = apagado.' },
            @{ File = 'desconectar.bat';    Name = $script:C.ShortcutOffName;     Desc = 'Cortar el tunel a mano.' }
        )
        foreach ($it in $items) {
            $target = Join-Path $PSScriptRoot $it.File
            if (-not (Test-Path -LiteralPath $target)) {
                Write-Host ("  Falta {0}, salto el atajo." -f $it.File) -ForegroundColor Yellow
                continue
            }
            $lnk = $shell.CreateShortcut((Join-Path $desktop ($it.Name + '.lnk')))
            $lnk.TargetPath       = $target
            $lnk.WorkingDirectory = $PSScriptRoot
            $lnk.IconLocation     = '%SystemRoot%\System32\shell32.dll,13'
            $lnk.Description      = $it.Desc
            $lnk.Save()
            Write-Host ("  Atajo en el escritorio: {0}" -f $it.Name) -ForegroundColor Green
        }
    }
}

# --- 3. Resumen ---
Write-Host ''
Write-Host ("  Perfil     : {0}" -f $script:C.ProfileName)
Write-Host ("  Pais       : {0}" -f $script:C.CountryCode)
Write-Host ("  Estado     : {0}" -f $script:StateDir)
Write-Host '  Siguiente  : doble clic en el atajo de sesion y deja la ventana abierta.' -ForegroundColor Cyan
Write-Host '  Diagnostico: vpngate.bat doctor' -ForegroundColor Gray
Write-Host ''
