# Check for Administrator elevation
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Host "[!] Script requires Administrator privileges. Elevating..." -ForegroundColor Yellow
    Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`"" -Verb RunAs
    exit
}

Write-Host "====================================================================" -ForegroundColor Cyan
Write-Host "       RESTORING SYSTEM-MANAGED (AUTOMATIC) PAGEFILE                " -ForegroundColor Cyan
Write-Host "====================================================================" -ForegroundColor Cyan

try {
    $regPath = "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management"

    # 1. Remove any stale custom Win32_PageFileSetting entries (e.g. D:\pagefile.sys)
    Write-Host "`n[1/3] Clearing custom pagefile entries..." -ForegroundColor Yellow
    $existingSettings = Get-CimInstance Win32_PageFileSetting -ErrorAction SilentlyContinue
    foreach ($setting in $existingSettings) {
        Remove-CimInstance -CimInstance $setting -ErrorAction SilentlyContinue
    }

    # 2. Enable Automatic Managed Pagefile via WMI/CIM
    Write-Host "[2/3] Enabling automatic pagefile management..." -ForegroundColor Yellow
    $cs = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
    $cs.AutomaticManagedPagefile = $true
    Set-CimInstance -CimInstance $cs -ErrorAction Stop

    # 3. Verify PagingFiles registry entry is set to system-managed (?\pagefile.sys)
    Write-Host "[3/3] Verifying system virtual memory configuration..." -ForegroundColor Yellow
    $currentPaging = (Get-ItemProperty -Path $regPath -Name "PagingFiles" -ErrorAction SilentlyContinue).PagingFiles
    if (-not $currentPaging -or ($currentPaging -join ",") -ne "?\pagefile.sys") {
        Set-ItemProperty -Path $regPath -Name "PagingFiles" -Value @("?\pagefile.sys") -Type MultiString -ErrorAction Stop
    }

    $verifiedCs = Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue
    $verifiedPaging = (Get-ItemProperty -Path $regPath -Name "PagingFiles" -ErrorAction SilentlyContinue).PagingFiles

    Write-Host "`n[SUCCESS] System-managed pagefile configuration applied!" -ForegroundColor Green
    Write-Host "--------------------------------------------------------------------"
    Write-Host "  AutomaticManagedPagefile : $($verifiedCs.AutomaticManagedPagefile)"
    Write-Host "  PagingFiles              : $($verifiedPaging -join ', ')"
    Write-Host "--------------------------------------------------------------------"
    Write-Host "NOTE: Please restart your PC so Windows creates and mounts pagefile.sys.`n" -ForegroundColor Cyan
} catch {
    Write-Host "`n[ERROR] Failed to configure pagefile: $_" -ForegroundColor Red
}

Write-Host "Press any key to exit..."
$null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
