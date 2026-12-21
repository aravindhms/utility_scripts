@echo off
setlocal
cd /d "%~dp0"

echo Removing Windows Insider Preview Watermark...
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0remove_insider_watermark.ps1"
echo.
pause
