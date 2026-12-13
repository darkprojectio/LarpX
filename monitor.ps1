param([int]$GamePid, [string]$OutFile, [int]$Seconds = 2)
$ErrorActionPreference = 'SilentlyContinue'
$smi = 'C:\Windows\System32\nvidia-smi.exe'
$head = 'ts,ram_free_mb,vram_used_mb,gpu_util,cpu_load,top_name,top_ws_mb'
Set-Content -Path $OutFile -Value $head -Encoding UTF8
while ($true) {
    $p = Get-Process -Id $GamePid -ErrorAction SilentlyContinue
    if (-not $p) { break }
    $ramFree = 0
    try { $ramFree = [int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1KB) } catch {}
    $vram = 0; $util = 0
    if (Test-Path $smi) {
        $line = & $smi --query-gpu=memory.used,utilization.gpu --format=csv,noheader,nounits 2>$null | Select-Object -First 1
        if ($line -match '(\d+)\s*,\s*(\d+)') { $vram = [int]$Matches[1]; $util = [int]$Matches[2] }
    }
    $cpu = 0
    try { $cpu = [int]((Get-CimInstance Win32_Processor | Measure-Object -Property LoadPercentage -Average).Average) } catch {}
    $topName = ''; $topWs = 0
    $top = Get-Process | Where-Object { $_.Id -ne $GamePid -and $_.Id -ne $PID -and $_.Id -gt 4 } | Sort-Object WorkingSet64 -Descending | Select-Object -First 1
    if ($top) { $topName = $top.ProcessName; $topWs = [int]($top.WorkingSet64 / 1MB) }
    ('{0},{1},{2},{3},{4},{5},{6}' -f (Get-Date -Format 'HH:mm:ss'), $ramFree, $vram, $util, $cpu, $topName, $topWs) | Add-Content -Path $OutFile -Encoding UTF8
    Start-Sleep -Seconds $Seconds
}
