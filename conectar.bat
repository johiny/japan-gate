@echo off
chcp 65001 >nul
title VPN Gate - Conectando a Japon
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0vpngate.ps1" best
echo.
pause
