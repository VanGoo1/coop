#requires -Version 5.1
<#
.SYNOPSIS
Build the co-op package for other PCs (Windows x64): one zip with the game's program, the
launcher (which collects the logs too) and the instructions.
.DESCRIPTION
Builds the port, robot_host.exe if its source is newer, and the C# launcher of
tools/coop/portable, then writes <workspace>\artifacts\SRHD-Coop-Win64-<date>-<revision>.zip.
Every player needs the same zip: build.txt in it (and the first lines of each log) name the
revision. The zip has no game data; each PC needs its own installed game, version 2.1.2500.
The working tree must be committed, so that the revision says what is inside; -AllowModified
packages it anyway, its name then ends in "-modified". -NoBuild takes the last build, if it is
one of this revision.
-KeepFolder also leaves the unpacked package in a new run folder, to try it
(run-net.ps1 -Exe <folder>\bin\Rangers.exe). The last line printed is the zip's path.
.EXAMPLE
Set-ExecutionPolicy -Scope Process Bypass -Force; ./tools/coop/package.ps1
#>
param([switch]$AllowModified, [switch]$NoBuild, [switch]$KeepFolder)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\common.ps1"
$portable = Join-Path $PSScriptRoot 'portable'
$work = Join-Path $Coop '.local\win64-x86_64\debug'
$bin = Join-Path $work 'bin'

$changes = & git -C $Coop status --porcelain
if ($changes -and -not $AllowModified) {
    throw "The working tree has changes; commit them, or give -AllowModified:`n$($changes -join "`n")"
}

if (-not $NoBuild) {
    Push-Location $Coop
    try {
        . (Join-Path $Coop 'tools\setup-windows.ps1') | Out-Host
        & python tools/build.py | Out-Host
        if ($LASTEXITCODE -ne 0) { throw "The build failed ($LASTEXITCODE)" }
    } finally { Pop-Location }
}
$battle = Join-Path $bin 'robot_host.exe'
$battleSource = Join-Path $Coop 'robot_host\robot_host.c'
if (-not (Test-Path $battle) -or (Get-Item $battle).LastWriteTime -lt (Get-Item $battleSource).LastWriteTime) {
    & (Join-Path $Coop 'robot_host\build.ps1') | Out-Host
}

# What the program says of itself in its log must be what is packaged.
$info = Get-Content (Join-Path $work 'generated\GameBuildInfo.pas') -Raw
$built = [regex]::Match($info, "GameBuildRevision = '(\w+)'").Groups[1].Value
$state = [regex]::Match($info, "GameBuildSourceState = '(\w+)'").Groups[1].Value
$head = (& git -C $Coop rev-parse HEAD).Trim()
if ($built -ne $head) { throw "The built program is of revision $built, the repository at ${head}: build it (without -NoBuild)" }
if ($state -ne 'clean' -and -not $AllowModified) { throw 'The program was built from a changed working tree: build it again (without -NoBuild)' }
$protocol = [regex]::Match((Get-Content (Join-Path $Coop 'source\game\CoopNet.pas') -Raw), 'CoopProtocolVersion = (\d+);').Groups[1].Value

# In UTC, of one form: the launcher tells a newer build by it (portable/Updater.cs).
function Get-CommitTime {
    $time = [DateTimeOffset]::FromUnixTimeSeconds([long](& git -C $Coop show -s --format=%ct HEAD)).UtcDateTime
    $time.ToString('yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture) + ' UTC'
}
$name = "SRHD-Coop-Win64-$(Get-Date -Format 'yyyy-MM-dd')-$($head.Substring(0, 7))"
if ($state -ne 'clean') { $name += '-modified' }
$stage = Join-Path (New-RunDirectory 'package') 'SRHD-Coop'
New-Item -ItemType Directory $stage, (Join-Path $stage 'bin'), (Join-Path $stage 'licenses') | Out-Null
Copy-Item (Join-Path $bin 'Rangers.exe'), $battle (Join-Path $stage 'bin')
Copy-Item (Join-Path $bin '*.dll') (Join-Path $stage 'bin')
Copy-Item (Join-Path $portable 'licenses\*.txt'), (Join-Path $Coop 'licenses\*.txt') (Join-Path $stage 'licenses')
Copy-Item (Join-Path $Coop 'LICENSE'), (Join-Path $Coop 'NOTICE.md') $stage
# Notepad of older Windows needs CRLF.
Get-ChildItem $portable -Filter '*.txt' | ForEach-Object {
    $text = [IO.File]::ReadAllText($_.FullName) -replace "`r?`n", "`r`n"
    [IO.File]::WriteAllText((Join-Path $stage $_.Name), $text, (New-Object Text.UTF8Encoding($true)))
}
[IO.File]::WriteAllLines((Join-Path $stage 'build.txt'), @(
    "Build: $($head.Substring(0, 7)) ($state), $(Get-Date -Format 'yyyy-MM-dd HH:mm')"
    "Revision: $head"
    "Committed: $(Get-CommitTime)"
    "Network protocol: $protocol"
    'Game data: 2.1.2500'))

$net = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319'
$references = @('System.Core.dll', 'System.IO.Compression.dll', 'System.Xaml.dll', 'WPF\WindowsBase.dll', 'WPF\PresentationCore.dll', 'WPF\PresentationFramework.dll') |
    ForEach-Object { "/reference:$(Join-Path $net $_)" }
$sources = 'Launcher.cs', 'Shapes.cs', 'LogCollector.cs', 'Updater.cs' | ForEach-Object { Join-Path $portable $_ }
& (Join-Path $net 'csc.exe') /nologo /codepage:65001 /optimize+ /platform:x64 /target:winexe "/out:$(Join-Path $stage 'PlayCoop.exe')" `
    "/win32icon:$(Join-Path $portable 'icon\PlayCoop.ico')" "/resource:$(Join-Path $portable 'Launcher.xaml'),Launcher.xaml" $references $sources | Out-Host
if ($LASTEXITCODE -ne 0) { throw "The launcher did not build ($LASTEXITCODE)" }

$artifacts = Join-Path $Root 'artifacts'
New-Item -ItemType Directory -Force $artifacts | Out-Null
$zipPath = Join-Path $artifacts "$name.zip"
if (Test-Path $zipPath) { Remove-Item $zipPath -Confirm:$false }
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$zip = [IO.Compression.ZipFile]::Open($zipPath, 'Create')
try {
    # Entry names by hand: CreateFromDirectory of .NET Framework may write backslashes.
    $base = (Split-Path $stage -Parent).Length + 1
    Get-ChildItem $stage -Recurse -File | ForEach-Object {
        [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $_.FullName, $_.FullName.Substring($base).Replace('\', '/'))
    }
} finally { $zip.Dispose() }
if ($KeepFolder) { "Unpacked: $stage" } else { Remove-Item (Split-Path $stage -Parent) -Recurse -Force -Confirm:$false }
"$([math]::Round((Get-Item $zipPath).Length / 1MB, 1)) MB, build $($head.Substring(0, 7)) ($state), protocol $protocol"
$zipPath
