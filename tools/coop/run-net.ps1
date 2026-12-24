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
-Clients 2..4 starts that many clients (profiles client, client2, ...), all with
-ClientScript and -ClientArgs, for 3-4 players (checklist p4-soak).
-Client2Script gives the second client its own script (the others keep -ClientScript), for tests
in which the guests choose different lobby slots (checklist p8-slots).
-Client2Args are added to the second client's -ClientArgs (p8-admin: only one guest has the
server's administrator key).
-Fast (p8-tests) passes --coop-test-fast to every copy: the day's film runs through in a fraction
of its time (20 steps a frame); nothing else of the game changes.
-Server (checklist p8-tests) runs a host's test in server mode: the host script runs on a hidden
server (--coop-server, profile server) that first waits for every guest; a stand-in guest (profile
standin, net-standin.txt) takes slot 0, the host's ranger (human 1), and ends its turns; the clients
join after it as before. The server holds each day while its script is not in endturns or roam, as
the host held it at its orders; its net:clients and net:acked leave the stand-in out. The stand-in
gets -HostArgs but the server's own (--coop-players, --coop-turn-timer, ...); it is stopped once
the server and the clients ended, its result does not count. -StandInScript gives it another script
(the host's ranger's own actions of a test, e.g. net-pickup-standin.txt).
-RestartScript (p8-tests): when the (first) client dies as a crash (exit code 9, the autotest's
"crash"), it is started again on its profile with this script; its log until then is kept as
rangers-fpc-crashed.log, printed as "client-crashed".
-ClientSound gives the (first) client the sound and mutes the host instead: for playtests in which
you play the client's planetary battle (net-manual-*.txt, with -Visible).
-Exe runs another Rangers.exe than this repository's build: an unpacked package's (package.ps1).
-StandingOrders (p10-standing): the guests keep their orders, and their turn in space ends by
itself after each film, as in a real game. Without it every copy gets --coop-hold-orders: the
scripted tests that give orders on the star map between films keep the old way.
-FlyOn (p13-takeoff): a guest that has taken off flies on after that day's film, as in a real game.
Without it the guests get --coop-hold-takeoff: they stop there for their first orders.
.EXAMPLE
./tools/coop/run-net.ps1 -HostScript tools/coop/autotest/net-host.txt -ClientScript tools/coop/autotest/net-client.txt -HostArgs '--coop-players=2'
.EXAMPLE
./tools/coop/run-net.ps1 -Interactive -HostArgs '--coop-players=2'   # play the host, watch the client
#>
param([string]$HostScript = '', [string]$ClientScript = '', [string]$Client2Script = '', [string]$RestartScript = '', [string]$StandInScript = '', [string[]]$HostArgs = @(), [string[]]$ClientArgs = @(), [string[]]$Client2Args = @(),
      [string]$Load = '', [string]$Exe = '', [int]$Port = 47100, [switch]$Visible, [switch]$Interactive, [switch]$Client32, [switch]$Lobby, [switch]$LaunchServer, [switch]$Server, [switch]$Fast, [int]$Clients = 1, [switch]$ClientSound, [switch]$StandingOrders, [switch]$FlyOn,
      [int]$TimeoutSeconds = 900, [string]$Language = 'russian', [int]$Width = 1024, [int]$Height = 768)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\common.ps1"
$exe64 = Join-Path $Coop '.local\win64-x86_64\debug\bin\Rangers.exe'
if ($Exe) { $exe64 = (Resolve-Path $Exe).Path }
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

