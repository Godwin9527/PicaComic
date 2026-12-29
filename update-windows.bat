@echo off
setlocal
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0update-windows.ps1"
echo.
pause
endlocal
