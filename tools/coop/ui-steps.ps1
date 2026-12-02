#requires -Version 5.1
<#
.SYNOPSIS
Drive the game UI from a save or the main menu: windowed 1024x768, own profile, keys and clicks, a screenshot
after every step (checklist p1-hotseat).
.DESCRIPTION
Each -Keys entry is either SendKeys text (' ' is Space, '{ENTER}') or click:X,Y in the
coordinates of the screenshots (the window rectangle, title bar included). Screenshots and
the profile with rangers-fpc.log go to a new run folder. Documents\SpaceRangersHD is not used.
Without -Load the game opens the main menu. -GameArgs passes more options to the game.
.EXAMPLE
# A two-human probe save: End Turn at the station, OK on the hand-over message, ...
./tools/coop/ui-steps.ps1 -Load day-5.sav -StartWait 40 -Keys 'click:975,768','click:520,463' -Pause 14
.EXAMPLE
# A new game with two humans (checklist p1-hotseat, step C), from the main menu.
./tools/coop/ui-steps.ps1 -GameArgs '--coop-players=2' -Keys 'click:512,300'
#>
param([string]$Load = '', [string[]]$Keys = @(), [int]$Pause = 6, [int]$StartWait = 15, [string[]]$GameArgs = @())
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\common.ps1"
Add-Type -AssemblyName System.Windows.Forms
Add-Type @'
using System; using System.Runtime.InteropServices;
public static class CoopMouse {
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, UIntPtr e);
  public static void Click(int x, int y) {
    SetCursorPos(x, y); System.Threading.Thread.Sleep(150);
    mouse_event(2, 0, 0, 0, UIntPtr.Zero); System.Threading.Thread.Sleep(80);
    mouse_event(4, 0, 0, 0, UIntPtr.Zero);
  }
}
'@
$exe = Join-Path $Coop '.local\win64-x86_64\debug\bin\Rangers.exe'
$run = New-RunDirectory 'ui-hotseat'
$profileDir = Join-Path $run 'profile'
New-Item -ItemType Directory $profileDir | Out-Null
$cfg = [System.IO.File]::ReadAllText((Join-Path $Game 'CFG.TXT'))
# MultiThread=True: the game's threads are not pinned to CPU 0 (the original's default). Without
# CurrentVersion the game takes the profile for a first run and resets MultiThread to False.
$cfg = $cfg.Replace('Window=False', 'Window=True').Replace('VideoMode=0,0', 'VideoMode=1024,768').Replace('MultiThread=False', 'MultiThread=True')
if ($cfg -notmatch '(?m)^CurrentVersion=') { $cfg = $cfg.TrimEnd() + "`r`nCurrentVersion=2.1.2500`r`n" }
[System.IO.File]::WriteAllText((Join-Path $profileDir 'CFG.TXT'), $cfg)
$userBefore = Test-Path $UserDir

function Save-Shot([System.Diagnostics.Process]$p, [string]$name) {
    $hwnd = [CoopWin]::FindForPid([uint32]$p.Id)
    if ($hwnd -eq [IntPtr]::Zero) { "no window for $name"; return }
    [CoopWin]::SetForegroundWindow($hwnd) | Out-Null
    Start-Sleep -Milliseconds 400
    $r = New-Object CoopWin+RECT
    [CoopWin]::GetWindowRect($hwnd, [ref]$r) | Out-Null
    $w = $r.R - $r.L; $h = $r.B - $r.T
    $bmp = New-Object System.Drawing.Bitmap $w, $h
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($r.L, $r.T, 0, 0, $bmp.Size)
    $bmp.Save((Join-Path $run "$name.png"), [System.Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose(); $bmp.Dispose()
}

$gameArguments = @("`"--game-dir=$Game`"", "`"--user-dir=$profileDir`"", '--language=russian') + $GameArgs
if ($Load) { $gameArguments += "`"--load=$((Resolve-Path $Load).Path)`"" }
$p = Start-Process $exe -ArgumentList $gameArguments -WorkingDirectory (Split-Path $exe) -PassThru
try {
    Start-Sleep -Seconds $StartWait
    Save-Shot $p '00-loaded'
    $i = 1
    foreach ($k in $Keys) {
        $hwnd = [CoopWin]::FindForPid([uint32]$p.Id)
        [CoopWin]::SetForegroundWindow($hwnd) | Out-Null
        Start-Sleep -Milliseconds 300
        if ($k -match '^click:(\d+),(\d+)$') {
            # Coordinates in the screenshot (window rectangle).
            $r = New-Object CoopWin+RECT
            [CoopWin]::GetWindowRect($hwnd, [ref]$r) | Out-Null
            [CoopMouse]::Click($r.L + [int]$Matches[1], $r.T + [int]$Matches[2])
        } else {
            [System.Windows.Forms.SendKeys]::SendWait($k)
        }
        Start-Sleep -Seconds $Pause
        $label = ($k -replace '[^A-Za-z]', '')
        if ($label -eq '') { $label = 'space' }
        Save-Shot $p ('{0:D2}-{1}' -f $i, $label)
        $i++
        if ($p.HasExited) { 'game exited'; break }
    }
} finally {
    if (-not $p.HasExited) { Close-ProcessWindow $p $null | Out-Null; "exit code: $(Wait-OrKill $p)" }
    $log = Join-Path $profileDir 'rangers-fpc.log'
    if (Test-Path $log) {
        Get-Content $log -Encoding UTF8 | Select-String 'hotseat|Screen=|WARN|ERROR|exception' | Select-Object -First 40 | ForEach-Object { '  ' + ($_.Line -replace '^\S+ ', '') }
        Get-Content $log -Encoding UTF8 | Select-Object -Last 2 | ForEach-Object { '  ' + $_ }
    }
    Remove-TestUserDir $userBefore
    "run folder: $run"
}