$hostName = if ($Server) { 'server' } else { 'host' }
$hostDir = New-Profile $hostName $xHost ([bool]$ClientSound)
$clientDir = New-Profile 'client' $xClient (-not $ClientSound)
$hostExtra = @("--coop-host=$Port") + $HostArgs
$clientExtra = @("--coop-join=127.0.0.1:$Port") + $ClientArgs
if ($Server) {
    if (-not $HostScript) { throw '-Server needs -HostScript' }
    $hostExtra = @("--coop-host=$Port", '--coop-server', '--coop-test-standin') + $HostArgs
    # The server first waits for the stand-in and every client, as the host scripts' new games
    # come before the clients join.
    $serverScript = Join-Path $run 'server-script.txt'
    [System.IO.File]::WriteAllLines($serverScript, @("waitfor net:guests >= $($Clients + 1) timeout=300") + (Get-Content $HostScript -Encoding UTF8))
    $HostScript = $serverScript
    $standInArgs = @("--coop-join=127.0.0.1:$Port") + @($HostArgs | Where-Object { $_ -notmatch '^--coop-(players|turn-timer|server|measure-delta|admin-key|owner)' })
}
if ($Lobby) {
    $hostExtra = $HostArgs; $clientExtra = $ClientArgs
    if ($Port -ne 47100) { $hostExtra = @($hostExtra) + "--coop-lobby-port=$Port"; $clientExtra = @($clientExtra) + "--coop-lobby-port=$Port" }
    if (-not $LaunchServer -and -not ($HostArgs -contains '--coop-server')) { $hostExtra = @('--coop-lobby-host') + $hostExtra }
}
if ($Load) { $hostExtra += "`"--load=$Load`"" }
if (-not $FlyOn) { $clientExtra += '--coop-hold-takeoff'; if ($Server) { $standInArgs += '--coop-hold-takeoff' } }
if (-not $StandingOrders) {
    $hostExtra += '--coop-hold-orders'; $clientExtra += '--coop-hold-orders'
    if ($Server) { $standInArgs += '--coop-hold-orders' }
}
if ($Fast) {
    $hostExtra += '--coop-test-fast'; $clientExtra += '--coop-test-fast'
    if ($Server) { $standInArgs += '--coop-test-fast' }
}
$procs = [ordered]@{}
$procs[$hostName] = Start-Copy $exe64 $hostDir $hostExtra $HostScript
Start-Sleep -Seconds 2
$standIn = $null
if ($Server) {
    # The stand-in must have slot 0 before a client joins (command line guests take the first free one).
    $standInDir = New-Profile 'standin' ($xHost + 24) $true
    $standInFile = if ($StandInScript) { $StandInScript } else { Join-Path $PSScriptRoot 'autotest\net-standin.txt' }
    $standIn = Start-Copy $exe64 $standInDir $standInArgs $standInFile
    $standInLog = Join-Path $standInDir 'rangers-fpc.log'
    $joinBy = (Get-Date).AddSeconds(120)
    while ((Get-Date) -lt $joinBy -and -not $standIn.HasExited -and
           -not ((Test-Path $standInLog) -and (Select-String -Path $standInLog -Pattern 'Joined the host as slot 0' -Quiet))) {
        Start-Sleep -Milliseconds 500
    }
}
$procs.client = Start-Copy $clientExe $clientDir $clientExtra $ClientScript
# Command line guests take the first free slot in the order they join: each waits for the one before.
function Wait-Joined([string]$Dir, $Proc) {
    if ($Lobby) { return }
    $log = Join-Path $Dir 'rangers-fpc.log'
    $by = (Get-Date).AddSeconds(30)
    while ((Get-Date) -lt $by -and -not $Proc.HasExited -and
           -not ((Test-Path $log) -and (Select-String -Path $log -Pattern 'Joined the host as slot' -Quiet))) {
        Start-Sleep -Milliseconds 300
    }
}
for ($i = 2; $i -le $Clients; $i++) {
    Wait-Joined (Join-Path $run $(if ($i -eq 2) { 'client' } else { "client$($i - 1)" })) $procs[$(if ($i -eq 2) { 'client' } else { "client$($i - 1)" })]
    $dir = New-Profile "client$i" ($xClient + 24 * ($i - 1)) $true
    $guestScript = if ($i -eq 2 -and $Client2Script) { $Client2Script } else { $ClientScript }
    $guestExtra = @($clientExtra)
    if ($i -eq 2) { $guestExtra += $Client2Args }
    $procs["client$i"] = Start-Copy $clientExe $dir $guestExtra $guestScript
}

$deadline = (Get-Date).AddSeconds($TimeoutSeconds)
$codes = [ordered]@{}
# Wait for every copy to end. A copy that fails (a script's exit code 3, or the stand-in ending)
# fails the test at once: the others are stopped instead of waiting for the timeout. The client may
# crash (exit code 9) and come back once with -RestartScript.
$restarted = $false
$stopReason = ''
while (@($procs.Values | Where-Object { -not $_.HasExited }).Count) {
    if (-not $Interactive -and (Get-Date) -ge $deadline) { $stopReason = 'timeout'; break }
    if ($RestartScript -and -not $restarted -and $procs.client.HasExited -and $procs.client.ExitCode -eq 9) {
        $restarted = $true
        "client: crashed (exit 9); starting it again with $RestartScript"
        Move-Item (Join-Path $clientDir 'rangers-fpc.log') (Join-Path $clientDir 'rangers-fpc-crashed.log') -Force
        $codes['client-crashed'] = 0
        Start-Sleep -Seconds 3
        $procs.client = Start-Copy $clientExe $clientDir $clientExtra $RestartScript
    }
    $failed = @($procs.Keys | Where-Object { $procs[$_].HasExited -and $procs[$_].ExitCode -ne 0 -and
                                             -not ($_ -eq 'client' -and $RestartScript -and -not $restarted -and $procs[$_].ExitCode -eq 9) })
    # The stand-in ends with the host's game; by itself only when its script passed (a game over:
    # it leaves the session, p8-tests net-gameover).
    if ($standIn -and $standIn.HasExited -and -not $procs[$hostName].HasExited -and $standIn.ExitCode -ne 0) { $failed += 'standin' }
    if (-not $Interactive -and $failed.Count) { $stopReason = "$($failed -join ', ') failed"; break }
    Start-Sleep -Milliseconds 500
}
foreach ($name in @($procs.Keys)) {
    $p = $procs[$name]
    if (-not $p.HasExited) {
        "${name}: still running ($stopReason); killing"
        Stop-Process -Id $p.Id -Force -Confirm:$false
        $p.WaitForExit(5000) | Out-Null
        $codes[$name] = 'killed'
    } else { $codes[$name] = $p.ExitCode }
}
if ($standIn) {
    if (-not $standIn.HasExited) { Stop-Process -Id $standIn.Id -Force -Confirm:$false; Start-Sleep -Seconds 1 }
    $procs['standin'] = $standIn
    $codes['standin'] = $(if ($stopReason -like '*standin*') { 'ended early' } else { 0 })
}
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

if ($codes.Contains('client-crashed')) { $procs['client-crashed'] = $null }
foreach ($name in $procs.Keys) {
    $dir = if ($name -eq 'server' -and $LaunchServer) { $serverDir } else { Join-Path $run $name }
    $shots = Join-Path $dir 'Autotest'
    if (Test-Path $shots) { Move-Item $shots (Join-Path $run "shots-$name") }
    $log = Join-Path $dir 'rangers-fpc.log'
    if ($name -eq 'client-crashed') { $log = Join-Path $run 'client\rangers-fpc-crashed.log' }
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
