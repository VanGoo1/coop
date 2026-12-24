#requires -Version 5.1
<#
.SYNOPSIS
Write a package's update.txt, by which the launchers of the players find it, and publish both.
.DESCRIPTION
Takes the zip of package.ps1 (its last line). update.txt, written next to the zip, tells the
revision, the time of its commit (newer is later), the release's tag, the zip's name, size and
SHA-256; portable/Updater.cs reads it at releases/latest/download/update.txt.
-Publish makes the GitHub release with both files, the latest one: every launcher then offers it.
.github/workflows/coop-release.yml does that after each push to the branch coop.
#>
param([Parameter(Mandatory)][string]$Zip, [switch]$Publish)
$ErrorActionPreference = 'Stop'
$file = Get-Item $Zip
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$archive = [IO.Compression.ZipFile]::OpenRead($file.FullName)
try {
    $reader = New-Object IO.StreamReader $archive.GetEntry('SRHD-Coop/build.txt').Open()
    $build = $reader.ReadToEnd()
    $reader.Dispose()
} finally { $archive.Dispose() }
function Get-BuildValue([string]$Name) {
    $found = [regex]::Match($build, "(?m)^${Name}: *(.*?)\s*$")
    if (-not $found.Success) { throw "build.txt of $($file.Name) has no $Name" }
    $found.Groups[1].Value
}
$revision = Get-BuildValue 'Revision'
$committed = Get-BuildValue 'Committed'
$short = $revision.Substring(0, 7)
$tag = "coop-$($committed -replace '[-:]' -replace ' UTC' -replace ' ', '-')-$short"
$update = Join-Path $file.DirectoryName 'update.txt'
[IO.File]::WriteAllLines($update, @(
    "Revision: $revision"
    "Committed: $committed"
    "Tag: $tag"
    "File: $($file.Name)"
    "Size: $($file.Length)"
    "SHA256: $((Get-FileHash $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant())"))
Get-Content $update

if ($Publish) {
    # Named, as gh in a fork may take the repository it was forked from.
    if (-not $env:GH_REPO) { $env:GH_REPO = 'VanGoo1/coop' }
    if ($build -notmatch '(?m)^Build: \w+ \(clean\)') { throw 'Only a package of a committed tree is published' }
    $notes = Join-Path $file.DirectoryName 'release-notes.txt'
    [IO.File]::WriteAllText($notes, "Space Rangers HD co-op for Windows x64, build $short.`n`nPlayers who have a launcher with updates get it by the button Update. Otherwise download $($file.Name) and unpack it to a new folder. The game itself (version $(Get-BuildValue 'Game data')) is not inside.`n")
    # gh publishes the release only when both files are there.
    & gh release create $tag $file.FullName $update --target $revision --title "Co-op $committed, $short" --notes-file $notes --latest
    if ($LASTEXITCODE -ne 0) { throw "The release was not made ($LASTEXITCODE)" }
}
