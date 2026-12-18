# One-command build for LarpX Next (Windows PowerShell 5.1+).
# Run from the project root:  powershell -ExecutionPolicy Bypass -File scripts\build.ps1
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$launcher = Join-Path $root "launcher"
$env:PATH = "C:\Program Files\nodejs;$env:PATH"

# Optional hybrid helpers: C++ / C# are built when their toolchains are available.
foreach ($helper in @("tools\cpp\build.ps1", "tools\csharp\build.ps1")) {
    $script = Join-Path $root $helper
    if (Test-Path $script) {
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $script
        if ($LASTEXITCODE -ne 0) { throw "helper build failed: $helper" }
    }
}
$goExe = $env:GO_EXE
if (-not $goExe) { $goCmd = Get-Command go -ErrorAction SilentlyContinue; if ($goCmd) { $goExe = $goCmd.Source } }
if ($goExe -and (Test-Path $goExe) -and (Test-Path (Join-Path $root "tools\go\build.ps1"))) {
    $env:GO_EXE = $goExe
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root "tools\go\build.ps1")
    if ($LASTEXITCODE -ne 0) { throw "Go helper build failed" }
}

Push-Location $launcher
try {
    & "C:\Program Files\nodejs\npm.cmd" run build
    if ($LASTEXITCODE -ne 0) { throw "frontend build failed" }
    & "C:\Program Files\nodejs\npm.cmd" run tauri build
    if ($LASTEXITCODE -ne 0) { throw "tauri build failed" }
} finally {
    Pop-Location
}

Get-Process LarpXNext -ErrorAction SilentlyContinue | Stop-Process -Force
$built = Join-Path $launcher "src-tauri\target\release\larpx-next.exe"
$dest = Join-Path $root "LarpXNext.exe"
Copy-Item $built $dest -Force
Write-Host "Done: $dest ($((Get-Item $dest).Length) bytes)"
