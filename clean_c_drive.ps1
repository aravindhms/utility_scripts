<#
.SYNOPSIS
    Futureproof, Safe, and Automated C:\ Drive Cleaner for Windows 10/11.
.DESCRIPTION
    Scans and purges system junk, temporary caches, crash dumps, Windows Update caches,
    browser shader/code/serviceworker caches, electron app updaters, and dead directories on Drive C.
    Preserves all logins, cookies, passwords, and user settings.
    Safely handles locked/in-use files without crashing and supports dry-run inspection.
.PARAMETER DryRun
    Simulates the cleanup and calculates total reclaimable space without deleting anything.
.PARAMETER IncludeDevCaches
    Also purges package manager and build caches (pip, npm, gradle, cargo, dotnet).
.PARAMETER RunDismCleanup
    Runs DISM Component Store cleanup to reclaim old Windows update system files.
.PARAMETER SkipRecycleBin
    Skips emptying the Recycle Bin.
#>

[CmdletBinding(SupportsShouldProcess = $true)]
param (
    [switch]$DryRun,
    [switch]$IncludeDevCaches,
    [switch]$RunDismCleanup,
    [switch]$SkipRecycleBin
)

# --- Environment & Privilege Initialization ---
$ErrorActionPreference = "SilentlyContinue"
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

$script:TotalBytesReclaimed = [int64]0
$script:TotalFilesDeleted = [int64]0
$script:TotalSkippedLocked = [int64]0

function Write-Header {
    param ([string]$Title)
    Write-Host ""
    Write-Host "====================================================================" -ForegroundColor Cyan
    Write-Host "  $Title" -ForegroundColor Cyan
    Write-Host "====================================================================" -ForegroundColor Cyan
}

function Write-Section {
    param ([string]$Name)
    Write-Host "`n[+] $Name..." -ForegroundColor Yellow
}

function Format-Size {
    param ([int64]$Bytes)
    if ($Bytes -ge 1GB) { return "$([math]::Round($Bytes / 1GB, 2)) GB" }
    if ($Bytes -ge 1MB) { return "$([math]::Round($Bytes / 1MB, 2)) MB" }
    if ($Bytes -ge 1KB) { return "$([math]::Round($Bytes / 1KB, 2)) KB" }
    return "$Bytes Bytes"
}

# --- Core Deletion Function (Safe & Resilient) ---
function Remove-SafeItem {
    param (
        [string]$Path,
        [string]$Filter = "*",
        [bool]$DeleteContainer = $false
    )

    if (-not (Test-Path -LiteralPath $Path)) { return }

    $targetItems = @()
    if ($DeleteContainer) {
        $targetItems = @(Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue)
    } else {
        $targetItems = @(Get-ChildItem -LiteralPath $Path -Filter $Filter -Force -ErrorAction SilentlyContinue)
    }

    foreach ($item in $targetItems) {
        if (-not $item) { continue }
        
        $itemSize = [int64]0
        if ($item.PSIsContainer) {
            $files = Get-ChildItem -LiteralPath $item.FullName -Recurse -File -Force -ErrorAction SilentlyContinue
            if ($files) {
                $itemSize = ($files | Measure-Object -Property Length -Sum).Sum
            }
        } else {
            $itemSize = $item.Length
        }

        if ($DryRun) {
            $script:TotalBytesReclaimed += $itemSize
            $script:TotalFilesDeleted++
            Write-Verbose "Dry-run: Would delete $($item.FullName) ($(Format-Size $itemSize))"
        } else {
            try {
                if ($item.PSIsContainer) {
                    [System.IO.Directory]::Delete($item.FullName, $true)
                } else {
                    [System.IO.File]::Delete($item.FullName)
                }
                $script:TotalBytesReclaimed += $itemSize
                $script:TotalFilesDeleted++
            } catch {
                # In-use/locked file -- safely skip
                $script:TotalSkippedLocked++
            }
        }
    }
}

function Remove-EmptyDir {
    param ([string]$Path)
    if (Test-Path -LiteralPath $Path) {
        $children = Get-ChildItem -LiteralPath $Path -Force -ErrorAction SilentlyContinue
        if ($null -eq $children -or $children.Count -eq 0) {
            if ($DryRun) {
                Write-Host "   -> Would remove empty folder: $Path" -ForegroundColor DarkGray
            } else {
                try {
                    [System.IO.Directory]::Delete($Path, $true)
                    Write-Host "   -> Removed empty folder: $Path" -ForegroundColor Green
                } catch { }
            }
        }
    }
}

