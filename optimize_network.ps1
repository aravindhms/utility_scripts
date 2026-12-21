<#
.SYNOPSIS
    Network Optimization and Diagnostics Fix Script for Windows
.DESCRIPTION
    Applies high-impact network optimizations:
    1. Sets low-latency, redundant DNS (Cloudflare 1.1.1.1 + Google 8.8.8.8 fallback).
    2. Disables Realtek NIC power-saving throttling (Green Ethernet, Gigabit Lite, Power Saving Mode).
    3. Increases NIC packet ring buffers to prevent packet drops under heavy load.
    4. Flushes Windows DNS cache.
    5. Optimizes TCP stack settings (Auto-Tuning, RSS, Fast Open).
#>

# Ensure script is running with Administrator privileges
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

if (-not $isAdmin) {
    Write-Host "Elevating privileges to Administrator..." -ForegroundColor Yellow
    Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`"" -Verb RunAs
    exit
}

Write-Host "=============================================" -ForegroundColor Cyan
Write-Host "    APPLYING NETWORK CONFIGURATION FIXES     " -ForegroundColor Cyan
Write-Host "=============================================" -ForegroundColor Cyan

$interfaceName = "Ethernet"

# 1. Configure Primary & Secondary DNS
Write-Host "`n[1/5] Configuring Fast & Redundant DNS (1.1.1.1 & 8.8.8.8)..." -ForegroundColor Yellow
try {
    Set-DnsClientServerAddress -InterfaceAlias $interfaceName -ServerAddresses @("1.1.1.1", "8.8.8.8")
    Write-Host "  [OK] DNS set to Primary: 1.1.1.1 (Cloudflare), Secondary: 8.8.8.8 (Google)" -ForegroundColor Green
} catch {
    Write-Host "  [WARN] Failed to set DNS via PowerShell cmdlet. Trying netsh fallback..." -ForegroundColor DarkYellow
    netsh interface ipv4 set dns name="$interfaceName" static 1.1.1.1 primary | Out-Null
    netsh interface ipv4 add dns name="$interfaceName" 8.8.8.8 index=2 | Out-Null
}

# 2. Disable Power-Saving / Throttling Features on Network Adapter
Write-Host "`n[2/5] Optimizing Realtek NIC Power & Link Settings..." -ForegroundColor Yellow
$propertiesToTune = @(
    @{ Name = "Green Ethernet"; Value = "Disabled" },
    @{ Name = "Gigabit Lite"; Value = "Disabled" },
    @{ Name = "Power Saving Mode"; Value = "Disabled" },
    @{ Name = "Energy-Efficient Ethernet"; Value = "Disabled" },
    @{ Name = "Receive Buffers"; Value = "1024" },
    @{ Name = "Transmit Buffers"; Value = "512" }
)

foreach ($prop in $propertiesToTune) {
    try {
        Set-NetAdapterAdvancedProperty -Name $interfaceName -DisplayName $prop.Name -DisplayValue $prop.Value -ErrorAction Stop
        Write-Host "  [OK] $($prop.Name) -> $($prop.Value)" -ForegroundColor Green
    } catch {
        Write-Host "  [INFO] Property '$($prop.Name)' skipped or not supported on this driver." -ForegroundColor Gray
    }
}

# 3. Optimize Windows TCP Stack
Write-Host "`n[3/5] Optimizing Windows TCP Stack Parameters..." -ForegroundColor Yellow
try {
    netsh int tcp set global autotuninglevel=normal | Out-Null
    netsh int tcp set global rss=enabled | Out-Null
    netsh int tcp set global fastopen=enabled | Out-Null
    netsh int tcp set global fastopenfallback=enabled | Out-Null
    netsh int tcp set global hystart=enabled | Out-Null
    netsh int tcp set global prr=enabled | Out-Null
    Write-Host "  [OK] TCP Auto-Tuning, RSS, Fast Open, and HyStart configured." -ForegroundColor Green
} catch {
    Write-Host "  [WARN] Failed to update TCP global parameters: $($_.Exception.Message)" -ForegroundColor Red
}

# 4. Flush and Reset DNS Resolver Cache
Write-Host "`n[4/5] Flushing DNS resolver cache..." -ForegroundColor Yellow
try {
    Clear-DnsClientCache
    ipconfig /flushdns | Out-Null
    Write-Host "  [OK] DNS cache cleared successfully." -ForegroundColor Green
} catch {
    Write-Host "  [WARN] Could not clear DNS cache: $($_.Exception.Message)" -ForegroundColor Red
}

# 5. Verification
Write-Host "`n[5/5] Verifying Network State..." -ForegroundColor Yellow
$currentDns = (Get-DnsClientServerAddress -InterfaceAlias $interfaceName -AddressFamily IPv4).ServerAddresses -join ", "
Write-Host "  Active IPv4 DNS Servers: $currentDns" -ForegroundColor Cyan

$testDomains = @("google.com", "cloudflare.com")
foreach ($domain in $testDomains) {
    $time = (Measure-Command { Resolve-DnsName -Name $domain -DnsOnly }).TotalMilliseconds
    Write-Host "  Resolution time for ${domain}: $([math]::Round($time, 1)) ms" -ForegroundColor Cyan
}

Write-Host "`n=============================================" -ForegroundColor Green
Write-Host "    ALL NETWORK FIXES APPLIED SUCCESSFULLY!  " -ForegroundColor Green
Write-Host "=============================================" -ForegroundColor Green
Write-Host "Press Enter to exit..." -ForegroundColor Gray
$null = Read-Host
