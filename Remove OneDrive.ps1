<#
.SYNOPSIS
    Standalone script to uninstall and disable Microsoft OneDrive on Windows 10/11.
.DESCRIPTION
    1. Stops OneDrive processes and runs OneDriveSetup.exe /uninstall (System32/SysWOW64).
    2. Removes OneDrive leftover caches and removes %USERPROFILE%\OneDrive only if empty.
    3. Disables OneDrive via Group Policy (both 64-bit and Wow6432Node) and unpins it
       from the File Explorer navigation pane.
    4. Removes the default-user OneDriveSetup Run hook and OneDrive scheduled tasks.
    5. Leaves WinSxS untouched for OS servicing safety.
.PARAMETER Force
    Skips the interactive confirmation prompt.
.PARAMETER NoPause
    Exits without waiting for a keypress.
#>

param(
    [switch]$Force,
    [switch]$NoPause
)

$ErrorActionPreference = "Continue"

# Self-elevate to Administrator if needed
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Host "[!] Administrator privileges required. Elevating..." -ForegroundColor Yellow
    $argList = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    if ($Force)   { $argList += " -Force" }
    if ($NoPause) { $argList += " -NoPause" }
    Start-Process powershell.exe -ArgumentList $argList -Verb RunAs
    exit
}

Write-Host "====================================================================" -ForegroundColor Cyan
Write-Host "             UNINSTALL & DISABLE MICROSOFT ONEDRIVE                 " -ForegroundColor Cyan
Write-Host "====================================================================" -ForegroundColor Cyan
Write-Host "This will uninstall OneDrive and disable its integration/policies."
Write-Host "Your %USERPROFILE%\OneDrive folder will ONLY be removed if it is empty."

if (-not $Force) {
    $confirm = Read-Host "`nProceed? (Y/N) [Default: N]"
    if (-not $confirm -or $confirm.Trim().ToUpper() -ne "Y") {
        Write-Host "Cancelled." -ForegroundColor Yellow
        exit 0
    }
}

function Set-RegDword {
    param([string]$Path, [string]$Name, [int]$Value)
    if (-not (Test-Path $Path)) {
        New-Item -Path $Path -Force | Out-Null
    }
    Set-ItemProperty -Path $Path -Name $Name -Value $Value -Type DWord -Force
}

# 1. Stop OneDrive process
Write-Host "`n[1/7] Stopping OneDrive processes..." -ForegroundColor Yellow
Get-Process -Name "OneDrive" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 1

# 2. Uninstall OneDrive
Write-Host "[2/7] Running OneDrive uninstaller..." -ForegroundColor Yellow
$uninstalled = $false
foreach ($setup in @(
    "$env:SystemRoot\System32\OneDriveSetup.exe",
    "$env:SystemRoot\SysWOW64\OneDriveSetup.exe"
)) {
    if (Test-Path $setup) {
        Write-Host "  -> Running $setup /uninstall" -ForegroundColor Gray
        Start-Process -FilePath $setup -ArgumentList "/uninstall" -Wait -NoNewWindow -ErrorAction SilentlyContinue
        $uninstalled = $true
    }
}
if (-not $uninstalled) {
    Write-Host "  -> OneDriveSetup.exe not found (already uninstalled or AppX build)." -ForegroundColor DarkGray
}

# 3. Remove OneDrive leftovers (Explorer stopped briefly to release shell extensions)
Write-Host "[3/7] Removing OneDrive leftovers..." -ForegroundColor Yellow
$explorerWasRunning = [bool](Get-Process -Name "explorer" -ErrorAction SilentlyContinue)
if ($explorerWasRunning) {
    Stop-Process -Name "explorer" -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 1
}

