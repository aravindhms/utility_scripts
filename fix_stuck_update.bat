@echo off
setlocal
cd /d "%~dp0"

net session >nul 2>&1
if %errorlevel% neq 0 (
    echo Requesting Administrator privileges...
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process cmd -ArgumentList '/c \"\"%~f0\"\"' -Verb RunAs"
    exit /b
)

:MENU
cls
echo ====================================================================
echo      FIX STUCK WINDOWS UPDATE (0x800f0991) ^& INSIDER OPT-OUT
echo ====================================================================
echo.
echo   [1] Repair 0x800f0991 ^& Clear Stuck Update Cache (Recommended first)
echo       - Stops Windows Update services
echo       - Clears SoftwareDistribution\Download, DataStore ^& catroot2
echo       - Runs DISM /RestoreHealth and sfc /scannow
echo       - Keeps your queued Insider opt-out intact
echo.
echo   [2] Force-Remove Insider Enrollment + Repair Cache
echo       - Backs up and deletes HKLM\SOFTWARE\Microsoft\WindowsSelfHost
echo       - Runs all cache reset, DISM, and SFC repair steps above
echo       - Stops Insider flight updates immediately (requires reboot)
echo.
echo   [3] Exit
echo.
echo ====================================================================
set /p "CHOICE=Select an option [1-3]: "

if "%CHOICE%"=="1" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0fix_stuck_update.ps1"
    goto DONE
)
if "%CHOICE%"=="2" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0fix_stuck_update.ps1" -ForceUnenroll
    goto DONE
)
if "%CHOICE%"=="3" (
    exit /b
)

echo Invalid choice.
timeout /t 2 >nul
goto MENU

:DONE
echo.
pause
