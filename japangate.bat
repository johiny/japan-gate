@echo off
chcp 65001 >nul
title Japan Gate
pushd "%~dp0"

rem One file to rule it: the first run installs what is missing, then the window
rem holds the tunnel. Everything else lives in engine\.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0engine\session.ps1" %*
set "RC=%ERRORLEVEL%"
if not "%RC%"=="0" (
    echo.
    echo Session ended with code %RC%. For details: engine\vpngate.bat doctor
    echo.
    pause
)
popd
exit /b %RC%
