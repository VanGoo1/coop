#requires -Version 5.1
<#
.SYNOPSIS
A co-op network host and client on one PC (checklists p3-tcp, p3-snapshot, p3-orders).
.DESCRIPTION
Starts two copies of the port, each with its own profile in a new run folder: the host with
--coop-host=<port>, the client with --coop-join=127.0.0.1:<port>. With -HostScript and
-ClientScript both run an autotest script (source/game/CoopAutotest.pas) in a hidden window
(SDL dummy video and audio, software renderer: the user's mouse and keyboard are never
read); -Visible shows both windows side by side, still driven only by the scripts. Without
scripts, -Interactive lets you play both windows yourself.
The script waits for both copies to exit (scripts end with "end") or kills them after
-TimeoutSeconds, then prints the [net] and [autotest] lines of each log. Exit code 0 when
both scripts passed. Documents\SpaceRangersHD is not used.
-Client32 runs the client from the 32-bit build (python tools/build.py --target=win32), to
check that snapshots of a 64-bit host load in a 32-bit client.
-Lobby opens both copies at the ordinary main menu without network arguments. The lobby
uses port 47100 and the scripts (or players with -Interactive) create and join the room. The
host's "Create game" hosts in its own process (--coop-lobby-host) unless -LaunchServer: then it
starts a server in a hidden process (profile host\CoopServer, checklist p8-launch) and joins it
as a guest; the server must end by itself before the timeout (give the host '--coop-owner-idle=<s>'),
its log is printed as "server".
-Clients 2..3 starts that many clients (profiles client, client2, client3), all with
-ClientScript and -ClientArgs, for 3-4 players (checklist p4-soak).
-Client2Script gives the second client its own script (the others keep -ClientScript), for tests
in which the guests choose different lobby slots (checklist p8-slots).
-Client2Args are added to the second client's -ClientArgs (p8-admin: only one guest has the
server's administrator key).
-ClientSound gives the (first) client the sound and mutes the host instead: for playtests in which
you play the client's planetary battle (net-manual-*.txt, with -Visible).
.EXAMPLE
./tools/coop/run-net.ps1 -HostScript tools/coop/autotest/net-host.txt -ClientScript tools/coop/autotest/net-client.txt -HostArgs '--coop-players=2'
.EXAMPLE
./tools/coop/run-net.ps1 -Interactive -HostArgs '--coop-players=2'   # play the host, watch the client
#>
param([string]$HostScript = '', [string]$ClientScript = '', [string]$Client2Script = '', [string[]]$HostArgs = @(), [string[]]$ClientArgs = @(), [string[]]$Client2Args = @(),
      [string]$Load = '', [int]$Port = 47100, [switch]$Visible, [switch]$Interactive, [switch]$Client32, [switch]$Lobby, [switch]$LaunchServer, [int]$Clients = 1, [switch]$ClientSound,
      [int]$TimeoutSeconds = 900, [string]$Language = 'russian', [int]$Width = 1024, [int]$Height = 768)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\common.ps1"
$exe64 = Join-Path $Coop '.local\win64-x86_64\debug\bin\Rangers.exe'
$exe32 = Join-Path $Coop '.local\win32-i386\debug\bin\Rangers.exe'
$clientExe = if ($Client32) { $exe32 } else { $exe64 }
foreach ($e in @($exe64, $clientExe)) { if (-not (Test-Path $e)) { throw "Not built: $e" } }
if ($Load) { $Load = (Resolve-Path $Load).Path }
$run = New-RunDirectory 'net'
$userBefore = Test-Path $UserDir
$hidden = -not ($Visible -or $Interactive)

Add-Type -AssemblyName System.Windows.Forms
$area = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
$xHost = $area.Left + 16
$xClient = $xHost + $Width + 16
$y = $area.Top + 40

