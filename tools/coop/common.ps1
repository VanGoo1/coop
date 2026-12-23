# Shared paths and helpers for the co-op test scripts. Dot-source it: . "$PSScriptRoot\common.ps1"
#
# Workspace layout (see CLAUDE.md in the workspace root):
#   <root>\coop       this repository
#   <root>\game       test copy of the game, version 2.1.2500 (GOG 2025-10-13)
#   <root>\runs       test output, one folder per run (not in git)
$Coop = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$Root = Split-Path $Coop -Parent
$Game = Join-Path $Root 'game'
$Runs = Join-Path $Root 'runs'
# Both the original game and the port write logs, saves and caches here.
$UserDir = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'SpaceRangersHD'

function New-RunDirectory([string]$Name) {
    # Unique even for tests started in the same second (run-net-suite.ps1 -Parallel).
    $base = Join-Path $Runs ((Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + $Name)
    # New-Item looks first and makes the folder after: two scripts in the same moment both got it.
    $mutex = New-Object System.Threading.Mutex($false, 'Local\SrhdCoopRunDirectory')
    try { [void]$mutex.WaitOne() } catch [System.Threading.AbandonedMutexException] { }
    try {
        for ($i = 1; ; $i++) {
            $dir = if ($i -eq 1) { $base } else { "$base$i" }
            try { New-Item -ItemType Directory $dir -ErrorAction Stop | Out-Null; return $dir } catch { if ($i -gt 50) { throw } }
        }
    } finally { $mutex.ReleaseMutex(); $mutex.Dispose() }
}

Add-Type -AssemblyName System.Drawing
if (-not ('CoopWin' -as [type])) {
    Add-Type @'
using System; using System.Runtime.InteropServices;
public static class CoopWin {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
  public delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc f, IntPtr l);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern IntPtr PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  // Largest visible top-level window of a process (FindWindow by class is unreliable here).
  public static IntPtr FindForPid(uint pid) {
    IntPtr found = IntPtr.Zero; int best = 0;
    EnumWindows((h, l) => { uint p; GetWindowThreadProcessId(h, out p);
      if (p == pid && IsWindowVisible(h)) { RECT r; GetWindowRect(h, out r); int a = (r.R - r.L) * (r.B - r.T);
        if (a > best) { best = a; found = h; } } return true; }, IntPtr.Zero);
    return found;
  }
}
'@
}
[CoopWin]::SetProcessDPIAware() | Out-Null

# Screenshot the process window into $Path, then ask it to close (WM_CLOSE). Returns $true if a window was found.
function Close-ProcessWindow([System.Diagnostics.Process]$Process, [string]$Path) {
    $hwnd = [CoopWin]::FindForPid([uint32]$Process.Id)
    if ($hwnd -eq [IntPtr]::Zero) { return $false }
    [CoopWin]::SetForegroundWindow($hwnd) | Out-Null
    Start-Sleep -Milliseconds 800
    $r = New-Object CoopWin+RECT
    [CoopWin]::GetWindowRect($hwnd, [ref]$r) | Out-Null
    $w = $r.R - $r.L; $h = $r.B - $r.T
    if ($Path -and $w -gt 0 -and $h -gt 0) {
        $bmp = New-Object System.Drawing.Bitmap $w, $h
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $g.CopyFromScreen($r.L, $r.T, 0, 0, $bmp.Size)
        $bmp.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
        $g.Dispose(); $bmp.Dispose()
    }
    [CoopWin]::PostMessage($hwnd, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null
    return $true
}

# Wait for exit; kill after $TimeoutMs. Returns the exit code.
function Wait-OrKill([System.Diagnostics.Process]$Process, [int]$TimeoutMs = 15000) {
    if (-not $Process.HasExited -and -not $Process.WaitForExit($TimeoutMs)) {
        Write-Output 'no exit in time; killing'
        Stop-Process -Id $Process.Id -Force -Confirm:$false
        Start-Sleep -Seconds 1
    }
    return $Process.ExitCode
}

# Tests must not leave Documents\SpaceRangersHD behind if it did not exist before.
function Remove-TestUserDir([bool]$ExistedBefore) {
    if (-not $ExistedBefore -and (Test-Path $UserDir)) {
        Remove-Item $UserDir -Recurse -Force -Confirm:$false
    }
}
