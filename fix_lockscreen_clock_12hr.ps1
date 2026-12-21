# =====================================================================
# Script: fix_lockscreen_clock_12hr.ps1
# Description: Fixes Windows 11 lock screen / welcome screen clock
#              resetting to 24-hour format (common with en-IN & Insider
#              updates) by syncing 12-hour format to system hives and
#              registering a SYSTEM startup task to keep it persistent.
# =====================================================================

param(
    [switch]$NoPause,
    [switch]$SkipStartupTask
)

$ErrorActionPreference = "Continue"

# Check for Administrator elevation
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Host "[!] Script requires Administrator privileges. Elevating..." -ForegroundColor Yellow
    $argList = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    if ($NoPause) { $argList += " -NoPause" }
    if ($SkipStartupTask) { $argList += " -SkipStartupTask" }
    Start-Process powershell.exe -ArgumentList $argList -Verb RunAs
    exit
}

Write-Host "====================================================================" -ForegroundColor Cyan
Write-Host "       FIXING WINDOWS 11 LOCK SCREEN CLOCK (FORCE 12-HOUR)          " -ForegroundColor Cyan
Write-Host "====================================================================" -ForegroundColor Cyan

# 1. Ensure current user (HKCU) is configured for 12-hour format
Write-Host "`n[1/5] Checking current user (HKCU) time format..." -ForegroundColor Yellow
$hkcuPath = "HKCU:\Control Panel\International"
$hkcuProps = Get-ItemProperty -Path $hkcuPath -ErrorAction Stop

$shortTime = if ($hkcuProps.sShortTime -and $hkcuProps.sShortTime -match "tt" -and $hkcuProps.iTime -eq "0") {
    $hkcuProps.sShortTime
} else {
    "hh:mm tt"
}

$timeFormat = if ($hkcuProps.sTimeFormat -and $hkcuProps.sTimeFormat -match "tt" -and $hkcuProps.iTime -eq "0") {
    $hkcuProps.sTimeFormat
} else {
    "hh:mm:ss tt"
}

$tlZero = if ($shortTime -match "^hh") { "1" } else { "0" }
$s1159  = if ($hkcuProps.s1159) { $hkcuProps.s1159 } else { "AM" }
$s2359  = if ($hkcuProps.s2359) { $hkcuProps.s2359 } else { "PM" }

Set-ItemProperty -Path $hkcuPath -Name "sShortTime"  -Value $shortTime  -Type String
Set-ItemProperty -Path $hkcuPath -Name "sTimeFormat" -Value $timeFormat -Type String
Set-ItemProperty -Path $hkcuPath -Name "iTime"       -Value "0"         -Type String
Set-ItemProperty -Path $hkcuPath -Name "iTLZero"     -Value $tlZero     -Type String
Set-ItemProperty -Path $hkcuPath -Name "s1159"       -Value $s1159      -Type String
Set-ItemProperty -Path $hkcuPath -Name "s2359"       -Value $s2359      -Type String
Write-Host "  -> HKCU set to: Short='$shortTime', Long='$timeFormat', iTime=0" -ForegroundColor Green

# 2. Copy international settings to Welcome Screen & New User Default hive
Write-Host "`n[2/5] Running Copy-UserInternationalSettingsToSystem..." -ForegroundColor Yellow
try {
    Copy-UserInternationalSettingsToSystem -WelcomeScreen $true -NewUser $true -ErrorAction Stop
    Write-Host "  -> Copied regional settings to Welcome Screen and New User profile." -ForegroundColor Green
} catch {
    Write-Host "  [!] Copy-UserInternationalSettingsToSystem warning: $_" -ForegroundColor DarkYellow
}

# 3. Explicitly enforce 12-hour values on system account hives (.DEFAULT, S-1-5-18/19/20)
Write-Host "`n[3/5] Enforcing 12-hour format on system account hives..." -ForegroundColor Yellow
$systemSids = @(".DEFAULT", "S-1-5-18", "S-1-5-19", "S-1-5-20")
foreach ($sid in $systemSids) {
    $regPath = "Registry::HKEY_USERS\$sid\Control Panel\International"
    if (Test-Path $regPath) {
        try {
            Set-ItemProperty -Path $regPath -Name "sShortTime"  -Value $shortTime  -Type String -ErrorAction Stop
            Set-ItemProperty -Path $regPath -Name "sTimeFormat" -Value $timeFormat -Type String -ErrorAction Stop
            Set-ItemProperty -Path $regPath -Name "iTime"       -Value "0"         -Type String -ErrorAction Stop
            Set-ItemProperty -Path $regPath -Name "iTLZero"     -Value $tlZero     -Type String -ErrorAction Stop
            Set-ItemProperty -Path $regPath -Name "s1159"       -Value $s1159      -Type String -ErrorAction Stop
            Set-ItemProperty -Path $regPath -Name "s2359"       -Value $s2359      -Type String -ErrorAction Stop
            Write-Host "  -> Updated $sid" -ForegroundColor Green
        } catch {
            Write-Host "  [!] Could not update ${sid}: $_" -ForegroundColor Red
        }
    }
}

