@echo off
chcp 65001 >nul
title VPN Gate Japon - sesion activa
cd /d "%~dp0"

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0session.ps1"
if errorlevel 1 (
    echo.
    echo La sesion no arranco. Revisa con: vpngate.bat status
    echo.
    pause
    exit /b 1
)

rem Ventana viva = VPN encendido. Salir de este bucle = desconectar.
:keepalive
timeout /t 5 /nobreak >nul 2>&1
goto keepalive
