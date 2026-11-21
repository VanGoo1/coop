#requires -Version 5.1
<#
.SYNOPSIS
Run one planetary battle in robot_host.exe (outside the game) and collect its result.
.DESCRIPTION
The host exe is copied into a fresh runs\ folder and started there, so robot_host.log and
robot_result.txt land next to it. Build it first with robot_host/build.ps1.
.EXAMPLE
./tools/coop/run-battle.ps1 -Map Atoll.cmap -Interactive   # play to the end, see the result code
./tools/coop/run-battle.ps1                                # default map, screenshot after 40 s, close
#>
param([string]$Map = '-', [string]$Lang = 'Rus', [int]$Width = 1280, [int]$Height = 720,
      [int]$WaitSeconds = 40, [switch]$Interactive, [switch]$KeepUserDir)
. "$PSScriptRoot\common.ps1"
$hostExe = Join-Path $Coop '.local\robot_host\robot_host.exe'
if (-not (Test-Path $hostExe)) { throw "Not built: $hostExe (robot_host/build.ps1)" }
$mapLabel = if ($Map -eq '-') { 'default' } else { $Map -replace '[^\w.-]', '' }
$run = New-RunDirectory "battle-$mapLabel"
Copy-Item $hostExe $run
$userBefore = Test-Path $UserDir

$p = Start-Process -FilePath (Join-Path $run 'robot_host.exe') -ArgumentList "`"$Game`"", $Map, $Lang, $Width, $Height `
    -WorkingDirectory $run -PassThru
if ($Interactive) {
    $p.WaitForExit()
} else {
    Start-Sleep -Seconds $WaitSeconds
    $p.Refresh()
    "alive after ${WaitSeconds}s: $(-not $p.HasExited)"
    if (-not (Close-ProcessWindow $p (Join-Path $run 'screen.png'))) { 'host window not found' }
}
"exit code: $(Wait-OrKill $p 20000)"
'--- robot_host.log'; Get-Content (Join-Path $run 'robot_host.log') -ErrorAction SilentlyContinue
'--- robot_result.txt'; Get-Content (Join-Path $run 'robot_result.txt') -ErrorAction SilentlyContinue
Remove-Item (Join-Path $run 'robot_host.exe')
# The DLL writes its map cache to Documents\SpaceRangersHD\Cache.
if (-not $KeepUserDir) { Remove-TestUserDir $userBefore }
"run folder: $run"
