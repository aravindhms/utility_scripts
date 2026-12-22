@echo off
setlocal
title SpotX (Spotify Desktop Patcher) Installer

echo ====================================================================
echo            SpotX Installer (SpotX-Official/SpotX)
echo ====================================================================
echo This script downloads and executes the official SpotX PowerShell
echo installer from:
echo   https://raw.githubusercontent.com/SpotX-Official/SpotX/refs/heads/main/run.ps1
echo.
echo Flags applied:
echo   -confirm_uninstall_ms_spoti  -confirm_spoti_recomended_over
echo   -podcasts_off                -adsections_off
echo   -block_update_on             -new_theme
echo   -lyrics_stat spotify         -start_spoti
echo ====================================================================
set /p "CONFIRM=Continue and run remote installer? (Y/N): "
if /I not "%CONFIRM%"=="Y" (
    echo Cancelled.
    exit /b 0
)

"%SYSTEMROOT%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; & ([scriptblock]::Create((Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/SpotX-Official/SpotX/refs/heads/main/run.ps1').Content)) -confirm_uninstall_ms_spoti -confirm_spoti_recomended_over -podcasts_off -block_update_on -start_spoti -new_theme -adsections_off -lyrics_stat spotify"

echo.
pause
exit /b %errorlevel%
