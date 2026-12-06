@echo off
chcp 65001 >nul
pushd "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0vpngate.ps1" best %*
set "RC=%ERRORLEVEL%"
echo.
pause
popd
exit /b %RC%
