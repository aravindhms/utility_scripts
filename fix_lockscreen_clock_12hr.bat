@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "& { Start-Process powershell.exe -ArgumentList '-NoProfile -ExecutionPolicy Bypass -File \"\"%~dp0fix_lockscreen_clock_12hr.ps1\"\"' -Verb RunAs }"
