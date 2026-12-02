#requires -Version 5.1
<#
.SYNOPSIS
Two copies of the port side by side on one PC, each with its own profile (checklist p0-window).
.DESCRIPTION
Creates two profiles (A and B) inside a new run folder. Each gets its own CFG.TXT: windowed,
1024x768, placed side by side with OverrideWindowPosition; B has sound and music off. Both
copies start with --user-dir, so saves, settings, logs and the instance lock stay apart and
Documents\SpaceRangersHD is not touched. Without -Interactive the script waits, takes one
screenshot of both windows without changing focus, checks that the windows do not overlap,
closes both and prints a summary of each log.
.EXAMPLE
./tools/coop/run-two.ps1                          # both to the main menu, 30 s, auto-close
./tools/coop/run-two.ps1 -Load path\to\file.sav   # both open the same save
./tools/coop/run-two.ps1 -Interactive             # play both yourself; logs are kept in the run folder
#>
param([int]$WaitSeconds = 30, [switch]$Release, [switch]$Interactive, [string]$Load,
      [int]$Width = 1024, [int]$Height = 768)
. "$PSScriptRoot\common.ps1"
$flavor = if ($Release) { 'release' } else { 'debug' }
$exe = Join-Path $Coop ".local\win64-x86_64\$flavor\bin\Rangers.exe"
if (-not (Test-Path $exe)) { throw "Not built: $exe (python tools/build.py$(if ($Release) { ' --release' }))" }
if ($Load) {
    if (-not (Test-Path $Load)) { throw "No save file: $Load" }
    $Load = (Resolve-Path $Load).Path
}
$run = New-RunDirectory 'two'

# The game config with the lines this test needs replaced or added.
function New-Profile([string]$Name, [int]$X, [int]$Y, [bool]$Muted) {
    $dir = Join-Path $run $Name
    New-Item -ItemType Directory $dir | Out-Null
    # MultiThread=True: otherwise each copy pins itself to CPU 0 (the original's default), and
    # the two copies share one core; the game itself runs the same either way. Without
    # CurrentVersion the game takes the profile for a first run and resets MultiThread to False.
    $set = [ordered]@{ Window = 'True'; VideoMode = "$Width,$Height"; OverrideWindowPosition = "$X,$Y"
                       MultiThread = 'True'; CurrentVersion = '2.1.2500' }
    if ($Muted) { $set.Sound = 'False'; $set.Music = 'False' }
    $lines = [System.Collections.Generic.List[string]](Get-Content (Join-Path $Game 'CFG.TXT'))
    foreach ($key in $set.Keys) {
        $i = $lines.FindIndex({ param($l) $l -like "$key=*" })
        if ($i -ge 0) { $lines[$i] = "$key=$($set[$key])" } else { $lines.Add("$key=$($set[$key])") }
    }
    [System.IO.File]::WriteAllLines((Join-Path $dir 'CFG.TXT'), $lines)
    return $dir
}

# Side by side on the primary screen, B right of A.
Add-Type -AssemblyName System.Windows.Forms
$area = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
$gap = 16
$xA = $area.Left + $gap
$xB = $xA + $Width + $gap
$y = $area.Top + 40
if ($xB + $Width -gt $area.Right) { Write-Warning "Screen is $($area.Width) px wide; the windows will overlap" }
$profiles = [ordered]@{ A = (New-Profile 'A' $xA $y $false); B = (New-Profile 'B' $xB $y $true) }

$procs = [ordered]@{}
foreach ($name in $profiles.Keys) {
    $gameArgs = @("`"--game-dir=$Game`"", "`"--user-dir=$($profiles[$name])`"")
    if ($Load) { $gameArgs += "`"--load=$Load`"" }
    $procs[$name] = Start-Process -FilePath $exe -ArgumentList $gameArgs -WorkingDirectory (Split-Path $exe) -PassThru
    Start-Sleep -Seconds 2   # let the first window appear first
}

if ($Interactive) {
    foreach ($p in $procs.Values) { $p.WaitForExit() }
} else {
    Start-Sleep -Seconds $WaitSeconds
    $rects = @{}
    foreach ($name in $procs.Keys) {
        $p = $procs[$name]; $p.Refresh()
        $hwnd = [CoopWin]::FindForPid([uint32]$p.Id)
        if ($p.HasExited -or $hwnd -eq [IntPtr]::Zero) { "${name}: not running or no window"; continue }
        $r = New-Object CoopWin+RECT
        [CoopWin]::GetWindowRect($hwnd, [ref]$r) | Out-Null
        $rects[$name] = $r
        "${name}: alive, window at $($r.L),$($r.T) size $($r.R - $r.L)x$($r.B - $r.T)"
    }
    if ($rects.Count -eq 2) {
        $a = $rects.A; $b = $rects.B
        $overlap = ($a.L -lt $b.R) -and ($b.L -lt $a.R) -and ($a.T -lt $b.B) -and ($b.T -lt $a.B)
        "windows overlap: $overlap"
        # One screenshot of the area covering both windows, focus untouched.
        $l = [Math]::Min($a.L, $b.L); $t = [Math]::Min($a.T, $b.T)
        $w = [Math]::Max($a.R, $b.R) - $l; $h = [Math]::Max($a.B, $b.B) - $t
        $bmp = New-Object System.Drawing.Bitmap $w, $h
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $g.CopyFromScreen($l, $t, 0, 0, $bmp.Size)
        $bmp.Save((Join-Path $run 'both.png'), [System.Drawing.Imaging.ImageFormat]::Png)
        $g.Dispose(); $bmp.Dispose()
    }
    foreach ($name in $procs.Keys) {
        $p = $procs[$name]
        if (-not $p.HasExited) {
            $hwnd = [CoopWin]::FindForPid([uint32]$p.Id)
            if ($hwnd -ne [IntPtr]::Zero) { [CoopWin]::PostMessage($hwnd, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null }
        }
    }
    foreach ($name in $procs.Keys) { "${name} exit code: $(Wait-OrKill $procs[$name])" }
}

foreach ($name in $profiles.Keys) {
    $log = Join-Path $profiles[$name] 'rangers-fpc.log'
    if (-not (Test-Path $log)) { "${name}: no rangers-fpc.log"; continue }
    $lines = Get-Content $log -Encoding UTF8
    "--- ${name}:"
    $lines | Select-String 'warn|error|exception|fail|Screen=|Session ended' | Select-Object -Last 8 | ForEach-Object { '  ' + $_.Line }
}
"run folder: $run"
