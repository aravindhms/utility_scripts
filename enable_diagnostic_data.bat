@echo off
setlocal
cd /d "%~dp0"

:: Check for Administrator privileges
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo Requesting Administrator privileges...
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process cmd -ArgumentList '/c \"\"%~f0\"\"' -Verb RunAs"
    exit /b
)

:: Running elevated
echo Running with Administrator privileges...
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0enable_diagnostic_data.ps1"
echo.
pause
