# One-command build for LarpX Next (Windows PowerShell 5.1+).
# Run from the project root:  powershell -ExecutionPolicy Bypass -File scripts\build.ps1
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$launcher = Join-Path $root "launcher"
$env:PATH = "C:\Program Files\nodejs;$env:PATH"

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
