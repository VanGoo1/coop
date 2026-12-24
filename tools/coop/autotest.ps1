#requires -Version 5.1
<#
.SYNOPSIS
Run a co-op autotest script (source/game/CoopAutotest.pas) against the real UI, without the
real mouse, keyboard or a visible window.
.DESCRIPTION
The game runs with its own profile in a new run folder, windowed 1024x768 (-VideoMode '1920,1080': another size). By default SDL
uses the dummy video and audio drivers and the software renderer, so nothing appears on
screen and the user's mouse and keyboard are never touched; -Visible shows the window
(input still comes only from the script). Screenshots from the script's "shot" commands
land in <run>\shots. Exit code: 0 passed, 3 failed, 4 the game closed early, 5 timeout.
Documents\SpaceRangersHD is not used.
.EXAMPLE
./tools/coop/autotest.ps1 -Script tools/coop/autotest/smoke.txt
.EXAMPLE
./tools/coop/autotest.ps1 -Script tools/coop/autotest/separate.txt -GameArgs '--coop-players=2'
#>
param([Parameter(Mandatory = $true)][string]$Script, [string]$Load = '', [string[]]$GameArgs = @(),
      [switch]$Visible, [int]$TimeoutSeconds = 900, [string]$Language = 'russian',
      [string]$VideoMode = '1024,768', [string]$Exe = '')
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\common.ps1"
$exe = if ($Exe) { (Resolve-Path $Exe).Path } else { Join-Path $Coop '.local\win64-x86_64\debug\bin\Rangers.exe' }
if (-not (Test-Path $exe)) { throw "Not built: $exe" }
if (-not (Test-Path $Script)) { throw "No script: $Script" }
$run = New-RunDirectory ('autotest-' + [IO.Path]::GetFileNameWithoutExtension($Script))
$profileDir = Join-Path $run 'profile'
New-Item -ItemType Directory $profileDir | Out-Null
Copy-Item $Script (Join-Path $run 'script.txt')
$cfg = [System.IO.File]::ReadAllText((Join-Path $Game 'CFG.TXT'))
# MultiThread=True: the game's threads are not pinned to CPU 0 (the original's default). Without
# CurrentVersion the game takes the profile for a first run and resets MultiThread to False.
$cfg = $cfg.Replace('Window=False', 'Window=True').Replace('VideoMode=0,0', "VideoMode=$VideoMode").Replace('MultiThread=False', 'MultiThread=True')
if ($cfg -notmatch '(?m)^CurrentVersion=') { $cfg = $cfg.TrimEnd() + "`r`nCurrentVersion=2.1.2500`r`n" }
[System.IO.File]::WriteAllText((Join-Path $profileDir 'CFG.TXT'), $cfg)
$userBefore = Test-Path $UserDir

$argList = @("`"--game-dir=$Game`"", "`"--user-dir=$profileDir`"", "--language=$Language",
             "`"--coop-autotest=$((Resolve-Path $Script).Path)`"") + $GameArgs
if ($Load) { $argList += "`"--load=$((Resolve-Path $Load).Path)`"" }
$saved = @{}
if (-not $Visible) {
    foreach ($pair in @(@('SDL_VIDEODRIVER', 'dummy'), @('SDL_AUDIODRIVER', 'dummy'), @('SDL_RENDER_DRIVER', 'software'))) {
        $saved[$pair[0]] = [Environment]::GetEnvironmentVariable($pair[0])
        [Environment]::SetEnvironmentVariable($pair[0], $pair[1])
    }
}
try {
    $p = Start-Process $exe -ArgumentList $argList -WorkingDirectory (Split-Path $exe) -PassThru
} finally {
    foreach ($k in $saved.Keys) { [Environment]::SetEnvironmentVariable($k, $saved[$k]) }
}
$code = 5
if ($p.WaitForExit($TimeoutSeconds * 1000)) { $code = $p.ExitCode }
else { 'timeout; killing'; Stop-Process -Id $p.Id -Force -Confirm:$false; Start-Sleep -Seconds 1 }

$shots = Join-Path $profileDir 'Autotest'
if (Test-Path $shots) { Move-Item $shots (Join-Path $run 'shots') }
$log = Join-Path $profileDir 'rangers-fpc.log'
if (Test-Path $log) {
    Copy-Item $log (Join-Path $run 'rangers-fpc.log')
    $lines = Get-Content $log -Encoding UTF8
    $lines | Select-String '\[autotest\]' | ForEach-Object { $_.Line -replace '^\S+ ', '' } | Select-Object -Last 40
    $lines | Select-String '\[(WARN|ERROR)' | Where-Object { $_.Line -notmatch '\[autotest\]' } |
        Select-Object -First 10 | ForEach-Object { '  ' + $_.Line }
    $lines | Select-Object -Last 1
} else { 'no rangers-fpc.log' }
Remove-TestUserDir $userBefore
$result = switch ($code) { 0 { 'PASSED' } 3 { 'FAILED' } 4 { 'GAME CLOSED EARLY' } 5 { 'TIMEOUT' } default { "EXIT $code" } }
"result: $result (exit $code)"
"run folder: $run"
exit $code
