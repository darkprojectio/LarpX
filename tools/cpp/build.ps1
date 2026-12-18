# Build the C++ Win32 probe helper with MSVC Build Tools.
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$bin = Join-Path $root "tools\bin"
$obj = Join-Path $root "tools\obj"
New-Item -ItemType Directory -Force -Path $bin, $obj | Out-Null
$vcvars = "C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat"
$src = Join-Path $PSScriptRoot "larpx_probe.cpp"
$exe = Join-Path $bin "larpx-probe-cpp.exe"
$bat = Join-Path $obj "build-probe.bat"
$lines = @(
  "@echo off",
  "call `"$vcvars`" >nul",
  "cd /d `"$obj`"",
  "cl /nologo /O2 /EHsc /std:c++17 /utf-8 /Fe:`"$exe`" `"$src`""
)
[IO.File]::WriteAllText($bat, ($lines -join "`r`n") + "`r`n", (New-Object Text.ASCIIEncoding))
cmd.exe /c "`"$bat`""
if ($LASTEXITCODE -ne 0) { throw "C++ build failed" }
Write-Host "Built: $exe"
