@echo off
setlocal EnableDelayedExpansion
title Restart Wi-Fi Adapter

:: Self-elevate to Administrator (required for netsh interface changes)
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo Requesting Administrator privileges...
    if "%~1"=="" (
        powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process cmd -ArgumentList '/c \"\"%~f0\"\"' -Verb RunAs"
    ) else (
        powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process cmd -ArgumentList '/c \"\"%~f0\"\" \"\"%~1\"\"' -Verb RunAs"
    )
    exit /b
)

set "ADAPTER=%~1"
if "%ADAPTER%"=="" set "ADAPTER=Wi-Fi"

:: Verify the adapter exists; otherwise try to auto-detect a Wi-Fi adapter
netsh interface show interface name="%ADAPTER%" >nul 2>&1
if %errorlevel% neq 0 (
    echo Adapter "%ADAPTER%" not found. Detecting Wi-Fi adapter...
    set "DETECTED="
    for /f "usebackq delims=" %%A in (`powershell -NoProfile -Command "$a = Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.PhysicalMediaType -like '*802.11*' -or $_.InterfaceDescription -match 'Wi-Fi|Wireless|WLAN' } | Select-Object -First 1 -ExpandProperty Name; if ($a) { $a }"`) do set "DETECTED=%%A"
    if not defined DETECTED (
        echo [ERROR] No Wi-Fi adapter found. Available interfaces:
        netsh interface show interface
        pause
        exit /b 1
    )
    set "ADAPTER=!DETECTED!"
    echo Using detected adapter: "!ADAPTER!"
)

echo Disabling "%ADAPTER%"...
netsh interface set interface name="%ADAPTER%" admin=disabled
if %errorlevel% neq 0 (
    echo [ERROR] Failed to disable "%ADAPTER%".
    pause
    exit /b 1
)

timeout /t 3 /nobreak >nul

echo Re-enabling "%ADAPTER%"...
netsh interface set interface name="%ADAPTER%" admin=enabled
if %errorlevel% neq 0 (
    echo [ERROR] Failed to re-enable "%ADAPTER%".
    pause
    exit /b 1
)

echo.
echo [DONE] "%ADAPTER%" has been restarted.
netsh interface show interface name="%ADAPTER%"
pause
