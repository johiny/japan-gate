@echo off
chcp 65001 >nul
title Japan Gate - sesion
pushd "%~dp0"

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0session.ps1" %*
set "RC=%ERRORLEVEL%"
if not "%RC%"=="0" (
    echo.
    echo La sesion termino con codigo %RC%. Detalle con: vpngate.bat doctor
    echo.
    pause
)
popd
exit /b %RC%
