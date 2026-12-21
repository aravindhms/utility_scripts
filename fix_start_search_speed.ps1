# =====================================================================
# Script: fix_start_search_speed.ps1
# Description: Fixes slow Windows 11 Start Menu search by:
#              1. Enforcing local-only search policies (no web/cloud stalls)
#              2. Disabling SearchIndexer backoff throttling
#              3. Excluding heavy dev/cache/backup folders via Search API
#              4. Clearing bloated SearchHost WebView2 cache (CBS EBWebView)
#              5. Restarting SearchHost & StartMenuExperienceHost cleanly
# =====================================================================

param(
    [switch]$RebuildIndex,
    [switch]$ExcludeOutlook,
    [switch]$NoPause
)

$ErrorActionPreference = "Continue"

# Check for Administrator elevation
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Host "[!] Script requires Administrator privileges. Elevating..." -ForegroundColor Yellow
    $argList = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    if ($RebuildIndex)   { $argList += " -RebuildIndex" }
    if ($ExcludeOutlook) { $argList += " -ExcludeOutlook" }
    if ($NoPause)        { $argList += " -NoPause" }
    Start-Process powershell.exe -ArgumentList $argList -Verb RunAs
    exit
}

Write-Host "====================================================================" -ForegroundColor Cyan
Write-Host "          OPTIMIZING WINDOWS 11 START MENU SEARCH SPEED             " -ForegroundColor Cyan
Write-Host "====================================================================" -ForegroundColor Cyan

# Helper to ensure registry key exists and set DWORD
function Set-RegDword {
    param([string]$Path, [string]$Name, [int]$Value)
    if (-not (Test-Path $Path)) {
        New-Item -Path $Path -Force | Out-Null
    }
    Set-ItemProperty -Path $Path -Name $Name -Value $Value -Type DWord -Force
}

# 1. Enforce local-only Start search policies (prevents WebView2/cloud stalls)
Write-Host "`n[1/5] Enforcing local-only Start Menu search policies..." -ForegroundColor Yellow

$hklmSearchPolicy = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search"
Set-RegDword $hklmSearchPolicy "AllowCortana"                 0
Set-RegDword $hklmSearchPolicy "CortanaConsent"               0
Set-RegDword $hklmSearchPolicy "DisableWebSearch"             1
Set-RegDword $hklmSearchPolicy "ConnectedSearchUseWeb"        0
Set-RegDword $hklmSearchPolicy "AllowCloudSearch"             0
Set-RegDword $hklmSearchPolicy "AllowSearchToUseLocation"     0
Set-RegDword $hklmSearchPolicy "DisableSearchBoxSuggestions"  1
Set-RegDword $hklmSearchPolicy "EnableDynamicContentInWSB"    0

$hkcuExplorerPolicy = "HKCU:\Software\Policies\Microsoft\Windows\Explorer"
Set-RegDword $hkcuExplorerPolicy "DisableSearchBoxSuggestions" 1

$hkcuSearch = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Search"
Set-RegDword $hkcuSearch "BingSearchEnabled"        0
Set-RegDword $hkcuSearch "CortanaConsent"           0
Set-RegDword $hkcuSearch "AllowSearchToUseLocation" 0
Set-RegDword $hkcuSearch "HistoryViewEnabled"       0
Set-RegDword $hkcuSearch "DeviceHistoryEnabled"     0

$hkcuSearchSettings = "HKCU:\Software\Microsoft\Windows\CurrentVersion\SearchSettings"
Set-RegDword $hkcuSearchSettings "IsDynamicSearchBoxEnabled"    0
Set-RegDword $hkcuSearchSettings "IsDeviceSearchHistoryEnabled" 0
Set-RegDword $hkcuSearchSettings "IsAADCloudSearchEnabled"      0
Set-RegDword $hkcuSearchSettings "IsMSACloudSearchEnabled"      0

# Reduce menu show delay from default 400ms to 50ms for snappier shell UI
$desktopKey = "HKCU:\Control Panel\Desktop"
if (Test-Path $desktopKey) {
    Set-ItemProperty -Path $desktopKey -Name "MenuShowDelay" -Value "50" -Type String -Force
}

Write-Host "  -> Web search, cloud suggestions, and location hooks disabled." -ForegroundColor Green

