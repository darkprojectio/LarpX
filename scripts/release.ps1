# Build and publish a LarpX Next release to GitHub.
# Requires GH_TOKEN (or %TEMP%\gigatool\gh-token.txt).
# Run from the project root:  powershell -ExecutionPolicy Bypass -File scripts\release.ps1 -Version 4.1.0
param([Parameter(Mandatory=$true)][string]$Version, [switch]$Prerelease)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$token = $env:GH_TOKEN
if (-not $token) { $tp = Join-Path $env:TEMP "gigatool\gh-token.txt"; if (Test-Path $tp) { $token = (Get-Content $tp -Raw).Trim() } }
if (-not $token) { throw "GH_TOKEN is required" }
$headers = @{ Authorization = "Bearer $token"; "User-Agent" = "LarpXNext"; Accept = "application/vnd.github+json" }
$repo = "sunsetcomp/LarpX"
$out = Join-Path $env:TEMP "gigatool\rel$($Version.Replace('.',''))"
if (Test-Path $out) { Remove-Item $out -Recurse -Force }
New-Item -ItemType Directory -Path "$out\app\data", "$out\srcroot\launcher\src-tauri" -Force | Out-Null
Copy-Item "$root\LarpXNext.exe", "$root\README.md", "$root\screenshot-home.png", "$root\screenshot-en.png", "$root\release-banner.png" "$out\app\" -Force
foreach ($x in "tweaks.json", "lang", "presets", "saves", "plugins") {
    $src = "$root\data\$x"
    if (Test-Path $src) { Copy-Item $src "$out\app\data\$x" -Recurse -Force }
}
if (Test-Path "$root\tools") { Copy-Item "$root\tools" "$out\app\tools" -Recurse -Force }
$zapp = "$out\LarpXNext-$Version-win64.zip"
Compress-Archive -Path "$out\app\*" -DestinationPath $zapp -CompressionLevel Optimal
# Source archive: everything except node_modules, target, dist and ai_secret.rs.
Copy-Item "$root\README.md", "$root\CHANGELOG.md", "$root\ARCHITECTURE.md", "$root\CONTRIBUTING.md", "$root\SECURITY.md", "$root\screenshot-home.png", "$root\screenshot-en.png", "$root\release-banner.png", "$root\lx-logo.png", "$root\lx-logo.svg" "$out\srcroot\" -Force -ErrorAction SilentlyContinue
Copy-Item "$root\.github", "$root\scripts", "$root\site" "$out\srcroot\" -Recurse -Force
if (Test-Path "$root\tools") { Copy-Item "$root\tools" "$out\srcroot\tools" -Recurse -Force }
Copy-Item "$root\launcher\index.html", "$root\launcher\overlay.html", "$root\launcher\package.json", "$root\launcher\tsconfig.json", "$root\launcher\vite.config.ts", "$root\.gitattributes", "$root\.gitignore" "$out\srcroot\" -Force
Copy-Item "$root\launcher\src", "$root\launcher\src-tauri\src", "$root\launcher\src-tauri\capabilities", "$root\launcher\src-tauri\icons" (Join-Path "$out\srcroot\launcher" "src-tauri") -Recurse -Force -ErrorAction SilentlyContinue
Copy-Item "$root\launcher\public" "$out\srcroot\launcher\public" -Recurse -Force -ErrorAction SilentlyContinue
Get-ChildItem "$root\launcher\src-tauri" -File | Where-Object { $_.Name -in @("Cargo.toml", "Cargo.lock", "tauri.conf.json", "build.rs") } | ForEach-Object { Copy-Item $_.FullName "$out\srcroot\launcher\src-tauri\" -Force }
Remove-Item "$out\srcroot\launcher\src-tauri\src\ai_secret.rs" -Force -ErrorAction SilentlyContinue
"pub fn key() -> String {`n    String::from(`"PUT_YOUR_ANYMODEL_KEY_HERE`")`n}`n`npub fn owner_code() -> String {`n    String::from(`"0000`")`n}`n`npub fn owner_pc_hash() -> u64 { 0 }`n" | Set-Content "$out\srcroot\launcher\src-tauri\src\ai_secret.rs" -Encoding UTF8
$zsrc = "$out\LarpXNext-Source-$Version.zip"
Compress-Archive -Path "$out\srcroot\*" -DestinationPath $zsrc -CompressionLevel Optimal
$sums = @(); foreach ($f in $zapp, $zsrc, "$out\app\LarpXNext.exe") { $sums += "$((Get-FileHash $f -Algorithm SHA256).Hash.ToLower())  $(Split-Path $f -Leaf)" }
[IO.File]::WriteAllText("$out\SHA256SUMS.txt", ($sums -join "`n") + "`n", (New-Object Text.UTF8Encoding($false)))
$notesFile = Join-Path $root "scripts\release-notes-$Version.md"
$notes = if (Test-Path $notesFile) { [IO.File]::ReadAllText($notesFile, [Text.Encoding]::UTF8) } else { "" }
$pre = [bool]$Prerelease; $relName = if ($pre) { "LarpX Next $Version Beta" } else { "LarpX Next $Version" }; $relObj = @{ tag_name = "v$Version"; name = $relName; draft = $false; prerelease = $pre }
if ($notes) { $relObj.body = $notes }
$body = [Text.Encoding]::UTF8.GetBytes(($relObj | ConvertTo-Json -Compress -Depth 4))
$rel = Invoke-RestMethod -Method Post -Uri "https://api.github.com/repos/$repo/releases" -Headers $headers -ContentType "application/json; charset=utf-8" -Body $body -TimeoutSec 30
foreach ($n in "LarpXNext-$Version-win64.zip", "LarpXNext-Source-$Version.zip", "SHA256SUMS.txt") {
    Invoke-RestMethod -Method Post -Uri "https://uploads.github.com/repos/$repo/releases/$($rel.id)/assets?name=$n" -Headers $headers -InFile "$out\$n" -ContentType "application/octet-stream" -TimeoutSec 600 | Out-Null
    Write-Host "uploaded $n"
}
Write-Host "Release: $($rel.html_url)"
