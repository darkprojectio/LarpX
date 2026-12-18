# Build the C# helper with the built-in .NET Framework compiler.
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$bin = Join-Path $root "tools\bin"
New-Item -ItemType Directory -Force -Path $bin | Out-Null
$csc = Join-Path $env:WINDIR "Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if (-not (Test-Path $csc)) { throw "csc.exe not found: $csc" }
$src = Join-Path $PSScriptRoot "LarpXProbe.cs"
$exe = Join-Path $bin "larpx-probe-cs.exe"
& $csc /nologo /optimize+ /out:$exe $src
if ($LASTEXITCODE -ne 0) { throw "C# build failed" }
Write-Host "Built: $exe"
