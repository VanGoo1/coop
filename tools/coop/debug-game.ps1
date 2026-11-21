#requires -Version 5.1
<#
.SYNOPSIS
Run the port's debug build under LLDB (checklist p0-debugger).
.DESCRIPTION
Starts Rangers.exe under the LLDB from llvm-mingw, with its own profile in a new run folder
(--user-dir), so Documents\SpaceRangersHD is not touched and the log stays with the run.
Pascal strings are shown as text (tools/coop/lldb/pascal.py). Names in the debug info are
upper case: break on LOADGAMEFROMFILE, or by line with -Break aSaveLoad.pas:406.

Without -Commands you get the LLDB prompt: `run` starts the game, Ctrl+C pauses it,
`bt`, `frame variable`, `target variable *CURRENTPLAYER`, `continue`, `quit`.
With -Commands the script runs them in batch mode, prints the output and kills the game.
.EXAMPLE
./tools/coop/debug-game.ps1                                  # LLDB prompt; type run
./tools/coop/debug-game.ps1 -Load save.sav -Break LOADGAMEFROMFILE
./tools/coop/debug-game.ps1 -Attach                          # attach to a running Rangers.exe
./tools/coop/debug-game.ps1 -Load save.sav -Break fGameLoad.pas:247 -Commands 'target variable *CURRENTPLAYER'
#>
param([string]$Load, [string[]]$Break = @(), [string[]]$Commands = @(), [switch]$Attach)
. "$PSScriptRoot\common.ps1"
$exe = Join-Path $Coop '.local\win64-x86_64\debug\bin\Rangers.exe'
if (-not (Test-Path $exe)) { throw "Not built: $exe (python tools/build.py)" }
$lldb = Get-ChildItem (Join-Path $Coop '.local\windows-tools') -Recurse -Filter lldb.exe |
    Select-Object -First 1 -ExpandProperty FullName
if (-not $lldb) { throw 'lldb.exe not found under .local\windows-tools (run tools/setup-windows.ps1)' }

$run = New-RunDirectory 'debug'
# Commands go through a file: Windows PowerShell 5.1 does not escape quotes inside
# arguments to native programs.
$cmds = [System.Collections.Generic.List[string]]::new()
$cmds.Add("command script import `"$(Join-Path $PSScriptRoot 'lldb\pascal.py')`"")
foreach ($b in $Break) {
    if ($b -match '^(.+\.(pas|dpr|inc|pp)):(\d+)$') { $cmds.Add("breakpoint set -f $($Matches[1]) -l $($Matches[3])") }
    else { $cmds.Add("breakpoint set -n $b") }
}

if ($Attach) {
    $game = Get-Process Rangers -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe }
    if (@($game).Count -ne 1) { throw "Expected one running $exe, found $(@($game).Count)" }
    $cmds.Add("process attach -p $($game.Id)")
} else {
    $profileDir = Join-Path $run 'profile'
    New-Item -ItemType Directory $profileDir | Out-Null
    $gameArgs = "`"--game-dir=$Game`" `"--user-dir=$profileDir`""
    if ($Load) {
        if (-not (Test-Path $Load)) { throw "No save file: $Load" }
        $gameArgs += " `"--load=$((Resolve-Path $Load).Path)`""
    }
    # `--` ends the options, otherwise LLDB reads --game-dir as one of its own.
    $cmds.Add("settings set -- target.run-args $gameArgs")
    if ($Commands.Count -gt 0) { $cmds.Add('process launch') }
    else { "Profile and log: $profileDir"; 'Type run to start the game.' }
}

$lldbArgs = @('-s', (Join-Path $PSScriptRoot 'lldb\init.lldb'))
if ($Commands.Count -gt 0) {
    foreach ($c in $Commands) { $cmds.Add($c) }
    $cmds.Add($(if ($Attach) { 'process detach' } else { 'process kill' }))
    $lldbArgs = @('-b') + $lldbArgs
}
$cmdFile = Join-Path $run 'commands.lldb'
[System.IO.File]::WriteAllLines($cmdFile, $cmds)
$userBefore = Test-Path $UserDir
# The game starts in LLDB's working directory, as run-game.ps1 starts it in bin.
Push-Location (Split-Path $exe)
try { & $lldb @lldbArgs -s $cmdFile $exe }
finally { Pop-Location; Remove-TestUserDir $userBefore }
"run folder: $run"
