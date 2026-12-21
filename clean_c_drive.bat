@echo off
setlocal EnableDelayedExpansion
title C:\ Drive Futureproof Hygiene ^& Cleanup Utility

:: Check for Administrator elevation and self-elevate if needed
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo Requesting Administrator privileges...
    powershell -Command "Start-Process cmd -ArgumentList '/c \"\"%~f0\"\"' -Verb RunAs"
    exit /b
)

cd /d "%~dp0"

:MENU
cls
echo ====================================================================
echo        FUTUREPROOF C:\ DRIVE HYGIENE ^& CLEANUP TOOL
echo ====================================================================
echo.
echo   [1] Standard Safe Clean (Recommended)
echo       - Windows ^& User Temp, Error Reports, Crash Dumps
echo       - Windows Update Cache (SoftwareDistribution\Download)
echo       - Browser Shader/GPU Caches (Keeps logins/cookies intact)
echo       - Electron App Updater Stashes ^& Dead/Empty Root Folders
echo       - Recycle Bin
echo.
echo   [2] Deep Clean (+ Developer Caches)
echo       - All of Option 1 PLUS:
echo       - pip, npm, gradle, cargo, rustup download caches
echo.
echo   [3] Full Overhaul (+ Windows Component Store DISM)
echo       - All of Option 2 PLUS:
echo       - DISM StartComponentCleanup (reclaims old Windows OS updates)
echo.
echo   [4] Dry-Run Simulation (Safe Preview)
echo       - Scans C:\ and calculates reclaimable GB without deleting anything
echo.
echo   [5] Exit
echo.
echo ====================================================================
set /p "CHOICE=Select an option [1-5]: "

if "%CHOICE%"=="1" (
    cls
    powershell -ExecutionPolicy Bypass -File "%~dp0clean_c_drive.ps1"
    goto FINISH
)
if "%CHOICE%"=="2" (
    cls
    powershell -ExecutionPolicy Bypass -File "%~dp0clean_c_drive.ps1" -IncludeDevCaches
    goto FINISH
)
if "%CHOICE%"=="3" (
    cls
    powershell -ExecutionPolicy Bypass -File "%~dp0clean_c_drive.ps1" -IncludeDevCaches -RunDismCleanup
    goto FINISH
)
if "%CHOICE%"=="4" (
    cls
    powershell -ExecutionPolicy Bypass -File "%~dp0clean_c_drive.ps1" -DryRun -IncludeDevCaches
    goto FINISH
)
if "%CHOICE%"=="5" (
    exit /b
)

echo Invalid choice. Please enter 1, 2, 3, 4, or 5.
timeout /t 2 >nul
goto MENU

:FINISH
echo.
echo Press any key to return to the menu or close this window...
pause >nul
goto MENU
