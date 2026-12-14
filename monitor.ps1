# v3
param([int]$GamePid, [string]$OutFile, [int]$Seconds = 2)
$ErrorActionPreference = 'SilentlyContinue'
$smi = 'C:\Windows\System32\nvidia-smi.exe'
$inv = [Globalization.CultureInfo]::InvariantCulture
$head = 'ts,ram_free_mb,vram_used_mb,gpu_util,gpu_temp_c,gpu_power_w,gpu_clock_mhz,gpu_mem_clock_mhz,gpu_fan_pct,cpu_load,cpu_temp_c,cpu_clock_mhz,top_name,top_ws_mb'
Set-Content -Path $OutFile -Value $head -Encoding UTF8

function Num($v) {
    if ($null -eq $v -or "$v" -eq '') { return '' }
    try { return ([double]$v).ToString('0.##', [Globalization.CultureInfo]::InvariantCulture) } catch { return '' }
}
function Get-CpuTempC {
    try {
        $z = Get-CimInstance -Namespace 'root/wmi' -ClassName MSAcpi_ThermalZoneTemperature -ErrorAction Stop | Select-Object -First 1
        if ($z -and $z.CurrentTemperature) { return [math]::Round(($z.CurrentTemperature / 10) - 273.15, 1) }
    } catch {}
    return ''
}

while ($true) {
    $p = Get-Process -Id $GamePid -ErrorAction SilentlyContinue
    if (-not $p) { break }

    $ramFree = 0
    try { $ramFree = [int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1KB) } catch {}

    $vram = 0; $util = 0; $gtemp = ''; $gpower = ''; $gclk = ''; $gmclk = ''; $gfan = ''
    if (Test-Path $smi) {
        $q = 'memory.used,utilization.gpu,temperature.gpu,power.draw,clocks.gr,clocks.mem,fan.speed'
        $line = & $smi --query-gpu=$q --format=csv,noheader,nounits 2>$null | Select-Object -First 1
        if ($line) {
            $f = @($line -split ',' | ForEach-Object { $_.Trim() })
            if ($f.Count -ge 2) { [void][int]::TryParse($f[0], [ref]$vram); [void][int]::TryParse($f[1], [ref]$util) }
            if ($f.Count -ge 3 -and $f[2] -match '^\d+(\.\d+)?$') { $gtemp = $f[2] }
            if ($f.Count -ge 4 -and $f[3] -match '^\d+(\.\d+)?$') { $gpower = $f[3] }
            if ($f.Count -ge 5 -and $f[4] -match '^\d+(\.\d+)?$') { $gclk = $f[4] }
            if ($f.Count -ge 6 -and $f[5] -match '^\d+(\.\d+)?$') { $gmclk = $f[5] }
            if ($f.Count -ge 7 -and $f[6] -match '^\d+(\.\d+)?$') { $gfan = $f[6] }
        }
    }

    $cpu = 0; $cclk = ''
    try { $cpu = [int]((Get-CimInstance Win32_Processor | Measure-Object -Property LoadPercentage -Average).Average) } catch {}
    try { $cclk = [int](Get-CimInstance Win32_Processor | Select-Object -First 1 -ExpandProperty CurrentClockSpeed) } catch {}
    $ctemp = Get-CpuTempC

    $topName = ''; $topWs = 0
    $top = Get-Process | Where-Object { $_.Id -ne $GamePid -and $_.Id -ne $PID -and $_.Id -gt 4 } | Sort-Object WorkingSet64 -Descending | Select-Object -First 1
    if ($top) { $topName = $top.ProcessName -replace ',', '_'; $topWs = [int]($top.WorkingSet64 / 1MB) }

    $row = @(
        (Get-Date -Format 'HH:mm:ss'),
        [string]$ramFree,
        [string]$vram,
        [string]$util,
        (Num $gtemp),
        (Num $gpower),
        (Num $gclk),
        (Num $gmclk),
        (Num $gfan),
        [string]$cpu,
        (Num $ctemp),
        [string]$cclk,
        $topName,
        [string]$topWs
    ) -join ','
    Add-Content -Path $OutFile -Value $row -Encoding UTF8
    Start-Sleep -Seconds $Seconds
}
