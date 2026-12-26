@echo off
title MiDrop Modern Context Menu - Uninstall
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\Uninstall.ps1" %*
echo.
pause