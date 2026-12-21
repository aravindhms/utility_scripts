@echo off
:: Batch wrapper to run optimize_network.ps1 with Administrator privileges
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "& { Start-Process powershell.exe -ArgumentList '-NoProfile -ExecutionPolicy Bypass -File \"\"%~dp0optimize_network.ps1\"\"' -Verb RunAs }"
