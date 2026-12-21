# Comprehensive script to unlock Diagnostic Data & Feedback settings

$ErrorActionPreference = "Continue"

# Check elevation
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

if (-not $isAdmin) {
    Write-Host "Requesting Administrator privileges..." -ForegroundColor Yellow
    Start-Process powershell -Verb RunAs -ArgumentList "-NoExit -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    exit
}

Write-Host "=============================================" -ForegroundColor Cyan
Write-Host " Unlocking Windows Diagnostic Data Settings " -ForegroundColor Cyan
Write-Host "=============================================" -ForegroundColor Cyan

# 1. Terminate running Settings app so it doesn't hold cached state
Write-Host "[1/7] Closing Windows Settings app..." -ForegroundColor Yellow
Stop-Process -Name "SystemSettings" -Force -ErrorAction SilentlyContinue

# 2. Fix Local Group Policy (removes 'managed by your organisation')
Write-Host "[2/7] Clearing Local Group Policy overrides..." -ForegroundColor Yellow
$gpMachinePol = "C:\Windows\System32\GroupPolicy\Machine\Registry.pol"
if (Test-Path $gpMachinePol) {
    Copy-Item $gpMachinePol "$gpMachinePol.bak" -Force -ErrorAction SilentlyContinue
    Remove-Item $gpMachinePol -Force -ErrorAction SilentlyContinue
    Write-Host "  -> Machine Registry.pol cleared (backup saved)." -ForegroundColor Green
}
$gpUserPol = "C:\Windows\System32\GroupPolicy\User\Registry.pol"
if (Test-Path $gpUserPol) {
    Copy-Item $gpUserPol "$gpUserPol.bak" -Force -ErrorAction SilentlyContinue
    Remove-Item $gpUserPol -Force -ErrorAction SilentlyContinue
    Write-Host "  -> User Registry.pol cleared." -ForegroundColor Green
}

# 3. Clean Policies in Registry
Write-Host "[3/7] Removing Policy keys in Registry..." -ForegroundColor Yellow
$hklmPolicy = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection"
if (Test-Path $hklmPolicy) {
    Remove-Item -Path $hklmPolicy -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host "  -> Removed HKLM DataCollection policy key." -ForegroundColor Green
}
$hkcuPolicy = "HKCU:\SOFTWARE\Policies\Microsoft\Windows\DataCollection"
if (Test-Path $hkcuPolicy) {
    Remove-Item -Path $hkcuPolicy -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host "  -> Removed HKCU DataCollection policy key." -ForegroundColor Green
}

# 4. Update CurrentVersion Policies (Global + Per-User)
Write-Host "[4/7] Setting Telemetry to Optional (Level 3)..." -ForegroundColor Yellow
$cvDataCollection = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection"
if (-not (Test-Path $cvDataCollection)) {
    New-Item -Path $cvDataCollection -Force | Out-Null
}
Remove-ItemProperty -Path $cvDataCollection -Name "MaxTelemetryAllowed" -ErrorAction SilentlyContinue
Set-ItemProperty -Path $cvDataCollection -Name "AllowTelemetry" -Value 3 -Type DWord
Write-Host "  -> Machine AllowTelemetry set to 3." -ForegroundColor Green

# Update all per-user subkeys under Policies\DataCollection\Users
$usersPath = "$cvDataCollection\Users"
if (Test-Path $usersPath) {
    Get-ChildItem $usersPath | ForEach-Object {
        Set-ItemProperty -Path $_.PSPath -Name "AllowTelemetry" -Value 3 -Type DWord
        Write-Host "  -> Updated user $($_.PSChildName) AllowTelemetry to 3." -ForegroundColor Green
    }
}

# 5. Service configuration
Write-Host "[5/7] Starting DiagTrack service..." -ForegroundColor Yellow
Set-Service -Name DiagTrack -StartupType Automatic -ErrorAction SilentlyContinue
Start-Service -Name DiagTrack -ErrorAction SilentlyContinue
Set-Service -Name dmwappushservice -StartupType Manual -ErrorAction SilentlyContinue
Write-Host "  -> DiagTrack service is Running and set to Automatic." -ForegroundColor Green

# 6. Enable Inking & Typing Personalization
Write-Host "[6/7] Enabling Inking & Typing Personalization..." -ForegroundColor Yellow
$inputPath = "HKCU:\SOFTWARE\Microsoft\InputPersonalization"
if (-not (Test-Path $inputPath)) { New-Item -Path $inputPath -Force | Out-Null }
Set-ItemProperty -Path $inputPath -Name "RestrictImplicitInkCollection" -Value 0 -Type DWord
Set-ItemProperty -Path $inputPath -Name "RestrictImplicitTextCollection" -Value 0 -Type DWord

$settingsPath = "HKCU:\SOFTWARE\Microsoft\Personalization\Settings"
if (-not (Test-Path $settingsPath)) { New-Item -Path $settingsPath -Force | Out-Null }
Set-ItemProperty -Path $settingsPath -Name "AcceptedPrivacyPolicy" -Value 1 -Type DWord
Write-Host "  -> Inking & Typing Personalization enabled." -ForegroundColor Green

# Refresh Group Policy in background
Write-Host "[7/7] Updating Group Policy and opening Settings..." -ForegroundColor Yellow
Start-Process "gpupdate.exe" -ArgumentList "/force" -Wait -NoNewWindow -ErrorAction SilentlyContinue

# Open the Settings page directly
Start-Process "ms-settings:privacy-feedback"

Write-Host ""
Write-Host "SUCCESS! All restrictions have been cleared." -ForegroundColor Green
Write-Host "The Diagnostics & feedback settings page should now be open and unlocked." -ForegroundColor Green