# --- Banner ---
Write-Header "C:\ DRIVE CACHE & UPDATER PURGE RUNTIME"
if ($DryRun) {
    Write-Host "  *** DRY RUN MODE: No files will be deleted. Scanning for space... ***" -ForegroundColor Magenta
}
if (-not $isAdmin) {
    Write-Host "  [i] Running in User Mode. System caches requiring elevation will be skipped." -ForegroundColor DarkYellow
}

$driveC = Get-PSDrive C -PSProvider FileSystem
$initialFree = $driveC.Free

# -------------------------------------------------------------------------
# 1. USER & SYSTEM TEMPORARY FILES
# -------------------------------------------------------------------------
Write-Section "Clearing User and System Temporary Files"
Remove-SafeItem -Path "$env:LOCALAPPDATA\Temp"
if ($isAdmin) {
    Remove-SafeItem -Path "$env:WINDIR\Temp"
}

# -------------------------------------------------------------------------
# 2. CRASH DUMPS & DIAGNOSTICS
# -------------------------------------------------------------------------
Write-Section "Purging Crash Dumps & Diagnostic Error Reports"
Remove-SafeItem -Path "$env:LOCALAPPDATA\CrashDumps"
Remove-SafeItem -Path "$env:LOCALAPPDATA\Microsoft\Windows\WER\ReportArchive"
Remove-SafeItem -Path "$env:LOCALAPPDATA\Microsoft\Windows\WER\ReportQueue"

if ($isAdmin) {
    Remove-SafeItem -Path "$env:PROGRAMDATA\Microsoft\Windows\WER\ReportArchive"
    Remove-SafeItem -Path "$env:PROGRAMDATA\Microsoft\Windows\WER\ReportQueue"
    Remove-SafeItem -Path "$env:WINDIR\Minidump"
    Remove-SafeItem -Path "$env:WINDIR\MEMORY.DMP" -DeleteContainer $true
}

# -------------------------------------------------------------------------
# 3. ELECTRON APP UPDATER STASHES & STALE VERSIONS
# -------------------------------------------------------------------------
Write-Section "Purging Electron App Updater Packages & Old Versions"
Get-ChildItem -Path "$env:LOCALAPPDATA" -Directory -Filter "*updater*" -ErrorAction SilentlyContinue | ForEach-Object {
    Write-Host "   -> Purging updater cache: $($_.Name)" -ForegroundColor DarkGray
    Remove-SafeItem -Path $_.FullName -DeleteContainer $true
}

# Squirrel apps (e.g., GitHubDesktop): purge packages cache and old app-* folders, keeping newest
$squirrelApps = @("$env:LOCALAPPDATA\GitHubDesktop")
foreach ($sApp in $squirrelApps) {
    if (Test-Path $sApp) {
        Remove-SafeItem -Path (Join-Path $sApp "packages") -DeleteContainer $true
        $versions = Get-ChildItem -Path $sApp -Directory -Filter "app-*" -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending
        if ($versions.Count -gt 1) {
            $versions | Select-Object -Skip 1 | ForEach-Object {
                Write-Host "   -> Pruning old version: $($_.Name)" -ForegroundColor DarkGray
                Remove-SafeItem -Path $_.FullName -DeleteContainer $true
            }
        }
    }
}

# GPU / Shader Caches
Remove-SafeItem -Path "$env:LOCALAPPDATA\AMD\OglCache"
Remove-SafeItem -Path "$env:LOCALAPPDATA\AMD\DxCache"
Remove-SafeItem -Path "$env:LOCALAPPDATA\AMD\DxcCache"

# -------------------------------------------------------------------------
# 4. BROWSER CACHES (Preserves Logins, Cookies, and Passwords)
# -------------------------------------------------------------------------
Write-Section "Purging Browser Code Caches & Service Worker Storage"

# Chrome & Edge profiles
$browserRoots = @(
    "$env:LOCALAPPDATA\Google\Chrome\User Data",
    "$env:LOCALAPPDATA\Microsoft\Edge\User Data"
)

foreach ($root in $browserRoots) {
    if (-not (Test-Path $root)) { continue }
    
    # Check Default and Profile *
    $profiles = Get-ChildItem -Path $root -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -eq "Default" -or $_.Name -like "Profile *" }
    
    foreach ($prof in $profiles) {
        $pPath = $prof.FullName
        $targets = @(
            (Join-Path $pPath "Cache"),
            (Join-Path $pPath "Code Cache"),
            (Join-Path $pPath "GPUCache"),
            (Join-Path $pPath "ShaderCache"),
            (Join-Path $pPath "GrShaderCache"),
            (Join-Path $pPath "Service Worker\CacheStorage"),
            (Join-Path $pPath "Service Worker\ScriptCache")
        )
        foreach ($t in $targets) {
            if (Test-Path $t) {
                Remove-SafeItem -Path $t
            }
        }
    }

    # Root caches (component_crx_cache, etc.)
    Remove-SafeItem -Path (Join-Path $root "component_crx_cache")
    Remove-SafeItem -Path (Join-Path $root "Crashpad")
}