# 4. Broadcast WM_SETTINGCHANGE ("intl") so Windows refreshes regional cache
Write-Host "`n[4/5] Broadcasting international settings change..." -ForegroundColor Yellow
try {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class IntlBroadcast {
    [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Auto)]
    public static extern IntPtr SendMessageTimeout(
        IntPtr hWnd, uint Msg, UIntPtr wParam, string lParam,
        uint fuFlags, uint uTimeout, out UIntPtr lpdwResult);
}
"@ -ErrorAction SilentlyContinue
    $result = [UIntPtr]::Zero
    [void][IntlBroadcast]::SendMessageTimeout([IntPtr]0xffff, 0x001A, [UIntPtr]::Zero, "intl", 0x0002, 5000, [ref]$result)
    Write-Host "  -> Broadcasted WM_SETTINGCHANGE (intl)." -ForegroundColor Green
} catch {
    Write-Host "  [!] Broadcast skipped: $_" -ForegroundColor DarkYellow
}

# 5. Register a SYSTEM startup scheduled task to prevent Windows Updates / sync from resetting it
Write-Host "`n[5/5] Configuring boot-time persistence task..." -ForegroundColor Yellow
$taskName = "WindowsFix_LockScreenClock12Hr"
if (-not $SkipStartupTask) {
    $safeShort  = $shortTime.Replace("'", "''")
    $safeLong   = $timeFormat.Replace("'", "''")
    $safeZero   = $tlZero.Replace("'", "''")
    $safeAm     = $s1159.Replace("'", "''")
    $safePm     = $s2359.Replace("'", "''")

    $enforceScript = @"
foreach (`$sid in @('.DEFAULT','S-1-5-18','S-1-5-19','S-1-5-20')) {
    `$p = "Registry::HKEY_USERS\`$sid\Control Panel\International"
    if (Test-Path `$p) {
        Set-ItemProperty -Path `$p -Name 'sShortTime'  -Value '$safeShort' -Type String -ErrorAction SilentlyContinue
        Set-ItemProperty -Path `$p -Name 'sTimeFormat' -Value '$safeLong'  -Type String -ErrorAction SilentlyContinue
        Set-ItemProperty -Path `$p -Name 'iTime'       -Value '0'          -Type String -ErrorAction SilentlyContinue
        Set-ItemProperty -Path `$p -Name 'iTLZero'     -Value '$safeZero'  -Type String -ErrorAction SilentlyContinue
        Set-ItemProperty -Path `$p -Name 's1159'       -Value '$safeAm'    -Type String -ErrorAction SilentlyContinue
        Set-ItemProperty -Path `$p -Name 's2359'       -Value '$safePm'    -Type String -ErrorAction SilentlyContinue
    }
}
"@
    $encodedCmd = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($enforceScript))

    try {
        $action    = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-NoProfile -NonInteractive -WindowStyle Hidden -EncodedCommand $encodedCmd"
        $trigger   = New-ScheduledTaskTrigger -AtStartup
        $principal = New-ScheduledTaskPrincipal -UserId "NT AUTHORITY\SYSTEM" -LogonType ServiceAccount -RunLevel Highest
        $settings  = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 2)

        Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Description "Keeps Windows lock/welcome screen clock in 12-hour format on boot." -Force | Out-Null
        Write-Host "  -> Registered startup task '$taskName' (runs as SYSTEM at boot)." -ForegroundColor Green
    } catch {
        Write-Host "  [!] Failed to register scheduled task: $_" -ForegroundColor Red
    }
} else {
    Write-Host "  -> Skipped startup task (-SkipStartupTask)." -ForegroundColor DarkYellow
}

# Verification summary
Write-Host "`n====================================================================" -ForegroundColor Cyan
Write-Host "                       VERIFICATION SUMMARY                         " -ForegroundColor Cyan
Write-Host "====================================================================" -ForegroundColor Cyan
foreach ($sid in @("HKCU", ".DEFAULT", "S-1-5-18", "S-1-5-19", "S-1-5-20")) {
    $path = if ($sid -eq "HKCU") { $hkcuPath } else { "Registry::HKEY_USERS\$sid\Control Panel\International" }
    if (Test-Path $path) {
        $v = Get-ItemProperty -Path $path -ErrorAction SilentlyContinue
        Write-Host ("  {0,-10} | sShortTime={1,-10} | sTimeFormat={2,-12} | iTime={3}" -f $sid, $v.sShortTime, $v.sTimeFormat, $v.iTime)
    }
}
Write-Host "`n[DONE] Press Win+L or restart your PC to verify the lock screen clock." -ForegroundColor Green

if (-not $NoPause) {
    Write-Host "`nPress any key to exit..."
    $null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
}
