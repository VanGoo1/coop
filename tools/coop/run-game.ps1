#requires -Version 5.1
<#
.SYNOPSIS
Smoke test: start the port with the test game copy, screenshot, close, keep the log.
.EXAMPLE
./tools/coop/run-game.ps1                 # debug build, 30 s, auto-close
./tools/coop/run-game.ps1 -Interactive    # play yourself; log is collected after you quit
./tools/coop/run-game.ps1 -Load path\to\file.sav   # open that save instead of the main menu
./tools/coop/run-game.ps1 -Interactive -GameArgs '--coop-players=2'   # hot-seat: new games with 2 rangers
./tools/coop/run-game.ps1 -Language english   # English instead of Russian
./tools/coop/run-game.ps1 -Interactive -GameArgs '--coop-players=2','--coop-test-battles'   # battle offers
#>
param([int]$WaitSeconds = 30, [switch]$Release, [switch]$Interactive, [switch]$KeepUserDir, [string]$Load,
      [string[]]$GameArgs = @(), [string]$Language = 'russian')
. "$PSScriptRoot\common.ps1"
$flavor = if ($Release) { 'release' } else { 'debug' }
$exe = Join-Path $Coop ".local\win64-x86_64\$flavor\bin\Rangers.exe"
if (-not (Test-Path $exe)) { throw "Not built: $exe (python tools/build.py$(if ($Release) { ' --release' }))" }
$run = New-RunDirectory 'game'
$userBefore = Test-Path $UserDir

# Without --language the port picks English, yet text quests and government offers came out in
# Russian in a playtest (2026-11-22), so the language is always given.
$argList = @("`"--game-dir=$Game`"", "--language=$Language")
if ($Load) {
    if (-not (Test-Path $Load)) { throw "No save file: $Load" }
    $argList += "`"--load=$((Resolve-Path $Load).Path)`""
}
$argList += $GameArgs
$p = Start-Process -FilePath $exe -ArgumentList $argList -WorkingDirectory (Split-Path $exe) -PassThru
if ($Interactive) {
    $p.WaitForExit()
} else {
    Start-Sleep -Seconds $WaitSeconds
    $p.Refresh()
    "alive after ${WaitSeconds}s: $(-not $p.HasExited)"
    if (-not (Close-ProcessWindow $p (Join-Path $run 'screen.png'))) { 'no visible window' }
}
"exit code: $(Wait-OrKill $p)"

$log = Join-Path $UserDir 'rangers-fpc.log'
if (Test-Path $log) {
    Copy-Item $log (Join-Path $run 'rangers-fpc.log')
    $lines = Get-Content $log -Encoding UTF8
    $lines | Select-String 'warn|error|exception|fail|mismatch' | Select-Object -First 15 | ForEach-Object { '  ' + $_.Line }
    '--- last lines:'; $lines | Select-Object -Last 5 | ForEach-Object { '  ' + $_ }
} else { 'no rangers-fpc.log' }
if (-not $KeepUserDir) { Remove-TestUserDir $userBefore }
"run folder: $run"
