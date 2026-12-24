#requires -Version 5.1
<#
.SYNOPSIS
Build PlayCoop.ico from large.svg (48 px and up) and small.svg (below), drawn by Edge.
.DESCRIPTION
Needed only after a change of a drawing: the icon is in git, package.ps1 takes it as it is.
#>
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$edge = "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe"
$temp = Join-Path $env:TEMP "coop-icon-$PID"
New-Item -ItemType Directory $temp | Out-Null
try {
    # All sizes on one transparent page, one below another: Edge has a least window size.
    $sizes = 16, 20, 24, 32, 40, 48, 64, 128, 256
    $page = '<style>body{margin:0}img{position:absolute;left:0}</style>'
    $top = 0
    foreach ($size in $sizes) {
        $drawing = if ($size -lt 48) { 'small.svg' } else { 'large.svg' }
        $page += "<img src=""$(([Uri](Join-Path $PSScriptRoot $drawing)).AbsoluteUri)"" width=$size height=$size style=""top:${top}px"">"
        $top += $size
    }
    [IO.File]::WriteAllText("$temp\page.html", $page)
    $arguments = '--headless', '--disable-gpu', '--hide-scrollbars', '--force-device-scale-factor=1', '--default-background-color=00000000',
        "--user-data-dir=""$temp\edge""", "--window-size=600,$top", "--screenshot=""$temp\page.png""", """$(([Uri]"$temp\page.html").AbsoluteUri)"""
    $run = Start-Process $edge $arguments -PassThru -WindowStyle Hidden
    if (-not $run.WaitForExit(50000)) { $run.Kill(); throw 'Edge did not finish' }
    if (-not (Test-Path "$temp\page.png")) { throw 'Edge made no picture' }

    $sheet = New-Object Drawing.Bitmap "$temp\page.png"
    $images = @()
    $top = 0
    foreach ($size in $sizes) {
        $picture = $sheet.Clone((New-Object Drawing.Rectangle 0, $top, $size, $size), [Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $top += $size
        $bytes = New-Object IO.MemoryStream
        if ($size -eq 256) { $picture.Save($bytes, [Drawing.Imaging.ImageFormat]::Png) }
        else {
            # A bitmap of an icon: its header with twice the height, rows from the bottom, an empty mask.
            $writer = New-Object IO.BinaryWriter $bytes
            foreach ($value in 40, $size, ($size * 2)) { $writer.Write([int]$value) }
            $writer.Write([int16]1); $writer.Write([int16]32)
            foreach ($value in 1..6) { $writer.Write([int]0) }
            for ($y = $size - 1; $y -ge 0; $y--) { for ($x = 0; $x -lt $size; $x++) { $writer.Write($picture.GetPixel($x, $y).ToArgb()) } }
            $writer.Write((New-Object byte[] ([math]::Ceiling($size / 32) * 4 * $size)))
        }
        $picture.Dispose()
        $images += , $bytes.ToArray()
    }
    $sheet.Dispose()

    $file = New-Object IO.MemoryStream
    $writer = New-Object IO.BinaryWriter $file
    foreach ($value in 0, 1, $sizes.Count) { $writer.Write([int16]$value) }
    $offset = 6 + 16 * $sizes.Count
    for ($i = 0; $i -lt $sizes.Count; $i++) {
        $side = [byte]($sizes[$i] % 256)   # 0 means 256
        $writer.Write([byte[]]($side, $side, 0, 0))
        $writer.Write([int16]1); $writer.Write([int16]32)
        $writer.Write([int]$images[$i].Length); $writer.Write([int]$offset)
        $offset += $images[$i].Length
    }
    foreach ($image in $images) { $writer.Write([byte[]]$image) }
    $target = Join-Path $PSScriptRoot 'PlayCoop.ico'
    [IO.File]::WriteAllBytes($target, $file.ToArray())
    "$target, $([math]::Round($file.Length / 1KB)) KB: $($sizes -join ', ') px"
} finally { Start-Sleep -Milliseconds 500; Remove-Item $temp -Recurse -Force -Confirm:$false -ErrorAction SilentlyContinue }