# -------------------------------------------------------------------------
# 5. PACKAGE MANAGER & BUILD CACHES (Optional: -IncludeDevCaches)
# -------------------------------------------------------------------------
if ($IncludeDevCaches) {
    Write-Section "Cleaning Package Manager Caches"
    if (-not $DryRun) {
        try {
            cmd /c "npm cache clean --force" 2>$null | Out-Null
        } catch { }
        if (Get-Command uv -ErrorAction SilentlyContinue) {
            try { uv cache clean 2>$null | Out-Null } catch { }
        }
    }
    Remove-SafeItem -Path "$env:LOCALAPPDATA\npm-cache"
    Remove-SafeItem -Path "$env:LOCALAPPDATA\pip\cache"
    Remove-SafeItem -Path "$env:LOCALAPPDATA\uv\cache"
    Remove-SafeItem -Path "$env:USERPROFILE\.cargo\registry\cache"
    Remove-SafeItem -Path "$env:USERPROFILE\.gradle\wrapper\dists"
    Remove-SafeItem -Path "$env:USERPROFILE\.gradle\.tmp"
}

# -------------------------------------------------------------------------
# 6. GHOST & EMPTY DIRECTORIES
# -------------------------------------------------------------------------
Write-Section "Auditing and Pruning Empty Directories"
$emptyCandidates = @(
    "C:\inetpub",
    "$env:USERPROFILE\InstallAnywhere"
)
foreach ($dir in $emptyCandidates) {
    Remove-EmptyDir -Path $dir
}

# -------------------------------------------------------------------------
# 7. WINDOWS UPDATE DOWNLOAD CACHE (If Elevated)
# -------------------------------------------------------------------------
if ($isAdmin) {
    Write-Section "Clearing Windows Update Download Cache"
    if (-not $DryRun) {
        Stop-Service -Name "wuauserv" -Force -ErrorAction SilentlyContinue | Out-Null
        Stop-Service -Name "dosvc" -Force -ErrorAction SilentlyContinue | Out-Null
    }
    Remove-SafeItem -Path "$env:WINDIR\SoftwareDistribution\Download"
    Remove-SafeItem -Path "$env:WINDIR\ServiceProfiles\NetworkService\AppData\Local\Microsoft\Windows\DeliveryOptimization\Cache"
    if (-not $DryRun) {
        Start-Service -Name "wuauserv" -ErrorAction SilentlyContinue | Out-Null
        Start-Service -Name "dosvc" -ErrorAction SilentlyContinue | Out-Null
    }
}

# -------------------------------------------------------------------------
# 8. WINDOWS COMPONENT STORE CLEANUP (Optional: -RunDismCleanup)
# -------------------------------------------------------------------------
if ($RunDismCleanup -and $isAdmin) {
    Write-Section "Running DISM Component Store Cleanup"
    if ($DryRun) {
        Write-Host "   -> Dry-run: Would run DISM /Online /Cleanup-Image /StartComponentCleanup" -ForegroundColor DarkGray
    } else {
        DISM.exe /Online /Cleanup-Image /StartComponentCleanup
    }
}

# -------------------------------------------------------------------------
# 9. RECYCLE BIN
# -------------------------------------------------------------------------
if (-not $SkipRecycleBin -and -not $DryRun) {
    Write-Section "Emptying Recycle Bin on Drive C:"
    Clear-RecycleBin -DriveLetter C -Force -Confirm:$false -ErrorAction SilentlyContinue
}

# -------------------------------------------------------------------------
# SUMMARY
# -------------------------------------------------------------------------
$driveCAfter = Get-PSDrive C -PSProvider FileSystem
$finalFree = $driveCAfter.Free

Write-Header "PURGE COMPLETED SUMMARY"
Write-Host "  Files Processed / Purged  : $($script:TotalFilesDeleted)" -ForegroundColor White
Write-Host "  Locked Files Skipped      : $($script:TotalSkippedLocked)" -ForegroundColor White
Write-Host "  Total Space Cleared       : $(Format-Size $script:TotalBytesReclaimed)" -ForegroundColor Green
Write-Host "  Drive C:\ Free Space Now  : $(Format-Size $finalFree)" -ForegroundColor Cyan
Write-Host "====================================================================`n" -ForegroundColor Cyan