function New-Profile([string]$Name, [int]$X, [bool]$Muted) {
    $dir = Join-Path $run $Name
    New-Item -ItemType Directory $dir | Out-Null
    # MultiThread=True: otherwise each copy pins itself to CPU 0 (the original's default), and
    # the two copies share one core; the game itself runs the same either way. Without
    # CurrentVersion the game takes the profile for a first run and resets MultiThread to False.
    $set = [ordered]@{ Window = 'True'; VideoMode = "$Width,$Height"; OverrideWindowPosition = "$X,$y"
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

function Start-Copy([string]$Exe, [string]$Profile, [string[]]$Extra, [string]$Script) {
    $argList = @("`"--game-dir=$Game`"", "`"--user-dir=$Profile`"", "--language=$Language") + $Extra
    if ($Script) {
        Copy-Item $Script (Join-Path $Profile 'script.txt')
        $argList += "`"--coop-autotest=$((Resolve-Path $Script).Path)`""
    }
    $saved = @{}
    if ($hidden) {
        foreach ($pair in @(@('SDL_VIDEODRIVER', 'dummy'), @('SDL_AUDIODRIVER', 'dummy'), @('SDL_RENDER_DRIVER', 'software'))) {
            $saved[$pair[0]] = [Environment]::GetEnvironmentVariable($pair[0])
            [Environment]::SetEnvironmentVariable($pair[0], $pair[1])
        }
    }
    try {
        return Start-Process $Exe -ArgumentList $argList -WorkingDirectory (Split-Path $Exe) -PassThru
    } finally {
        foreach ($k in $saved.Keys) { [Environment]::SetEnvironmentVariable($k, $saved[$k]) }
    }
}

$hostDir = New-Profile 'host' $xHost ([bool]$ClientSound)
$clientDir = New-Profile 'client' $xClient (-not $ClientSound)
$hostExtra = @("--coop-host=$Port") + $HostArgs
$clientExtra = @("--coop-join=127.0.0.1:$Port") + $ClientArgs
if ($Lobby) {
    $hostExtra = $HostArgs; $clientExtra = $ClientArgs
    if (-not $LaunchServer -and -not ($HostArgs -contains '--coop-server')) { $hostExtra = @('--coop-lobby-host') + $HostArgs }
}
if ($Load) { $hostExtra += "`"--load=$Load`"" }
$procs = [ordered]@{}
$procs.host = Start-Copy $exe64 $hostDir $hostExtra $HostScript
Start-Sleep -Seconds 2
$procs.client = Start-Copy $clientExe $clientDir $clientExtra $ClientScript
for ($i = 2; $i -le $Clients; $i++) {
    $dir = New-Profile "client$i" ($xClient + 24 * ($i - 1)) $true
    $guestScript = if ($i -eq 2 -and $Client2Script) { $Client2Script } else { $ClientScript }
    $guestExtra = @($clientExtra)
    if ($i -eq 2) { $guestExtra += $Client2Args }
    $procs["client$i"] = Start-Copy $clientExe $dir $guestExtra $guestScript
}

$deadline = (Get-Date).AddSeconds($TimeoutSeconds)
$codes = [ordered]@{}
foreach ($name in $procs.Keys) {
    $p = $procs[$name]
    $left = [int][Math]::Max(1000, ($deadline - (Get-Date)).TotalMilliseconds)
    if ($Interactive) { $p.WaitForExit() }
    elseif (-not $p.WaitForExit($left)) {
        "${name}: timeout; killing"
        Stop-Process -Id $p.Id -Force -Confirm:$false
        Start-Sleep -Seconds 1
    }
    $codes[$name] = $p.ExitCode
}
# The other copy may still run when one of them ended early.
foreach ($p in $procs.Values) { if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force -Confirm:$false } }
# p8-launch: the server the host's lobby started (its profile is under the run folder) ends by
# itself once it has no guests; one still running at the timeout fails the test and is stopped.
$serverDir = Join-Path $run 'host\CoopServer'
if ($LaunchServer) {
    $procs['server'] = $null
    $codes['server'] = 0
    do {
        $left = @(Get-CimInstance Win32_Process -Filter "Name='Rangers.exe'" | Where-Object { $_.CommandLine -like "*$serverDir*" })
        if ($left.Count -eq 0) { break }
        Start-Sleep -Seconds 2
    } while ((Get-Date) -lt $deadline)
    foreach ($s in $left) {
        "server: still running at the timeout; killing"
        Stop-Process -Id $s.ProcessId -Force -Confirm:$false
        $codes['server'] = 1
    }
}

foreach ($name in $procs.Keys) {
    $dir = if ($name -eq 'server') { $serverDir } else { Join-Path $run $name }
    $shots = Join-Path $dir 'Autotest'
    if (Test-Path $shots) { Move-Item $shots (Join-Path $run "shots-$name") }
    $log = Join-Path $dir 'rangers-fpc.log'
    "--- ${name} (exit $($codes[$name])):"
    if (-not (Test-Path $log)) { '  no rangers-fpc.log'; continue }
    $lines = Get-Content $log -Encoding UTF8
    $lines | Select-String '\[net\]|\[autotest\]' | ForEach-Object { '  ' + ($_.Line -replace '^\S+ ', '') } | Select-Object -Last 40
    $lines | Select-String '\[(WARN|ERROR)' | Where-Object { $_.Line -notmatch '\[autotest\]|\[net\]' } |
        Select-Object -First 8 | ForEach-Object { '  ' + $_.Line }
    '  ' + ($lines | Select-Object -Last 1)
}
Remove-TestUserDir $userBefore
"run folder: $run"
$ok = @($codes.Values | Where-Object { $_ -ne 0 }).Count -eq 0
if ($HostScript -or $ClientScript) { "result: $(if ($ok) { 'PASSED' } else { 'FAILED' })" }
if (-not $ok -and ($HostScript -or $ClientScript)) { exit 3 }