try {
    foreach ($dir in @(
        "$env:LOCALAPPDATA\Microsoft\OneDrive",
        "$env:ProgramData\Microsoft OneDrive",
        "$env:SystemDrive\OneDriveTemp"
    )) {
        if (Test-Path -LiteralPath $dir) {
            Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue
            Write-Host "  -> Removed $dir" -ForegroundColor Gray
        }
    }

    $userOneDrive = "$env:USERPROFILE\OneDrive"
    if (Test-Path -LiteralPath $userOneDrive) {
        $remaining = Get-ChildItem -LiteralPath $userOneDrive -Recurse -Force -ErrorAction SilentlyContinue | Measure-Object
        if ($remaining.Count -eq 0) {
            Remove-Item -LiteralPath $userOneDrive -Recurse -Force -ErrorAction SilentlyContinue
            Write-Host "  -> Removed empty folder: $userOneDrive" -ForegroundColor Gray
        } else {
            Write-Host "  [i] Kept $userOneDrive (contains $($remaining.Count) item(s))." -ForegroundColor DarkYellow
        }
    }
} finally {
    # 4. Disable OneDrive via Group Policy (64-bit & 32-bit)
    Write-Host "[4/7] Disabling OneDrive via Group Policy..." -ForegroundColor Yellow
    Set-RegDword "HKLM:\SOFTWARE\Policies\Microsoft\Windows\OneDrive" "DisableFileSyncNGSC" 1
    Set-RegDword "HKLM:\SOFTWARE\Wow6432Node\Policies\Microsoft\Windows\OneDrive" "DisableFileSyncNGSC" 1

    # 5. Unpin OneDrive from File Explorer sidebar
    Write-Host "[5/7] Removing OneDrive from Explorer navigation pane..." -ForegroundColor Yellow
    foreach ($clsidPath in @(
        "Registry::HKEY_CLASSES_ROOT\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}",
        "Registry::HKEY_CLASSES_ROOT\Wow6432Node\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}"
    )) {
        Set-RegDword $clsidPath "System.IsPinnedToNameSpaceTree" 0
    }

    # Restart Explorer promptly if we stopped it
    if ($explorerWasRunning -and -not (Get-Process -Name "explorer" -ErrorAction SilentlyContinue)) {
        Start-Process "explorer.exe"
    }
}

# 6. Remove OneDriveSetup Run hook for new user accounts
Write-Host "[6/7] Removing OneDriveSetup run hook for new users..." -ForegroundColor Yellow
$defaultHive = "C:\Users\Default\NTUSER.DAT"
if (Test-Path -LiteralPath $defaultHive) {
    $hiveLoaded = $false
    try {
        & reg.exe load "HKU\TempDefault" $defaultHive 2>&1 | Out-Null
        if ($LASTEXITCODE -eq 0) {
            $hiveLoaded = $true
            $runKey = "Registry::HKEY_USERS\TempDefault\SOFTWARE\Microsoft\Windows\CurrentVersion\Run"
            if (Test-Path $runKey) {
                Remove-ItemProperty -Path $runKey -Name "OneDriveSetup" -ErrorAction SilentlyContinue
                Write-Host "  -> Cleared Default user OneDriveSetup entry." -ForegroundColor Gray
            }
        }
    } finally {
        if ($hiveLoaded) {
            [gc]::Collect()
            Start-Sleep -Milliseconds 300
            & reg.exe unload "HKU\TempDefault" 2>&1 | Out-Null
        }
    }
}

# 7. Remove Start Menu shortcut and scheduled tasks
Write-Host "[7/7] Removing Start Menu shortcut and scheduled tasks..." -ForegroundColor Yellow
Remove-Item -LiteralPath "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\OneDrive.lnk" -Force -ErrorAction SilentlyContinue
Get-ScheduledTask -TaskPath "\" -TaskName "OneDrive*" -ErrorAction SilentlyContinue |
    Unregister-ScheduledTask -Confirm:$false -ErrorAction SilentlyContinue

Write-Host "`n[DONE] OneDrive has been uninstalled and disabled." -ForegroundColor Green
Write-Host "A sign-out or reboot ensures all Explorer and policy changes take effect." -ForegroundColor Cyan

if (-not $NoPause) {
    Write-Host "`nPress any key to exit..."
    $null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
}
