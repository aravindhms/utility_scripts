<#
.SYNOPSIS
    Fixes stuck Windows Update error 0x800f0991 (PSFX_E_MISSING_PAYLOAD_FILE)
    and optionally force-clears Windows Insider enrollment.
#>

param (
    [switch]$ForceUnenroll
)

$ErrorActionPreference = "Continue"

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Host "Requesting Administrator privileges..." -ForegroundColor Yellow
    $argList = "-NoExit -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    if ($ForceUnenroll) { $argList += " -ForceUnenroll" }
    Start-Process powershell -Verb RunAs -ArgumentList $argList
    exit
}

Write-Host "====================================================================" -ForegroundColor Cyan
Write-Host "  WINDOWS UPDATE 0x800f0991 & STUCK INSIDER UPDATE REPAIR" -ForegroundColor Cyan
Write-Host "====================================================================" -ForegroundColor Cyan

# Step 1: Optional force unenroll (clears WindowsSelfHost)
if ($ForceUnenroll) {
    Write-Host "`n[1/6] Backing up and clearing WindowsSelfHost enrollment..." -ForegroundColor Yellow
    $regKey = "HKLM\SOFTWARE\Microsoft\WindowsSelfHost"
    if (Test-Path "HKLM:\SOFTWARE\Microsoft\WindowsSelfHost") {
        $stamp = Get-Date -Format "yyyyMMdd_HHmmss"
        $backupFile = Join-Path $PSScriptRoot "WindowsSelfHost_backup_$stamp.reg"
        reg export $regKey $backupFile /y | Out-Null
        Write-Host "  -> Backup saved: $backupFile" -ForegroundColor Green
        reg delete $regKey /f | Out-Null
        Write-Host "  -> Removed HKLM\SOFTWARE\Microsoft\WindowsSelfHost" -ForegroundColor Green
    } else {
        Write-Host "  -> WindowsSelfHost key already absent." -ForegroundColor DarkGray
    }

    if (Test-Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\PreviewBuilds") {
        reg delete "HKLM\SOFTWARE\Policies\Microsoft\Windows\PreviewBuilds" /f | Out-Null
        Write-Host "  -> Cleared PreviewBuilds policy key." -ForegroundColor Green
    }
} else {
    Write-Host "`n[1/6] Keeping existing Insider opt-out queue state (no registry wipe)." -ForegroundColor DarkGray
}

# Step 2: Stop Windows Update & Servicing services
Write-Host "`n[2/6] Stopping Windows Update and servicing services..." -ForegroundColor Yellow
$services = @("wuauserv", "bits", "dosvc", "cryptsvc", "msiserver", "TrustedInstaller")
foreach ($svc in $services) {
    Stop-Service -Name $svc -Force -ErrorAction SilentlyContinue
}
Start-Sleep -Seconds 2
Write-Host "  -> Services stopped." -ForegroundColor Green

# Step 3: Clear SoftwareDistribution cache and reset catroot2
Write-Host "`n[3/6] Clearing stuck Windows Update cache (SoftwareDistribution & catroot2)..." -ForegroundColor Yellow
$sdDownload = Join-Path $env:WINDIR "SoftwareDistribution\Download"
$sdDataStore = Join-Path $env:WINDIR "SoftwareDistribution\DataStore"
$sdPostReboot = Join-Path $env:WINDIR "SoftwareDistribution\PostRebootEventCache.V2"

foreach ($path in @($sdDownload, $sdDataStore, $sdPostReboot)) {
    if (Test-Path $path) {
        Get-ChildItem -LiteralPath $path -Force -ErrorAction SilentlyContinue | ForEach-Object {
            Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction SilentlyContinue
        }
        Write-Host "  -> Cleared $path" -ForegroundColor Green
    }
}

$catroot2 = Join-Path $env:WINDIR "System32\catroot2"
$catroot2Old = Join-Path $env:WINDIR "System32\catroot2.old"
if (Test-Path $catroot2Old) {
    Remove-Item -LiteralPath $catroot2Old -Recurse -Force -ErrorAction SilentlyContinue
}
if (Test-Path $catroot2) {
    try {
        Rename-Item -LiteralPath $catroot2 -NewName "catroot2.old" -Force -ErrorAction Stop
        Write-Host "  -> Reset catroot2 (renamed to catroot2.old)" -ForegroundColor Green
    } catch {
        Get-ChildItem -LiteralPath $catroot2 -Force -ErrorAction SilentlyContinue | ForEach-Object {
            Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction SilentlyContinue
        }
        Write-Host "  -> Cleared catroot2 contents" -ForegroundColor Green
    }
}

# Step 4: Restart services
Write-Host "`n[4/6] Restarting Windows Update services..." -ForegroundColor Yellow
foreach ($svc in @("cryptsvc", "bits", "wuauserv", "msiserver", "dosvc")) {
    Start-Service -Name $svc -ErrorAction SilentlyContinue
}
Write-Host "  -> Services restarted." -ForegroundColor Green

# Step 5: Repair Component Store (fixes PSFX_E_MISSING_PAYLOAD_FILE / 0x800f0991)
Write-Host "`n[5/6] Repairing Windows Component Store (DISM RestoreHealth + SFC)..." -ForegroundColor Yellow
Write-Host "  -> Running DISM /Online /Cleanup-Image /RestoreHealth (this may take several minutes)..." -ForegroundColor Cyan
DISM.exe /Online /Cleanup-Image /RestoreHealth
if ($LASTEXITCODE -eq 0) {
    Write-Host "  -> DISM RestoreHealth completed successfully." -ForegroundColor Green
} else {
    Write-Host "  -> DISM returned exit code $LASTEXITCODE." -ForegroundColor DarkYellow
}

Write-Host "`n  -> Running sfc /scannow..." -ForegroundColor Cyan
sfc.exe /scannow

# Step 6: Trigger fresh Windows Update scan
Write-Host "`n[6/6] Triggering fresh Windows Update scan..." -ForegroundColor Yellow
UsoClient.exe StartScan 2>$null
Write-Host "  -> Update scan triggered." -ForegroundColor Green

Write-Host "`n====================================================================" -ForegroundColor Cyan
Write-Host "  REPAIR COMPLETE" -ForegroundColor Green
if ($ForceUnenroll) {
    Write-Host "  Restart your PC so Windows Update drops the Insider flight state." -ForegroundColor Yellow
} else {
    Write-Host "  Restart your PC, then check Windows Update again." -ForegroundColor Yellow
}
Write-Host "====================================================================" -ForegroundColor Cyan
