@echo off
title MiDrop Modern Context Menu - Install
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\Install.ps1" %*
echo.
pause