@echo off
chcp 65001 >nul
title VPN Gate - Desconectando
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0vpngate.ps1" disconnect
echo.
pause
