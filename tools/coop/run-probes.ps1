# Runs the save probe in every mode (tools/coop/run-save-probe.py) and prints one summary
# per mode: exit code, run folder, the last "ok" line of each named check, warnings.
#   ./tools/coop/run-probes.ps1                      # all modes
#   ./tools/coop/run-probes.ps1 -Modes seed,joined   # some of them
#   ./tools/coop/run-probes.ps1 -Baseline <run dir>  # the seed mode also compares with that run
param(
    [string[]]$Modes = @('seed', 'joined', 'players2', 'players3', 'players4', 'busy3', 'quest2', 'pirates2', 'hole3', 'bench4'),
    [string[]]$Checks = @('Detailed stars ok', 'Star films ok', 'Hole dive ok', 'Bench ok'),
    [string]$Baseline = ''
)
$ErrorActionPreference = 'Stop'
$repo = Resolve-Path (Join-Path $PSScriptRoot '..\..')
$table = @{
    seed     = @{ SR_COOP_PROBE_SEED = '123456789'; SR_COOP_PROBE_DUMP = '1' }
    joined   = @{}
    players2 = @{ SR_COOP_PROBE_PLAYERS = '2' }
    players3 = @{ SR_COOP_PROBE_PLAYERS = '3' }
    players4 = @{ SR_COOP_PROBE_PLAYERS = '4' }
    busy3    = @{ SR_COOP_PROBE_PLAYERS = '3'; SR_COOP_PROBE_BUSY = '1' }
    busy4    = @{ SR_COOP_PROBE_PLAYERS = '4'; SR_COOP_PROBE_BUSY = '1' }
    quest2   = @{ SR_COOP_PROBE_PLAYERS = '2'; SR_COOP_PROBE_QUEST = '1' }
    pirates2 = @{ SR_COOP_PROBE_PLAYERS = '2'; SR_COOP_PROBE_PIRATES = '1' }
    hole3    = @{ SR_COOP_PROBE_PLAYERS = '3'; SR_COOP_PROBE_HOLE = '1' }
    # checklist p2-bench: 4 humans in 1, 2 or 4 stars, the time of the day's jobs
    bench1   = @{ SR_COOP_PROBE_PLAYERS = '4'; SR_COOP_PROBE_BENCH = '1' }
    bench2   = @{ SR_COOP_PROBE_PLAYERS = '4'; SR_COOP_PROBE_BENCH = '2' }
    bench4   = @{ SR_COOP_PROBE_PLAYERS = '4'; SR_COOP_PROBE_BENCH = '4' }
}
$failed = 0
foreach ($mode in $Modes) {
    $vars = $table[$mode]
    if ($null -eq $vars) { throw "Unknown mode $mode" }
    foreach ($k in $vars.Keys) { Set-Item "Env:$k" $vars[$k] }
    try {
        # A failing probe writes to stderr; that must not stop the other modes.
        $ErrorActionPreference = 'Continue'
        $out = & python (Join-Path $repo 'tools\coop\run-save-probe.py') 2>&1
        $code = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = 'Stop'
        foreach ($k in $vars.Keys) { Remove-Item "Env:$k" }
    }
    $run = [string]($out | Select-Object -First 1)
    "$mode exit=$code $run"
    $log = Join-Path $run 'host\rangers-fpc.log'
    if (Test-Path $log) {
        foreach ($check in $Checks) {
            $line = Select-String -Path $log -Pattern $check -SimpleMatch | Select-Object -Last 1
            if ($line) { '   ' + ($line.Line -replace '^.*\] ', '') }
        }
        $end = Select-String -Path $log -Pattern 'warning records=' -SimpleMatch | Select-Object -Last 1
        if ($end) { '   ' + ($end.Line -replace '^.*elapsed=', 'elapsed=') }
    }
    if ($code -ne 0) {
        $failed++
        $out | Select-Object -Last 6 | ForEach-Object { "   $_" }
    }
    if ($mode -eq 'seed' -and $Baseline -and $code -eq 0) {
        & python (Join-Path $repo 'tools\coop\compare_galaxy_dumps.py') $Baseline $run | ForEach-Object { "   $_" }
    }
}
"failed modes: $failed"
