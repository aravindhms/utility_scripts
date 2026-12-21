# =====================================================================
# Script: remove_insider_watermark.ps1
# Description: Dynamically removes Windows Insider / Evaluation desktop watermark
#              by locating and patching CDesktopWatermark::s_DesktopBuildPaint
#              directly in memory. No external dependencies, no hardcoded RVAs.
# =====================================================================

$ErrorActionPreference = "SilentlyContinue"

Add-Type -TypeDefinition @"
using System;
using System.IO;
using System.Diagnostics;
using System.Threading;
using System.Runtime.InteropServices;

public class DynamicWatermarkRemover {
    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern IntPtr OpenProcess(uint dwDesiredAccess, bool bInheritHandle, int dwProcessId);

    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool WriteProcessMemory(IntPtr hProcess, IntPtr lpBaseAddress, byte[] lpBuffer, int nSize, out IntPtr lpNumberOfBytesWritten);

    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool CloseHandle(IntPtr hObject);

    [DllImport("user32.dll", CharSet = CharSet.Auto)]
    public static extern int SystemParametersInfo(int uAction, int uParam, string lpvParam, int fuWinIni);

    [DllImport("shell32.dll")]
    public static extern void SHChangeNotify(int wEventId, uint uFlags, IntPtr dwItem1, IntPtr dwItem2);

    public const uint PROCESS_VM_OPERATION = 0x0008;
    public const uint PROCESS_VM_WRITE = 0x0020;
    public const int SPI_SETDESKWALLPAPER = 20;
    public const int SPIF_SENDCHANGE = 0x02;

    public static int FindWatermarkFunctionRVA() {
        try {
            string shell32Path = Path.Combine(Environment.SystemDirectory, "shell32.dll");
            byte[] data = File.ReadAllBytes(shell32Path);

            int e_lfanew = BitConverter.ToInt32(data, 0x3C);
            int optHdr = e_lfanew + 24;
            int didatRva = BitConverter.ToInt32(data, optHdr + 216);

            int brandingIatRva = 0;
            int currDescRva = didatRva;

            while (true) {
                int dllNameRva = BitConverter.ToInt32(data, currDescRva + 4);
                if (dllNameRva == 0) break;

                int iatRva = BitConverter.ToInt32(data, currDescRva + 12);
                int intRva = BitConverter.ToInt32(data, currDescRva + 16);

                int end = dllNameRva;
                while (end < data.Length && data[end] != 0) end++;
                string dllName = System.Text.Encoding.ASCII.GetString(data, dllNameRva, end - dllNameRva);

                if (dllName.ToLower().Contains("winbrand")) {
                    int slot = 0;
                    while (true) {
                        long intEntry = BitConverter.ToInt64(data, intRva + slot * 8);
                        if (intEntry == 0) break;
                        if ((intEntry & (1L << 63)) == 0) {
                            int nameRva = (int)(intEntry + 2);
                            int nameEnd = nameRva;
                            while (nameEnd < data.Length && data[nameEnd] != 0) nameEnd++;
                            string funcName = System.Text.Encoding.ASCII.GetString(data, nameRva, nameEnd - nameRva);
                            if (funcName == "BrandingLoadStringForEdition") {
                                brandingIatRva = iatRva + slot * 8;
                                break;
                            }
                        }
                        slot++;
                    }
                    break;
                }
                currDescRva += 32;
            }

            if (brandingIatRva == 0) return 0;

            int callSite = 0;
            int scanLimit = Math.Min(data.Length - 4, 0x650000);
            for (int offset = 0x1000; offset < scanLimit; offset++) {
                int disp = BitConverter.ToInt32(data, offset);
                if (disp == (brandingIatRva - (offset + 4))) {
                    if (offset >= 3 && data[offset - 3] == 0x48 && data[offset - 2] == 0xFF && data[offset - 1] == 0x15) {
                        callSite = offset - 3;
                        break;
                    }
                    if (offset >= 2 && data[offset - 2] == 0xFF && data[offset - 1] == 0x15) {
                        callSite = offset - 2;
                        break;
                    }
                }
            }

            if (callSite == 0) return 0;

            for (int i = callSite; i > callSite - 0x1000 && i >= 4; i--) {
                if (data[i - 4] == 0xCC && data[i - 3] == 0xCC && data[i - 2] == 0xCC && data[i - 1] == 0xCC) {
                    return i;
                }
            }
        } catch {}
        return 0;
    }

    public static bool ApplyPatch() {
        int rva = FindWatermarkFunctionRVA();
        if (rva == 0) return false;

        // Ensure explorer is running (retry up to 15 times on fresh startup)
        Process[] procs = Process.GetProcessesByName("explorer");
        int retries = 0;
        while (procs.Length == 0 && retries < 15) {
            Thread.Sleep(1000);
            procs = Process.GetProcessesByName("explorer");
            retries++;
        }

        if (procs.Length == 0) return false;

        byte[] retOpcode = new byte[] { 0xC3 };
        bool anyPatched = false;

        foreach (Process proc in procs) {
            try {
                IntPtr shell32Base = IntPtr.Zero;
                foreach (ProcessModule mod in proc.Modules) {
                    if (mod.ModuleName.Equals("shell32.dll", StringComparison.OrdinalIgnoreCase)) {
                        shell32Base = mod.BaseAddress;
                        break;
                    }
                }
                if (shell32Base == IntPtr.Zero) continue;

                IntPtr target = new IntPtr(shell32Base.ToInt64() + rva);
                IntPtr hProcess = OpenProcess(PROCESS_VM_OPERATION | PROCESS_VM_WRITE, false, proc.Id);
                if (hProcess == IntPtr.Zero) continue;

                IntPtr written;
                if (WriteProcessMemory(hProcess, target, retOpcode, 1, out written)) {
                    anyPatched = true;
                }
                CloseHandle(hProcess);
            } catch {}
        }

        if (anyPatched) {
            SystemParametersInfo(SPI_SETDESKWALLPAPER, 0, null, SPIF_SENDCHANGE);
            SHChangeNotify(0x08000000, 0, IntPtr.Zero, IntPtr.Zero);
        }

        return anyPatched;
    }
}
"@ -ErrorAction SilentlyContinue

$result = [DynamicWatermarkRemover]::ApplyPatch()
if ($result) {
    Write-Host "Desktop watermark disabled successfully." -ForegroundColor Green
} else {
    Write-Host "Failed to apply watermark patch." -ForegroundColor Red
}