# 2. Disable Windows Search Indexer backoff throttling & verify WSearch service
Write-Host "`n[2/5] Optimizing Windows Search service (WSearch)..." -ForegroundColor Yellow
$gatherKey = "HKLM:\SOFTWARE\Microsoft\Windows Search\Gathering Manager"
Set-RegDword $gatherKey "DisableBackoff" 1

$wsearch = Get-Service -Name "WSearch" -ErrorAction SilentlyContinue
if ($wsearch) {
    if ($wsearch.StartType -eq "Disabled") {
        Set-Service -Name "WSearch" -StartupType Automatic
    }
    if ($wsearch.Status -ne "Running") {
        Start-Service -Name "WSearch" -ErrorAction SilentlyContinue
    }
    Write-Host "  -> WSearch status: $((Get-Service WSearch).Status) (DisableBackoff=1)" -ForegroundColor Green
}

# 3. Exclude heavy dev/cache/backup folders from Search Index using official COM API
Write-Host "`n[3/5] Excluding bloated dev, cache, and backup folders from index..." -ForegroundColor Yellow

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

[ComImport, Guid("AB310581-AC80-11D1-8DF3-00C04FB6EF69"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface ISearchManager {
    void GetIndexerVersionStr([MarshalAs(UnmanagedType.LPWStr)] out string ppszVersionString);
    void GetIndexerVersion(out uint pdwMajor, out uint pdwMinor);
    IntPtr GetParameter([MarshalAs(UnmanagedType.LPWStr)] string pszName);
    void SetParameter([MarshalAs(UnmanagedType.LPWStr)] string pszName, IntPtr pValue);
    [return: MarshalAs(UnmanagedType.LPWStr)] string get_ProxyName();
    [return: MarshalAs(UnmanagedType.LPWStr)] string get_BypassList();
    void SetProxy(int sUseProxy, bool fLocalByPassProxy, uint dwPortNumber, [MarshalAs(UnmanagedType.LPWStr)] string pszProxyName, [MarshalAs(UnmanagedType.LPWStr)] string pszByPassList);
    ISearchCatalogManager GetCatalog([MarshalAs(UnmanagedType.LPWStr)] string pszCatalog);
}

[ComImport, Guid("AB310581-AC80-11D1-8DF3-00C04FB6EF50"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface ISearchCatalogManager {
    [return: MarshalAs(UnmanagedType.LPWStr)] string get_Name();
    IntPtr GetParameter([MarshalAs(UnmanagedType.LPWStr)] string pszName);
    void SetParameter([MarshalAs(UnmanagedType.LPWStr)] string pszName, IntPtr pValue);
    void GetCatalogStatus(out int pStatus, out int pPausedReason);
    void Reset();
    void Reindex();
    void ReindexMatchingURLs([MarshalAs(UnmanagedType.LPWStr)] string pszPattern);
    void ReindexSearchRoot([MarshalAs(UnmanagedType.LPWStr)] string pszRootURL);
    uint get_ConnectTimeout();
    void put_ConnectTimeout(uint dwConnectTimeout);
    uint get_DataTimeout();
    void put_DataTimeout(uint dwDataTimeout);
    int NumberOfItems();
    void NumberOfItemsToIndex(out int plIncrementalCount, out int plNotificationQueue, out int plHighPriorityQueue);
    [return: MarshalAs(UnmanagedType.LPWStr)] string URLBeingIndexed();
    uint GetURLIndexingState([MarshalAs(UnmanagedType.LPWStr)] string pszURL);
    IntPtr GetPersistentItemsChangedSink();
    void RegisterViewForNotification([MarshalAs(UnmanagedType.LPWStr)] string pszView, IntPtr pViewChangedSink, out uint pdwCookie);
    void GetItemsChangedSink(IntPtr pISearchNotifyInlineSite, ref Guid riid, out IntPtr ppv, out Guid pGUIDCatalogResetSignature, out Guid pGUIDCheckPointSignature, out uint pdwLastCheckPointNumber);
    void UnregisterViewForNotification(uint dwCookie);
    void SetExtensionClsid([MarshalAs(UnmanagedType.LPWStr)] string pszExtension, ref Guid pClsid);
    void GetExtensionClsid([MarshalAs(UnmanagedType.LPWStr)] string pszExtension, out Guid pClsid);
    void GetQueryHelper(out IntPtr ppSearchQueryHelper);
    bool get_DiacriticSensitivity();
    void put_DiacriticSensitivity(bool fDiacriticSensitivity);
    ISearchCrawlScopeManager GetCrawlScopeManager();
}

[ComImport, Guid("AB310581-AC80-11D1-8DF3-00C04FB6EF55"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface ISearchCrawlScopeManager {
    void AddDefaultScopeRule([MarshalAs(UnmanagedType.LPWStr)] string pszURL, bool fInclude, uint fFollowFlags);
    void AddRoot(IntPtr pSearchRoot);
    void RemoveRoot([MarshalAs(UnmanagedType.LPWStr)] string pszURL);
    IntPtr EnumerateRoots();
    void AddHierarchicalScope([MarshalAs(UnmanagedType.LPWStr)] string pszURL, bool fInclude, bool fDefault, bool fOverrideChildren);
    void AddUserScopeRule([MarshalAs(UnmanagedType.LPWStr)] string pszURL, bool fInclude, bool fOverrideChildren, uint fFollowFlags);
    void RemoveScopeRule([MarshalAs(UnmanagedType.LPWStr)] string pszRule);
    IntPtr EnumerateScopeRules();
    [return: MarshalAs(UnmanagedType.Bool)] bool HasParentScopeRule([MarshalAs(UnmanagedType.LPWStr)] string pszURL);
    [return: MarshalAs(UnmanagedType.Bool)] bool IncludedInCrawlScope([MarshalAs(UnmanagedType.LPWStr)] string pszURL);
    void IncludedInCrawlScopeEx([MarshalAs(UnmanagedType.LPWStr)] string pszURL, out int pfIsIncluded, out int pReason);
    void RevertToDefaultScopes();
    void SaveAll();
    void GetParentScopeVersionId([MarshalAs(UnmanagedType.LPWStr)] string pszURL, out int plScopeId);
    void RemoveDefaultScopeRule([MarshalAs(UnmanagedType.LPWStr)] string pszURL);
}

public class SearchIndexOptimizer {
    public static ISearchCatalogManager GetSystemCatalog() {
        var t = Type.GetTypeFromCLSID(new Guid("7D096C5F-AC08-4F1F-BEB7-5C22C517CE39"));
        var mgr = (ISearchManager)Activator.CreateInstance(t);
        return mgr.GetCatalog("SystemIndex");
    }

    public static bool ExcludeUrl(ISearchCrawlScopeManager csm, string url) {
        int isIncluded = 0;
        int reason = 0;
        csm.IncludedInCrawlScopeEx(url, out isIncluded, out reason);
        if (isIncluded != 0) {
            csm.AddUserScopeRule(url, false, true, 0);
            return true;
        }
        return false;
    }
}
"@ -ErrorAction Stop

try {
    $cat = [SearchIndexOptimizer]::GetSystemCatalog()
    $beforeCount = $cat.NumberOfItems()
    $csm = $cat.GetCrawlScopeManager()

    $pathsToExclude = [System.Collections.Generic.List[string]]::new()

    # Known non-search bloat paths under user & public profiles
    $staticCandidates = @(
        "$env:USERPROFILE\Apple\MobileSync\Backup",
        "$env:USERPROFILE\Pictures\LightCraft Library\thumbs",
        "C:\Users\Public\MiniTool GA Uploader\WebView2Cache"
    )
    foreach ($p in $staticCandidates) {
        if (Test-Path $p) { $pathsToExclude.Add($p) }
    }

    # BCU Backup folders in Documents
    Get-ChildItem "$env:USERPROFILE\Documents" -Directory -Filter "BCU Backup*" -ErrorAction SilentlyContinue |
        ForEach-Object { $pathsToExclude.Add($_.FullName) }

    # Heavy dev/build/cache folders inside indexed user libraries
    $noiseNames = @("node_modules", ".git", "dist", "build", "target", "venv", ".venv", "__pycache__", "EBWebView", "Code Cache")
    foreach ($root in @("$env:USERPROFILE\Documents", "$env:USERPROFILE\Desktop", "$env:USERPROFILE\Downloads")) {
        if (Test-Path $root) {
            Get-ChildItem $root -Directory -Recurse -Depth 4 -Force -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -in $noiseNames } |
                ForEach-Object { $pathsToExclude.Add($_.FullName) }
        }
    }

    $addedCount = 0
    foreach ($dir in ($pathsToExclude | Select-Object -Unique)) {
        $norm = $dir.TrimEnd('\') + '\'
        $url = "file:///$norm"
        if ([SearchIndexOptimizer]::ExcludeUrl($csm, $url)) {
            Write-Host "  -> Excluded: $dir" -ForegroundColor Gray
            $addedCount++
        }
    }

    if ($ExcludeOutlook) {
        $sid = ([Security.Principal.WindowsIdentity]::GetCurrent()).User.Value
        $mapiUrl = "mapi16://{$sid}/"
        if ([SearchIndexOptimizer]::ExcludeUrl($csm, $mapiUrl)) {
            Write-Host "  -> Excluded Outlook MAPI store ($mapiUrl)" -ForegroundColor Gray
            $addedCount++
        }
    }

    if ($addedCount -gt 0 -or $RebuildIndex) {
        $csm.SaveAll()
        Write-Host "  -> Saved $addedCount new exclusion rule(s)." -ForegroundColor Green
    } else {
        Write-Host "  -> All target bloat paths are already excluded." -ForegroundColor Green
    }

    if ($RebuildIndex) {
        Write-Host "  -> Resetting and rebuilding clean Search Index..." -ForegroundColor Yellow
        $cat.Reset()
    }
    $afterCount = $cat.NumberOfItems()
    Write-Host "  -> Indexed items: $beforeCount -> $afterCount" -ForegroundColor Cyan
} catch {
    Write-Host "  [!] CrawlScope optimization warning: $_" -ForegroundColor DarkYellow
}

# 4. Clear SearchHost WebView2 cache (Client.CBS EBWebView) & restart Search processes
Write-Host "`n[4/5] Clearing SearchHost WebView2 cache & restarting Start/Search UI..." -ForegroundColor Yellow

# Stop only WebView2 processes owned by Client.CBS (SearchHost)
Get-CimInstance Win32_Process -Filter "Name='msedgewebview2.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like "*MicrosoftWindows.Client.CBS_cw5n1h2txyewy*" } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

Stop-Process -Name "SearchHost" -Force -ErrorAction SilentlyContinue
Stop-Process -Name "StartMenuExperienceHost" -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 800

$cbsPkg = "$env:LOCALAPPDATA\Packages\MicrosoftWindows.Client.CBS_cw5n1h2txyewy"
foreach ($sub in @("LocalState\EBWebView", "TempState")) {
    $target = Join-Path $cbsPkg $sub
    if (Test-Path $target) {
        try {
            Remove-Item -Path "$target\*" -Recurse -Force -ErrorAction SilentlyContinue
            Write-Host "  -> Cleared $sub" -ForegroundColor Green
        } catch {
            Write-Host "  [!] Partial clear on ${sub}: $_" -ForegroundColor DarkYellow
        }
    }
}

# 5. Benchmark local search query latency
Write-Host "`n[5/5] Verifying Search Index responsiveness..." -ForegroundColor Yellow
try {
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $conn = New-Object -ComObject ADODB.Connection
    $conn.Open("Provider=Search.CollatorDSO;Extended Properties='Application=Windows';")
    $rs = $conn.Execute("SELECT TOP 15 System.ItemName, System.ItemPathDisplay FROM SYSTEMINDEX WHERE System.ItemName LIKE '%notepad%'")
    $rows = 0
    while (-not $rs.EOF) { $rows++; $rs.MoveNext() }
    $sw.Stop()
    $rs.Close()
    $conn.Close()
    Write-Host ("  -> Query test ('notepad'): $rows results in $($sw.ElapsedMilliseconds) ms" ) -ForegroundColor Green
} catch {
    Write-Host "  [!] Query benchmark skipped (index may still be resetting): $_" -ForegroundColor DarkYellow
}

Write-Host "`n[DONE] Start Menu Search optimizations applied!" -ForegroundColor Green
Write-Host "Press the Windows key and test typing in Start Search (a sign-out/reboot ensures all HKLM policy flags take full effect)." -ForegroundColor Cyan

if (-not $NoPause) {
    Write-Host "`nPress any key to exit..."
    $null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
}
