#requires -Version 5.1
<#
.SYNOPSIS
Runs the network autotests of tools/coop/net-tests.txt (checklist p8-tests).
.DESCRIPTION
Each line of net-tests.txt is a test's name, its tags and its run-net.ps1 arguments. -Server runs
them in server mode (run-net.ps1 -Server: the host's script on a server, a stand-in guest as the
host's ranger); tests marked [server] are server tests already and run as they are, [host] ones
(the host's own ranger, its in-process lobby room) are skipped in server mode. [long] ones (the
soak) run only with -Long.

Speed: every test runs with run-net.ps1 -Fast (the day's films run through) but those tagged
[film] (they watch or break a film off), unless -NoFast. -Parallel N runs N tests at once, each on
its own port (-BasePort 47200, 47210, ...: give a second suite at the same time another one; lobby tests get it as the lobby's port); [solo]
ones run alone after them. Each copy of the game takes about 0.5-1 GB: mind the memory.

-Only takes names (wildcards) to run, -From the name to start at (after a stop). -MaxSeconds caps
each test's time (run-net.ps1 -TimeoutSeconds, where a test's own is longer); -StopAfter ends the
suite after that many failures (no new test starts). Prints one line per finished test and a
summary (in the list's order); exit code 0 when every test run passed.
-Exe runs another build (a copy of the bin folder: the build goes on meanwhile).
.EXAMPLE
./tools/coop/run-net-suite.ps1 -Server -Parallel 2
.EXAMPLE
./tools/coop/run-net-suite.ps1 -Server -Only goods,equip,'script*'
#>
param([switch]$Server, [switch]$Long, [string[]]$Only = @(), [string]$From = '', [int]$MaxSeconds = 0,
      [int]$StopAfter = 0, [int]$Parallel = 1, [int]$BasePort = 47200, [switch]$NoFast, [string]$Exe = '')
$ErrorActionPreference = 'Stop'
$list = Join-Path $PSScriptRoot 'net-tests.txt'
$runNet = Join-Path $PSScriptRoot 'run-net.ps1'
$tests = [System.Collections.Generic.List[object]]::new()
$results = [System.Collections.Generic.List[object]]::new()
foreach ($line in Get-Content $list -Encoding UTF8) {
    if ($line -match '^\s*(#|$)') { continue }
    $name, $rest = $line -split "`t", 2
    $tags = @([regex]::Matches($rest, '^\s*(\[\w+\]\s*)+').Value -split '\s+' | Where-Object { $_ })
    $rest = $rest -replace '^\s*(\[\w+\]\s*)+', ''
    if ($From) { if ($name -ne $From) { continue }; $From = '' }
    if ($MaxSeconds) {
        if ($rest -match '-TimeoutSeconds (\d+)') { if ([int]$Matches[1] -gt $MaxSeconds) { $rest = $rest -replace '-TimeoutSeconds \d+', "-TimeoutSeconds $MaxSeconds" } }
        else { $rest += " -TimeoutSeconds $MaxSeconds" }
    }
    if ($Only.Count -and -not @($Only | Where-Object { $name -like $_ }).Count) { continue }
    if ($tags -contains '[long]' -and -not $Long) { continue }
    if ($Server -and $tags -contains '[host]') {
        $results.Add([pscustomobject]@{ Test = $name; Result = 'skipped (host)'; Seconds = 0; Run = ''; Order = $tests.Count })
        $tests.Add($null); continue
    }
    $mode = if ($Server -and -not ($tags -contains '[server]')) { ' -Server' } else { '' }
    if (-not $NoFast -and -not ($tags -contains '[film]')) { $mode += ' -Fast' }
    $solo = $tags -contains '[solo]'
    $tests.Add([pscustomobject]@{ Name = $name; Args = "$mode $rest"; Solo = $solo; Order = $tests.Count })
}

function Show-Result($r) { "{0,-18} {1,-7} {2,5}s  {3}" -f $r.Test, $r.Result, $r.Seconds, $r.Run }

function Complete-Test($job) {
    $out = @(Get-Content $job.Out -Encoding UTF8 -ErrorAction SilentlyContinue) + @(Get-Content $job.Err -Encoding UTF8 -ErrorAction SilentlyContinue)
    $passed = ($out | Select-String -SimpleMatch 'result: PASSED' -Quiet)
    $line = $out | Select-String '^run folder: (.*)$' | Select-Object -Last 1
    $run = if ($line) { $line.Matches.Groups[1].Value } else { '' }
    if ($run) { $out | Set-Content (Join-Path $run 'run-net.txt') -Encoding UTF8 }
    Remove-Item $job.Out, $job.Err -ErrorAction SilentlyContinue
    $r = [pscustomobject]@{ Test = $job.Test.Name; Result = $(if ($passed) { 'PASSED' } else { 'FAILED' })
                            Seconds = [int]((Get-Date) - $job.Started).TotalSeconds; Run = $run; Order = $job.Test.Order }
    $results.Add($r)
    Show-Result $r
}

# Each test is a PowerShell process of its own running run-net.ps1, its output in a temporary file.
function Start-Test($test, [int]$port) {
    $tmp = [System.IO.Path]::GetTempFileName()
    $portArg = if ($port) { " -Port $port" } else { '' }
    if ($Exe) { $portArg += " -Exe '$Exe'" }
    $command = "Set-ExecutionPolicy -Scope Process Bypass -Force; & '$runNet'$($test.Args)$portArg"
    $p = Start-Process powershell -ArgumentList @('-NoProfile', '-Command', $command) -WindowStyle Hidden -PassThru `
        -RedirectStandardOutput "$tmp.out" -RedirectStandardError "$tmp.err"
    Remove-Item $tmp -ErrorAction SilentlyContinue
    return [pscustomobject]@{ Test = $test; Proc = $p; Out = "$tmp.out"; Err = "$tmp.err"; Started = Get-Date; Port = $port }
}

function Test-Stop { $StopAfter -and @($results | Where-Object { $_.Result -eq 'FAILED' }).Count -ge $StopAfter }

$queue = [System.Collections.Generic.Queue[object]]::new()
foreach ($t in $tests) { if ($t -and -not $t.Solo) { $queue.Enqueue($t) } }
$running = [System.Collections.Generic.List[object]]::new()
$slots = [Math]::Max(1, $Parallel)
while ($queue.Count -or $running.Count) {
    foreach ($job in @($running)) {
        if ($job.Proc.HasExited) { $running.Remove($job) | Out-Null; Complete-Test $job }
    }
    while ($queue.Count -and $running.Count -lt $slots -and -not (Test-Stop)) {
        $used = @($running | ForEach-Object { $_.Port })
        $port = @(0..($slots - 1) | ForEach-Object { $BasePort + 10 * $_ } | Where-Object { $used -notcontains $_ })[0]
        $running.Add((Start-Test $queue.Dequeue() $port))
        Start-Sleep -Seconds 5        # the copies' starts (galaxy, loading) do not all fall together
    }
    if (Test-Stop) { $queue.Clear() }
    Start-Sleep -Seconds 2
}
foreach ($t in $tests) {
    if (-not $t -or -not $t.Solo -or (Test-Stop)) { continue }
    $job = Start-Test $t $BasePort
    $job.Proc.WaitForExit()
    Complete-Test $job
}

$failed = @($results | Where-Object { $_.Result -eq 'FAILED' } | Sort-Object Order)
"--- {0} passed, {1} failed, {2} skipped" -f @($results | Where-Object { $_.Result -eq 'PASSED' }).Count, $failed.Count,
    @($results | Where-Object { $_.Result -like 'skipped*' }).Count
foreach ($f in $failed) { "FAILED: $($f.Test)  $($f.Run)" }
if ($failed.Count) { exit 3 }
