@echo off
setlocal EnableDelayedExpansion
title Bulk App Installer (WinGet)

:: Verify winget is installed
where winget >nul 2>&1
if %errorlevel% neq 0 (
    echo [ERROR] winget was not found. Install "App Installer" from the Microsoft Store.
    pause
    exit /b 1
)

:: Edit the package IDs below to customize your install list.
:: Removed IDs no longer in winget:
::   TimKosse.FileZilla.Client
::   xiaomi.miuiplus
:: Updated IDs:
::   Microsoft.dotNetFramework -> Microsoft.DotNet.DesktopRuntime.8
::   dbeaver.dbeaver           -> DBeaver.DBeaver.Community
::   Python.Python.3           -> Python.Python.3.13
::   Radionomy.Winamp          -> Winamp.Winamp
set "PACKAGES="
set "PACKAGES=%PACKAGES% 7zip.7zip"
set "PACKAGES=%PACKAGES% AntibodySoftware.WizTree"
set "PACKAGES=%PACKAGES% AOMEI.PartitionAssistant"
set "PACKAGES=%PACKAGES% Apple.iTunes"
set "PACKAGES=%PACKAGES% Bandisoft.Honeyview"
set "PACKAGES=%PACKAGES% BleachBit.BleachBit"
set "PACKAGES=%PACKAGES% CodeJelly.Launchy"
set "PACKAGES=%PACKAGES% CodeSector.TeraCopy"
set "PACKAGES=%PACKAGES% DBeaver.DBeaver.Community"
set "PACKAGES=%PACKAGES% Foxit.PhantomPDF"
set "PACKAGES=%PACKAGES% Google.Chrome"
set "PACKAGES=%PACKAGES% IDRIX.VeraCrypt"
set "PACKAGES=%PACKAGES% Microsoft.DotNet.DesktopRuntime.8"
set "PACKAGES=%PACKAGES% Microsoft.VisualStudioCode"
set "PACKAGES=%PACKAGES% NathanOsman.NitroShare"
set "PACKAGES=%PACKAGES% Notepad++.Notepad++"
set "PACKAGES=%PACKAGES% Oracle.JavaRuntimeEnvironment"
set "PACKAGES=%PACKAGES% Piriform.Recuva"
set "PACKAGES=%PACKAGES% Python.Python.3.13"
set "PACKAGES=%PACKAGES% qBittorrent.qBittorrent"
set "PACKAGES=%PACKAGES% Rufus.Rufus"
set "PACKAGES=%PACKAGES% SaeraSoft.CaesiumPH"
set "PACKAGES=%PACKAGES% TeamViewer.TeamViewer"
set "PACKAGES=%PACKAGES% TorProject.TorBrowser"
set "PACKAGES=%PACKAGES% VideoLAN.VLC"
set "PACKAGES=%PACKAGES% voidtools.Everything"
set "PACKAGES=%PACKAGES% Winamp.Winamp"
set "PACKAGES=%PACKAGES% XnSoft.XnConvert"

echo ====================================================================
echo                  BULK APPLICATION INSTALLER (WINGET)
echo ====================================================================
set /p "CONFIRM=Install all listed packages via winget? (Y/N): "
if /I not "%CONFIRM%"=="Y" (
    echo Cancelled.
    exit /b 0
)

set /a OK_COUNT=0
set /a FAIL_COUNT=0
set "FAILED_LIST="

for %%P in (%PACKAGES%) do (
    echo.
    echo --------------------------------------------------------------------
    echo Installing %%P...
    echo --------------------------------------------------------------------
    winget install --id "%%P" -e --accept-source-agreements --accept-package-agreements
    if !errorlevel! equ 0 (
        set /a OK_COUNT+=1
    ) else (
        echo [WARN] Failed or skipped: %%P ^(exit code !errorlevel!^)
        set /a FAIL_COUNT+=1
        set "FAILED_LIST=!FAILED_LIST! %%P"
    )
)

echo.
echo ====================================================================
echo   SUMMARY: !OK_COUNT! succeeded, !FAIL_COUNT! failed/skipped
if defined FAILED_LIST echo   Check manually:!FAILED_LIST!
echo ====================================================================
pause
