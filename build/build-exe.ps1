param(
    [string]$Configuration = 'Release'
)

$root = Split-Path $PSScriptRoot -Parent
$csc  = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) {
    $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe'
}
if (-not (Test-Path $csc)) {
    Write-Error 'Не найден csc.exe (.NET Framework 4.x). Поставь .NET Framework 4.8 и повтори.'
    exit 1
}

$out = Join-Path $root 'LarpX.exe'
& $csc /nologo /target:winexe /optimize+ /platform:anycpu `
    "/win32icon:$root\assets\icon.ico" `
    "/out:$out" `
    "$root\src\Launcher.cs"

if ($LASTEXITCODE -ne 0) { Write-Error "csc вернул $LASTEXITCODE"; exit $LASTEXITCODE }
Write-Output ("Готово: {0} ({1:N0} КБ)" -f $out, ((Get-Item $out).Length / 1KB))
