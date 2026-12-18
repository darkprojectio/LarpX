# Build the Go helper (portable Go or go in PATH).
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$bin = Join-Path $root "tools\bin"
New-Item -ItemType Directory -Force -Path $bin | Out-Null
$go = $env:GO_EXE
if (-not $go) {
    $cmd = Get-Command go -ErrorAction SilentlyContinue
    if ($cmd) { $go = $cmd.Source }
}
if (-not $go -or -not (Test-Path $go)) { throw "Go compiler not found (set GO_EXE or install Go)" }
$env:GOTOOLCHAIN = "local"
$env:GOCACHE = Join-Path $env:TEMP "gigatool\gocache"
$env:GOPATH = Join-Path $env:TEMP "gigatool\gopath"
Push-Location $PSScriptRoot
try {
    & $go build -trimpath -ldflags "-s -w" -o "$bin\larpx-probe-go.exe" .
    if ($LASTEXITCODE -ne 0) { throw "Go build failed" }
} finally { Pop-Location }
Write-Host "Built: $bin\larpx-probe-go.exe"
