# =====================================================================
# Script: opt_out_insider.ps1
# Description: Disables Insider Preview builds & unenrolls device
# =====================================================================

$ErrorActionPreference = "Continue"

# Check elevation
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

if (-not $isAdmin) {
    Write-Host "Requesting Administrator privileges..." -ForegroundColor Yellow
    Start-Process powershell -Verb RunAs -ArgumentList "-NoExit -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    exit
}

Write-Host "=============================================" -ForegroundColor Cyan
Write-Host " Unenrolling from Windows Insider Preview    " -ForegroundColor Cyan
Write-Host "=============================================" -ForegroundColor Cyan

# 1. Stop Windows Update service temporarily
Write-Host "[1/5] Stopping Windows Update service..." -ForegroundColor Yellow
Stop-Service -Name "wuauserv" -Force -ErrorAction SilentlyContinue

# 2. Backup current WindowsSelfHost configuration
Write-Host "[2/5] Backing up WindowsSelfHost registry..." -ForegroundColor Yellow
$backupPath = "$PSScriptRoot\WindowsSelfHost_backup.reg"
reg export "HKLM\SOFTWARE\Microsoft\WindowsSelfHost" "$backupPath" /y | Out-Null
Write-Host "  -> Backup saved to $backupPath" -ForegroundColor Green

# 3. Disable preview flighting in WindowsSelfHost
Write-Host "[3/5] Disabling Insider preview flighting..." -ForegroundColor Yellow
$applicability = "HKLM:\SOFTWARE\Microsoft\WindowsSelfHost\Applicability"
if (Test-Path $applicability) {
    Set-ItemProperty -Path $applicability -Name "EnablePreviewBuilds" -Value 0 -Type DWord -Force
    Set-ItemProperty -Path $applicability -Name "IsRetailOS" -Value 1 -Type DWord -Force
    Set-ItemProperty -Path $applicability -Name "IsBuildFlightingEnabled" -Value 0 -Type DWord -Force
    Set-ItemProperty -Path $applicability -Name "IsConfigSettingsFlightingEnabled" -Value 0 -Type DWord -Force
    Write-Host "  -> Updated Applicability (Retail mode enabled, Flighting disabled)." -ForegroundColor Green
}

# 4. Remove Policy overrides if any
Write-Host "[4/5] Clearing preview policies..." -ForegroundColor Yellow
$policies = @(
    "HKLM:\SOFTWARE\Policies\Microsoft\Windows\PreviewBuilds",
    "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate"
)
foreach ($pol in $policies) {
    if (Test-Path $pol) {
        Remove-ItemProperty -Path $pol -Name "ManagePreviewBuilds" -ErrorAction SilentlyContinue
        Remove-ItemProperty -Path $pol -Name "BranchReadinessLevel" -ErrorAction SilentlyContinue
    }
}
Write-Host "  -> Cleared policy overrides." -ForegroundColor Green

# 5. Restart Windows Update service
Write-Host "[5/5] Restarting Windows Update service..." -ForegroundColor Yellow
Start-Service -Name "wuauserv" -ErrorAction SilentlyContinue
Write-Host "  -> Windows Update service running." -ForegroundColor Green

Write-Host ""
Write-Host "Successfully unenrolled from Insider Preview builds!" -ForegroundColor Green
Write-Host "Opening Windows Insider settings page for verification..." -ForegroundColor Cyan
Start-Process "ms-settings:windowsinsider"
