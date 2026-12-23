@echo off
setlocal
title Umas Redemption
if "%~1"=="" (
  powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0instalar.ps1"
) else (
  powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0instalar.ps1" -Jogo "%~1"
)
echo.
pause
