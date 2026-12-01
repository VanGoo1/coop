#requires -Version 5.1
<#
.SYNOPSIS
Build robot_host.exe (32-bit) with the port's LLVM-MinGW toolchain.
.DESCRIPTION
MatrixGame.dll is a 32-bit DLL, so its host must be 32-bit too. The toolchain comes from
tools/setup-windows.ps1 (run the port build once first); no WSL is needed.
Output: .local/robot_host/robot_host.exe, copied next to every built Rangers.exe
(.local/win*/*/bin), where the game looks for it (checklist rh-port).
#>
$ErrorActionPreference = 'Stop'
$project = Split-Path $PSScriptRoot -Parent
$clang = Get-ChildItem (Join-Path $project '.local/windows-tools') -Recurse -Filter 'i686-w64-mingw32-clang.exe' -ErrorAction SilentlyContinue |
    Select-Object -First 1
if (-not $clang) { throw 'LLVM-MinGW not found. Run tools/setup-windows.ps1 (or one port build) first.' }
$out = Join-Path $project '.local/robot_host'
New-Item -ItemType Directory -Force $out | Out-Null
$exe = Join-Path $out 'robot_host.exe'
& $clang.FullName -municode -mwindows -O2 -Wall -Wextra -Wno-unused-parameter -std=c11 -static `
    (Join-Path $PSScriptRoot 'robot_host.c') -o $exe -ld3d9 -lgdi32 -luser32 -lws2_32
if ($LASTEXITCODE -ne 0) { throw "robot_host build failed ($LASTEXITCODE)" }
Write-Host "Built: $exe"
Get-ChildItem (Join-Path $project '.local') -Directory -Filter 'win*' -ErrorAction SilentlyContinue | ForEach-Object {
    Get-ChildItem $_.FullName -Directory -ErrorAction SilentlyContinue | ForEach-Object {
        $bin = Join-Path $_.FullName 'bin'
        if (Test-Path (Join-Path $bin 'Rangers.exe')) {
            Copy-Item $exe $bin -Force
            Write-Host "Copied to: $bin"
        }
    }
}
