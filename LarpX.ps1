# LarpX launcher for LarpCity (GTA VI recomp)
# GTA VI style UI + auto-tuned presets by VRAM.
param([switch]$ScanOnly, [string]$UiLang = '', [switch]$I18nAudit)

if (-not $ScanOnly) { Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase }

$Root      = Split-Path -Parent $MyInvocation.MyCommand.Path
$LangFile  = Join-Path $Root 'ui.json'
$script:Tweaks = @()
try { $tf = Join-Path $Root 'tweaks.json'; if (Test-Path $tf) { $raw = Get-Content $tf -Raw -Encoding UTF8 | ConvertFrom-Json; $script:Tweaks = @($raw | ForEach-Object { $_ }) } } catch {}

$script:InstanceMutex = $null
if (-not $ScanOnly) {
    try {
        $script:InstanceMutex = New-Object System.Threading.Mutex($false, 'LarpX_Launcher_SingleInstance')
        if (-not $script:InstanceMutex.WaitOne(0)) { exit }
    } catch {}
}

function Test-LauncherFolder([string]$path) {
    if (-not $path) { return $false }
    $full = $path.TrimEnd([char]'\', [char]'/')
    $rootFull = ([string]$Root).TrimEnd([char]'\', [char]'/')
    if ($rootFull -and ($full -ieq $rootFull)) { return $true }
    if ([System.IO.File]::Exists((Join-Path $full 'LarpX.ps1'))) { return $true }
    if ([System.IO.File]::Exists((Join-Path $full 'LarpX.exe'))) { return $true }
    $leaf = Split-Path $full -Leaf
    return ($leaf -ieq 'LarpStarter')
}
function Test-RunnerFolder([string]$path) {
    if (-not $path) { return $false }
    $full = $path.TrimEnd([char]'\', [char]'/')
    if (-not $full -or -not [System.IO.Directory]::Exists($full)) { return $false }
    if (Test-LauncherFolder $full) { return $false }
    if ([System.IO.File]::Exists((Join-Path $full 'vodka-launcher.exe'))) { return $true }
    if ([System.IO.File]::Exists((Join-Path $full 'vodka.exe'))) { return $true }
    if ([System.IO.File]::Exists((Join-Path $full 'bin\launch.ps1'))) { return $true }
    if ([System.IO.File]::Exists((Join-Path $full 'bin\larp.exe'))) { return $true }
    return $false
}
$script:ScanSkipDirs = @('windows', 'programdata', '$recycle.bin', 'system volume information', 'recovery', 'perflogs', 'appdata', 'windowsapps', 'node_modules', '.git', '.cache', 'users', 'driverstore', 'winsxs', 'program files', 'program files (x86)', 'common files', 'windows.old', '$windows.~bt', 'onedrive', 'yandex.disk', 'dropbox', 'msocache', 'cache', 'data', 'logs', 'shaders', 'pipelines', 'dlss', 'fsr', 'streamline', 'webview')
$script:RunnerCache = $null
$script:RunnerCacheAt = [datetime]::MinValue

function Get-RunnerRoots {
    $roots = New-Object System.Collections.Generic.List[string]
    $cur = $Root
    for ($i = 0; $i -lt 4; $i++) {
        if (-not $cur) { break }
        $roots.Add($cur)
        $cur = Split-Path $cur -Parent
    }
    foreach ($d in @((Join-Path $env:USERPROFILE 'Desktop'), (Join-Path $env:USERPROFILE 'Downloads'),
                     (Join-Path $env:USERPROFILE 'Documents'), $env:USERPROFILE,
                     'C:\Games', 'D:\Games', 'E:\Games', 'C:\Game', 'D:\Game')) {
        if ($d -and (Test-Path -LiteralPath $d)) { $roots.Add($d) }
    }
    foreach ($drv in @('C:\', 'D:\', 'E:\', 'F:\', 'G:\')) {
        if (-not (Test-Path -LiteralPath $drv)) { continue }
        $fixed = $false
        try {
            $di = New-Object System.IO.DriveInfo($drv)
            $fixed = ($di.DriveType -eq [System.IO.DriveType]::Fixed)
        } catch { $fixed = $false }
        if ($fixed) { $roots.Add($drv) }
    }
    return @($roots | Select-Object -Unique)
}

function Find-RunnerFolders {
    if ($script:RunnerCache -and ((Get-Date) - $script:RunnerCacheAt).TotalSeconds -lt 60) { return $script:RunnerCache }
    $res = New-Object System.Collections.Generic.List[string]
    $seen = New-Object 'System.Collections.Generic.HashSet[string]'
    $add = {
        param([string]$p)
        if (-not $p) { return }
        $full = $p.TrimEnd([char]'\', [char]'/')
        if (-not $full) { return }
        if (-not (Test-RunnerFolder $full)) { return }
        if ($seen.Add($full.ToLowerInvariant())) { [void]$res.Add($full) }
    }
    foreach ($root in @(Get-RunnerRoots)) {
        if (-not $root -or -not (Test-Path -LiteralPath $root)) { continue }
        $rootSw = [System.Diagnostics.Stopwatch]::StartNew()
        & $add $root
        $isDrive = ($root.Length -le 3)
        $leafRoot = ''
        try { $leafRoot = ([System.IO.Path]::GetFileName($root.TrimEnd([char]'\'))).ToLowerInvariant() } catch { $leafRoot = '' }
        if ($isDrive) {
            $maxDepth = 3; $budget = 2200
        } elseif ($root -ieq $env:USERPROFILE) {
            $maxDepth = 2; $budget = 700
        } elseif ($leafRoot -in @('desktop', 'downloads')) {
            $maxDepth = 4; $budget = 1200
        } elseif ($leafRoot -in @('documents', 'games', 'game')) {
            $maxDepth = 4; $budget = 800
        } else {
            $maxDepth = 3; $budget = 600
        }
        $queue = New-Object System.Collections.Generic.Queue[object]
        $queue.Enqueue(@($root.TrimEnd([char]'\'), 0))
        $visited = 0
        while ($queue.Count -gt 0 -and $visited -lt $budget) {
            $item = $queue.Dequeue()
            $dir = [string]$item[0]
            $lvl = [int]$item[1]
            if ($lvl -ge $maxDepth) { continue }
            $kids = @()
            try { $kids = [System.IO.Directory]::GetDirectories($dir) } catch { continue }
            foreach ($k in $kids) {
                $visited++
                if ($visited -gt $budget) { break }
                $leaf = [System.IO.Path]::GetFileName($k)
                if (-not $leaf) { continue }
                if ($script:ScanSkipDirs -contains $leaf.ToLowerInvariant()) { continue }
                if ($seen.Contains($k.ToLowerInvariant())) { continue }
                if (Test-RunnerFolder $k) {
                    [void]$seen.Add($k.ToLowerInvariant())
                    [void]$res.Add($k)
                    continue
                }
                $queue.Enqueue(@($k, $lvl + 1))
            }
        }
        $rootSw.Stop()
        if (-not $script:RunnerTimings) { $script:RunnerTimings = @{} }
        $script:RunnerTimings[$root] = $rootSw.ElapsedMilliseconds
    }
    $script:RunnerCache = @($res)
    $script:RunnerCacheAt = Get-Date
    return $script:RunnerCache
}

# ---- 1.8: game folder auto-detect --------------------------------------
function Find-GameDir {
    $hints = New-Object System.Collections.Generic.List[string]
    $addHint = {
        param([string]$p)
        if (-not $p) { return }
        $full = $p.TrimEnd([char]'\', [char]'/')
        if (-not $full) { return }
        if (-not $hints.Contains($full)) { [void]$hints.Add($full) }
    }
    & $addHint $Root
    $p1 = Split-Path $Root -Parent
    & $addHint $p1
    if ($p1) {
        & $addHint (Split-Path $p1 -Parent)
        & $addHint (Join-Path $p1 'Game')
    }
    foreach ($r in @(Find-RunnerFolders)) {
        & $addHint $r
        & $addHint (Join-Path $r 'Game')
        $rp = Split-Path $r -Parent
        if ($rp) {
            & $addHint $rp
            & $addHint (Join-Path $rp 'Game')
        }
        try {
            $gd = Join-Path $r 'game-dir.txt'
            if (Test-Path -LiteralPath $gd) { & $addHint ((Get-Content -LiteralPath $gd -TotalCount 1).Trim()) }
        } catch {}
    }
    foreach ($fr in @($script:FoundRuntimes)) {
        if (-not $fr) { continue }
        & $addHint $fr
        try {
            $gd = Join-Path $fr 'game-dir.txt'
            if (Test-Path -LiteralPath $gd) { & $addHint ((Get-Content -LiteralPath $gd -TotalCount 1).Trim()) }
        } catch {}
    }
    foreach ($d in @((Join-Path $env:USERPROFILE 'Desktop'), (Join-Path $env:USERPROFILE 'Downloads'),
                     'C:\Games', 'D:\Games', 'E:\Games')) {
        if ($d -and (Test-Path -LiteralPath $d)) { & $addHint $d }
    }
    foreach ($drv in @('C:\', 'D:\', 'E:\', 'F:\', 'G:\')) {
        if (Test-Path -LiteralPath $drv) { & $addHint $drv }
    }

    foreach ($h in $hints) {
        try { if (Test-Path -LiteralPath (Join-Path $h 'game_scarlett_master.exe')) { return $h } } catch {}
    }

    $budget = 6000
    foreach ($root in $hints) {
        if (-not $root -or -not (Test-Path -LiteralPath $root)) { continue }
        $queue = New-Object System.Collections.Generic.Queue[object]
        $queue.Enqueue(@($root.TrimEnd([char]'\'), 0))
        $visited = 0
        while ($queue.Count -gt 0 -and $visited -lt $budget) {
            $item = $queue.Dequeue()
            $dir = [string]$item[0]
            $lvl = [int]$item[1]
            try { if (Test-Path -LiteralPath (Join-Path $dir 'game_scarlett_master.exe')) { return $dir } } catch {}
            if ($lvl -ge 4) { continue }
            $kids = @()
            try { $kids = [System.IO.Directory]::GetDirectories($dir) } catch { continue }
            foreach ($k in $kids) {
                $visited++
                if ($visited -gt $budget) { break }
                $leaf = [System.IO.Path]::GetFileName($k)
                if (-not $leaf) { continue }
                if ($script:ScanSkipDirs -contains $leaf.ToLowerInvariant()) { continue }
                $queue.Enqueue(@($k, $lvl + 1))
            }
        }
    }
    return $null
}

if ($ScanOnly) {
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $found = @(Find-RunnerFolders)
    $sw.Stop()
    "version   = 2.7.0"
    "launcher  = $Root"
    "runners   = $($found.Count)"
    "scan-ms   = $($sw.ElapsedMilliseconds)"
    foreach ($f in $found) {
        $gd = ''
        try {
            $gf = Join-Path $f 'game-dir.txt'
            if (Test-Path -LiteralPath $gf) { $gd = (Get-Content -LiteralPath $gf -TotalCount 1).Trim() }
        } catch {}
        $kind = 'larp'
        if (Test-Path -LiteralPath (Join-Path $f 'vodka.exe')) { $kind = 'vodka' }
        elseif (-not (Test-Path -LiteralPath (Join-Path $f 'bin\launch.ps1'))) { $kind = 'direct' }
        $line = "  [{0}] {1}" -f $kind, $f
        if ($gd) { $line += "  game-dir=$gd" }
        $line
    }
    if ($script:RunnerTimings) {
        "-- timings --"
        $script:RunnerTimings.GetEnumerator() | Sort-Object Value -Descending | ForEach-Object { "  {0,5} ms  {1}" -f $_.Value, $_.Key }
    }
    $sw2 = [System.Diagnostics.Stopwatch]::StartNew()
    $game = Find-GameDir
    $sw2.Stop()
    "game      = $game"
    "game-ms   = $($sw2.ElapsedMilliseconds)"
    exit
}

# ---- settings first: the runtime folder lives in ui.json ----
$script:Lang = 'ru'; $script:Theme = 'vice'; $script:SoundOn = $true; $script:VideoOn = $true
$script:NotifyOn = $true; $script:OwnerMode = $false; $script:Version = '2.7.0'; $script:TelegramUrl = 'https://t.me/larpxcommunity'
$script:RT = $Root
if (Test-Path $LangFile) {
    try {
        $cfg = Get-Content $LangFile -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($cfg.lang) { $script:Lang = $cfg.lang }
        if ($cfg.theme) { $script:Theme = $cfg.theme }
        if ($cfg.telegram) { $script:TelegramUrl = [string]$cfg.telegram }
        if ($null -ne $cfg.sound) { $script:SoundOn = [bool]$cfg.sound }
        if ($null -ne $cfg.video) { $script:VideoOn = [bool]$cfg.video }
        if ($null -ne $cfg.notify) { $script:NotifyOn = [bool]$cfg.notify }
        if ($null -ne $cfg.owner) { $script:OwnerMode = [bool]$cfg.owner }
        if ($cfg.runtime) {
            $rtCand = [string]$cfg.runtime
            if (Test-RunnerFolder $rtCand) { $script:RT = $rtCand }
        }
    } catch {}
}
$RT        = $script:RT
$script:LxStarted = Get-Date
$script:Launches = 0
try { if ($cfg -and $null -ne $cfg.launches) { $script:Launches = [int]$cfg.launches } } catch {}
$script:Launches++
if (-not (Test-RunnerFolder $RT)) {
    $found = @(Find-RunnerFolders)
    $starter = @($found | Where-Object { Test-Path -LiteralPath (Join-Path $_ 'bin\launch.ps1') })
    $named = @($starter | Where-Object { (Split-Path $_ -Leaf) -ieq 'Larp' })
    if ($named.Count -gt 0) { $script:RT = [string]$named[0] }
    elseif ($starter.Count -gt 0) { $script:RT = [string]$starter[0] }
    elseif ($found.Count -gt 0) { $script:RT = [string]$found[0] }
    $RT = $script:RT
}

function Read-LogTail([string]$path, [int]$n = 24) {
    if (-not $path -or -not (Test-Path -LiteralPath $path)) { return @() }
    try {
        $res = @(Get-Content -LiteralPath $path -Tail $n -Encoding UTF8 -ErrorAction Stop)
        $esc = [char]27
        return @($res | ForEach-Object { [regex]::Replace($_, "$esc\[[0-9;]*m", '') })
    } catch { return @() }
}

function Get-VodkaLog([string]$path) {
    try {
        $f = Get-ChildItem -LiteralPath $path -Filter 'RTXMFG-vodka-*.log' -File -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if ($f) { return $f.FullName }
    } catch {}
    return ''
}
$BinDir    = Join-Path $RT 'bin'
$script:IsVodka = Test-Path (Join-Path $RT 'vodka.exe')
$LarpExe   = if ($script:IsVodka) { Join-Path $RT 'vodka.exe' } else { Join-Path $BinDir 'larp.exe' }
$OptIni    = Join-Path $RT 'options.ini'
if (-not (Test-Path -LiteralPath $OptIni)) { $OptIni = Join-Path $Root 'options.ini' }
$LogDir    = Join-Path $Root 'logs'
$PlayLog   = if ($script:IsVodka) { Get-VodkaLog $RT } else { Join-Path $RT 'logs\play.log' }
$ErrLog    = $PlayLog + '.err'
$DataRoot  = Join-Path $RT 'data'


$script:SelfPath = $PSCommandPath
if (-not $script:SelfPath) { $script:SelfPath = $MyInvocation.MyCommand.Path }
$script:CrashLog = Join-Path $Root 'last-error.log'
trap {
    try { ('[' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + '] ' + $_.Exception.Message + [Environment]::NewLine + $_.ScriptStackTrace) | Add-Content -Path $script:CrashLog -Encoding UTF8 } catch {}
    break
}

$GameDir = ''
$GameDirFile = Join-Path $Root 'game-dir.txt'
if (Test-Path $GameDirFile) { $GameDir = (Get-Content $GameDirFile -TotalCount 1).Trim() }

$ProfileDir = $null
if (-not (Test-Path $DataRoot)) { try { New-Item -ItemType Directory -Force $DataRoot | Out-Null } catch {} }
if (Test-Path $DataRoot) {
    try { $ProfileDir = (Get-ChildItem $DataRoot -Directory -ErrorAction Stop | Sort-Object Name | Select-Object -First 1).FullName } catch {}
}
$SettingsIni = if ($ProfileDir) { Join-Path $ProfileDir 'settings.ini' } else { $null }

if ($script:Lang -notin @('ru', 'en', 'uk', 'de', 'es')) { $script:Lang = 'ru' }
if ($UiLang) { $script:Lang = $UiLang }
if ($script:Lang -notin @('ru', 'en', 'uk', 'de', 'es')) { $script:Lang = 'ru' }
if ($script:Theme -notin @('vice', 'violet', 'ice')) { $script:Theme = 'vice' }
function Save-UiSettings {
    $wx = $null; $wy = $null
    try { if ($script:Win) { $wx = [int]$script:Win.Left; $wy = [int]$script:Win.Top } } catch {}
    @{ lang = $script:Lang; theme = $script:Theme; sound = $script:SoundOn; video = $script:VideoOn
       notify = $script:NotifyOn; owner = $script:OwnerMode; telegram = $script:TelegramUrl
       runtime = $script:RT; winX = $wx; winY = $wy; launches = $script:Launches } |
        ConvertTo-Json | Set-Content -Path $LangFile -Encoding UTF8
}
$themeMaps = @{
    violet = [ordered]@{ '#FF2E6A' = '#A855F7'; '#FF5C86' = '#C084FC'; '#59FF2E6A' = '#59A855F7'; '#33FF5C86' = '#33C084FC'; '#FFE9F0' = '#F5EBFF'; '#FF8FAE' = '#D8B4FE'; '#FFFF5C86' = '#FFC084FC'; '#33FF2E6A' = '#33A855F7'; '#FF7FA6' = '#D8B4FE'; '#26FF2E6A' = '#26A855F7' }
    ice    = [ordered]@{ '#FF2E6A' = '#22D3EE'; '#FF5C86' = '#67E8F9'; '#59FF2E6A' = '#5922D3EE'; '#33FF5C86' = '#3367E8F9'; '#FFE9F0' = '#ECFEFF'; '#FF8FAE' = '#A5F3FC'; '#FFFF5C86' = '#FF67E8F9'; '#33FF2E6A' = '#3322D3EE'; '#FF7FA6' = '#A5F3FC'; '#26FF2E6A' = '#2622D3EE' }
}

$tr = @{
    ru = @{
        ready = 'ГОТОВ К ЗАПУСКУ'; running = 'ИГРА ЗАПУЩЕНА'; stopped = 'ОСТАНОВЛЕНО'; closed = 'ИГРА ЗАКРЫТА'
        launch = 'ЗАПУСТИТЬ ИГРУ'; stop = 'ОСТАНОВИТЬ'
        fpsLine = '{0} fps · {1} мс/кадр'
        avgNone = 'среднего ещё нет — запусти игру'
        avg = 'средний {0:N1} fps за последние {1} замеров'
        noUpscaler = 'без апскейлера'; noFg = 'без FG'
        done = 'Готово'
        noGame = 'Не найдена игра: проверь game-dir.txt (configure.cmd)'
        gameNotFound = 'Игра не найдена — запусти configure.cmd или поправь game-dir.txt'
        procStarted = 'Процесс {0} · {1} · {2} fps'
        procExited = 'Процесс завершён (код {0})'
        launchError = 'Ошибка запуска: {0}'
        presetApplied = 'Применён профиль: {0}'
        tuneDone = 'Автонастройка выполнена'
        rollbackDone = 'Откат выполнен'
        nvRequested = 'Запущен nv-profile (подтверди UAC)'
        nvError = 'nv-profile: {0}'
        savesBackup = 'Бэкап сохранений: {0}'
        backupError = 'Бэкап: {0}'
        noSaves = 'Сохранений пока нет'
        noData = 'Папка data не найдена'
        crashEmpty = 'Краш-лог пуст или не найден — хороший знак'
        logEmpty = 'Лога ещё нет'
        working = 'Работаю…'
        cpu = 'CPU'; ram = 'ОЗУ'; vram = 'VRAM'; free = 'свободно'
        tuneHint = 'Выбери пункты и нажми «ОПТИМИЗИРОВАТЬ». Все изменения Windows пишутся в backup\windows-backup.json — их можно откатить.'
        tuneIntro = 'Готово к запуску — нажми «ОПТИМИЗИРОВАТЬ».'
        workPlan = 'План питания: Высокая производительность'
        tuneLs = 'Автонастройка'
        statsSaved = 'Статистика сохранена: {0}'
        noStats = 'Статистики пока нет — поиграй'
        hwLine = '{0} · ОЗУ {1} ГБ · {2} · {3} ГБ VRAM · свободно {4} ГБ'
    }
    en = @{
        ready = 'READY TO LAUNCH'; running = 'GAME IS RUNNING'; stopped = 'STOPPED'; closed = 'GAME CLOSED'
        launch = 'LAUNCH GAME'; stop = 'STOP'
        fpsLine = '{0} fps · {1} ms/frame'
        avgNone = 'no average yet — start the game'
        avg = 'average {0:N1} fps over last {1} samples'
        noUpscaler = 'no upscaler'; noFg = 'no FG'
        done = 'Ready'
        noGame = 'Game not found: check game-dir.txt (configure.cmd)'
        gameNotFound = 'Game not found — run configure.cmd or fix game-dir.txt'
        procStarted = 'Process {0} · {1} · {2} fps'
        procExited = 'Process exited (code {0})'
        launchError = 'Launch error: {0}'
        presetApplied = 'Preset applied: {0}'
        tuneDone = 'Auto-tune finished'
        rollbackDone = 'Rollback finished'
        nvRequested = 'nv-profile started (confirm UAC)'
        nvError = 'nv-profile: {0}'
        savesBackup = 'Saves backed up: {0}'
        backupError = 'Backup: {0}'
        noSaves = 'No saves yet'
        noData = 'data folder not found'
        crashEmpty = 'Crash log is empty or missing — good sign'
        logEmpty = 'No log yet'
        working = 'Working…'
        cpu = 'CPU'; ram = 'RAM'; vram = 'VRAM'; free = 'free'
        tuneHint = 'Pick the items and press OPTIMIZE. Every Windows change is written to backup\windows-backup.json and can be rolled back.'
        tuneIntro = 'Ready — press OPTIMIZE.'
        workPlan = 'Power plan: High performance'
        tuneLs = 'Auto-tune'
        statsSaved = 'Stats saved: {0}'
        noStats = 'No stats yet — play first'
        hwLine = '{0} · RAM {1} GB · {2} · {3} GB VRAM · {4} GB free'
    }
    uk = @{
        ready = 'ГОТОВО ДО ЗАПУСКУ'; running = 'ГРА ЗАПУЩЕНА'; stopped = 'ЗУПИНЕНО'; closed = 'ГРА ЗАКРИТА'
        launch = 'ЗАПУСТИТИ ГРУ'; stop = 'ЗУПИНИТИ'
        fpsLine = '{0} fps · {1} мс/кадр'
        avgNone = 'середнього ще немає — запусти гру'
        avg = 'середній {0:N1} fps за останні {1} замірів'
        noUpscaler = 'без апскейлера'; noFg = 'без FG'
        done = 'Готово'
        noGame = 'Гру не знайдено: перевір game-dir.txt (configure.cmd)'
        gameNotFound = 'Гру не знайдено — запусти configure.cmd або виправ game-dir.txt'
        procStarted = 'Процес {0} · {1} · {2} fps'
        procExited = 'Процес завершено (код {0})'
        launchError = 'Помилка запуску: {0}'
        presetApplied = 'Застосовано профіль: {0}'
        tuneDone = 'Автоналаштування виконано'
        rollbackDone = 'Відкат виконано'
        nvRequested = 'Запущено nv-profile (підтверди UAC)'
        nvError = 'nv-profile: {0}'
        savesBackup = 'Бекап збережень: {0}'
        backupError = 'Бекап: {0}'
        noSaves = 'Збережень ще немає'
        noData = 'Папку data не знайдено'
        crashEmpty = 'Краш-лог порожній або не знайдений — добрий знак'
        logEmpty = 'Логу ще немає'
        working = 'Працюю…'
        cpu = 'CPU'; ram = 'ОЗП'; vram = 'VRAM'; free = 'вільно'
        tuneHint = 'Обери пункти й натисни «ОПТИМІЗУВАТИ». Усі зміни Windows записуються в backup\windows-backup.json — їх можна відкотити.'
        tuneIntro = 'Готово до запуску — натисни «ОПТИМІЗУВАТИ».'
        workPlan = 'План живлення: Висока продуктивність'
        tuneLs = 'Автоналаштування'
        statsSaved = 'Статистику збережено: {0}'
        noStats = 'Статистики поки немає — пограй'
        hwLine = '{0} · ОЗП {1} ГБ · {2} · {3} ГБ VRAM · вільно {4} ГБ'
    }
    de = @{
        ready = 'BEREIT ZUM START'; running = 'SPIEL LÄUFT'; stopped = 'GESTOPPT'; closed = 'SPIEL BEENDET'
        launch = 'SPIEL STARTEN'; stop = 'STOPPEN'
        fpsLine = '{0} fps · {1} ms/Bild'
        avgNone = 'noch kein Durchschnitt — starte das Spiel'
        avg = 'Durchschnitt {0:N1} fps über die letzten {1} Messungen'
        noUpscaler = 'ohne Upscaler'; noFg = 'ohne FG'
        done = 'Fertig'
        noGame = 'Spiel nicht gefunden: prüfe game-dir.txt (configure.cmd)'
        gameNotFound = 'Spiel nicht gefunden — starte configure.cmd oder korrigiere game-dir.txt'
        procStarted = 'Prozess {0} · {1} · {2} fps'
        procExited = 'Prozess beendet (Code {0})'
        launchError = 'Startfehler: {0}'
        presetApplied = 'Profil angewendet: {0}'
        tuneDone = 'Auto-Tuning abgeschlossen'
        rollbackDone = 'Rollback abgeschlossen'
        nvRequested = 'nv-profile gestartet (UAC bestätigen)'
        nvError = 'nv-profile: {0}'
        savesBackup = 'Spielstände gesichert: {0}'
        backupError = 'Backup: {0}'
        noSaves = 'Noch keine Spielstände'
        noData = 'Ordner data nicht gefunden'
        crashEmpty = 'Crash-Log ist leer oder fehlt — gutes Zeichen'
        logEmpty = 'Noch kein Log'
        working = 'Arbeite…'
        cpu = 'CPU'; ram = 'RAM'; vram = 'VRAM'; free = 'frei'
        tuneHint = 'Wähle die Punkte und drücke „OPTIMIEREN“. Jede Windows-Änderung wird in backup\windows-backup.json gespeichert und kann zurückgerollt werden.'
        tuneIntro = 'Bereit — drücke „OPTIMIEREN“.'
        workPlan = 'Energieplan: Höchstleistung'
        tuneLs = 'Auto-Tuning'
        statsSaved = 'Statistik gespeichert: {0}'
        noStats = 'Noch keine Statistik — spiel zuerst'
        hwLine = '{0} · RAM {1} GB · {2} · {3} GB VRAM · {4} GB frei'
    }
    es = @{
        ready = 'LISTO PARA INICIAR'; running = 'JUEGO EN EJECUCIÓN'; stopped = 'DETENIDO'; closed = 'JUEGO CERRADO'
        launch = 'INICIAR JUEGO'; stop = 'DETENER'
        fpsLine = '{0} fps · {1} ms/fotograma'
        avgNone = 'aún no hay promedio — inicia el juego'
        avg = 'promedio {0:N1} fps en las últimas {1} muestras'
        noUpscaler = 'sin escalado'; noFg = 'sin FG'
        done = 'Listo'
        noGame = 'Juego no encontrado: revisa game-dir.txt (configure.cmd)'
        gameNotFound = 'Juego no encontrado — ejecuta configure.cmd o corrige game-dir.txt'
        procStarted = 'Proceso {0} · {1} · {2} fps'
        procExited = 'Proceso finalizado (código {0})'
        launchError = 'Error de inicio: {0}'
        presetApplied = 'Perfil aplicado: {0}'
        tuneDone = 'Optimización automática completada'
        rollbackDone = 'Reversión completada'
        nvRequested = 'nv-profile iniciado (confirma UAC)'
        nvError = 'nv-profile: {0}'
        savesBackup = 'Partidas guardadas: {0}'
        backupError = 'Copia de seguridad: {0}'
        noSaves = 'Aún no hay partidas guardadas'
        noData = 'Carpeta data no encontrada'
        crashEmpty = 'El registro de errores está vacío o no existe — buena señal'
        logEmpty = 'Aún no hay registro'
        working = 'Trabajando…'
        cpu = 'CPU'; ram = 'RAM'; vram = 'VRAM'; free = 'libre'
        tuneHint = 'Elige las opciones y pulsa «OPTIMIZAR». Cada cambio de Windows se guarda en backup\windows-backup.json y se puede revertir.'
        tuneIntro = 'Listo — pulsa «OPTIMIZAR».'
        workPlan = 'Plan de energía: Alto rendimiento'
        tuneLs = 'Optimización automática'
        statsSaved = 'Estadísticas guardadas: {0}'
        noStats = 'Aún no hay estadísticas — juega primero'
        hwLine = '{0} · RAM {1} GB · {2} · {3} GB VRAM · {4} GB libres'
    }
}
function T([string]$key) {
    $d = $tr[$script:Lang]
    if (-not ($d -and $d.ContainsKey($key))) { $d = $tr['en'] }
    if ($d -and $d.ContainsKey($key)) { return $d[$key] }
    return $key
}
$script:LangOrder = @('ru', 'en', 'uk', 'de', 'es')
$script:LangShort = @{ ru = 'RU'; en = 'EN'; uk = 'UK'; de = 'DE'; es = 'ES' }
$script:LangNames = @{ ru = 'Русский'; en = 'English'; uk = 'Українська'; de = 'Deutsch'; es = 'Español' }
$script:GroupEn = @{ 'Безопасность' = 'Security'; 'Ввод' = 'Input'; 'Графика' = 'Graphics'; 'Диск' = 'Disk'; 'Звук' = 'Sound'; 'Игры' = 'Gaming'; 'Магазин' = 'Store'; 'Питание' = 'Power'; 'Поиск' = 'Search'; 'Приватность' = 'Privacy'; 'Проводник' = 'Explorer'; 'Сеть' = 'Network'; 'Система' = 'System' }
$script:TlDict = New-Object 'System.Collections.Generic.Dictionary[string,string]'
$script:GroupDict = New-Object 'System.Collections.Generic.Dictionary[string,string]'
$script:LangData = $null
if ($script:Lang -notin @('ru', 'en')) {
    try {
        $lf = Join-Path $Root ('lang\' + $script:Lang + '.json')
        if (Test-Path -LiteralPath $lf) {
            $script:LangData = Get-Content -LiteralPath $lf -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($script:LangData.tl) { foreach ($pr in $script:LangData.tl) { $script:TlDict[[string]$pr[0]] = [string]$pr[1] } }
            if ($script:LangData.groups) { foreach ($pr in $script:LangData.groups) { $script:GroupDict[[string]$pr[0]] = [string]$pr[1] } }
        }
    } catch {}
}
function Get-TweakGroup([string]$g) {
    if ($script:Lang -eq 'ru') { return $g }
    if ($script:GroupDict.ContainsKey($g)) { return $script:GroupDict[$g] }
    if ($script:GroupEn.ContainsKey($g)) { return $script:GroupEn[$g] }
    return $g
}
function TL([string]$ru, [string]$en) {
    if ($script:Lang -eq 'ru') { return $ru }
    if ($script:Lang -eq 'en') { return $en }
    if ($script:TlDict.ContainsKey($en)) { return $script:TlDict[$en] }
    return $en
}

# English UI strings: applied to the XAML before it is parsed.
$xamlEn = [ordered]@{
    'GRAND THEFT AUTO VI · LARPCITY v1.3.0 · VICE CITY MODE' = 'GRAND THEFT AUTO VI · LARPCITY v1.3.0 · VICE CITY MODE'
    'СОСТОЯНИЕ' = 'STATUS'
    'ГОТОВ К ЗАПУСКУ' = 'READY TO LAUNCH'
    '— fps · — мс/кадр' = '— fps · — ms/frame'
    'среднего ещё нет — запусти игру' = 'no average yet — start the game'
    'ЗАПУСТИТЬ ИГРУ' = 'LAUNCH GAME'
    'ПРОИЗВОДИТЕЛЬНОСТЬ' = 'PERFORMANCE'
    'Профиль консоли' = 'Console profile'
    'Ограничение кадров' = 'Frame cap'
    'Бюджет стриминга, МБ' = 'Stream budget, MB'
    'Чем меньше бюджет — тем стабильнее на 8 ГБ, но мыльнее текстуры' = 'Lower budget = more stable on 8 GB, but blurrier textures'
    'ЛОГ ИГРЫ' = 'GAME LOG'
    'открыть' = 'open'
    'АВТОПОДБОР' = 'AUTO-TUNE'
    'Настройки под твоё железо' = 'Settings for your hardware'
    'Определю видеопамять и выставлю профиль: консоль, fps, бюджет, апскейлер, FG и текстуры.' = 'Detects your VRAM and sets the profile: console, fps, budget, upscaler, FG and textures.'
    '⚡ ПОДОБРАТЬ НАСТРОЙКИ' = '⚡ PICK SETTINGS'
    '⚙ Оптимизировать Windows' = '⚙ Optimize Windows'
    'АПСКЕЙЛЕР' = 'UPSCALER'
    'Режим' = 'Mode'
    'КАДРЫ И ОТКЛИК' = 'FRAMES / LATENCY'
    'Генерация кадров' = 'Frame generation'
    'КАЧЕСТВО ТЕКСТУР' = 'TEXTURE QUALITY'
    '−1 уровень' = '−1 level'
    'СЕРВИС' = 'SERVICE'
    'Бэкап сейвов' = 'Back up saves'
    'Краш-лог' = 'Crash log'
    'Папка' = 'Folder'
    'Статистика' = 'Stats'
    'Готово' = 'Ready'
    'Оптимальные настройки' = 'Optimal settings'
    'Сколько у тебя видеопамяти?' = 'How much VRAM do you have?'
    'БУДЕТ ВЫСТАВЛЕНО' = 'WILL BE APPLIED'
    'Ориентир: Series S рекомендуется для карт 6–12 ГБ, Series X — от 12 ГБ. Правишь потом в любой момент — автоподбор не блокирует ручные настройки.' = 'Rule of thumb: Series S for 6–12 GB cards, Series X from 12 GB. You can change anything later — auto-tune does not lock manual settings.'
    'Отмена' = 'Cancel'
    'ПРИМЕНИТЬ' = 'APPLY'
    'СИСТЕМА' = 'SYSTEM'
    'Автонастройка' = 'Auto-tune'
    'Windows: Game Mode, Game DVR, мышь, GPU-приоритет, полный экран' = 'Windows: Game Mode, Game DVR, mouse, GPU priority, fullscreen'
    'План питания: Высокая производительность (на батарее быстрее садится)' = 'Power plan: High performance (drains battery faster)'
    'LarpX и игра: профиль по видеопамяти, fps, бюджет, апскейлер, FG, текстуры, разрешение' = 'LarpX and game: VRAM profile, fps, budget, upscaler, FG, textures, resolution'
    'Defender: добавить папку игры в исключения (нужен админ)' = 'Defender: exclude the game folder (needs admin)'
    'NVIDIA: поднять shader heap через nv-profile --mb 2048 (нужен админ)' = 'NVIDIA: raise shader heap via nv-profile --mb 2048 (needs admin)'
    'Выбери пункты и нажми «ОПТИМИЗИРОВАТЬ». Все изменения Windows пишутся в backup\windows-backup.json — их можно откатить.' = 'Pick the items and press OPTIMIZE. Every Windows change is written to backup\windows-backup.json and can be rolled back.'
    'Откатить' = 'Roll back'
    'ОПТИМИЗИРОВАТЬ' = 'OPTIMIZE'
    'Как это работает' = 'How it works'
    'Проверка' = 'Preflight'
    'Выкл' = 'Off'
    '4 ГБ' = '4 GB'
    '6 ГБ' = '6 GB'
    '8 ГБ' = '8 GB'
    '12 ГБ' = '12 GB'
    '16+ ГБ' = '16+ GB'
    'Рекомендуется для 6–12 ГБ VRAM' = 'Recommended for 6–12 GB VRAM'
    'Поднять shader heap драйвера (нужен админ)' = 'Raise the driver shader heap (needs admin)'
    '⚠ Меняем только твой профиль (HKCU): службы, HKLM и системные файлы не трогаем. Перед изменениями пишется бэкап, «Откатить» возвращает всё назад.' = '⚠ Only your own profile is changed (HKCU): services, HKLM and system files are never touched. A backup is written first and Roll back restores everything.'
    'безопасно' = 'safe'
    'с осторожностью' = 'careful'
    '▤  Процессы и память' = '▤  Processes &amp; memory'
    '◈  Шейдеры и кэш' = '◈  Shaders &amp; cache'
    '◈ Шейдеры: кэш и предзагрузка' = '◈ Shaders: cache &amp; preload'
    '◎  Оверлеи' = '◎  Overlays'
    '↑ Проверить обновления' = '↑ Check for updates'
    '↻  Проверить обновления' = '↻  Check for updates'
    '★  Готовые настройки' = '★  Ready-made settings'
    '♨ Прогреть шейдеры' = '♨ Warm shaders'
    '✦  Советник' = '✦  Advisor'
    '40 fps, бюджет 3000, DLSS quality, текстуры −1' = '40 fps, 3000 MB budget, DLSS quality, textures −1'
    '60 fps, бюджет 2200, DLSS performance, текстуры −2' = '60 fps, 2200 MB budget, DLSS performance, textures −2'
    '60 fps, бюджет 5000, DLSS quality, текстуры full' = '60 fps, 5000 MB budget, DLSS quality, textures full'
    'CSV сессий' = 'Sessions CSV'
    'F5 — запуск · F6 — пресеты · F7 — автонастройка' = 'F5 — launch · F6 — presets · F7 — auto-tune'
    'Language / Язык' = 'Language'
    'Larp и CNF-Larp запускаются своим bin\launch.ps1, VODKA — через vodka-launcher.exe. Лаунчер и LarpStarter в списке не участвуют.' = 'Larp and CNF-Larp start via their bin\launch.ps1, VODKA via vodka-launcher.exe. The launcher itself and LarpStarter are not in the list.'
    'Windows: игровой профиль Multimedia, приоритет GPU, FSE, сеть, поиск, виджеты (31 твик)' = 'Windows: Multimedia game profile, GPU priority, FSE, network, search, widgets (31 tweaks)'
    'Windows: убрать анимации, прозрачность и тени (только твой профиль)' = 'Windows: remove animations, transparency and shadows (your profile only)'
    'АВТОР' = 'AUTHOR'
    'Баланс' = 'Balance'
    'Видеокарта: определяется…' = 'GPU: detecting…'
    'Видеофон / Video background' = 'Video background'
    'Всё служебное — в одном месте. Панели открываются поверх окна.' = 'All service tools in one place. Panels open over the window.'
    'Выбери активный раннер — LarpX запомнит выбор и подхватит его настройки.' = 'Pick the active runner — LarpX remembers the choice and uses its settings.'
    'Выбери профиль и нажми «ПРИМЕНИТЬ» — LarpX сам найдёт settings.ini в папке игры, Larp, CNF-Larp и Starter.' = 'Pick a profile and press APPLY — LarpX finds settings.ini in the game folder, Larp, CNF-Larp and Starter.'
    'Готовые конфиги' = 'Ready-made configs'
    'ДИАГНОСТИКА ПРОШЛОГО ЗАПУСКА' = 'LAST RUN DIAGNOSIS'
    'ДИСК' = 'DISK'
    'Добавить порт: выбрать папку с раннером или игрой' = 'Add port: pick a folder with a runner or the game'
    'ДРУГИЕ ГОТОВЫЕ ФАЙЛЫ' = 'OTHER READY-MADE FILES'
    'Живой лог лаунчера и игры' = 'Live launcher and game log'
    'Загрузка каталога…' = 'Loading catalogue…'
    'ЗАКРЫТЬ ВЫБРАННЫЕ' = 'CLOSE SELECTED'
    'Заодно dstorage-кэш (+1–3 ГБ, быстрее загрузка мира)' = 'Also enable DStorage cache (+1–3 GB, faster world streaming)'
    'ЗАПУСК' = 'LAUNCH'
    'Звуки / Sound' = 'Sound'
    'ИГРА И РАННЕРЫ' = 'GAME &amp; RUNNERS'
    'Из CNF-Larp' = 'From CNF-Larp'
    'ИМПОРТИРОВАТЬ ИЗ LARP' = 'IMPORT FROM LARP'
    'ИНСТРУМЕНТЫ' = 'TOOLS'
    'Исправить' = 'Fix'
    'ИСТОЧНИК' = 'SOURCE'
    'Качество' = 'Quality'
    'Конфиги автора, отчёт и статистика.' = 'Author''s configs, report and statistics.'
    'Копировать' = 'Copy'
    'Красиво' = 'Pretty'
    'Кто ест видеопамять' = 'Who is eating the VRAM'
    'КЭШ' = 'CACHE'
    'Кэш шейдеров' = 'Shader cache'
    'Кэш, логи, отчёты и бэкапы.' = 'Cache, logs, reports and backups.'
    'ЛОГИ' = 'LOGS'
    'МОИ СЕТАПЫ' = 'MY SETUPS'
    'На карте 8 ГБ VRAM лишние 1–2 ГБ решают. Закрываем только игры, браузеры и программы — системные процессы не трогаем.' = 'On an 8 GB card an extra 1–2 GB matters. Only games, browsers and apps are closed — system processes are never touched.'
    'Нажми «Импортировать из Larp» — LarpX доберёт недостающие шейдеры и пайплайны.' = 'Press “Import from Larp” — LarpX will add the missing shaders and pipelines.'
    'Найти файлы' = 'Find files'
    'Обновить' = 'Refresh'
    'ОБСЛУЖИВАНИЕ' = 'SERVICE'
    'ОВЕРЛЕИ' = 'OVERLAYS'
    'Оверлеи забирают от 2 до 15–20% производительности. LarpX найдёт их и выключит одной кнопкой — приложения закроются, их можно запустить снова.' = 'Overlays take 2–20% of performance. LarpX finds them and disables them with one button — the apps are closed and can be started again.'
    'Один клик: Windows, игра и NVIDIA. Только HKCU, с бэкапом и откатом.' = 'One click: Windows, game and NVIDIA. HKCU only, with backup and rollback.'
    'Один прогон с LARP_PRELOAD=1: компилирует пайплайны и выходит' = 'One run with LARP_PRELOAD=1: compiles pipelines and exits'
    'Опасные твики помечены красным. Перед применением LarpX пишет бэкап в backup\windows-backup.json — кнопка «Откатить» в автонастройке вернёт значения.' = 'Dangerous tweaks are marked red. LarpX writes a backup to backup\windows-backup.json before applying — “Roll back” in auto-tune restores the values.'
    'определяю видеокарту…' = 'detecting GPU…'
    'ОТКЛЮЧИТЬ ОВЕРЛЕИ' = 'DISABLE OVERLAYS'
    'Открыть Telegram-канал автора' = 'Open the author''s Telegram channel'
    'Открыть логи' = 'Open logs'
    'Открыть папку' = 'Open folder'
    'Открыть папку presets' = 'Open the presets folder'
    'Открыть файл' = 'Open file'
    'Отчёт' = 'Report'
    'Отчёты' = 'Reports'
    'ПАМЯТЬ' = 'MEMORY'
    'ПАМЯТЬ И ПРОИЗВОДИТЕЛЬНОСТЬ' = 'MEMORY &amp; PERFORMANCE'
    'Папка игры…' = 'Game folder…'
    'Первый запуск компилирует шейдеры 30–60 минут. Можно сразу подхватить готовый кэш из соседней папки Larp — игра стартует без долгой компиляции.' = 'The first launch compiles shaders for 30–60 minutes. You can reuse a ready cache from the neighbouring Larp folder — the game starts without the long compile.'
    'Плавно' = 'Smooth'
    'Подхватить готовые шейдеры из соседней папки Larp' = 'Import ready shaders from the neighbouring Larp folder'
    'Поиск по строкам и фильтр ошибок.' = 'Search lines and filter errors.'
    'Поиск, папка игры и кэш шейдеров.' = 'Search, game folder and shader cache.'
    'Показать пути кэша, данных и игры' = 'Show cache, data and game paths'
    'Полностью закрыть и выгрузить процессы' = 'Fully close and unload processes'
    'Починить' = 'Repair'
    'Пресеты' = 'Presets'
    'ПРЕСЕТЫ И ОТЧЁТЫ' = 'PRESETS &amp; REPORTS'
    'Применить settings (1).ini из хранилища' = 'Apply settings (1).ini from the vault'
    'Применить settings.ini из хранилища' = 'Apply settings.ini from the vault'
    'Применить выбранные' = 'Apply selected'
    'Проверить' = 'Check'
    'Проверка игры, DLL и junction-ов.' = 'Check the game, DLLs and junctions.'
    'Проверь файлы игры и раннера, освободи место и почини junction-ы одним кликом.' = 'Check game and runner files, free space and repair junctions in one click.'
    'Прогноз: —' = 'Estimate: —'
    'прогноз: — fps' = 'estimate: — fps'
    'Просканировать диск и найти larp.exe / vodka.exe' = 'Scan the disk for larp.exe / vodka.exe'
    'Профиль' = 'Profile'
    'Профиль NVIDIA, бэкапы и краш-логи.' = 'NVIDIA profile, backups and crash logs.'
    'Процессы, оверлеи и советы под сборку.' = 'Processes, overlays and advice for your build.'
    'Разрешение игры (settings.ini)' = 'Game resolution (settings.ini)'
    'Разрешение, советы, прогноз' = 'Resolution, tips, estimate'
    'РАННЕРЫ' = 'RUNNERS'
    'Рантайм' = 'Runtime'
    'Рекомендуется: NVIDIA RTX 5060 · Ryzen 7 · 16 ГБ ОЗУ' = 'Recommended: NVIDIA RTX 5060 · Ryzen 7 · 16 GB RAM'
    'Свои сборки настроек' = 'Your own setups'
    'Сервис, диагностика и обновления' = 'Service, diagnostics and updates'
    'СЕТАПЫ' = 'SETUPS'
    'Скачать larpcity' = 'Download larpcity'
    'Скачать VODKA' = 'Download VODKA'
    'Скачать и установить сохранения с 100% прохождением сюжета' = 'Download and install saves with 100% story completion'
    'Скопировать команду запуска в буфер' = 'Copy the launch command to clipboard'
    'Собрать обезличенный отчёт (логи, железо, сессия) и открыть issue на GitHub' = 'Build an anonymised report (logs, hardware, session) and open a GitHub issue'
    'СОВЕТНИК' = 'ADVISOR'
    'Советы под твою сборку' = 'Tips for your build'
    'Создать' = 'Create'
    'СООБЩЕСТВО' = 'COMMUNITY'
    'Сохраняй наборы в setups\*.json и переноси их на другой ПК — лаунчер применит всё одним кликом.' = 'Save sets to setups\*.json and move them to another PC — the launcher applies everything in one click.'
    'Сохранять .bak рядом со старым settings.ini' = 'Keep a .bak next to the old settings.ini'
    'Сравнить с последним релизом на GitHub' = 'Compare with the latest GitHub release'
    'Ссылки и настройки автора' = 'Author links and settings'
    'Статистика лаунчера' = 'Launcher statistics'
    'Статус портов и моды GTA VI.' = 'Port status and GTA VI mods.'
    'Счётчики GitHub и локальная статистика: сессии, время, средний и лучший fps, ошибки в логе, кэш. Персональные данные никуда не отправляются.' = 'GitHub counters and local stats: sessions, time, average and best fps, log errors, cache. No personal data is sent anywhere.'
    'Счётчики GitHub и локальные сессии — без телеметрии.' = 'GitHub counters and local sessions — no telemetry.'
    'ТВИКИ WINDOWS' = 'WINDOWS TWEAKS'
    'Тема / Theme' = 'Theme'
    'Только ошибки' = 'Errors only'
    'Турбо-профиль: MAX FPS, освобождение VRAM, RT off, твики Windows, приоритет игры' = 'Turbo profile: MAX FPS, free VRAM, RT off, Windows tweaks, game priority'
    'Уведомления вкл/выкл' = 'Notifications on/off'
    'Удалить' = 'Delete'
    'Указать папку игры (game_scarlett_master.exe)' = 'Set the game folder (game_scarlett_master.exe)'
    'файлы · размер' = 'files · size'
    'Файлы в папке setups.' = 'Files in the setups folder.'
    'ХРАНИЛИЩЕ НАСТРОЕК' = 'SETTINGS VAULT'
    'ЦЕЛОСТНОСТЬ' = 'INTEGRITY'
    'Целостность и диск' = 'Integrity and disk'
    'Через что запускать игру: список реальных раннеров (Larp, CNF-Larp, VODKA)' = 'What launches the game: the real runners list (Larp, CNF-Larp, VODKA)'
    'Через что запустить' = 'Choose the runner'
    'Что важнее: картинка или плавность?' = 'What matters more: looks or smoothness?'
    'ЧТО ВКЛЮЧИТЬ' = 'WHAT TO ENABLE'
    'Шейдеры и пайплайны' = 'Shaders and pipelines'
    '🌐  Статус портов' = '🌐  Port status'
    '💾  100% сюжет (сейвы)' = '💾  100% story (saves)'
    '💾  Бэкап сейвов' = '💾  Back up saves'
    '📁  Папка игры' = '📁  Game folder'
    '📦  Report об ошибке' = '📦  Bug report'
    '🔍  Найти раннеры' = '🔍  Find runners'
    '🔍 Найти раннеры на ПК' = '🔍 Find runners on this PC'
    '🖥  Оверлей в игре' = '🖥  In-game overlay'
    '🛠  Обслуживание' = '🛠  Maintenance'
    '🧩  Моды GTA VI' = '🧩  GTA VI mods'
    '🧾  Краш-лог' = '🧾  Crash log'
}
$xamlExtraEn = @(
    @('Логи', 'Logs'), @('Открыть', 'Open'), @('Применить', 'Apply'), @('Производительность', 'Performance')
)

function Read-Options {
    $o = @{ frame_rate = '60'; stream_budget = '4200' }
    if (Test-Path $OptIni) {
        foreach ($line in (Get-Content $OptIni -Encoding UTF8)) {
            $t = ($line -replace '[;#].*$', '').Trim()
            if (-not $t) { continue }
            $k, $v = $t -split '=', 2
            if ($k -and $v) { $o[$k.Trim().ToLower()] = $v.Trim() }
        }
    }
    return $o
}

function Set-IniValue([string]$path, [string]$key, [string]$value) {
    if (-not (Test-Path $path)) { return }
    $text = [IO.File]::ReadAllText($path)
    $pattern = '(?m)^(\s*' + [regex]::Escape($key) + '\s*=\s*).*$'
    if ([regex]::IsMatch($text, $pattern)) {
        $text = [regex]::Replace($text, $pattern, '${1}' + $value)
    }
    [IO.File]::WriteAllText($path, $text, (New-Object Text.UTF8Encoding($false)))
}

function Get-IniValue([string]$path, [string]$key, [string]$default) {
    if (-not (Test-Path $path)) { return $default }
    foreach ($line in (Get-Content $path -Encoding UTF8)) {
        $t = ($line -replace '[;#].*$', '').Trim()
        if ($t -match ('^' + [regex]::Escape($key) + '\s*=\s*(.+)$')) { return $Matches[1].Trim() }
    }
    return $default
}

function Get-GpuInfo {
    $gpu = @{ name = (TL 'GPU не определён' 'GPU unknown'); vram = 0 }
    try {
        $smi = 'C:\Windows\System32\nvidia-smi.exe'
        if (Test-Path $smi) {
            $line = (& $smi --query-gpu=name,memory.total --format=csv,noheader 2>$null | Select-Object -First 1)
            if ($line -match '^(.*),\s*(\d+)\s*MiB') {
                $gpu.name = $Matches[1].Trim()
                $gpu.vram = [int][math]::Round([int]$Matches[2] / 1024)
            }
        }
    } catch {}
    if ($gpu.vram -eq 0) {
        try {
            $vc = Get-CimInstance Win32_VideoController | Where-Object { $_.Name -match 'NVIDIA|AMD|Radeon|GeForce' } | Select-Object -First 1
            if ($vc) {
                $gpu.name = $vc.Name
                if ($vc.AdapterRAM -gt 0) { $gpu.vram = [int][math]::Round($vc.AdapterRAM / 1GB) }
            }
        } catch {}
    }
    return $gpu
}

$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="LarpX" Width="1200" Height="975" WindowStartupLocation="CenterScreen"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent" ResizeMode="CanMinimize"
        FontFamily="Segoe UI" UseLayoutRounding="True" Foreground="#F4ECFF">
  <Window.Resources>
    <LinearGradientBrush x:Key="Gold" StartPoint="0,0" EndPoint="1,0">
      <GradientStop Color="#FF2E6A" Offset="0"/>
      <GradientStop Color="#FF5C86" Offset="1"/>
    </LinearGradientBrush>
    <LinearGradientBrush x:Key="Mint" StartPoint="0,0" EndPoint="1,0">
      <GradientStop Color="#2C2439" Offset="0"/>
      <GradientStop Color="#221C2E" Offset="1"/>
    </LinearGradientBrush>
    <LinearGradientBrush x:Key="Violet" StartPoint="0,0" EndPoint="1,1">
      <GradientStop Color="#2A2338" Offset="0"/>
      <GradientStop Color="#1E1930" Offset="1"/>
    </LinearGradientBrush>

    <Style x:Key="Glass" TargetType="Border">
      <Setter Property="Background" Value="#B3120C1C"/>
      <Setter Property="BorderBrush" Value="#26FFFFFF"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="CornerRadius" Value="18"/>
      <Setter Property="Padding" Value="18,14"/>
      <Setter Property="Margin" Value="0,0,0,10"/>
    </Style>

    <Style x:Key="Cap" TargetType="TextBlock">
      <Setter Property="Foreground" Value="#9A86B4"/>
      <Setter Property="FontSize" Value="10"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
    </Style>

    <Style x:Key="Label" TargetType="TextBlock">
      <Setter Property="Foreground" Value="#B9A6D2"/>
      <Setter Property="FontSize" Value="11.5"/>
      <Setter Property="Margin" Value="0,0,0,7"/>
    </Style>

    <Style x:Key="Pill" TargetType="RadioButton">
      <Setter Property="Foreground" Value="#B9A6D2"/>
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="Margin" Value="0,0,6,0"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="RadioButton">
            <Border x:Name="Bd" CornerRadius="14" Background="#14FFFFFF" BorderBrush="#26FFFFFF" BorderThickness="1" Padding="13,6">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#22FFFFFF"/>
              </Trigger>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#33FF2E6A"/>
                <Setter TargetName="Bd" Property="BorderBrush" Value="#FFFF5C86"/>
                <Setter Property="Foreground" Value="#FFF3F8"/>
                <Setter Property="FontWeight" Value="SemiBold"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="RailBtn" TargetType="Button">
      <Setter Property="Foreground" Value="#8E79A8"/>
      <Setter Property="FontSize" Value="17"/>
      <Setter Property="Height" Value="42"/>
      <Setter Property="Width" Value="42"/>
      <Setter Property="Margin" Value="0,0,0,8"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Bd" CornerRadius="12" Background="Transparent">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#22FFFFFF"/>
                <Setter Property="Foreground" Value="#FFE7F0"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Ghost" TargetType="Button">
      <Setter Property="Foreground" Value="#E7DCF6"/>
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="Background" Value="#14FFFFFF"/>
      <Setter Property="BorderBrush" Value="#26FFFFFF"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Bd" CornerRadius="11" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1" Padding="12,9">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="Opacity" Value="0.9"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="Bd" Property="Opacity" Value="0.75"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="WinBtn" TargetType="Button">
      <Setter Property="Foreground" Value="#B9A6D2"/>
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Bd" CornerRadius="9" Background="Transparent">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="Opacity" Value="0.9"/>
                <Setter Property="Foreground" Value="#FFFFFF"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Check" TargetType="CheckBox">
      <Setter Property="Foreground" Value="#D9CBEA"/>
      <Setter Property="FontSize" Value="11.5"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <StackPanel Orientation="Horizontal">
              <Border x:Name="Box" Width="18" Height="18" CornerRadius="5" Background="#14FFFFFF" BorderBrush="#33FFFFFF" BorderThickness="1" Margin="0,0,9,0">
                <TextBlock x:Name="Mark" Text="&#10003;" FontSize="11" FontWeight="Bold" Foreground="#06120F" HorizontalAlignment="Center" VerticalAlignment="Center" Visibility="Collapsed"/>
              </Border>
              <ContentPresenter VerticalAlignment="Center"/>
            </StackPanel>
            <ControlTemplate.Triggers>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="Box" Property="Background" Value="#39F0C8"/>
                <Setter TargetName="Box" Property="BorderBrush" Value="#39F0C8"/>
                <Setter TargetName="Mark" Property="Visibility" Value="Visible"/>
                <Setter Property="Foreground" Value="#FFF3F8"/>
              </Trigger>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Box" Property="BorderBrush" Value="#66FFFFFF"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Slim" TargetType="Slider">
      <Setter Property="IsMoveToPointEnabled" Value="True"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Slider">
            <Grid Height="24" VerticalAlignment="Center">
              <Border Height="6" CornerRadius="3" Background="#2AFFFFFF" VerticalAlignment="Center"/>
              <Track x:Name="PART_Track">
                <Track.DecreaseRepeatButton><RepeatButton Opacity="0" Focusable="False"/></Track.DecreaseRepeatButton>
                <Track.IncreaseRepeatButton><RepeatButton Opacity="0" Focusable="False"/></Track.IncreaseRepeatButton>
                <Track.Thumb>
                  <Thumb>
                    <Thumb.Template>
                      <ControlTemplate TargetType="Thumb">
                        <Ellipse Width="18" Height="18" Fill="#FFF3F8">
                          <Ellipse.Effect>
                            <DropShadowEffect BlurRadius="16" ShadowDepth="0" Color="#FF2E6A" Opacity="0.9"/>
                          </Ellipse.Effect>
                        </Ellipse>
                      </ControlTemplate>
                    </Thumb.Template>
                  </Thumb>
                </Track.Thumb>
              </Track>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Primary" TargetType="Button">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FontWeight" Value="Bold"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Bd" CornerRadius="28" Background="{StaticResource Gold}">
              <Border.Effect>
                <DropShadowEffect BlurRadius="26" ShadowDepth="0" Color="#FF2E6A" Opacity="0.55"/>
              </Border.Effect>
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="Opacity" Value="0.92"/>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False">
                <Setter TargetName="Bd" Property="Opacity" Value="0.45"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>

  <Border CornerRadius="22" BorderBrush="#33FFFFFF" BorderThickness="1">
    <Border.Effect>
      <DropShadowEffect BlurRadius="40" ShadowDepth="0" Opacity="0.6" Color="#000000"/>
    </Border.Effect>
    <Border.Background>
      <SolidColorBrush Color="#FF07080B"/>
    </Border.Background>

    <Grid>
      <!-- decor -->
      <!-- video background -->
      <Grid x:Name="VideoLayer" IsHitTestVisible="False" ClipToBounds="True">
        <Grid.Clip>
          <RectangleGeometry Rect="0,0,1800,1463" RadiusX="22" RadiusY="22"/>
        </Grid.Clip>
        <MediaElement x:Name="BgVideo" Stretch="UniformToFill" IsMuted="True" Volume="0"
                      LoadedBehavior="Manual" UnloadedBehavior="Manual" Opacity="0.75"/>
        <Border>
          <Border.Background>
            <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
              <GradientStop Color="#8C07080B" Offset="0"/>
              <GradientStop Color="#6607080B" Offset="0.42"/>
              <GradientStop Color="#CC07080B" Offset="1"/>
            </LinearGradientBrush>
          </Border.Background>
        </Border>
      </Grid>
      <Grid IsHitTestVisible="False" ClipToBounds="True" Visibility="Collapsed">
        <Ellipse Width="520" Height="520" HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,-190,-140,0">
          <Ellipse.Fill>
            <RadialGradientBrush>
              <GradientStop Color="#FFFF3D7A" Offset="0"/>
              <GradientStop Color="#66FF3D7A" Offset="0.45"/>
              <GradientStop Color="#00FF3D7A" Offset="1"/>
            </RadialGradientBrush>
          </Ellipse.Fill>
        </Ellipse>
        <Ellipse Width="430" Height="430" HorizontalAlignment="Left" VerticalAlignment="Bottom" Margin="-160,0,0,-180">
          <Ellipse.Fill>
            <RadialGradientBrush>
              <GradientStop Color="#5539F0C8" Offset="0"/>
              <GradientStop Color="#0039F0C8" Offset="1"/>
            </RadialGradientBrush>
          </Ellipse.Fill>
        </Ellipse>
        <TextBlock Text="VI" FontFamily="Bahnschrift" FontSize="540" FontWeight="Black" Foreground="#12FFFFFF"
                   HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,-120,-30,0"/>
      </Grid>

      <Grid>
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width="208"/>
          <ColumnDefinition Width="*"/>
        </Grid.ColumnDefinitions>
        <Grid.RowDefinitions>
          <RowDefinition Height="*"/>
          <RowDefinition Height="34"/>
        </Grid.RowDefinitions>

        <!-- sidebar -->
        <Border Grid.Column="0" Grid.RowSpan="2" BorderBrush="#1CFFFFFF" BorderThickness="0,0,1,0" Background="#FF16181D">
          <Grid>
            <Grid.RowDefinitions>
              <RowDefinition Height="Auto"/>
              <RowDefinition Height="*"/>
              <RowDefinition Height="Auto"/>
            </Grid.RowDefinitions>
            <StackPanel Margin="18,20,18,0">
              <Border Width="46" Height="46" CornerRadius="23" BorderBrush="#FFE23A2E" BorderThickness="2" HorizontalAlignment="Left" Margin="0,0,0,10">
                <Border.Clip>
                  <EllipseGeometry Center="23,23" RadiusX="23" RadiusY="23"/>
                </Border.Clip>
                <Image x:Name="ImgAvatar" Stretch="UniformToFill"/>
              </Border>
              <TextBlock Text="larpx" FontFamily="Bahnschrift" FontSize="30" FontWeight="Bold" Foreground="#FF4D6A"/>
              <TextBlock Text="GTA VI LAUNCHER" FontSize="9" Foreground="#8E79A8" Margin="2,0,0,24"/>
              <Button x:Name="NavHome" Content="Home" Background="#FF20242B" BorderBrush="#E23A2E" BorderThickness="3,0,0,0" Style="{StaticResource Ghost}" HorizontalContentAlignment="Left" Margin="0,0,0,6"/>
              <Button x:Name="NavRunners" Content="Runners" Background="#FF1F232A" BorderBrush="#FF2E333C" Style="{StaticResource Ghost}" HorizontalContentAlignment="Left" Margin="0,0,0,6"/>
              <Button x:Name="NavLogs" Content="Logs" Background="#FF1F232A" BorderBrush="#FF2E333C" Style="{StaticResource Ghost}" HorizontalContentAlignment="Left" Margin="0,0,0,6"/>
              <Button x:Name="NavSettings" Content="Settings" Background="#FF1F232A" BorderBrush="#FF2E333C" Style="{StaticResource Ghost}" HorizontalContentAlignment="Left" Margin="0,0,0,6"/>
              <Button x:Name="NavTools" Content="Tools" Background="#FF1F232A" BorderBrush="#FF2E333C" Style="{StaticResource Ghost}" HorizontalContentAlignment="Left" Margin="0,0,0,6"/>
              <Button x:Name="NavStats" Content="Statistics" Background="#FF1F232A" BorderBrush="#FF2E333C" Style="{StaticResource Ghost}" HorizontalContentAlignment="Left" Margin="0,0,0,6"/>
<Button x:Name="NavSetups" Content="Setups" Background="#FF1F232A" BorderBrush="#FF2E333C" Style="{StaticResource Ghost}" HorizontalContentAlignment="Left" Margin="0,0,0,6"/>
<Button x:Name="NavVault" Content="Пресеты" Background="#FF1F232A" BorderBrush="#FF2E333C" Style="{StaticResource Ghost}" HorizontalContentAlignment="Left" Margin="0,0,0,6"/>
            </StackPanel>
            <StackPanel Grid.Row="2" Margin="18,0,18,16">
              <Button x:Name="BtnDiscord" Height="38" Background="#FF229ED9" BorderBrush="#FF229ED9" Style="{StaticResource Ghost}" Margin="0,0,0,8">
                <StackPanel Orientation="Horizontal" HorizontalAlignment="Center" VerticalAlignment="Center">
                  <Image x:Name="ImgDiscord" Width="18" Height="18" Stretch="Uniform" Margin="0,0,8,0"/>
                  <TextBlock Text="Telegram" Foreground="#FFFFFF" FontWeight="Bold" VerticalAlignment="Center"/>
                </StackPanel>
              </Button>
              <Button x:Name="BtnGithub" Height="38" Background="#FF1F232A" BorderBrush="#FF3A4048" Style="{StaticResource Ghost}" Margin="0,0,0,10">
                <StackPanel Orientation="Horizontal" HorizontalAlignment="Center" VerticalAlignment="Center">
                  <Image x:Name="ImgGithub" Width="18" Height="18" Stretch="Uniform" Margin="0,0,8,0"/>
                  <TextBlock Text="GitHub" Foreground="#FFFFFF" FontWeight="Bold" VerticalAlignment="Center"/>
                </StackPanel>
              </Button>
              <Button x:Name="NavUpdate" Content="Check for update" Style="{StaticResource Ghost}" HorizontalContentAlignment="Left"/>
              <TextBlock x:Name="TxtSideVer" Text="Version 2.7.0" FontSize="9.5" Foreground="#5C4B73" Margin="2,10,0,0"/>
              <TextBlock x:Name="TxtSideStatus" Text="Status: Up to date" FontSize="9.5" Foreground="#39F0C8" Margin="2,4,0,0"/>
            </StackPanel>
            <StackPanel Grid.Row="1" Visibility="Collapsed">
              <Button x:Name="RailPlay" Style="{StaticResource RailBtn}" Content="&#9654;"/>
              <Button x:Name="RailGfx"  Style="{StaticResource RailBtn}" Content="&#9889;"/>
              <Button x:Name="RailShaders" Style="{StaticResource RailBtn}" Content="&#9672;"/>
              <Button x:Name="RailProc" Style="{StaticResource RailBtn}" Content="&#9636;"/>
              <Button x:Name="RailOv" Style="{StaticResource RailBtn}" Content="&#9678;"/>
              <Button x:Name="RailAdv" Style="{StaticResource RailBtn}" Content="&#10022;"/>
              <Button x:Name="RailPresets" Style="{StaticResource RailBtn}" Content="&#9733;"/>
              <Button x:Name="RailStats" Style="{StaticResource RailBtn}" Content="&#128202;" Visibility="Collapsed"/>
              <Button x:Name="RailFolder" Style="{StaticResource RailBtn}" Content="&#128193;"/>
            </StackPanel>
          </Grid>
        </Border>

        <!-- main -->
        <Grid Grid.Column="1" Grid.Row="0">
          <Grid.RowDefinitions>
            <RowDefinition Height="80"/>
            <RowDefinition Height="*"/>
          </Grid.RowDefinitions>

          <Grid Grid.Row="0" x:Name="HeaderBar" Background="Transparent">
            <StackPanel VerticalAlignment="Center" Margin="24,0,0,0">
              <StackPanel Orientation="Horizontal">
                <Border Background="#26FF2E6A" CornerRadius="6" Padding="7,2" Margin="0,4,0,0" VerticalAlignment="Center">
                  <TextBlock Text="GTA VI" FontSize="9.5" FontWeight="Bold" Foreground="#FF7FA6"/>
                </Border>
              </StackPanel>
              <TextBlock Text="GRAND THEFT AUTO VI · LARPCITY v1.3.0 · VICE CITY MODE"
                         FontSize="9.5" Foreground="#9A86B4" Margin="0,3,0,0"/>
            </StackPanel>

            <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center" Margin="0,0,16,0">
              <Border x:Name="GpuChip" MaxWidth="330" Background="#14FFFFFF" BorderBrush="#26FFFFFF" BorderThickness="1" CornerRadius="12" Padding="12,6" Margin="0,0,12,0">
                <StackPanel Orientation="Horizontal">
                  <Ellipse Width="7" Height="7" Fill="#39F0C8" VerticalAlignment="Center" Margin="0,0,8,0"/>
                  <TextBlock x:Name="TxtGpuChip" Text="определяю видеокарту…" FontSize="10.5" Foreground="#D9CBEA" VerticalAlignment="Center" MaxWidth="290" TextTrimming="CharacterEllipsis"/>
                </StackPanel>
              </Border>
              <Button x:Name="BtnBell" Content="&#128276;" Width="34" Height="28" Style="{StaticResource WinBtn}" Margin="0,0,6,0" ToolTip="Уведомления вкл/выкл"/>
              <Button x:Name="BtnVideo" Visibility="Collapsed" Content="&#9638;" Width="34" Height="28" Style="{StaticResource WinBtn}" Margin="0,0,6,0" ToolTip="Видеофон / Video background"/>
              <Button x:Name="BtnTheme" Visibility="Collapsed" Content="&#9680;" Width="34" Height="28" Style="{StaticResource WinBtn}" Margin="0,0,6,0" ToolTip="Тема / Theme"/>
              <Button x:Name="BtnSound" Visibility="Collapsed" Content="&#9834;" Width="34" Height="28" Style="{StaticResource WinBtn}" Margin="0,0,6,0" ToolTip="Звуки / Sound"/>
              <Button x:Name="BtnLang" Content="EN" Width="44" Height="28" Style="{StaticResource WinBtn}" Margin="0,0,12,0" ToolTip="Language / Язык"/>
              <Button x:Name="BtnQuit" Content="&#9211;" Width="34" Height="28" Style="{StaticResource WinBtn}" Margin="0,0,6,0" ToolTip="Полностью закрыть и выгрузить процессы"/>
              <Button x:Name="BtnMin" Content="&#8212;" Width="36" Height="28" Style="{StaticResource WinBtn}"/>
              <Button x:Name="BtnClose" Content="&#10005;" Width="36" Height="28" Style="{StaticResource WinBtn}" Margin="8,0,0,0"/>
            </StackPanel>
          </Grid>

        <Grid Grid.Row="1" Margin="24,0,24,6">
          <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
          </Grid.RowDefinitions>
          <StackPanel Grid.Row="0" Margin="0,0,0,10">
            <Grid Margin="0,0,0,10">
              <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                <TextBlock Text="PORT RUNNER DASHBOARD" FontFamily="Bahnschrift" FontSize="19" FontWeight="Bold"/>
                <Border Background="#14FFFFFF" CornerRadius="10" Padding="10,4" Margin="14,2,0,0" VerticalAlignment="Center">
                  <TextBlock x:Name="TxtActiveCount" Text="Active Runners: —" FontSize="10" Foreground="#B9A6D2"/>
                </Border>                <Border Background="#14FFFFFF" CornerRadius="10" Padding="10,4" Margin="8,2,0,0" VerticalAlignment="Center">
                  <TextBlock Text="Optimal Driver: Installed" FontSize="10" Foreground="#B9A6D2"/>
                </Border>
                <Border Background="#14FFFFFF" CornerRadius="10" Padding="10,4" Margin="8,2,0,0" VerticalAlignment="Center">
                  <TextBlock Text="Emulator Version: v24.12.1" FontSize="10" Foreground="#B9A6D2"/>
                </Border>
              </StackPanel>
              <Button x:Name="BtnDashUpdate" Content="Check for update" Visibility="Collapsed" HorizontalAlignment="Right" Width="210" Style="{StaticResource Ghost}"/>
            </Grid>
            <WrapPanel x:Name="CardsPanel"/>
            <Grid Margin="0,4,0,0">
              <StackPanel Orientation="Horizontal">
                <Button x:Name="BtnTurbo" Content="⚡ TURBO" Width="120" Background="#F5A524" Foreground="#1A1206" BorderBrush="#F5A524" Style="{StaticResource Ghost}" Margin="0,0,8,0" ToolTip="Турбо-профиль: MAX FPS, освобождение VRAM, RT off, твики Windows, приоритет игры"/>
 <Button x:Name="BtnDashAdd" Content="Add Port / Build" Width="170" Background="#2563EB" Foreground="#FFFFFF" BorderBrush="#2563EB" Style="{StaticResource Ghost}" Margin="0,0,8,0" ToolTip="Добавить порт: выбрать папку с раннером или игрой"/>
 <Button x:Name="BtnDashRunners" Content="Runner Settings" Width="150" Style="{StaticResource Ghost}" Margin="0,0,8,0"/>
 <Button x:Name="BtnDashLaunch" Content="Launch GTA VI (with DLSS)" Width="230" Background="#E23A2E" Foreground="#FFFFFF" BorderBrush="#E23A2E" Style="{StaticResource Ghost}" Margin="0,0,8,0"/>
 <Button x:Name="BtnDashLaunch2" Content="Launch Game" Width="130" Background="#C7362C" Foreground="#FFFFFF" BorderBrush="#C7362C" Style="{StaticResource Ghost}"/>
</StackPanel>
              <Border HorizontalAlignment="Right" Background="#1E3B2A" BorderBrush="#2E6B47" BorderThickness="1" CornerRadius="12" Padding="12,6" VerticalAlignment="Center">
                <TextBlock x:Name="TxtDashState" Text="Up to date" FontSize="10" Foreground="#8FF3DE"/>
              </Border>
            </Grid>
            <Border Background="#0E1117" BorderBrush="#26FFFFFF" BorderThickness="1" CornerRadius="14" Padding="14,12" Margin="0,10,0,0" Height="232">
              <StackPanel>
                <Grid>
                  <TextBlock Text="Runner Status &amp; Logs" FontSize="12" FontWeight="Bold" Foreground="#E7DCF6" VerticalAlignment="Center"/>
                  <Button x:Name="BtnDashReport" Content="Report" Width="120" HorizontalAlignment="Right" Style="{StaticResource Ghost}" Padding="8,4"/>
                </Grid>
                <TextBox x:Name="TxtConsole" IsReadOnly="True" Margin="0,8,0,0" Height="180" FontFamily="Consolas" FontSize="10" Background="#0A0712" Foreground="#9AE6C9" BorderThickness="0" TextWrapping="NoWrap" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Auto"/>
              </StackPanel>
            </Border>
            <Border Background="#0E1117" BorderBrush="#26FFFFFF" BorderThickness="1" CornerRadius="14" Padding="14,12" Margin="0,10,0,0">
              <StackPanel>
                <TextBlock Text="Ссылки и настройки автора" FontSize="12" FontWeight="Bold" Foreground="#E7DCF6"/>
                <WrapPanel Margin="0,10,0,0">
                  <Button x:Name="BtnDlVodka" Content="Скачать VODKA" Width="190" Background="#FF2563EB" Foreground="#FFFFFF" BorderBrush="#FF2563EB" Style="{StaticResource Ghost}" Margin="0,0,8,8"/>
                  <Button x:Name="BtnDlLarp" Content="Скачать larpcity" Width="190" Style="{StaticResource Ghost}" Margin="0,0,8,8"/>
                  <Button x:Name="BtnSaves" Content="💾  100% сюжет (сейвы)" Width="230" Background="#FF229ED9" Foreground="#FFFFFF" BorderBrush="#FF229ED9" Style="{StaticResource Ghost}" Margin="0,0,8,8" ToolTip="Скачать и установить сохранения с 100% прохождением сюжета"/>
                  <Button x:Name="BtnBuildWatch" Content="🌐  Статус портов" Width="190" Background="#FF0EA5E9" Foreground="#FFFFFF" BorderBrush="#FF0EA5E9" Style="{StaticResource Ghost}" Margin="0,0,8,8"/>
                  <Button x:Name="BtnMods" Content="🧩  Моды GTA VI" Width="190" Background="#FF7C3AED" Foreground="#FFFFFF" BorderBrush="#FF7C3AED" Style="{StaticResource Ghost}" Margin="0,0,8,8"/>
                </WrapPanel>
              </StackPanel>
            </Border>
          </StackPanel>
          <Grid Grid.Row="1" Visibility="Collapsed">
            <Grid.ColumnDefinitions>
              <ColumnDefinition Width="1.04*"/>
              <ColumnDefinition Width="16"/>
              <ColumnDefinition Width="0.96*"/>
            </Grid.ColumnDefinitions>

            <!-- left -->
            <StackPanel Grid.Column="0">
              <Border CornerRadius="20" Padding="20,18" Margin="0,0,0,14" BorderThickness="1" BorderBrush="#33FF5C86">
                <Border.Background>
                  <LinearGradientBrush StartPoint="0,0" EndPoint="1,1">
                    <GradientStop Color="#59FF2E6A" Offset="0"/>
                    <GradientStop Color="#40120A1C" Offset="0.42"/>
                    <GradientStop Color="#CC0C0816" Offset="1"/>
                  </LinearGradientBrush>
                </Border.Background>
                <StackPanel>
                  <StackPanel Orientation="Horizontal">
                    <Ellipse Width="8" Height="8" Fill="#39F0C8" VerticalAlignment="Center" Margin="0,0,8,0"/>
                    <TextBlock Text="СОСТОЯНИЕ" Style="{StaticResource Cap}" Foreground="#8FF3DE" VerticalAlignment="Center"/>
                  </StackPanel>
                  <TextBlock x:Name="TxtState" Text="ГОТОВ К ЗАПУСКУ" FontFamily="Bahnschrift" FontSize="32" FontWeight="Bold" Margin="0,6,0,0"/>
                  <TextBlock x:Name="TxtFps" Text="— fps · — мс/кадр" FontFamily="Bahnschrift" FontSize="17" FontWeight="SemiBold" Foreground="#FF5C86" Margin="0,6,0,0"/>
                  <TextBlock x:Name="TxtAvg" Text="среднего ещё нет — запусти игру" FontSize="10.5" Foreground="#8E79A8" Margin="0,2,0,0"/>
                  <TextBlock x:Name="TxtLive" Text="—" FontSize="10.5" Foreground="#8FF3DE" Margin="0,4,0,0"/>
                  <TextBlock x:Name="TxtPlay" Text="" FontSize="9.5" Foreground="#7E6A99" Margin="0,2,0,0"/>
                  <Border Margin="0,12,0,0" CornerRadius="12" BorderThickness="1" BorderBrush="#1FFFFFFF" ClipToBounds="True">
                    <Border.Background>
                      <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
                        <GradientStop Color="#12FF2E6A" Offset="0"/>
                        <GradientStop Color="#0A0C0816" Offset="1"/>
                      </LinearGradientBrush>
                    </Border.Background>
                    <Grid x:Name="GraphArea" Height="64" ClipToBounds="True">
                      <Rectangle Height="1" Fill="#12FFFFFF" VerticalAlignment="Top" Margin="0,16,0,0"/>
                      <Rectangle Height="1" Fill="#12FFFFFF" VerticalAlignment="Top" Margin="0,32,0,0"/>
                      <Rectangle Height="1" Fill="#12FFFFFF" VerticalAlignment="Top" Margin="0,48,0,0"/>
                      <Canvas x:Name="GraphCanvas" ClipToBounds="True">
                        <Line x:Name="GraphTarget" X1="0" Y1="0" X2="0" Y2="0" Stroke="#80FF8FAE" StrokeThickness="1" StrokeDashArray="3 3"/>
                        <TextBlock x:Name="TxtGraphTarget" Text="" FontSize="8" Foreground="#99FF8FAE" Visibility="Collapsed"/>
                      </Canvas>
                      <Path x:Name="GraphFill" Stretch="None">
                        <Path.Fill>
                          <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
                            <GradientStop Color="#59FF2E6A" Offset="0"/>
                            <GradientStop Color="#33FF2E6A" Offset="0.55"/>
                            <GradientStop Color="#00FF2E6A" Offset="1"/>
                          </LinearGradientBrush>
                        </Path.Fill>
                      </Path>
                      <Path x:Name="GraphHalo" Stretch="None" Stroke="#4DFF2E6A" StrokeThickness="7" StrokeLineJoin="Round" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
                      <Path x:Name="GraphLine" Stretch="None" StrokeThickness="2" StrokeLineJoin="Round"
                            StrokeStartLineCap="Round" StrokeEndLineCap="Round">
                        <Path.Stroke>
                          <LinearGradientBrush StartPoint="0,0" EndPoint="1,0">
                            <GradientStop Color="#B3FF2E6A" Offset="0"/>
                            <GradientStop Color="#FFFF5C86" Offset="0.6"/>
                            <GradientStop Color="#FFFFC2D6" Offset="1"/>
                          </LinearGradientBrush>
                        </Path.Stroke>
                      </Path>
                      <Canvas x:Name="GraphCanvas2" ClipToBounds="True">
                        <Ellipse x:Name="GraphDot" Width="7" Height="7" Fill="#FFFFF6FB" Visibility="Collapsed">
                        </Ellipse>
                      </Canvas>
                      <TextBlock x:Name="TxtGraphHi" Text="" FontSize="8.5" Foreground="#8CFFFFFF"
                                 HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,2,8,0"/>
                    </Grid>
                  </Border>
                  <ProgressBar x:Name="ShaderBar" Height="4" Margin="0,10,0,0" Visibility="Collapsed" Background="#26FFFFFF" BorderBrush="Transparent" Foreground="#FF2E6A" IsIndeterminate="True"/>
                  <TextBlock x:Name="TxtStage" Text="" Visibility="Collapsed" FontSize="9.5" Foreground="#8E79A8" Margin="0,5,0,0" TextWrapping="Wrap"/>
                  <Button x:Name="BtnLaunch" Height="58" Margin="0,16,0,0" Style="{StaticResource Primary}" FontSize="15">
                    <TextBlock x:Name="TxtLaunch" Text="ЗАПУСТИТЬ ИГРУ" Foreground="#1A0308" FontFamily="Bahnschrift" FontWeight="Bold" FontSize="15"/>
                  </Button>
                  <TextBlock x:Name="TxtSummary" Text="Series S · 60 fps · 4200 MB" FontSize="10.5" Foreground="#B9A6D2" Margin="0,10,0,0"/>
                  <TextBlock x:Name="TxtFpsEst" Text="прогноз: — fps" FontSize="10.5" Foreground="#8FF3DE" Margin="0,3,0,0"/>
                  <Border x:Name="DiagCard" Visibility="Collapsed" Background="#1FFF7A3C" BorderBrush="#66FFA53B" BorderThickness="1" CornerRadius="10" Padding="10,8" Margin="0,8,0,0">
                    <StackPanel>
                      <TextBlock Text="ДИАГНОСТИКА ПРОШЛОГО ЗАПУСКА" Style="{StaticResource Cap}" Foreground="#FFD9BE"/>
                      <TextBlock x:Name="TxtDiag" Text="" FontSize="9.5" Foreground="#FFE6D2" TextWrapping="Wrap" Margin="0,4,0,0"/>
                      <Button x:Name="BtnFixCrash" Content="Исправить" Style="{StaticResource Ghost}" HorizontalAlignment="Left" Margin="0,8,0,0" Padding="16,6" Visibility="Collapsed"/>
                    </StackPanel>
                  </Border>
                </StackPanel>
              </Border>

              <Border Style="{StaticResource Glass}">
                <StackPanel>
                  <TextBlock Text="ПРОИЗВОДИТЕЛЬНОСТЬ" Style="{StaticResource Cap}"/>
                  <StackPanel Orientation="Horizontal" Margin="0,10,0,0">
                    <Button x:Name="BtnQSpeed" Content="MAX FPS" Style="{StaticResource Ghost}" Height="34" Width="102" Margin="0,0,6,0"
                            ToolTip="60 fps, бюджет 2200, DLSS performance, текстуры −2"/>
                    <Button x:Name="BtnQBalance" Content="BALANCE" Style="{StaticResource Ghost}" Height="34" Width="102" Margin="0,0,6,0"
                            ToolTip="40 fps, бюджет 3000, DLSS quality, текстуры −1"/>
                    <Button x:Name="BtnQQuality" Content="QUALITY" Style="{StaticResource Ghost}" Height="34" Width="102"
                            ToolTip="60 fps, бюджет 5000, DLSS quality, текстуры full"/>
                  </StackPanel>
                  <TextBlock Text="Профиль консоли" Style="{StaticResource Label}" Margin="0,12,0,7"/>                  <StackPanel Orientation="Horizontal">
                    <RadioButton x:Name="SegSeriesS" Content="Series S" GroupName="profile" Style="{StaticResource Pill}" ToolTip="Рекомендуется для 6–12 ГБ VRAM"/>
                    <RadioButton x:Name="SegSeriesX" Content="Series X" GroupName="profile" Style="{StaticResource Pill}"/>
                  </StackPanel>
                  <TextBlock Text="Ограничение кадров" Style="{StaticResource Label}" Margin="0,14,0,7"/>
                  <StackPanel Orientation="Horizontal">
                    <RadioButton x:Name="SegFps30" Content="30" GroupName="fps" Style="{StaticResource Pill}"/>
                    <RadioButton x:Name="SegFps40" Content="40" GroupName="fps" Style="{StaticResource Pill}"/>
                    <RadioButton x:Name="SegFps60" Content="60" GroupName="fps" Style="{StaticResource Pill}"/>
                  </StackPanel>
                  <Grid Margin="0,16,0,0">
                    <TextBlock Text="Бюджет стриминга, МБ" Style="{StaticResource Label}"/>
                    <TextBlock x:Name="TxtBudget" Text="4200" HorizontalAlignment="Right" FontSize="12" FontWeight="SemiBold" Foreground="#FF8FAE"/>
                  </Grid>
                  <Slider x:Name="SlBudget" Minimum="2000" Maximum="6400" TickFrequency="100" IsSnapToTickEnabled="True" Style="{StaticResource Slim}"/>
                  <TextBlock Text="Чем меньше бюджет — тем стабильнее на 8 ГБ, но мыльнее текстуры" FontSize="9.5" Foreground="#7E6A99" Margin="0,6,0,0"/>
                </StackPanel>
              </Border>

              <Border Style="{StaticResource Glass}" Margin="0,0,0,0">
                <StackPanel>
                  <Grid>
                    <TextBlock Text="ЛОГ ИГРЫ" Style="{StaticResource Cap}"/>
                    <Button x:Name="BtnLogOpen" Content="открыть" HorizontalAlignment="Right" Style="{StaticResource Ghost}" Padding="8,2" FontSize="9.5"/>
                  </Grid>
                  <TextBox x:Name="LogBox" Margin="0,8,0,0" Height="120" IsReadOnly="True" BorderThickness="0"
                           Background="Transparent" Foreground="#9C8CB6" FontFamily="Consolas" FontSize="10.5"
                           VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" TextWrapping="NoWrap"/>
                </StackPanel>
              </Border>
            </StackPanel>

            <!-- right -->
            <ScrollViewer Grid.Column="2" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
            <StackPanel>
              <Border CornerRadius="18" Padding="18,16" Margin="0,0,0,14" BorderThickness="1" BorderBrush="#2A2338">
                <Border.Background>
                  <LinearGradientBrush StartPoint="0,0" EndPoint="1,1">
                    <GradientStop Color="#141018" Offset="0"/>
                    <GradientStop Color="#120E1A" Offset="0.55"/>
                    <GradientStop Color="#0F0C16" Offset="1"/>
                  </LinearGradientBrush>
                </Border.Background>
                <StackPanel>
                  <TextBlock Text="АВТОПОДБОР" Style="{StaticResource Cap}" Foreground="#8FF3DE"/>
                  <TextBlock Text="Настройки под твоё железо" FontFamily="Bahnschrift" FontSize="17" FontWeight="Bold" Margin="0,6,0,0"/>
                  <TextBlock Text="Определю видеопамять и выставлю профиль: консоль, fps, бюджет, апскейлер, FG и текстуры."
                             TextWrapping="Wrap" FontSize="10.5" Foreground="#A995C1" Margin="0,5,0,0"/>
                  <Button x:Name="BtnOptimal" Height="44" Margin="0,12,0,0" Cursor="Hand" FontWeight="Bold">
                    <Button.Template>
                      <ControlTemplate TargetType="Button">
                        <Border x:Name="Bd" CornerRadius="22" Background="#1A1522" BorderBrush="#FF2E6A" BorderThickness="1">
                          <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bd" Property="Opacity" Value="0.9"/></Trigger>
                        </ControlTemplate.Triggers>
                      </ControlTemplate>
                    </Button.Template>
                    <TextBlock Text="⚡ ПОДОБРАТЬ НАСТРОЙКИ" Foreground="#FFE9F0" FontFamily="Bahnschrift" FontWeight="Bold" FontSize="12.5"/>
                  </Button>
                  <Button x:Name="BtnAutoTune" Content="⚙ Оптимизировать Windows" Style="{StaticResource Ghost}" Margin="0,8,0,0" Height="36"/>
                </StackPanel>
              </Border>

              <Border Style="{StaticResource Glass}">
                <StackPanel>
                  <TextBlock Text="АПСКЕЙЛЕР" Style="{StaticResource Cap}"/>
                  <StackPanel Orientation="Horizontal" Margin="0,12,0,0">
                    <RadioButton x:Name="SegUpDlss" Content="DLSS" GroupName="up" Style="{StaticResource Pill}"/>
                    <RadioButton x:Name="SegUpFsr" Content="FSR" GroupName="up" Style="{StaticResource Pill}"/>
                    <RadioButton x:Name="SegUpOff" Content="Выкл" GroupName="up" Style="{StaticResource Pill}"/>
                  </StackPanel>
                  <TextBlock Text="Режим" Style="{StaticResource Label}" Margin="0,14,0,7"/>
                  <WrapPanel>
                    <RadioButton x:Name="SegModeNative" Content="Native" GroupName="mode" Style="{StaticResource Pill}" Margin="0,0,6,6"/>
                    <RadioButton x:Name="SegModeQuality" Content="Quality" GroupName="mode" Style="{StaticResource Pill}" Margin="0,0,6,6"/>
                    <RadioButton x:Name="SegModeBalanced" Content="Balanced" GroupName="mode" Style="{StaticResource Pill}" Margin="0,0,6,6"/>
                    <RadioButton x:Name="SegModePerf" Content="Performance" GroupName="mode" Style="{StaticResource Pill}" Margin="0,0,6,6"/>
                  </WrapPanel>
                </StackPanel>
              </Border>

              <Border Style="{StaticResource Glass}">
                <StackPanel>
                  <TextBlock Text="КАДРЫ И ОТКЛИК" Style="{StaticResource Cap}"/>
                  <TextBlock Text="Генерация кадров" Style="{StaticResource Label}" Margin="0,12,0,7"/>
                  <StackPanel Orientation="Horizontal">
                    <RadioButton x:Name="SegFgOff" Content="Выкл" GroupName="fg" Style="{StaticResource Pill}"/>
                    <RadioButton x:Name="SegFg2" Content="2x" GroupName="fg" Style="{StaticResource Pill}"/>
                    <RadioButton x:Name="SegFg3" Content="3x" GroupName="fg" Style="{StaticResource Pill}"/>
                    <RadioButton x:Name="SegFg4" Content="4x" GroupName="fg" Style="{StaticResource Pill}"/>
                  </StackPanel>
                  <TextBlock Text="Reflex" Style="{StaticResource Label}" Margin="0,14,0,7"/>
                  <StackPanel Orientation="Horizontal">
                    <RadioButton x:Name="SegRefOff" Content="Выкл" GroupName="ref" Style="{StaticResource Pill}"/>
                    <RadioButton x:Name="SegRefOn" Content="On" GroupName="ref" Style="{StaticResource Pill}"/>
                    <RadioButton x:Name="SegRefBoost" Content="Boost" GroupName="ref" Style="{StaticResource Pill}"/>
                  </StackPanel>
                </StackPanel>
              </Border>

              <Border Style="{StaticResource Glass}">
                <StackPanel>
                  <TextBlock Text="КАЧЕСТВО ТЕКСТУР" Style="{StaticResource Cap}"/>
                  <StackPanel Orientation="Horizontal" Margin="0,12,0,0">
                    <RadioButton x:Name="SegTexFull" Content="Full" GroupName="tex" Style="{StaticResource Pill}"/>
                    <RadioButton x:Name="SegTex1" Content="−1 уровень" GroupName="tex" Style="{StaticResource Pill}"/>
                    <RadioButton x:Name="SegTex2" Content="−2" GroupName="tex" Style="{StaticResource Pill}"/>
                  </StackPanel>
                </StackPanel>
              </Border>

              <Border Style="{StaticResource Glass}" Margin="0,0,0,0">
                <StackPanel>
                  <TextBlock Text="СЕРВИС" Style="{StaticResource Cap}"/>
                  <Grid Margin="0,12,0,0">
                    <Grid.ColumnDefinitions>
                      <ColumnDefinition Width="*"/>
                      <ColumnDefinition Width="8"/>
                      <ColumnDefinition Width="*"/>
                    </Grid.ColumnDefinitions>
                    <Grid.RowDefinitions>
                      <RowDefinition Height="Auto"/>
                      <RowDefinition Height="8"/>
                      <RowDefinition Height="Auto"/>
                      <RowDefinition Height="8"/>
                      <RowDefinition Height="Auto"/>
                      <RowDefinition Height="8"/>
                      <RowDefinition Height="Auto"/>
                      <RowDefinition Height="8"/>
                      <RowDefinition Height="Auto"/>
                    </Grid.RowDefinitions>
                    <Button x:Name="BtnScan" Grid.Row="8" Grid.Column="0" Grid.ColumnSpan="3" Content="🔍 Найти раннеры на ПК"
                            Style="{StaticResource Ghost}" Margin="0,8,0,0" ToolTip="Просканировать диск и найти larp.exe / vodka.exe"/>
                    <Button x:Name="BtnNv" Grid.Row="0" Grid.Column="0" Content="nv-profile" Style="{StaticResource Ghost}" ToolTip="Поднять shader heap драйвера (нужен админ)"/>
                    <Button x:Name="BtnBackup" Grid.Row="0" Grid.Column="2" Content="Бэкап сейвов" Style="{StaticResource Ghost}"/>
                    <Button x:Name="BtnCrash" Grid.Row="2" Grid.Column="0" Content="Краш-лог" Style="{StaticResource Ghost}"/>
                    <Button x:Name="BtnFolder" Grid.Row="2" Grid.Column="2" Content="Папка игры…" Style="{StaticResource Ghost}" ToolTip="Указать папку игры (game_scarlett_master.exe)"/>
                    <Button x:Name="BtnShaders" Grid.Row="4" Grid.Column="0" Grid.ColumnSpan="3" Content="◈ Шейдеры: кэш и предзагрузка"
                            Style="{StaticResource Ghost}" Margin="0,8,0,0" ToolTip="Подхватить готовые шейдеры из соседней папки Larp"/>
                    <Button x:Name="BtnUpdate" Grid.Row="6" Grid.Column="0" Grid.ColumnSpan="3" Content="↑ Проверить обновления"
                            Style="{StaticResource Ghost}" Margin="0,8,0,0" ToolTip="Сравнить с последним релизом на GitHub"/>
                  </Grid>
                </StackPanel>
              </Border>
            </StackPanel>
            </ScrollViewer>
          </Grid>
        </Grid>
          </Grid>

        <!-- footer -->
        <Border Grid.Column="1" Grid.Row="1" BorderBrush="#1CFFFFFF" BorderThickness="0,1,0,0">
          <Grid Margin="24,0,16,0">
            <TextBlock x:Name="TxtStatus" Text="Готово" VerticalAlignment="Center" FontSize="10.5" Foreground="#8E79A8"/>
            <TextBlock Text="F5 — запуск · F6 — пресеты · F7 — автонастройка" HorizontalAlignment="Center" VerticalAlignment="Center" FontSize="9.5" Foreground="#5C4B73"/>
            <TextBlock x:Name="TxtPath" Text="" VerticalAlignment="Center" HorizontalAlignment="Right" FontSize="10" Foreground="#5C4B73"/>
          </Grid>
        </Border>
      </Grid>

      <!-- overlay: optimal settings -->
      <Grid x:Name="Overlay" Background="#E6080410" Visibility="Collapsed">
        <Border Width="720" CornerRadius="22" Background="#F2100A1C" BorderBrush="#40FFFFFF" BorderThickness="1" Padding="26,22" VerticalAlignment="Center" HorizontalAlignment="Center">
          <Border.Effect>
            <DropShadowEffect BlurRadius="40" ShadowDepth="0" Opacity="0.7" Color="#000000"/>
          </Border.Effect>
          <StackPanel>
            <Grid>
              <StackPanel>
                <TextBlock Text="АВТОПОДБОР" Style="{StaticResource Cap}" Foreground="#8FF3DE"/>
                <TextBlock Text="Оптимальные настройки" FontFamily="Bahnschrift" FontSize="26" FontWeight="Bold" Margin="0,4,0,0"/>
              </StackPanel>
              <Button x:Name="BtnCloseOverlay" Content="&#10005;" Width="34" Height="28" HorizontalAlignment="Right" VerticalAlignment="Top" Style="{StaticResource WinBtn}"/>
            </Grid>
            <TextBlock x:Name="TxtVramDetected" Text="Видеокарта: определяется…" FontSize="11" Foreground="#B9A6D2" Margin="0,8,0,0"/>

            <TextBlock Text="Сколько у тебя видеопамяти?" Style="{StaticResource Label}" Margin="0,16,0,7"/>
            <StackPanel Orientation="Horizontal">
              <RadioButton x:Name="SegVram4" Content="4 ГБ" GroupName="vram" Style="{StaticResource Pill}"/>
              <RadioButton x:Name="SegVram6" Content="6 ГБ" GroupName="vram" Style="{StaticResource Pill}"/>
              <RadioButton x:Name="SegVram8" Content="8 ГБ" GroupName="vram" Style="{StaticResource Pill}"/>
              <RadioButton x:Name="SegVram12" Content="12 ГБ" GroupName="vram" Style="{StaticResource Pill}"/>
              <RadioButton x:Name="SegVram16" Content="16+ ГБ" GroupName="vram" Style="{StaticResource Pill}"/>
            </StackPanel>

            <TextBlock Text="Что важнее: картинка или плавность?" Style="{StaticResource Label}" Margin="0,16,0,7"/>
            <StackPanel Orientation="Horizontal">
              <RadioButton x:Name="SegWantPretty" Content="Красиво" GroupName="want" Style="{StaticResource Pill}" IsChecked="True"/>
              <RadioButton x:Name="SegWantSmooth" Content="Плавно" GroupName="want" Style="{StaticResource Pill}"/>
            </StackPanel>

            <Border Background="#14FFFFFF" BorderBrush="#26FFFFFF" BorderThickness="1" CornerRadius="14" Padding="16,14" Margin="0,16,0,0">
              <StackPanel>
                <TextBlock Text="БУДЕТ ВЫСТАВЛЕНО" Style="{StaticResource Cap}"/>
                <TextBlock x:Name="TxtPresetDetails" Text="—" FontSize="12" Foreground="#E7DCF6" TextWrapping="Wrap" Margin="0,8,0,0" LineHeight="20"/>
              </StackPanel>
            </Border>

            <TextBlock Text="Ориентир: Series S рекомендуется для карт 6–12 ГБ, Series X — от 12 ГБ. Правишь потом в любой момент — автоподбор не блокирует ручные настройки."
                       FontSize="9.5" Foreground="#7E6A99" TextWrapping="Wrap" Margin="0,10,0,0"/>

            <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,18,0,0">
              <Button x:Name="BtnPresetCancel" Content="Отмена" Style="{StaticResource Ghost}" Width="120" Margin="0,0,10,0"/>
              <Button x:Name="BtnApplyPreset" Width="190" Height="42" Cursor="Hand">
                <Button.Template>
                  <ControlTemplate TargetType="Button">
                    <Border x:Name="Bd" CornerRadius="21" Background="{StaticResource Gold}">
                      <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                    </Border>
                    <ControlTemplate.Triggers>
                      <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bd" Property="Opacity" Value="0.9"/></Trigger>
                    </ControlTemplate.Triggers>
                  </ControlTemplate>
                </Button.Template>
                <TextBlock Text="ПРИМЕНИТЬ" Foreground="#1A0308" FontFamily="Bahnschrift" FontWeight="Bold" FontSize="12.5"/>
              </Button>
            </StackPanel>
                <TextBlock Text="ДРУГИЕ ГОТОВЫЕ ФАЙЛЫ" Style="{StaticResource Cap}" Foreground="#8FF3DE" Margin="0,14,0,0"/>
                <StackPanel Orientation="Horizontal" Margin="0,8,0,0">
                  <Button x:Name="BtnVault1" Content="settings.ini" Width="150" Style="{StaticResource Ghost}" Margin="0,0,8,0" ToolTip="Применить settings.ini из хранилища"/>
                  <Button x:Name="BtnVault2" Content="settings (1).ini" Width="160" Style="{StaticResource Ghost}" Margin="0,0,8,0" ToolTip="Применить settings (1).ini из хранилища"/>
                  <Button x:Name="BtnVaultOpen" Content="Открыть папку" Width="150" Style="{StaticResource Ghost}" ToolTip="Открыть папку presets"/>
                </StackPanel>
          </StackPanel>
        </Border>
      </Grid>
      <Grid x:Name="Overlay2" Background="#E6080410" Visibility="Collapsed">
        <Border Width="760" CornerRadius="22" Background="#F2100A1C" BorderBrush="#40FFFFFF" BorderThickness="1" Padding="26,22" VerticalAlignment="Center" HorizontalAlignment="Center">
          <Border.Effect>
            <DropShadowEffect BlurRadius="40" ShadowDepth="0" Opacity="0.7" Color="#000000"/>
          </Border.Effect>
          <StackPanel>
            <Grid>
              <StackPanel>
                <TextBlock Text="СИСТЕМА" Style="{StaticResource Cap}" Foreground="#8FF3DE"/>
                <TextBlock Text="Автонастройка" FontFamily="Bahnschrift" FontSize="26" FontWeight="Bold" Margin="0,4,0,0"/>
                <TextBlock Text="Один клик: Windows, игра и NVIDIA. Только HKCU, с бэкапом и откатом." FontSize="10.5" Foreground="#9A86B4" Margin="0,4,0,0"/>
              </StackPanel>
              <Button x:Name="BtnCloseTune" Content="&#10005;" Width="34" Height="28" HorizontalAlignment="Right" VerticalAlignment="Top" Style="{StaticResource WinBtn}"/>
            </Grid>
            <TextBlock x:Name="TxtHw" Text="…" FontSize="10.5" Foreground="#B9A6D2" Margin="0,8,0,0" TextWrapping="Wrap"/>

            <Border Background="#1FFF7A3C" BorderBrush="#66FFA53B" BorderThickness="1" CornerRadius="12" Padding="12,10" Margin="0,12,0,0">
              <TextBlock x:Name="TxtWarn" TextWrapping="Wrap" FontSize="10" Foreground="#FFD9BE"
                         Text="⚠ Меняем только твой профиль (HKCU): службы, HKLM и системные файлы не трогаем. Перед изменениями пишется бэкап, «Откатить» возвращает всё назад."/>
            </Border>

            <ProgressBar x:Name="TuneBar" Height="4" Margin="0,12,0,0" Background="#26FFFFFF" BorderBrush="Transparent" Foreground="#FF2E6A" Maximum="100" Value="0"/>
            <TextBlock x:Name="TxtTuneStep" Text="" FontSize="9.5" Foreground="#8E79A8" Margin="0,5,0,0"/>

            <StackPanel Orientation="Horizontal" Margin="0,10,0,0">
              <Ellipse Width="8" Height="8" Fill="#39F0C8" VerticalAlignment="Center" Margin="0,0,5,0"/>
              <TextBlock Text="безопасно" FontSize="9.5" Foreground="#8E79A8" VerticalAlignment="Center" Margin="0,0,14,0"/>
              <Ellipse Width="8" Height="8" Fill="#FFB03B" VerticalAlignment="Center" Margin="0,0,5,0"/>
              <TextBlock Text="с осторожностью" FontSize="9.5" Foreground="#8E79A8" VerticalAlignment="Center"/>
            </StackPanel>

            <Border Background="#0E1117" BorderBrush="#1FFFFFFF" BorderThickness="1" CornerRadius="14" Padding="14,12" Margin="0,14,0,0">
              <StackPanel>
                <TextBlock Text="ЧТО ВКЛЮЧИТЬ" Style="{StaticResource Cap}" Foreground="#8FF3DE" Margin="0,0,0,10"/>
                <CheckBox x:Name="ChkWindowsSafe" Style="{StaticResource Check}" Margin="0,0,0,8">
                <StackPanel Orientation="Horizontal">
                  <Ellipse Width="8" Height="8" Fill="#39F0C8" VerticalAlignment="Center" Margin="0,0,6,0"/>
                  <TextBlock Text="Windows: Game Mode, Game DVR, мышь, GPU-приоритет, полный экран" VerticalAlignment="Center"/>
                </StackPanel>
              </CheckBox>
              <CheckBox x:Name="ChkPower" Style="{StaticResource Check}" Margin="0,0,0,8">
                <StackPanel Orientation="Horizontal">
                  <Ellipse Width="8" Height="8" Fill="#FFB03B" VerticalAlignment="Center" Margin="0,0,6,0"/>
                  <TextBlock Text="План питания: Высокая производительность (на батарее быстрее садится)" VerticalAlignment="Center"/>
                </StackPanel>
              </CheckBox>
              <CheckBox x:Name="ChkLarp" Style="{StaticResource Check}" Margin="0,0,0,8">
                <StackPanel Orientation="Horizontal">
                  <Ellipse Width="8" Height="8" Fill="#39F0C8" VerticalAlignment="Center" Margin="0,0,6,0"/>
                  <TextBlock Text="LarpX и игра: профиль по видеопамяти, fps, бюджет, апскейлер, FG, текстуры, разрешение" VerticalAlignment="Center"/>
                </StackPanel>
              </CheckBox>
              <CheckBox x:Name="ChkDefender" Style="{StaticResource Check}" Margin="0,0,0,8">
                <StackPanel Orientation="Horizontal">
                  <Ellipse Width="8" Height="8" Fill="#FFB03B" VerticalAlignment="Center" Margin="0,0,6,0"/>
                  <TextBlock Text="Defender: добавить папку игры в исключения (нужен админ)" VerticalAlignment="Center"/>
                </StackPanel>
              </CheckBox>
              <CheckBox x:Name="ChkNv" Style="{StaticResource Check}" Margin="0,0,0,8">
                <StackPanel Orientation="Horizontal">
                  <Ellipse Width="8" Height="8" Fill="#FFB03B" VerticalAlignment="Center" Margin="0,0,6,0"/>
                  <TextBlock Text="NVIDIA: поднять shader heap через nv-profile --mb 2048 (нужен админ)" VerticalAlignment="Center"/>
                </StackPanel>
              </CheckBox>
              <CheckBox x:Name="ChkVisualFx" Style="{StaticResource Check}">
                <StackPanel Orientation="Horizontal">
                  <Ellipse Width="8" Height="8" Fill="#39F0C8" VerticalAlignment="Center" Margin="0,0,6,0"/>
                  <TextBlock Text="Windows: убрать анимации, прозрачность и тени (только твой профиль)" VerticalAlignment="Center"/>
                </StackPanel>
              </CheckBox>
              <CheckBox x:Name="ChkWinPerf" Style="{StaticResource Check}" Margin="0,8,0,0">
                <StackPanel Orientation="Horizontal">
                  <Ellipse Width="8" Height="8" Fill="#39F0C8" VerticalAlignment="Center" Margin="0,0,6,0"/>
                  <TextBlock Text="Windows: игровой профиль Multimedia, приоритет GPU, FSE, сеть, поиск, виджеты (31 твик)" VerticalAlignment="Center"/>
                </StackPanel>
              </CheckBox>
            </StackPanel>
            </Border>

            <Border Background="#0FFFFFFF" BorderBrush="#1FFFFFFF" BorderThickness="1" CornerRadius="10" Padding="12,8" Margin="0,12,0,0">
              <StackPanel>
                <TextBlock Text="Проверка" Style="{StaticResource Cap}" Margin="0,0,0,4"/>
                <TextBlock x:Name="TxtPreflight" Text="…" FontFamily="Consolas" FontSize="10" Foreground="#B9A6D2" TextWrapping="Wrap" LineHeight="16"/>
              </StackPanel>
            </Border>

            <Border Background="#14FFFFFF" BorderBrush="#26FFFFFF" BorderThickness="1" CornerRadius="14" Padding="14,12" Margin="0,14,0,0">
              <TextBox x:Name="TuneLog" Height="128" IsReadOnly="True" BorderThickness="0" Background="Transparent" Foreground="#B9E9DD"
                       FontFamily="Consolas" FontSize="10.5" TextWrapping="Wrap" VerticalScrollBarVisibility="Auto"
                       Text="Выбери пункты и нажми «ОПТИМИЗИРОВАТЬ». Все изменения Windows пишутся в backup\windows-backup.json — их можно откатить."/>
            </Border>

            <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,16,0,0">
              <Button x:Name="BtnRollback" Content="Откатить" Style="{StaticResource Ghost}" Width="120" Margin="0,0,10,0"/>
              <Button x:Name="BtnRunTune" Width="210" Height="42" Cursor="Hand">
                <Button.Template>
                  <ControlTemplate TargetType="Button">
                    <Border x:Name="Bd" CornerRadius="21" Background="{StaticResource Gold}">
                      <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                    </Border>
                    <ControlTemplate.Triggers>
                      <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bd" Property="Opacity" Value="0.9"/></Trigger>
                    </ControlTemplate.Triggers>
                  </ControlTemplate>
                </Button.Template>
                <TextBlock Text="ОПТИМИЗИРОВАТЬ" Foreground="#1A0308" FontFamily="Bahnschrift" FontWeight="Bold" FontSize="12.5"/>
              </Button>
            </StackPanel>
          </StackPanel>
        </Border>
      </Grid>
      <Grid x:Name="Overlay3" Background="#E6080410" Visibility="Collapsed">
        <Border Width="760" CornerRadius="22" Background="#F2100A1C" BorderBrush="#40FFFFFF" BorderThickness="1" Padding="26,22" VerticalAlignment="Center" HorizontalAlignment="Center">
          <Border.Effect>
            <DropShadowEffect BlurRadius="40" ShadowDepth="0" Opacity="0.7" Color="#000000"/>
          </Border.Effect>
          <StackPanel>
            <Grid>
              <StackPanel>
                <TextBlock x:Name="TxtShadersCap" Text="КЭШ" Style="{StaticResource Cap}" Foreground="#8FF3DE"/>
                <TextBlock x:Name="TxtShadersTitle" Text="Шейдеры и пайплайны" FontFamily="Bahnschrift" FontSize="26" FontWeight="Bold" Margin="0,4,0,0"/>
              </StackPanel>
              <Button x:Name="BtnCloseShaders" Content="&#10005;" Width="34" Height="28" HorizontalAlignment="Right" VerticalAlignment="Top" Style="{StaticResource WinBtn}"/>
            </Grid>
            <TextBlock x:Name="TxtShadersIntro" TextWrapping="Wrap" FontSize="10.5" Foreground="#B9A6D2" Margin="0,8,0,0"
                       Text="Первый запуск компилирует шейдеры 30–60 минут. Можно сразу подхватить готовый кэш из соседней папки Larp — игра стартует без долгой компиляции."/>

            <Border Background="#0FFFFFFF" BorderBrush="#1FFFFFFF" BorderThickness="1" CornerRadius="12" Padding="14,12" Margin="0,12,0,0">
              <StackPanel>
                <Grid Margin="0,0,0,6">
                  <TextBlock x:Name="TxtShadersSourcesCap" Text="ИСТОЧНИК" Style="{StaticResource Cap}"/>
                  <TextBlock x:Name="TxtShadersHint" Text="файлы · размер" HorizontalAlignment="Right" FontSize="9" Foreground="#6E5C86"/>
                </Grid>
                <TextBlock x:Name="TxtShadersCurrent" Text="LarpX — …" FontFamily="Consolas" FontSize="10.5" Foreground="#E7DCF6"/>
                <TextBlock x:Name="TxtShadersLarp" Text="Larp — …" FontFamily="Consolas" FontSize="10.5" Foreground="#B9A6D2" Margin="0,4,0,0"/>
                <TextBlock x:Name="TxtShadersCnf" Text="CNF-Larp — …" FontFamily="Consolas" FontSize="10.5" Foreground="#8E79A8" Margin="0,4,0,0"/>
              </StackPanel>
            </Border>

            <CheckBox x:Name="ChkDstorage" Style="{StaticResource Check}" Margin="0,12,0,0">
              <StackPanel Orientation="Horizontal">
                <Ellipse Width="8" Height="8" Fill="#FFB03B" VerticalAlignment="Center" Margin="0,0,6,0"/>
                <TextBlock x:Name="TxtDstorage" Text="Заодно dstorage-кэш (+1–3 ГБ, быстрее загрузка мира)" VerticalAlignment="Center"/>
              </StackPanel>
            </CheckBox>

            <ProgressBar x:Name="ShaderCopyBar" Height="4" Margin="0,12,0,0" Visibility="Collapsed" IsIndeterminate="True"
                         Background="#26FFFFFF" BorderBrush="Transparent" Foreground="#FF2E6A"/>

            <StackPanel Orientation="Horizontal" Margin="0,12,0,0">
              <Button x:Name="BtnWarm" Content="♨ Прогреть шейдеры" Style="{StaticResource Ghost}" Width="168" Margin="0,0,8,0"
                      ToolTip="Один прогон с LARP_PRELOAD=1: компилирует пайплайны и выходит"/>
              <Button x:Name="BtnZipLogs" Content="Отчёт" Style="{StaticResource Ghost}" Width="96" Margin="0,0,8,0"
                      ToolTip="Собрать обезличенный отчёт (логи, железо, сессия) и открыть issue на GitHub"/>
              <Button x:Name="BtnConfigCheck" Content="config" Style="{StaticResource Ghost}" Width="96"
                      ToolTip="Показать пути кэша, данных и игры"/>
              <Button x:Name="BtnCopyCmd" Content="copy cmd" Style="{StaticResource Ghost}" Width="96" Margin="8,0,0,0" ToolTip="Скопировать команду запуска в буфер"/>
              <Button x:Name="BtnRuntime" Content="Рантайм" Style="{StaticResource Ghost}" Width="164" Margin="8,0,0,0"
                      ToolTip="Через что запускать игру: список реальных раннеров (Larp, CNF-Larp, VODKA)"/>
            </StackPanel>

            <Border Background="#14FFFFFF" BorderBrush="#26FFFFFF" BorderThickness="1" CornerRadius="14" Padding="14,12" Margin="0,12,0,0">
              <TextBox x:Name="ShaderLog" Height="96" IsReadOnly="True" BorderThickness="0" Background="Transparent" Foreground="#B9E9DD"
                       FontFamily="Consolas" FontSize="10.5" TextWrapping="Wrap" VerticalScrollBarVisibility="Auto"
                       Text="Нажми «Импортировать из Larp» — LarpX доберёт недостающие шейдеры и пайплайны."/>
            </Border>

            <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,16,0,0">
              <Button x:Name="BtnShadersRefresh" Content="Проверить" Style="{StaticResource Ghost}" Width="112" Margin="0,0,10,0"/>
              <Button x:Name="BtnShadersCnf" Content="Из CNF-Larp" Style="{StaticResource Ghost}" Width="132" Margin="0,0,10,0"/>
              <Button x:Name="BtnShadersImport" Width="240" Height="42" Cursor="Hand">
                <Button.Template>
                  <ControlTemplate TargetType="Button">
                    <Border x:Name="Bd" CornerRadius="21" Background="{StaticResource Gold}">
                      <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                    </Border>
                    <ControlTemplate.Triggers>
                      <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bd" Property="Opacity" Value="0.9"/></Trigger>
                    </ControlTemplate.Triggers>
                  </ControlTemplate>
                </Button.Template>
                <TextBlock x:Name="TxtShadersImport" Text="ИМПОРТИРОВАТЬ ИЗ LARP" Foreground="#1A0308" FontFamily="Bahnschrift" FontWeight="Bold" FontSize="12"/>
              </Button>
            </StackPanel>
          </StackPanel>
        </Border>
      </Grid>
      <Grid x:Name="ToastHost" VerticalAlignment="Top" HorizontalAlignment="Right" Margin="0,78,18,0">
        <StackPanel x:Name="ToastStack"/>
      </Grid>
      <Grid x:Name="Overlay4" Background="#E6080410" Visibility="Collapsed">
        <Border Width="760" CornerRadius="22" Background="#F2100A1C" BorderBrush="#40FFFFFF" BorderThickness="1" Padding="26,22" VerticalAlignment="Center" HorizontalAlignment="Center">
          <Border.Effect>
            <DropShadowEffect BlurRadius="40" ShadowDepth="0" Opacity="0.7" Color="#000000"/>
          </Border.Effect>
          <StackPanel>
            <Grid>
              <StackPanel>
                <TextBlock Text="ПАМЯТЬ" Style="{StaticResource Cap}" Foreground="#8FF3DE"/>
                <TextBlock Text="Кто ест видеопамять" FontFamily="Bahnschrift" FontSize="26" FontWeight="Bold" Margin="0,4,0,0"/>
              </StackPanel>
              <Button x:Name="BtnCloseProc" Content="&#10005;" Width="34" Height="28" HorizontalAlignment="Right" VerticalAlignment="Top" Style="{StaticResource WinBtn}"/>
            </Grid>
            <TextBlock x:Name="TxtProcHint" TextWrapping="Wrap" FontSize="10.5" Foreground="#B9A6D2" Margin="0,8,0,0"
                       Text="На карте 8 ГБ VRAM лишние 1–2 ГБ решают. Закрываем только игры, браузеры и программы — системные процессы не трогаем."/>
            <ScrollViewer MaxHeight="290" VerticalScrollBarVisibility="Auto" Margin="0,12,0,0">
              <StackPanel x:Name="ProcList"/>
            </ScrollViewer>
            <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,16,0,0">
              <Button x:Name="BtnProcRefresh" Content="Обновить" Style="{StaticResource Ghost}" Width="120" Margin="0,0,10,0"/>
              <Button x:Name="BtnProcClose" Width="220" Height="42" Cursor="Hand">
                <Button.Template>
                  <ControlTemplate TargetType="Button">
                    <Border x:Name="Bd" CornerRadius="21" Background="{StaticResource Gold}">
                      <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                    </Border>
                    <ControlTemplate.Triggers>
                      <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bd" Property="Opacity" Value="0.9"/></Trigger>
                    </ControlTemplate.Triggers>
                  </ControlTemplate>
                </Button.Template>
                <TextBlock Text="ЗАКРЫТЬ ВЫБРАННЫЕ" Foreground="#1A0308" FontFamily="Bahnschrift" FontWeight="Bold" FontSize="12"/>
              </Button>
            </StackPanel>
          </StackPanel>
        </Border>
      </Grid>
      <Grid x:Name="Overlay5" Background="#E6080410" Visibility="Collapsed">
        <Border Width="760" CornerRadius="22" Background="#F2100A1C" BorderBrush="#40FFFFFF" BorderThickness="1" Padding="26,22" VerticalAlignment="Center" HorizontalAlignment="Center">
          <Border.Effect>
            <DropShadowEffect BlurRadius="40" ShadowDepth="0" Opacity="0.7" Color="#000000"/>
          </Border.Effect>
          <StackPanel>
            <Grid>
              <StackPanel>
                <TextBlock Text="ОВЕРЛЕИ" Style="{StaticResource Cap}" Foreground="#8FF3DE"/>
                <TextBlock Text="Discord, NVIDIA App, Game Bar" FontFamily="Bahnschrift" FontSize="26" FontWeight="Bold" Margin="0,4,0,0"/>
              </StackPanel>
              <Button x:Name="BtnCloseOv" Content="&#10005;" Width="34" Height="28" HorizontalAlignment="Right" VerticalAlignment="Top" Style="{StaticResource WinBtn}"/>
            </Grid>
            <TextBlock x:Name="TxtOvHint" TextWrapping="Wrap" FontSize="10.5" Foreground="#B9A6D2" Margin="0,8,0,0"
                       Text="Оверлеи забирают от 2 до 15–20% производительности. LarpX найдёт их и выключит одной кнопкой — приложения закроются, их можно запустить снова."/>
            <ScrollViewer MaxHeight="240" VerticalScrollBarVisibility="Auto" Margin="0,12,0,0">
              <StackPanel x:Name="OverlayList"/>
            </ScrollViewer>
            <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,16,0,0">
              <Button x:Name="BtnOvRefresh" Content="Проверить" Style="{StaticResource Ghost}" Width="120" Margin="0,0,10,0"/>
              <Button x:Name="BtnOvDisable" Width="230" Height="42" Cursor="Hand">
                <Button.Template>
                  <ControlTemplate TargetType="Button">
                    <Border x:Name="Bd" CornerRadius="21" Background="{StaticResource Gold}">
                      <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                    </Border>
                    <ControlTemplate.Triggers>
                      <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bd" Property="Opacity" Value="0.9"/></Trigger>
                    </ControlTemplate.Triggers>
                  </ControlTemplate>
                </Button.Template>
                <TextBlock Text="ОТКЛЮЧИТЬ ОВЕРЛЕИ" Foreground="#1A0308" FontFamily="Bahnschrift" FontWeight="Bold" FontSize="12"/>
              </Button>
            </StackPanel>
          </StackPanel>
        </Border>
      </Grid>
      <Grid x:Name="Overlay6" Background="#E6080410" Visibility="Collapsed">
        <Border Width="760" CornerRadius="22" Background="#F2100A1C" BorderBrush="#40FFFFFF" BorderThickness="1" Padding="26,22" VerticalAlignment="Center" HorizontalAlignment="Center">
          <Border.Effect>
            <DropShadowEffect BlurRadius="40" ShadowDepth="0" Opacity="0.7" Color="#000000"/>
          </Border.Effect>
          <StackPanel>
            <Grid>
              <StackPanel>
                <TextBlock Text="АВТОР" Style="{StaticResource Cap}" Foreground="#8FF3DE"/>
                <TextBlock Text="Статистика лаунчера" FontFamily="Bahnschrift" FontSize="26" FontWeight="Bold" Margin="0,4,0,0"/>
                <TextBlock Text="Счётчики GitHub и локальные сессии — без телеметрии." FontSize="10.5" Foreground="#9A86B4" Margin="0,4,0,0"/>
              </StackPanel>
              <Button x:Name="BtnCloseStats" Content="&#10005;" Width="34" Height="28" HorizontalAlignment="Right" VerticalAlignment="Top" Style="{StaticResource WinBtn}"/>
            </Grid>
            <TextBlock x:Name="TxtStatsNote" TextWrapping="Wrap" FontSize="9.5" Foreground="#7E6A99" Margin="0,8,0,0"
                       Text="Счётчики GitHub и локальная статистика: сессии, время, средний и лучший fps, ошибки в логе, кэш. Персональные данные никуда не отправляются."/>
            <TextBox x:Name="TxtStats" Height="250" Margin="0,12,0,0" IsReadOnly="True" BorderThickness="0" Background="#14FFFFFF"
                     Foreground="#E7DCF6" FontFamily="Consolas" FontSize="11" TextWrapping="Wrap" VerticalScrollBarVisibility="Auto"/>
            <TextBlock x:Name="TxtStatsWhen" Text="" FontSize="9.5" Foreground="#8FF3DE" Margin="0,8,0,0" TextWrapping="Wrap"/>
            <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,16,0,0">
              <Button x:Name="BtnStatsLogs" Content="Открыть логи" Style="{StaticResource Ghost}" Width="150" Margin="0,0,8,0"/>
              <Button x:Name="BtnStatsCsv" Content="CSV сессий" Style="{StaticResource Ghost}" Width="150" Margin="0,0,8,0"/>
              <Button x:Name="BtnStatsReport" Content="Отчёт" Style="{StaticResource Ghost}" Width="120" Margin="0,0,8,0"/>
              <Button x:Name="BtnStatsCopy" Content="Копировать" Style="{StaticResource Ghost}" Width="140" Margin="0,0,8,0"/>
              <Button x:Name="BtnStatsRefresh" Content="Обновить" Style="{StaticResource Ghost}" Width="130"/>
            </StackPanel>
          </StackPanel>
        </Border>
      </Grid>
      <Grid x:Name="Overlay7" Background="#E6080410" Visibility="Collapsed">
        <Border Width="780" CornerRadius="22" Background="#F2100A1C" BorderBrush="#40FFFFFF" BorderThickness="1" Padding="26,22" VerticalAlignment="Center" HorizontalAlignment="Center">
          <Border.Effect>
            <DropShadowEffect BlurRadius="40" ShadowDepth="0" Opacity="0.7" Color="#000000"/>
          </Border.Effect>
          <StackPanel>
            <Grid>
              <StackPanel>
                <TextBlock Text="СОВЕТНИК" Style="{StaticResource Cap}" Foreground="#8FF3DE"/>
                <TextBlock Text="Разрешение, советы, прогноз" FontFamily="Bahnschrift" FontSize="26" FontWeight="Bold" Margin="0,4,0,0"/>
              </StackPanel>
              <Button x:Name="BtnCloseAdv" Content="&#10005;" Width="34" Height="28" HorizontalAlignment="Right" VerticalAlignment="Top" Style="{StaticResource WinBtn}"/>
            </Grid>
            <TextBlock Text="Разрешение игры (settings.ini)" Style="{StaticResource Label}" Margin="0,14,0,7"/>
            <WrapPanel x:Name="ResPanel"/>
            <Border Background="#1FFF7A3C" BorderBrush="#66FFA53B" BorderThickness="1" CornerRadius="12" Padding="12,10" Margin="0,14,0,0">
              <TextBlock x:Name="TxtEstimate" Text="Прогноз: —" FontSize="13" Foreground="#FFE6D2" TextWrapping="Wrap"/>
            </Border>
            <TextBlock Text="Советы под твою сборку" Style="{StaticResource Label}" Margin="0,14,0,7"/>
            <TextBox x:Name="TxtAdvice" Height="180" IsReadOnly="True" BorderThickness="0" Background="#0FFFFFFF"
                     Foreground="#D9CBEA" FontSize="10.5" TextWrapping="Wrap" VerticalScrollBarVisibility="Auto"/>
            <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,14,0,0">
              <Button x:Name="BtnAdvApply" Width="210" Height="42" Cursor="Hand">
                <Button.Template>
                  <ControlTemplate TargetType="Button">
                    <Border x:Name="Bd" CornerRadius="21" Background="{StaticResource Gold}">
                      <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                    </Border>
                    <ControlTemplate.Triggers>
                      <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bd" Property="Opacity" Value="0.9"/></Trigger>
                    </ControlTemplate.Triggers>
                  </ControlTemplate>
                </Button.Template>
                <TextBlock Text="ПРИМЕНИТЬ" Foreground="#1A0308" FontFamily="Bahnschrift" FontWeight="Bold" FontSize="12.5"/>
              </Button>
            </StackPanel>
          </StackPanel>
        </Border>
      </Grid>
      <Grid x:Name="Overlay8" Background="#E6080410" Visibility="Collapsed">
        <Border Width="780" CornerRadius="22" Background="#F2100A1C" BorderBrush="#40FFFFFF" BorderThickness="1" Padding="26,22" VerticalAlignment="Center" HorizontalAlignment="Center">
          <Border.Effect>
            <DropShadowEffect BlurRadius="40" ShadowDepth="0" Opacity="0.7" Color="#000000"/>
          </Border.Effect>
          <StackPanel>
            <Grid>
              <StackPanel>
                <TextBlock Text="ХРАНИЛИЩЕ НАСТРОЕК" Style="{StaticResource Cap}" Foreground="#8FF3DE"/>
                <TextBlock Text="Готовые конфиги" FontFamily="Bahnschrift" FontSize="26" FontWeight="Bold" Margin="0,4,0,0"/>
              </StackPanel>
              <Button x:Name="BtnClosePresets" Content="&#10005;" Width="34" Height="28" HorizontalAlignment="Right" VerticalAlignment="Top" Style="{StaticResource WinBtn}"/>
            </Grid>
            <Border Background="#14FFFFFF" BorderBrush="#26FFFFFF" BorderThickness="1" CornerRadius="12" Padding="14,10" Margin="0,12,0,0">
              <Grid>
                <StackPanel>
                  <TextBlock Text="АВТОР" Style="{StaticResource Cap}"/>
                  <TextBlock Text="Marshall Majestic" FontFamily="Bahnschrift" FontSize="15" FontWeight="Bold" Margin="0,3,0,0"/>
                </StackPanel>
                <Button x:Name="BtnTg" Content="t.me/marshall_majestic" HorizontalAlignment="Right" VerticalAlignment="Center" Style="{StaticResource Ghost}" ToolTip="Открыть Telegram-канал автора"/>
              </Grid>
            </Border>
            <TextBlock x:Name="TxtPresetReco" Text="Рекомендуется: NVIDIA RTX 5060 · Ryzen 7 · 16 ГБ ОЗУ" FontSize="10" Foreground="#8FF3DE" Margin="0,10,0,0" TextWrapping="Wrap"/>
            <TextBlock Text="Профиль" Style="{StaticResource Label}" Margin="0,14,0,7"/>
            <StackPanel Orientation="Horizontal">
              <RadioButton x:Name="SegPreQuality" Content="Качество" GroupName="preset" Style="{StaticResource Pill}" IsChecked="True"/>
              <RadioButton x:Name="SegPreBalance" Content="Баланс" GroupName="preset" Style="{StaticResource Pill}"/>
              <RadioButton x:Name="SegPrePerf" Content="Производительность" GroupName="preset" Style="{StaticResource Pill}"/>
            </StackPanel>
            <TextBlock x:Name="TxtPresetInfo" FontFamily="Consolas" FontSize="10" Foreground="#B9E9DD" TextWrapping="Wrap" Margin="0,10,0,0" LineHeight="15"/>
            <TextBlock x:Name="TxtPresetFiles" FontSize="10" Foreground="#8E79A8" TextWrapping="Wrap" Margin="0,8,0,0"/>
            <CheckBox x:Name="ChkPresetBak" Style="{StaticResource Check}" Margin="0,10,0,0" IsChecked="True">
              <TextBlock Text="Сохранять .bak рядом со старым settings.ini" VerticalAlignment="Center"/>
            </CheckBox>
            <TextBox x:Name="TxtPresetLog" Height="92" Margin="0,10,0,0" IsReadOnly="True" BorderThickness="0" Background="#0FFFFFFF"
                     Foreground="#B9E9DD" FontFamily="Consolas" FontSize="10.5" TextWrapping="Wrap" VerticalScrollBarVisibility="Auto"
                     Text="Выбери профиль и нажми «ПРИМЕНИТЬ» — LarpX сам найдёт settings.ini в папке игры, Larp, CNF-Larp и Starter."/>
            <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,14,0,0">
              <Button x:Name="BtnPresetRefresh" Content="Найти файлы" Style="{StaticResource Ghost}" Width="130" Margin="0,0,10,0"/>
              <Button x:Name="BtnPresetApply" Width="230" Height="42" Cursor="Hand">
                <Button.Template>
                  <ControlTemplate TargetType="Button">
                    <Border x:Name="Bd" CornerRadius="21" Background="{StaticResource Gold}">
                      <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                    </Border>
                    <ControlTemplate.Triggers>
                      <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bd" Property="Opacity" Value="0.9"/></Trigger>
                    </ControlTemplate.Triggers>
                  </ControlTemplate>
                </Button.Template>
                <TextBlock Text="ПРИМЕНИТЬ" Foreground="#1A0308" FontFamily="Bahnschrift" FontWeight="Bold" FontSize="12.5"/>
              </Button>
            </StackPanel>
          </StackPanel>
        </Border>
      </Grid>
      <Grid x:Name="Overlay9" Background="#E6080410" Visibility="Collapsed">
        <Border Width="720" CornerRadius="22" Background="#F2100A1C" BorderBrush="#40FFFFFF" BorderThickness="1" Padding="26,22" VerticalAlignment="Center" HorizontalAlignment="Center">
          <Border.Effect>
            <DropShadowEffect BlurRadius="40" ShadowDepth="0" Opacity="0.7" Color="#000000"/>
          </Border.Effect>
          <StackPanel>
            <Grid>
              <StackPanel>
                <TextBlock Text="ЗАПУСК" Style="{StaticResource Cap}" Foreground="#8FF3DE"/>
                <TextBlock Text="Через что запустить" FontFamily="Bahnschrift" FontSize="26" FontWeight="Bold" Margin="0,4,0,0"/>
                <TextBlock Text="Выбери активный раннер — LarpX запомнит выбор и подхватит его настройки." FontSize="10.5" Foreground="#9A86B4" Margin="0,4,0,0"/>
              </StackPanel>
              <Button x:Name="BtnCloseRun" Content="&#10005;" Width="34" Height="28" HorizontalAlignment="Right" VerticalAlignment="Top" Style="{StaticResource WinBtn}"/>
            </Grid>
            <TextBlock x:Name="TxtRunHint" TextWrapping="Wrap" FontSize="10.5" Foreground="#B9A6D2" Margin="0,8,0,0"
                       Text="Larp и CNF-Larp запускаются своим bin\launch.ps1, VODKA — через vodka-launcher.exe. Лаунчер и LarpStarter в списке не участвуют."/>
            <Border Background="#0E1117" BorderBrush="#1FFFFFFF" BorderThickness="1" CornerRadius="14" Padding="14,12" Margin="0,14,0,0">
              <StackPanel>
                <TextBlock Text="РАННЕРЫ" Style="{StaticResource Cap}" Foreground="#8FF3DE"/>
                <WrapPanel x:Name="RunList" Margin="0,8,0,0"/>
              </StackPanel>
            </Border>
            <Border Background="#14FFFFFF" BorderBrush="#26FFFFFF" BorderThickness="1" CornerRadius="12" Padding="12,10" Margin="0,14,0,0">
              <TextBlock x:Name="TxtRunInfo" FontSize="10.5" Foreground="#E7DCF6" TextWrapping="Wrap"/>
            </Border>
            <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,16,0,0">
              <Button x:Name="BtnRunSelected" Width="240" Height="42" Cursor="Hand">
                <Button.Template>
                  <ControlTemplate TargetType="Button">
                    <Border x:Name="Bd" CornerRadius="21" Background="{StaticResource Gold}">
                      <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                    </Border>
                    <ControlTemplate.Triggers>
                      <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bd" Property="Opacity" Value="0.9"/></Trigger>
                    </ControlTemplate.Triggers>
                  </ControlTemplate>
                </Button.Template>
                <TextBlock Text="ЗАПУСТИТЬ ИГРУ" Foreground="#1A0308" FontFamily="Bahnschrift" FontWeight="Bold" FontSize="12.5"/>
              </Button>
            </StackPanel>
          </StackPanel>
        </Border>
      </Grid>
      <!-- overlay: logs -->
      <Grid x:Name="Overlay10" Background="#E6080410" Visibility="Collapsed">
        <Border Width="900" MaxHeight="700" CornerRadius="22" Background="#F2100A1C" BorderBrush="#40FFFFFF" BorderThickness="1" Padding="24,20" VerticalAlignment="Center" HorizontalAlignment="Center">
          <Border.Effect>
            <DropShadowEffect BlurRadius="40" ShadowDepth="0" Opacity="0.7" Color="#000000"/>
          </Border.Effect>
          <StackPanel>
            <Grid>
              <StackPanel>
                <TextBlock Text="ЛОГИ" Style="{StaticResource Cap}" Foreground="#8FF3DE"/>
                <TextBlock Text="Живой лог лаунчера и игры" FontFamily="Bahnschrift" FontSize="26" FontWeight="Bold" Margin="0,4,0,0"/>
                <TextBlock Text="Поиск по строкам и фильтр ошибок." FontSize="10.5" Foreground="#9A86B4" Margin="0,4,0,0"/>
              </StackPanel>
              <Button x:Name="BtnCloseLogs" Content="&#10005;" Width="34" Height="28" HorizontalAlignment="Right" VerticalAlignment="Top" Style="{StaticResource WinBtn}"/>
            </Grid>
            <Grid Margin="0,14,0,0">
              <Grid.ColumnDefinitions>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="Auto"/>
              </Grid.ColumnDefinitions>
              <Border Background="#14FFFFFF" BorderBrush="#26FFFFFF" BorderThickness="1" CornerRadius="10" Padding="10,6" Margin="0,0,10,0">
                <TextBox x:Name="TxtLogQuery" BorderThickness="0" Background="Transparent" Foreground="#E7DCF6" FontSize="11" CaretBrush="#8FF3DE"/>
              </Border>
              <CheckBox x:Name="ChkLogErrors" Grid.Column="1" Style="{StaticResource Check}" VerticalAlignment="Center">
                <TextBlock Text="Только ошибки" VerticalAlignment="Center" FontSize="11"/>
              </CheckBox>
            </Grid>
            <Border Background="#0A0712" BorderBrush="#1FFFFFFF" BorderThickness="1" CornerRadius="12" Padding="2" Margin="0,10,0,0">
              <TextBox x:Name="LogPeek" IsReadOnly="True" FontFamily="Consolas" FontSize="10.5" Background="Transparent" Foreground="#D9CBEA" BorderThickness="0" Padding="10" Height="430" TextWrapping="NoWrap" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Auto"/>
            </Border>
            <Grid Margin="0,10,0,0">
              <TextBlock x:Name="TxtLogCount" Text="" FontSize="9.5" Foreground="#8FF3DE" VerticalAlignment="Center"/>
              <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
                <Button x:Name="BtnLogsOpenFile" Content="Открыть файл" Style="{StaticResource Ghost}" Width="170" Margin="0,0,8,0"/>
                <Button x:Name="BtnLogsRefresh" Content="Обновить" Style="{StaticResource Ghost}" Width="140"/>
              </StackPanel>
            </Grid>
          </StackPanel>
        </Border>
      </Grid>

      <!-- overlay: tools -->
      <Grid x:Name="Overlay11" Background="#E6080410" Visibility="Collapsed">
        <Border Width="880" MaxHeight="720" CornerRadius="22" Background="#F2100A1C" BorderBrush="#40FFFFFF" BorderThickness="1" Padding="26,22" VerticalAlignment="Center" HorizontalAlignment="Center">
          <Border.Effect>
            <DropShadowEffect BlurRadius="40" ShadowDepth="0" Opacity="0.7" Color="#000000"/>
          </Border.Effect>
          <ScrollViewer VerticalScrollBarVisibility="Auto">
            <StackPanel>
              <Grid>
                <StackPanel>
                  <TextBlock Text="ИНСТРУМЕНТЫ" Style="{StaticResource Cap}" Foreground="#8FF3DE"/>
                  <TextBlock Text="Сервис, диагностика и обновления" FontFamily="Bahnschrift" FontSize="26" FontWeight="Bold" Margin="0,4,0,0"/>
                  <TextBlock Text="Всё служебное — в одном месте. Панели открываются поверх окна." FontSize="10.5" Foreground="#9A86B4" Margin="0,4,0,0"/>
                </StackPanel>
                <Button x:Name="BtnCloseTools" Content="&#10005;" Width="34" Height="28" HorizontalAlignment="Right" VerticalAlignment="Top" Style="{StaticResource WinBtn}"/>
              </Grid>
              <Grid Margin="0,16,0,0">
                <Grid.ColumnDefinitions>
                  <ColumnDefinition Width="*"/>
                  <ColumnDefinition Width="12"/>
                  <ColumnDefinition Width="*"/>
                </Grid.ColumnDefinitions>
                <StackPanel Grid.Column="0">
                  <Border Background="#0E1117" BorderBrush="#1FFFFFFF" BorderThickness="1" CornerRadius="14" Padding="14,12" Margin="0,0,0,12">
                    <StackPanel>
                      <TextBlock Text="ИГРА И РАННЕРЫ" Style="{StaticResource Cap}" Foreground="#8FF3DE"/>
                      <TextBlock Text="Поиск, папка игры и кэш шейдеров." FontSize="9.5" Foreground="#8A93A3" Margin="0,3,0,10"/>
                      <Button x:Name="BtnTScan" Content="🔍  Найти раннеры" Style="{StaticResource Ghost}" Margin="0,0,0,6"/>
                      <Button x:Name="BtnTFolder" Content="📁  Папка игры" Style="{StaticResource Ghost}" Margin="0,0,0,6"/>
                      <Button x:Name="BtnTShaders" Content="◈  Шейдеры и кэш" Style="{StaticResource Ghost}"/>
                    </StackPanel>
                  </Border>
                  <Border Background="#0E1117" BorderBrush="#1FFFFFFF" BorderThickness="1" CornerRadius="14" Padding="14,12">
                    <StackPanel>
                      <TextBlock Text="СИСТЕМА" Style="{StaticResource Cap}" Foreground="#8FF3DE"/>
                      <TextBlock Text="Профиль NVIDIA, бэкапы и краш-логи." FontSize="9.5" Foreground="#8A93A3" Margin="0,3,0,10"/>
                      <Button x:Name="BtnTNv" Content="⚡  nv-profile" Style="{StaticResource Ghost}" Margin="0,0,0,6"/>
                      <Button x:Name="BtnTBackup" Content="💾  Бэкап сейвов" Style="{StaticResource Ghost}" Margin="0,0,0,6"/>
                      <Button x:Name="BtnTCrash" Content="🧾  Краш-лог" Style="{StaticResource Ghost}" Margin="0,0,0,6"/>
                      <Button x:Name="BtnTService" Content="🛠  Обслуживание" Style="{StaticResource Ghost}" Margin="0,0,0,6"/>
                      <Button x:Name="BtnTOverlay" Content="🖥  Оверлей в игре" Style="{StaticResource Ghost}" Margin="0,0,0,6"/>
                      <Button x:Name="BtnTBoost" Content="⚡  VRAM Boost" Style="{StaticResource Ghost}" Margin="0,0,0,6"/>
                      <Button x:Name="BtnTRtOff" Content="🧊  RT off (VODKA)" Style="{StaticResource Ghost}"/>
                    </StackPanel>
                  </Border>
                  <Border Background="#0E1117" BorderBrush="#1FFFFFFF" BorderThickness="1" CornerRadius="14" Padding="14,12" Margin="0,12,0,0">
                    <StackPanel>
                      <TextBlock Text="СООБЩЕСТВО" Style="{StaticResource Cap}" Foreground="#8FF3DE"/>
                      <TextBlock Text="Статус портов и моды GTA VI." FontSize="9.5" Foreground="#8A93A3" Margin="0,3,0,10"/>
                      <Button x:Name="BtnTBuildWatch" Content="🌐  Статус портов" Background="#FF0EA5E9" Foreground="#FFFFFF" BorderBrush="#FF0EA5E9" Style="{StaticResource Ghost}" Margin="0,0,0,6"/>
                      <Button x:Name="BtnTMods" Content="🧩  Моды GTA VI" Background="#FF7C3AED" Foreground="#FFFFFF" BorderBrush="#FF7C3AED" Style="{StaticResource Ghost}"/>
                    </StackPanel>
                  </Border>
                </StackPanel>
                <StackPanel Grid.Column="2">
                  <Border Background="#0E1117" BorderBrush="#1FFFFFFF" BorderThickness="1" CornerRadius="14" Padding="14,12" Margin="0,0,0,12">
                    <StackPanel>
                      <TextBlock Text="ПАМЯТЬ И ПРОИЗВОДИТЕЛЬНОСТЬ" Style="{StaticResource Cap}" Foreground="#8FF3DE"/>
                      <TextBlock Text="Процессы, оверлеи и советы под сборку." FontSize="9.5" Foreground="#8A93A3" Margin="0,3,0,10"/>
                      <Button x:Name="BtnTMemory" Content="▤  Процессы и память" Style="{StaticResource Ghost}" Margin="0,0,0,6"/>
                      <Button x:Name="BtnTOverlays" Content="◎  Оверлеи" Style="{StaticResource Ghost}" Margin="0,0,0,6"/>
                      <Button x:Name="BtnTAdvisor" Content="✦  Советник" Style="{StaticResource Ghost}"/>
                    </StackPanel>
                  </Border>
                  <Border Background="#0E1117" BorderBrush="#1FFFFFFF" BorderThickness="1" CornerRadius="14" Padding="14,12">
                    <StackPanel>
                      <TextBlock Text="ПРЕСЕТЫ И ОТЧЁТЫ" Style="{StaticResource Cap}" Foreground="#8FF3DE"/>
                      <TextBlock Text="Конфиги автора, отчёт и статистика." FontSize="9.5" Foreground="#8A93A3" Margin="0,3,0,10"/>
                      <Button x:Name="BtnTPresets" Content="★  Готовые настройки" Style="{StaticResource Ghost}" Margin="0,0,0,6"/>
                      <Button x:Name="BtnTReport" Content="📦  Report об ошибке" Style="{StaticResource Ghost}" Margin="0,0,0,6"/>
                      <Button x:Name="BtnTStats" Content="📊  Statistics" Style="{StaticResource Ghost}" Margin="0,0,0,6"/>
                      <Button x:Name="BtnTUpdate" Content="↻  Проверить обновления" Style="{StaticResource Ghost}"/>
                    </StackPanel>
                  </Border>
                </StackPanel>
              </Grid>
            </StackPanel>
          </ScrollViewer>
        </Border>
      </Grid>
      <!-- overlay: service (integrity & disk) -->
      <Grid x:Name="Overlay13" Background="#E6080410" Visibility="Collapsed">
        <Border Width="1000" MaxHeight="740" CornerRadius="22" Background="#F2100A1C" BorderBrush="#40FFFFFF" BorderThickness="1" Padding="24,20" VerticalAlignment="Center" HorizontalAlignment="Center">
          <Border.Effect>
            <DropShadowEffect BlurRadius="40" ShadowDepth="0" Opacity="0.7" Color="#000000"/>
          </Border.Effect>
          <ScrollViewer VerticalScrollBarVisibility="Auto">
            <StackPanel>
              <Grid>
                <StackPanel>
                  <TextBlock Text="ОБСЛУЖИВАНИЕ" Style="{StaticResource Cap}" Foreground="#8FF3DE"/>
                  <TextBlock Text="Целостность и диск" FontFamily="Bahnschrift" FontSize="26" FontWeight="Bold" Margin="0,4,0,0"/>
                  <TextBlock Text="Проверь файлы игры и раннера, освободи место и почини junction-ы одним кликом." FontSize="10.5" Foreground="#9A86B4" Margin="0,4,0,0"/>
                </StackPanel>
                <Button x:Name="BtnCloseService" Content="&#10005;" Width="34" Height="28" HorizontalAlignment="Right" VerticalAlignment="Top" Style="{StaticResource WinBtn}"/>
              </Grid>
              <Grid Margin="0,14,0,0">
                <Grid.ColumnDefinitions>
                  <ColumnDefinition Width="*"/>
                  <ColumnDefinition Width="12"/>
                  <ColumnDefinition Width="*"/>
                </Grid.ColumnDefinitions>
                <StackPanel Grid.Column="0">
                  <Border Background="#0E1117" BorderBrush="#1FFFFFFF" BorderThickness="1" CornerRadius="14" Padding="14,12">
                    <StackPanel>
                      <TextBlock Text="ЦЕЛОСТНОСТЬ" Style="{StaticResource Cap}" Foreground="#8FF3DE"/>
                      <TextBlock x:Name="TxtIntegrityHint" Text="Проверка игры, DLL и junction-ов." FontSize="9.5" Foreground="#8A93A3" Margin="0,3,0,10"/>
                      <Border Background="#0A0712" BorderBrush="#1FFFFFFF" BorderThickness="1" CornerRadius="10" Padding="8">
                        <ScrollViewer Height="330" VerticalScrollBarVisibility="Auto">
                          <StackPanel x:Name="IntegrityList"/>
                        </ScrollViewer>
                      </Border>
                      <StackPanel Orientation="Horizontal" Margin="0,10,0,0">
                        <Button x:Name="BtnIntegrityCheck" Content="Проверить" Style="{StaticResource Ghost}" Width="120" Margin="0,0,6,0"/>
                        <Button x:Name="BtnIntegrityFix" Content="Починить" Style="{StaticResource Ghost}" Width="120" Margin="0,0,6,0"/>
                        <Button x:Name="BtnIntegrityBin" Content="bin" Style="{StaticResource Ghost}" Width="80"/>
                      </StackPanel>
                    </StackPanel>
                  </Border>
                </StackPanel>
                <StackPanel Grid.Column="2">
                  <Border Background="#0E1117" BorderBrush="#1FFFFFFF" BorderThickness="1" CornerRadius="14" Padding="14,12">
                    <StackPanel>
                      <TextBlock Text="ДИСК" Style="{StaticResource Cap}" Foreground="#8FF3DE"/>
                      <TextBlock x:Name="TxtDiskHint" Text="Кэш, логи, отчёты и бэкапы." FontSize="9.5" Foreground="#8A93A3" Margin="0,3,0,10"/>
                      <Border Background="#0A0712" BorderBrush="#1FFFFFFF" BorderThickness="1" CornerRadius="10" Padding="8">
                        <StackPanel x:Name="DiskList"/>
                      </Border>
                      <StackPanel Orientation="Horizontal" Margin="0,10,0,0">
                        <Button x:Name="BtnDiskLogs" Content="Логи" Style="{StaticResource Ghost}" Width="90" Margin="0,0,6,0"/>
                        <Button x:Name="BtnDiskReports" Content="Отчёты" Style="{StaticResource Ghost}" Width="96" Margin="0,0,6,0"/>
                        <Button x:Name="BtnDiskCache" Content="Кэш шейдеров" Style="{StaticResource Ghost}" Width="150" Margin="0,0,6,0"/>
                        <Button x:Name="BtnDiskOpen" Content="Открыть" Style="{StaticResource Ghost}" Width="90"/>
                      </StackPanel>
                    </StackPanel>
                  </Border>
                </StackPanel>
              </Grid>
            </StackPanel>
          </ScrollViewer>
        </Border>
      </Grid>      <!-- overlay: setups & tweaks -->
      <Grid x:Name="Overlay12" Background="#E6080410" Visibility="Collapsed">
        <Border Width="1040" MaxHeight="780" CornerRadius="22" Background="#F2100A1C" BorderBrush="#40FFFFFF" BorderThickness="1" Padding="24,20" VerticalAlignment="Center" HorizontalAlignment="Center">
          <Border.Effect>
            <DropShadowEffect BlurRadius="40" ShadowDepth="0" Opacity="0.7" Color="#000000"/>
          </Border.Effect>
          <ScrollViewer VerticalScrollBarVisibility="Auto">
            <StackPanel>
              <Grid>
                <StackPanel>
                  <TextBlock Text="СЕТАПЫ" Style="{StaticResource Cap}" Foreground="#8FF3DE"/>
                  <TextBlock Text="Свои сборки настроек" FontFamily="Bahnschrift" FontSize="26" FontWeight="Bold" Margin="0,4,0,0"/>
                  <TextBlock Text="Сохраняй наборы в setups\*.json и переноси их на другой ПК — лаунчер применит всё одним кликом." FontSize="10.5" Foreground="#9A86B4" Margin="0,4,0,0"/>
                </StackPanel>
                <Button x:Name="BtnCloseSetups" Content="&#10005;" Width="34" Height="28" HorizontalAlignment="Right" VerticalAlignment="Top" Style="{StaticResource WinBtn}"/>
              </Grid>
              <Grid Margin="0,14,0,0">
                <Grid.ColumnDefinitions>
                  <ColumnDefinition Width="*"/>
                  <ColumnDefinition Width="12"/>
                  <ColumnDefinition Width="1.25*"/>
                </Grid.ColumnDefinitions>
                <StackPanel Grid.Column="0">
                  <Border Background="#0E1117" BorderBrush="#1FFFFFFF" BorderThickness="1" CornerRadius="14" Padding="14,12">
                    <StackPanel>
                      <TextBlock Text="МОИ СЕТАПЫ" Style="{StaticResource Cap}" Foreground="#8FF3DE"/>
                      <TextBlock Text="Файлы в папке setups." FontSize="9.5" Foreground="#8A93A3" Margin="0,3,0,10"/>
                      <Border Background="#0A0712" BorderBrush="#1FFFFFFF" BorderThickness="1" CornerRadius="10" Padding="4">
                        <ListBox x:Name="SetupsList" Height="330" Background="Transparent" BorderThickness="0" Foreground="#E7DCF6" FontSize="11"/>
                      </Border>
                      <StackPanel Orientation="Horizontal" Margin="0,10,0,0">
                        <Button x:Name="BtnSetupSave" Content="Создать" Style="{StaticResource Ghost}" Width="110" Margin="0,0,6,0"/>
                        <Button x:Name="BtnSetupApply" Content="Применить" Style="{StaticResource Ghost}" Width="110" Margin="0,0,6,0"/>
                        <Button x:Name="BtnSetupDelete" Content="Удалить" Style="{StaticResource Ghost}" Width="100" Margin="0,0,6,0"/>
                        <Button x:Name="BtnSetupFolder" Content="Папка" Style="{StaticResource Ghost}" Width="90"/>
                      </StackPanel>
                    </StackPanel>
                  </Border>
                  <Border Background="#1FFF7A3C" BorderBrush="#66FFA53B" BorderThickness="1" CornerRadius="12" Padding="12,10" Margin="0,10,0,0">
                    <TextBlock Text="Опасные твики помечены красным. Перед применением LarpX пишет бэкап в backup\windows-backup.json — кнопка «Откатить» в автонастройке вернёт значения." FontSize="9.5" Foreground="#FFD9BE" TextWrapping="Wrap"/>
                  </Border>
                </StackPanel>
                <StackPanel Grid.Column="2">
                  <Border Background="#0E1117" BorderBrush="#1FFFFFFF" BorderThickness="1" CornerRadius="14" Padding="14,12">
                    <StackPanel>
                      <TextBlock Text="ТВИКИ WINDOWS" Style="{StaticResource Cap}" Foreground="#8FF3DE"/>
                      <TextBlock x:Name="TxtTweaksCount" Text="Загрузка каталога…" FontSize="9.5" Foreground="#8A93A3" Margin="0,3,0,10"/>
                      <Grid Margin="0,0,0,8">
                        <Grid.ColumnDefinitions>
                          <ColumnDefinition Width="*"/>
                          <ColumnDefinition Width="Auto"/>
                        </Grid.ColumnDefinitions>
                        <Border Background="#14FFFFFF" BorderBrush="#26FFFFFF" BorderThickness="1" CornerRadius="10" Padding="10,6" Margin="0,0,8,0">
                          <TextBox x:Name="TxtTweakQuery" BorderThickness="0" Background="Transparent" Foreground="#E7DCF6" FontSize="11" CaretBrush="#8FF3DE"/>
                        </Border>
                        <ComboBox x:Name="CmbTweakRisk" Grid.Column="1" Width="150" Background="#14FFFFFF" Foreground="#E7DCF6" BorderBrush="#26FFFFFF" FontSize="11"/>
                      </Grid>
                      <Border Background="#0A0712" BorderBrush="#1FFFFFFF" BorderThickness="1" CornerRadius="10" Padding="6">
                        <ScrollViewer Height="360" VerticalScrollBarVisibility="Auto">
                          <StackPanel x:Name="TweaksList"/>
                        </ScrollViewer>
                      </Border>
                      <Button x:Name="BtnTweaksApply" Content="Применить выбранные" Height="40" Margin="0,10,0,0" Style="{StaticResource Ghost}"/>
                    </StackPanel>
                  </Border>
                </StackPanel>
              </Grid>
            </StackPanel>
          </ScrollViewer>
        </Border>
      </Grid>    </Grid>
  </Border>
</Window>
'@

if ($script:Lang -ne 'ru') {
    $xmap = New-Object 'System.Collections.Generic.Dictionary[string,string]'
    foreach ($k in $xamlEn.Keys) { $xmap[[string]$k] = [string]$xamlEn[$k] }
    foreach ($pr in $xamlExtraEn) { $xmap[[string]$pr[0]] = [string]$pr[1] }
    if ($script:LangData -and $script:LangData.xaml) { foreach ($pr in $script:LangData.xaml) { $xmap[[string]$pr[0]] = [string]$pr[1] } }
    foreach ($k in (@($xmap.Keys) | Sort-Object Length -Descending)) { $xaml = $xaml.Replace($k, $xmap[$k]) }
}
if ($script:Theme -ne 'vice') { $tm = $themeMaps[$script:Theme]; if ($tm) { foreach ($k in $tm.Keys) { $xaml = $xaml.Replace($k, $tm[$k]) } } }
$reader = New-Object System.Xml.XmlNodeReader ([xml]$xaml)
$win = [Windows.Markup.XamlReader]::Load($reader)
try { $win.Icon = New-Object System.Windows.Media.Imaging.BitmapImage ([Uri](Join-Path $Root 'media\avatar.png')) } catch {}
try { $win.FindName('ImgAvatar').Source = New-Object System.Windows.Media.Imaging.BitmapImage ([Uri](Join-Path $Root 'media\avatar-small.png')) } catch {}
try { $win.FindName('ImgDiscord').Source = New-Object System.Windows.Media.Imaging.BitmapImage ([Uri](Join-Path $Root 'media\telegram.png')) } catch {}
try { $win.FindName('ImgGithub').Source = New-Object System.Windows.Media.Imaging.BitmapImage ([Uri](Join-Path $Root 'media\github.png')) } catch {}
$script:Win = $win
try {
    if ($cfg -and $null -ne $cfg.winX -and $null -ne $cfg.winY) {
        $win.WindowStartupLocation = 'Manual'
        $win.Left = [double]$cfg.winX
        $win.Top = [double]$cfg.winY
    }
} catch {}
function N([string]$name) { $win.FindName($name) }

$ui = @{
    State = N 'TxtState'; Fps = N 'TxtFps'; Avg = N 'TxtAvg'; Summary = N 'TxtSummary'; Launch = N 'BtnLaunch'
    LaunchText = N 'TxtLaunch'; Budget = N 'TxtBudget'; Slider = N 'SlBudget'; Log = N 'LogBox'
    Status = N 'TxtStatus'; Path = N 'TxtPath'; GpuChip = N 'TxtGpuChip'
    Overlay = N 'Overlay'; PresetDetails = N 'TxtPresetDetails'; VramDetected = N 'TxtVramDetected'
    Overlay2 = N 'Overlay2'; TxtHw = N 'TxtHw'; TuneLog = N 'TuneLog'; Preflight = N 'TxtPreflight'; TxtPreflight = N 'TxtPreflight'; ShaderBar = N 'ShaderBar'; Stage = N 'TxtStage'; Video = N 'BgVideo'; VideoLayer = N 'VideoLayer'
    TuneBar = N 'TuneBar'; TxtTuneStep = N 'TxtTuneStep'; DiagCard = N 'DiagCard'; Diag = N 'TxtDiag'; FpsEst = N 'TxtFpsEst'
    GraphArea = N 'GraphArea'; GraphLine = N 'GraphLine'; GraphHalo = N 'GraphHalo'; GraphFill = N 'GraphFill'; GraphDot = N 'GraphDot'
    GraphTarget = N 'GraphTarget'; TxtGraphTarget = N 'TxtGraphTarget'; TxtGraphHi = N 'TxtGraphHi'
    Shaders = N 'Overlay3'; ShaderLog = N 'ShaderLog'; ShadersCurrent = N 'TxtShadersCurrent'
    ShadersLarp = N 'TxtShadersLarp'; ShadersCnf = N 'TxtShadersCnf'; ShaderCopyBar = N 'ShaderCopyBar'
    ChkDstorage = N 'ChkDstorage'; TxtShadersImport = N 'TxtShadersImport'; TxtShadersIntro = N 'TxtShadersIntro'
    TxtShadersHint = N 'TxtShadersHint'; TxtDstorage = N 'TxtDstorage'; Play = N 'TxtPlay'
    BtnWarm = N 'BtnWarm'; BtnZipLogs = N 'BtnZipLogs'; BtnConfigCheck = N 'BtnConfigCheck'; BtnRuntime = N 'BtnRuntime'
    TxtShadersCap = N 'TxtShadersCap'; TxtShadersTitle = N 'TxtShadersTitle'
    BtnShadersRefresh = N 'BtnShadersRefresh'; BtnShadersCnf = N 'BtnShadersCnf'
}

# ---- shader cache ----
$script:RecompRoot = Split-Path -Parent $Root
function Find-CacheDonor([string]$leaf) {
    $direct = Join-Path $script:RecompRoot $leaf
    if (Test-Path -LiteralPath (Join-Path $direct 'cache\images')) { return (Join-Path $direct 'cache') }
    foreach ($p in @(Find-RunnerFolders)) {
        if ((Split-Path $p -Leaf) -ine $leaf) { continue }
        if (Test-Path -LiteralPath (Join-Path $p 'cache\images')) { return (Join-Path $p 'cache') }
    }
    return $direct + '\cache'
}
$script:CacheSrc = [ordered]@{
    larp = @{ label = 'Larp'; path = (Find-CacheDonor 'Larp') }
    cnf  = @{ label = 'CNF-Larp'; path = (Find-CacheDonor 'CNF-Larp') }
}
$script:CacheStats = $null
$script:ScanJob = $null
$script:CopyProc = $null
$script:CopyStarted = $null

function Format-Size([double]$b) {
    if ($b -ge 1GB) { return ('{0:N2} GB' -f ($b / 1GB)) }
    if ($b -ge 1MB) { return ('{0:N0} MB' -f ($b / 1MB)) }
    return ('{0:N0} KB' -f ($b / 1KB))
}
function Start-CacheScan {
    if ($script:ScanJob) { return }
    $paths = @{
        current = (Join-Path $RT 'cache')
        larp    = $script:CacheSrc['larp'].path
        cnf     = $script:CacheSrc['cnf'].path
    }
    $ui.ShadersCurrent.Text = 'LarpX — ' + (TL 'сканирую…' 'scanning…')
    $ui.ShadersLarp.Text = 'Larp — ' + (TL 'сканирую…' 'scanning…')
    $ui.ShadersCnf.Text = 'CNF-Larp — ' + (TL 'сканирую…' 'scanning…')
    $script:ScanJob = Start-Job -ScriptBlock {
        param($paths)
        $res = @{}
        foreach ($k in $paths.Keys) {
            $b = $paths[$k]
            $o = @{ ok = $false; files = 0; bytes = 0; shaders = 0; pipelines = 0 }
            if ($b -and (Test-Path $b)) {
                $o.ok = $true
                foreach ($sub in @('shaders', 'pipelines')) {
                    $p = Join-Path $b $sub
                    if (Test-Path $p) {
                        $n = 0; $sum = [double]0
                        foreach ($f in [System.IO.Directory]::EnumerateFiles($p, '*', 'AllDirectories')) {
                            $n++
                            try { $sum += (New-Object System.IO.FileInfo $f).Length } catch {}
                        }
                        $o.files += $n
                        $o.bytes += $sum
                        if ($sub -eq 'shaders') { $o.shaders = $n } else { $o.pipelines = $n }
                    }
                }
            }
            $res[$k] = $o
        }
        $res | ConvertTo-Json -Depth 4 -Compress
    } -ArgumentList $paths
}
function Format-CacheLine([string]$name, $s) {
    if (-not $s) { return "$name — …" }
    if (-not $s.ok) { return "$name — " + (TL 'папки нет' 'no folder') }
    $tail = (TL 'шейдеры {0:N0} · пайплайны {1:N0}' 'shaders {0:N0} · pipelines {1:N0}') -f $s.shaders, $s.pipelines
    return ("{0} — {1:N0} {2} · {3}   [{4}]" -f $name, $s.files, (TL 'файлов' 'files'), (Format-Size ([double]$s.bytes)), $tail)
}
function Update-CachePanel {
    $st = $script:CacheStats
    if (-not $st) { return }
    $ui.ShadersCurrent.Text = Format-CacheLine 'LarpX' $st.current
    $ui.ShadersLarp.Text = Format-CacheLine 'Larp' $st.larp
    $ui.ShadersCnf.Text = Format-CacheLine 'CNF-Larp' $st.cnf
    if ($st.current -and $st.larp -and $st.larp.ok -and $st.current.ok) {
        $missing = [Math]::Max(0, [int]$st.larp.files - [int]$st.current.files)
        if ($missing -gt 0) {
            $ui.ShadersCurrent.Text += '   ← ' + ((TL 'не хватает ~{0:N0} файлов' '~{0:N0} files missing') -f $missing)
        }
    }
}
function Show-Shaders {
    $ui.Shaders.Visibility = 'Visible'
    if (-not $script:CacheStats) { Start-CacheScan }
}
function Hide-Shaders { $ui.Shaders.Visibility = 'Collapsed' }
function Start-CacheImport([string]$which) {
    $srcInfo = $script:CacheSrc[$which]
    if (-not $srcInfo) { return }
    if ($script:CopyProc -and -not $script:CopyProc.HasExited) {
        $ui.ShaderLog.Text = TL 'Копирование уже идёт — дождись окончания.' 'Copy already running — wait for it to finish.'
        return
    }
    if ($script:proc -and -not $script:proc.HasExited) {
        $ui.ShaderLog.Text = TL 'Сначала закрой игру: кэш занят процессом игры.' 'Close the game first: the game process holds the cache.'
        return
    }
    $src = $srcInfo.path
    if (-not (Test-Path $src)) {
        $ui.ShaderLog.Text = (TL 'Не найдено: ' 'Not found: ') + $src
        return
    }
    $dst = Join-Path $RT 'cache'
    New-Item -ItemType Directory -Force $dst | Out-Null
    $argList = @(('"' + $src + '"'), ('"' + $dst + '"'), '/E', '/R:1', '/W:1', '/NFL', '/NDL', '/NJH', '/NJS', '/NP')
    if (-not $ui.ChkDstorage.IsChecked) { $argList += @('/XD', 'dstorage') }
    $script:CopyStarted = Get-Date
    $script:CopyProc = Start-Process -FilePath 'robocopy.exe' -ArgumentList $argList -PassThru -WindowStyle Hidden
    $ui.ShaderCopyBar.Visibility = 'Visible'
    $ui.ShaderLog.Text = (((TL 'Копирую {0} → LarpX (только недостающее и изменённое)…' 'Copying {0} → LarpX (missing and changed files only)…') -f $srcInfo.label))
    $ui.Status.Text = (TL 'Импорт кэша шейдеров…' 'Importing shader cache…')
}

$ui.TxtShadersCap.Text = TL 'КЭШ' 'CACHE'
$ui.TxtShadersTitle.Text = TL 'Шейдеры и пайплайны' 'Shaders & pipelines'
$ui.TxtShadersIntro.Text = TL 'Первый запуск компилирует шейдеры 30–60 минут. Можно сразу подхватить готовый кэш из соседней папки Larp — игра стартует без долгой компиляции.' 'The first launch compiles shaders for 30–60 minutes. You can pull a ready cache from the neighbouring Larp folder — the game starts without the long compile.'
$ui.TxtShadersHint.Text = TL 'файлы · размер' 'files · size'
$ui.TxtDstorage.Text = TL 'Заодно dstorage-кэш (+1–3 ГБ, быстрее загрузка мира)' 'Also dstorage cache (+1–3 GB, faster world streaming)'
$ui.TxtShadersImport.Text = TL 'ИМПОРТИРОВАТЬ ИЗ LARP' 'IMPORT FROM LARP'
$ui.BtnShadersRefresh.Content = TL 'Проверить' 'Rescan'
$ui.BtnShadersCnf.Content = TL 'Из CNF-Larp' 'From CNF-Larp'
$ui.ShaderLog.Text = TL 'Нажми «Импортировать из Larp» — LarpX доберёт недостающие шейдеры и пайплайны.' 'Press “Import from Larp” — LarpX will add the missing shaders and pipelines.'
(N 'BtnShaders').Content = TL '◈ Шейдеры: кэш и предзагрузка' '◈ Shaders: cache & preload'
(N 'RailShaders').ToolTip = TL 'Шейдеры: кэш и предзагрузка' 'Shaders: cache & preload'

(N 'RailShaders').Add_Click({ Show-Shaders })
(N 'BtnShaders').Add_Click({ Show-Shaders })
(N 'BtnCloseShaders').Add_Click({ Hide-Shaders })
$ui.Shaders.Add_MouseLeftButtonDown({ param($s, $e) if ($e.OriginalSource -eq $ui.Shaders) { Hide-Shaders } })
$ui.BtnShadersRefresh.Add_Click({ $script:CacheStats = $null; Start-CacheScan })
$ui.BtnShadersCnf.Add_Click({ Start-CacheImport 'cnf' })
(N 'BtnShadersImport').Add_Click({ Start-CacheImport 'larp' })
Start-CacheScan

$state = @{
    profile = 's'; fps = '60'; budget = 4200
    upscaler = 'dlss'; mode = 'quality'; fg = '2x'; gen = 'dlss'; reflex = 'boost'; tex = 'full'
    res = 'default'; vram = 8
}

function Load-RuntimeSettings {
    $o = Read-Options
    if ($o['frame_rate'] -in '30', '40', '60') { $state.fps = $o['frame_rate'] }
    if ($o['stream_budget'] -match '^\d+$') { $state.budget = [int]$o['stream_budget'] }
    if ($SettingsIni -and (Test-Path -LiteralPath $SettingsIni)) {
        $v = Get-IniValue $SettingsIni 'upscaler' 'default';        if ($v -ne 'default') { $state.upscaler = $v }
        $v = Get-IniValue $SettingsIni 'upscaler_mode' 'default';   if ($v -ne 'default') { $state.mode = $v }
        $v = Get-IniValue $SettingsIni 'frame_generation' 'default'; if ($v -ne 'default') { $state.fg = $v }
        $v = Get-IniValue $SettingsIni 'frame_generator' 'default';  if ($v -ne 'default') { $state.gen = $v }
        $v = Get-IniValue $SettingsIni 'reflex' 'default';          if ($v -ne 'default') { $state.reflex = $v }
        $v = Get-IniValue $SettingsIni 'texture_detail' 'default';  if ($v -ne 'default') { $state.tex = $v }
    }
    if ($state.fg -eq 'default') { $state.fg = '2x' }
}
Load-RuntimeSettings

$script:syncing = $false
function Sync-UI {
    $script:syncing = $true
    $map = @{
        SegSeriesS = ($state.profile -eq 's'); SegSeriesX = ($state.profile -eq 'x')
        SegFps30 = ($state.fps -eq '30'); SegFps40 = ($state.fps -eq '40'); SegFps60 = ($state.fps -eq '60')
        SegUpDlss = ($state.upscaler -eq 'dlss'); SegUpFsr = ($state.upscaler -eq 'fsr'); SegUpOff = ($state.upscaler -eq 'off')
        SegModeNative = ($state.mode -eq 'native'); SegModeQuality = ($state.mode -eq 'quality')
        SegModeBalanced = ($state.mode -eq 'balanced'); SegModePerf = ($state.mode -eq 'performance')
        SegFgOff = ($state.fg -eq 'off'); SegFg2 = ($state.fg -eq '2x'); SegFg3 = ($state.fg -eq '3x'); SegFg4 = ($state.fg -eq '4x')
        SegRefOff = ($state.reflex -eq 'off'); SegRefOn = ($state.reflex -eq 'on'); SegRefBoost = ($state.reflex -eq 'boost')
        SegTexFull = ($state.tex -eq 'full'); SegTex1 = ($state.tex -eq '1 level down'); SegTex2 = ($state.tex -eq '2 levels down')
    }
    foreach ($k in $map.Keys) { $el = N $k; if ($el) { $el.IsChecked = [bool]$map[$k] } }
    $ui.Slider.Value = $state.budget
    $ui.Budget.Text = "$($state.budget)"
    $profileName = if ($state.profile -eq 's') { 'Series S' } else { 'Series X' }
    $upName = switch ($state.upscaler) { 'dlss' { 'DLSS' } 'fsr' { 'FSR' } default { TL 'без апскейлера' 'no upscaler' } }
    $fgName = if ($state.fg -eq 'off') { TL 'без FG' 'no FG' } else { "FG $($state.fg)" }
    $ui.Summary.Text = "$profileName · $($state.fps) fps · $($state.budget) MB · $upName · $fgName"
    $script:syncing = $false
}
Sync-UI

function Set-OrAdd-Ini([string]$path, [string]$key, [string]$value) {
    if (-not (Test-Path -LiteralPath $path)) { return }
    $text = [IO.File]::ReadAllText($path)
    if ($text -match ('(?m)^\s*' + [regex]::Escape($key) + '\s*=')) {
        Set-IniValue $path $key $value
    } else {
        Add-Content -LiteralPath $path -Value "$key = $value" -Encoding UTF8
    }
}

function Save-Config {
    if (-not (Test-Path -LiteralPath $OptIni)) {
        $lines = @(
            (TL '; Настройки запуска LarpX (читаются при каждом старте игры).' '; LarpX launch settings (read on every game start).'),
            (TL '; frame_rate: 30, 40 или 60.' '; frame_rate: 30, 40 or 60.'),
            "frame_rate = $($state.fps)",
            (TL '; stream_budget: бюджет стриминга текстур и геометрии в МБ.' '; stream_budget: texture and geometry streaming budget in MB.'),
            "stream_budget = $($state.budget)"
        )
        try { [IO.File]::WriteAllText($OptIni, ($lines -join "`r`n") + "`r`n", (New-Object Text.UTF8Encoding($true))) } catch {}
    } else {
        try {
            Set-OrAdd-Ini $OptIni 'frame_rate' "$($state.fps)"
            Set-OrAdd-Ini $OptIni 'stream_budget' "$($state.budget)"
        } catch {}
    }
    if ($SettingsIni) {
        Set-IniValue $SettingsIni 'upscaler' $state.upscaler
        Set-IniValue $SettingsIni 'upscaler_mode' $state.mode
        Set-IniValue $SettingsIni 'frame_generation' $state.fg
        Set-IniValue $SettingsIni 'frame_generator' $state.gen
        Set-IniValue $SettingsIni 'reflex' $state.reflex
        Set-IniValue $SettingsIni 'texture_detail' $state.tex
        if ($state.res) { Set-IniValue $SettingsIni 'resolution' $state.res }
    }
    Sync-UI
}

function Apply-Quick([string]$kind) {
    switch ($kind) {
        'speed' {
            $state.fps = '60'; $state.budget = 2200; $state.upscaler = 'dlss'; $state.mode = 'performance'
            $state.fg = '2x'; $state.gen = 'dlss'; $state.reflex = 'boost'; $state.tex = '2 levels down'
        }
        'balance' {
            $state.fps = '40'; $state.budget = 3000; $state.upscaler = 'dlss'; $state.mode = 'quality'
            $state.fg = '2x'; $state.gen = 'dlss'; $state.reflex = 'boost'; $state.tex = '1 level down'
        }
        'quality' {
            $state.fps = '60'; $state.budget = 5000; $state.upscaler = 'dlss'; $state.mode = 'quality'
            $state.fg = '2x'; $state.gen = 'dlss'; $state.reflex = 'boost'; $state.tex = 'full'
        }
    }
    Save-Config
    $ui.Status.Text = (TL 'Пресет применён: ' 'Preset applied: ') + $kind
    Play-Cue 'ok'
}
function Apply-Preset([int]$bucket) {
    $p = $presets[$bucket]
    $state.profile = $p.profile; $state.fps = "$($p.fps)"; $state.budget = [int]$p.budget
    $state.upscaler = $p.upscaler; $state.mode = $p.mode; $state.fg = $p.fg; $state.gen = $p.gen
    $state.reflex = $p.reflex; $state.tex = $p.tex; $state.res = $p.res
    Save-Config
    return $p
}

# ---- presets ----
$presets = @{
    4  = @{ name = '4 ГБ — эконом'; nameEn = '4 GB — economy'; profile = 's'; fps = '30'; budget = 2200; upscaler = 'fsr'; mode = 'performance'; fg = 'off'; gen = 'fsr'; reflex = 'on';  tex = '2 levels down'; res = '1920x1080' }
    6  = @{ name = '6 ГБ — сбалансированный'; nameEn = '6 GB — balanced'; profile = 's'; fps = '40'; budget = 3000; upscaler = 'dlss'; mode = 'balanced'; fg = '2x'; gen = 'dlss'; reflex = 'boost'; tex = '1 level down'; res = '1920x1080' }
    8  = @{ name = '8 ГБ — оптимум'; nameEn = '8 GB — optimum'; profile = 's'; fps = '40'; budget = 3800; upscaler = 'dlss'; mode = 'quality'; fg = '2x'; gen = 'dlss'; reflex = 'boost'; tex = '1 level down'; res = '1920x1080' }
    12 = @{ name = '12 ГБ — высокий'; nameEn = '12 GB — high'; profile = 'x'; fps = '60'; budget = 5000; upscaler = 'dlss'; mode = 'quality'; fg = '2x'; gen = 'dlss'; reflex = 'boost'; tex = 'full'; res = 'default' }
    16 = @{ name = '16+ ГБ — максимум'; nameEn = '16+ GB — maximum'; profile = 'x'; fps = '60'; budget = 6200; upscaler = 'dlss'; mode = 'quality'; fg = '3x'; gen = 'dlss'; reflex = 'boost'; tex = 'full'; res = 'default' }
}
function Get-Bucket([int]$gb) {
    if ($gb -le 4) { return 4 }
    elseif ($gb -le 6) { return 6 }
    elseif ($gb -le 10) { return 8 }
    elseif ($gb -le 14) { return 12 }
    else { return 16 }
}
function Format-Preset([int]$bucket) {
    $p = $presets[$bucket]
    $prof = if ($p.profile -eq 's') { 'Series S' } else { 'Series X' }
    $fg = if ($p.fg -eq 'off') { (TL 'выключена' 'off') } else { "FG $($p.fg)" }
    $tex = switch ($p.tex) { 'full' { 'Full' } '1 level down' { TL '−1 уровень' '−1 level' } default { TL '−2 уровня' '−2 levels' } }
    $res = if ($p.res -eq 'default') { TL 'как в игре' 'as in game' } else { $p.res -replace 'x', '×' }
    $name = if ($script:Lang -ne 'ru' -and $p.nameEn) { $p.nameEn } else { $p.name }
    return "$name`n$(TL 'Консоль' 'Console'): $prof · $(TL 'кадры' 'frames'): $($p.fps)`n$(TL 'Бюджет стриминга' 'Stream budget'): $($p.budget) MB`n$(TL 'Апскейлер' 'Upscaler'): $($p.upscaler.ToUpper()) / $($p.mode)`n$fg · Reflex $($p.reflex)`n$(TL 'Текстуры' 'Textures'): $tex`n$(TL 'Разрешение' 'Resolution'): $res"
}
function Select-Preset([int]$bucket) {
    $state.vram = $bucket
    foreach ($b in 4, 6, 8, 12, 16) {
        $el = N "SegVram$b"
        if ($el) { $el.IsChecked = ($b -eq $bucket) }
    }
    $ui.PresetDetails.Text = Format-Preset $bucket
}

# ---- events ----
$bind = @{
    SegSeriesS = @('profile', 's'); SegSeriesX = @('profile', 'x')
    SegFps30 = @('fps', '30'); SegFps40 = @('fps', '40'); SegFps60 = @('fps', '60')
    SegUpDlss = @('upscaler', 'dlss'); SegUpFsr = @('upscaler', 'fsr'); SegUpOff = @('upscaler', 'off')
    SegModeNative = @('mode', 'native'); SegModeQuality = @('mode', 'quality')
    SegModeBalanced = @('mode', 'balanced'); SegModePerf = @('mode', 'performance')
    SegFgOff = @('fg', 'off'); SegFg2 = @('fg', '2x'); SegFg3 = @('fg', '3x'); SegFg4 = @('fg', '4x')
    SegRefOff = @('reflex', 'off'); SegRefOn = @('reflex', 'on'); SegRefBoost = @('reflex', 'boost')
    SegTexFull = @('tex', 'full'); SegTex1 = @('tex', '1 level down'); SegTex2 = @('tex', '2 levels down')
}
foreach ($k in $bind.Keys) {
    $el = N $k
    if (-not $el) { continue }
    $el.Tag = @{ key = $bind[$k][0]; val = $bind[$k][1] }
    $el.Add_Checked({ param($s, $e) if ($script:syncing) { return }; if ($s.Tag) { $state[$s.Tag.key] = $s.Tag.val; Save-Config } })
}
$ui.Slider.Add_ValueChanged({ param($s, $e) if ($script:syncing) { return }; $state.budget = [int]$ui.Slider.Value; $ui.Budget.Text = "$($state.budget)"; Sync-UI })

function Test-RuntimeFolder([string]$path) {
    return (Test-RunnerFolder $path)
}

function Get-RuntimeList {
    $out = New-Object System.Collections.Generic.List[string]
    $seen = New-Object 'System.Collections.Generic.HashSet[string]'
    $addRun = {
        param([string]$p)
        if (-not $p) { return }
        if (-not (Test-RunnerFolder $p)) { return }
        $full = $p.TrimEnd([char]'\', [char]'/')
        if ($seen.Add($full.ToLowerInvariant())) { [void]$out.Add($full) }
    }
    & $addRun $RT
    foreach ($p in @(Find-RunnerFolders)) { & $addRun $p }
    foreach ($fr in @($script:FoundRuntimes)) {
        if (-not $fr) { continue }
        & $addRun $fr
        $frParent = Split-Path $fr -Parent
        if ($frParent -and (Test-Path -LiteralPath $frParent)) {
            foreach ($d in @(Get-ChildItem -LiteralPath $frParent -Directory -ErrorAction SilentlyContinue)) { & $addRun $d.FullName }
        }
    }
    return @($out)
}
function Cycle-Runtime {
    $list = @(Get-RuntimeList)
    if ($list.Count -lt 2) {
        $ui.Status.Text = TL 'Других рантаймов с bin\larp.exe рядом нет' 'No other runtime with bin\larp.exe nearby'
        return
    }
    $i = [array]::IndexOf($list, $RT)
    $next = $list[($i + 1) % $list.Count]
    $script:RT = $next
    Save-UiSettings
    $ui.Status.Text = (TL 'Рантайм: ' 'Runtime: ') + $next
    Restart-App
}

function Restart-App {
    $oldTheme = $script:Theme
    $proc = $null
    try {
    if (-not $script:SelfPath -or -not (Test-Path $script:SelfPath)) { throw ((TL 'скрипт не найден: ' 'script not found: ') + $script:SelfPath) }
        try { if ($script:VideoOn) { $ui.Video.Pause() } } catch {}
        $ui.Status.Text = (TL 'Перезапуск с новыми настройками…' 'Restarting with new settings…')
        $proc = Start-Process -FilePath 'powershell.exe' -ArgumentList @('-STA', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', ('"' + $script:SelfPath + '"')) -PassThru
        $deadline = (Get-Date).AddSeconds(20)
        $ready = $false
        while ((Get-Date) -lt $deadline) {
            Start-Sleep -Milliseconds 150
            if ($proc.HasExited) { break }
            try {
                $proc.Refresh()
                if ($proc.MainWindowHandle -ne [IntPtr]::Zero) { $ready = $true; break }
            } catch {}
        }
        if (-not $ready) { throw (TL 'новое окно не открылось' 'the new window did not open') }
        $win.Close()
    } catch {
        if ($proc -and -not $proc.HasExited) { try { $proc.Kill() } catch {} }
        $script:Theme = $oldTheme
        try { Save-UiSettings } catch {}
        try { ($_.Exception.Message) | Add-Content -Path $script:CrashLog -Encoding UTF8 } catch {}
        try { $ui.Status.Text = (TL 'Не удалось перезапустить: ' 'Restart failed: ') + $_.Exception.Message } catch {}
        try { Play-Cue 'error' } catch {}
    }
}

# window chrome
(N 'HeaderBar').Add_MouseLeftButtonDown({ param($s,$e) if ($e.OriginalSource -is [System.Windows.Controls.Button]) { return }; try { $win.DragMove() } catch {} })
(N 'BtnMin').Add_Click({ try { $ui.Video.Pause() } catch {}; $win.Hide(); $script:Tray.ShowBalloonTip(1500, 'LarpX', (TL 'Свёрнуто в трей — лаунчер и игра продолжают работать.' 'Minimized to tray — the launcher and the game keep running.'), 'Info') })
(N 'BtnClose').Add_Click({ $win.Close() })
(N 'BtnLang').Content = $script:LangShort[$script:Lang]; (N 'BtnLang').ToolTip = $script:LangNames[$script:Lang]
(N 'BtnSound').Opacity = if ($script:SoundOn) { 1 } else { 0.4 }
(N 'BtnTheme').Content = switch ($script:Theme) { 'violet' { '◐' } 'ice' { '❄' } default { '◑' } }
(N 'BtnLang').Add_Click({
    $order = $script:LangOrder
    $i = [Array]::IndexOf($order, $script:Lang)
    if ($i -lt 0) { $i = 0 }
    $script:Lang = $order[($i + 1) % $order.Count]
    Save-UiSettings
    Restart-App
})
(N 'BtnTheme').Add_Click({
    $script:Theme = switch ($script:Theme) { 'vice' { 'violet' } 'violet' { 'ice' } default { 'vice' } }
    Save-UiSettings
    Restart-App
})
(N 'BtnSound').Add_Click({
    $script:SoundOn = -not $script:SoundOn
    Save-UiSettings
    (N 'BtnSound').Opacity = if ($script:SoundOn) { 1 } else { 0.4 }
    Play-Cue 'ok'
})
(N 'BtnVideo').Add_Click({
    $script:VideoOn = -not $script:VideoOn
    Save-UiSettings
    if ($script:VideoOn) {
        try { $ui.Video.Play() } catch {}
        (N 'BtnVideo').Opacity = 1
    } else {
        try { $ui.Video.Pause() } catch {}
        (N 'BtnVideo').Opacity = 0.4
    }
})

# overlay
function Show-Optimal {
    Show-Fade $ui.Overlay
    Select-Preset (Get-Bucket $state.vram)
}
function Hide-Optimal { $ui.Overlay.Visibility = 'Collapsed' }
(N 'BtnOptimal').Add_Click({ Show-Optimal })
(N 'RailGfx').Add_Click({ Show-Optimal })
(N 'BtnCloseOverlay').Add_Click({ Hide-Optimal })
$ui.Overlay.Add_MouseLeftButtonDown({ param($s, $e) if ($e.OriginalSource -eq $ui.Overlay) { Hide-Optimal } })
$win.Add_KeyDown({
    param($s, $e)
    switch ($e.Key.ToString()) {
        'F5' { $e.Handled = $true; if ($script:proc -and -not $script:proc.HasExited) { Stop-Game } else { Start-Game } }
        'F6' { $e.Handled = $true; Show-Optimal }
        'F7' { $e.Handled = $true; Show-Fade $ui.Overlay2; $ui.TxtPreflight.Text = Get-Preflight }
        'Q' {
            if ([System.Windows.Input.Keyboard]::Modifiers -band [System.Windows.Input.ModifierKeys]::Control) {
                $e.Handled = $true
                Invoke-FullShutdown
            }
        }
        'Escape' {
            if ($ui.Overlay.Visibility -eq 'Visible') { Hide-Optimal }
            if ($ui.Overlay2.Visibility -eq 'Visible') { $ui.Overlay2.Visibility = 'Collapsed' }
        }
    }
})
(N 'BtnPresetCancel').Add_Click({ Hide-Optimal })
foreach ($b in 4, 6, 8, 12, 16) {
    $el = N "SegVram$b"
    if (-not $el) { continue }
    $el.Tag = $b
    $el.Add_Click({ param($s, $e) Select-Preset ([int]$s.Tag) })
}
(N 'BtnApplyPreset').Add_Click({
    $p = Apply-Preset $state.vram
    Hide-Optimal
    $nm = if ($script:Lang -eq 'en' -and $p.nameEn) { $p.nameEn } else { $p.name }
    $ui.Status.Text = ((TL 'Применён профиль: {0}' 'Preset applied: {0}') -f $nm)
    Play-Cue 'ok'
    Notice 'LarpX' ((TL 'Профиль применён: ' 'Preset applied: ') + $nm) 'Info'
})

# ---- launching ----
$script:proc = $null
function Get-TitlePath { Join-Path $GameDir 'game_scarlett_master.exe' }

function Apply-RuntimeEnv {
    $env:LARP_CACHE_DIR = Join-Path $RT 'cache'
    $env:LARP_DATA_DIR  = Join-Path $RT 'data'
    $env:LARP_FRAME_RATE = $state.fps
    if ($script:IsVodka) {
        $env:LARP_DLSS_PATH = Join-Path $RT 'dlss'
        $env:LARP_FSR_PATH  = Join-Path $RT 'fsr'
        if (Test-Path (Join-Path $RT 'streamline')) { $env:LARP_STREAMLINE_DIR = Join-Path $RT 'streamline' }
        if (Test-Path (Join-Path $RT 'mfg\MFGUnlocker.dll')) { $env:LARP_MFG_UNLOCKER = Join-Path $RT 'mfg\MFGUnlocker.dll' }
        $cfg = Join-Path $env:APPDATA 'app.skuza.vodka\launcher-config.json'
        if (Test-Path $cfg) {
            try {
                $v = Get-Content $cfg -Raw -Encoding UTF8 | ConvertFrom-Json
                if ($v.paths.dataDir)  { $env:LARP_DATA_DIR  = [string]$v.paths.dataDir }
                if ($v.paths.cacheDir) { $env:LARP_CACHE_DIR = [string]$v.paths.cacheDir }
            } catch {}
        }
    } else {
        $env:LARP_DLSS_PATH = Join-Path $BinDir 'dlss'
        $env:LARP_FSR_PATH  = Join-Path $BinDir 'fsr'
    }
}


function Sync-VodkaConfig {
    $cfg = Join-Path $env:APPDATA 'app.skuza.vodka\launcher-config.json'
    if (-not (Test-Path -LiteralPath $cfg)) { return $false }
    try {
        $j = Get-Content -LiteralPath $cfg -Raw -Encoding UTF8 | ConvertFrom-Json
        if (-not $j.paths) { return $false }
        $changed = $false
        $wantExe = Join-Path $RT 'vodka.exe'
        if ($j.paths.larpExe -ne $wantExe) { $j.paths.larpExe = $wantExe; $changed = $true }
        if ($GameDir -and (Test-Path -LiteralPath $GameDir) -and ($j.paths.gameDir -ne $GameDir)) { $j.paths.gameDir = $GameDir; $changed = $true }
        if ($changed) { ($j | ConvertTo-Json -Depth 10) | Set-Content -LiteralPath $cfg -Encoding UTF8 }
        return $changed
    } catch { return $false }
}

function Get-BrokenRuntimeDirs([string]$path) {
    $bad = New-Object System.Collections.Generic.List[object]
    foreach ($sub in @('cache', 'data')) {
        $p = Join-Path $path $sub
        if (-not (Test-Path -LiteralPath $p)) { continue }
        $it = $null
        try { $it = Get-Item -LiteralPath $p -Force -ErrorAction Stop } catch { continue }
        if (-not $it) { continue }
        $isLink = $false
        try { if ($it.LinkType) { $isLink = $true } } catch { $isLink = $false }
        if (-not $isLink) { continue }
        $target = ''
        try { $target = [string](@($it.Target) | Where-Object { $_ } | Select-Object -First 1) } catch { $target = '' }
        $alive = $false
        if ($target) { try { $alive = Test-Path -LiteralPath $target } catch { $alive = $false } }
        if (-not $alive) {
            $entry = New-Object psobject
            $entry | Add-Member -NotePropertyName sub -NotePropertyValue $sub
            $entry | Add-Member -NotePropertyName path -NotePropertyValue $p
            $entry | Add-Member -NotePropertyName target -NotePropertyValue $target
            $bad.Add($entry)
        }
    }
    return $bad.ToArray()
}

function Repair-RuntimeDirs([string]$path) {
    $fixed = New-Object System.Collections.Generic.List[string]
    $broken = @(Get-BrokenRuntimeDirs $path)
    if ($broken.Count -eq 0) { return @() }
    $donor = $null
    foreach ($cand in @(Find-RunnerFolders)) {
        if ($cand -ieq $path) { continue }
        $cc = Join-Path $cand 'cache'
        if (Test-Path -LiteralPath (Join-Path $cc 'images')) { $donor = $cand; break }
    }
    foreach ($b in $broken) {
        try { if (Test-Path -LiteralPath $b.path) { & cmd.exe /c rmdir "$($b.path)" | Out-Null } } catch {}
        $made = $false
        if ($b.sub -eq 'cache' -and $donor) {
            try {
                New-Item -ItemType Junction -Path $b.path -Target (Join-Path $donor 'cache') -ErrorAction Stop | Out-Null
                [void]$fixed.Add(((TL 'cache → шейдеры из {0}' 'cache → shaders from {0}') -f (Split-Path $donor -Leaf)))
                $made = $true
            } catch { $made = $false }
        }
        if (-not $made) {
            try {
                New-Item -ItemType Directory -Force -Path $b.path | Out-Null
                [void]$fixed.Add($b.sub + ' ✓')
            } catch {}
        }
    }
    return $fixed.ToArray()
}

function Watch-Launch {
    if ($script:WatchTimer) { try { $script:WatchTimer.Stop() } catch {} }
    $script:WatchTimer = New-Object Windows.Threading.DispatcherTimer
    $script:WatchTimer.Interval = [TimeSpan]::FromSeconds(15)
    $script:WatchTimer.Add_Tick({
        try { $script:WatchTimer.Stop() } catch {}
        if (-not $script:proc) { return }
        if ($script:proc -and -not $script:proc.HasExited) { return }
        $tail = ''
        try { if ($PlayLog) { $tail = [string]::Join("`n", @(Read-LogTail $PlayLog 60)) } } catch {}
        $errLine = ($tail -split "`n" | Where-Object { $_ -match '^\s*Error\b|^\s*Caused by' } | Select-Object -First 1)
        if ($errLine) {
            $ui.Status.Text = (TL 'Игра закрылась: ' 'The game exited: ') + $errLine.Trim()
            Notice 'LarpX' ((TL 'Игра не стартовала: {0}' 'The game did not start: {0}') -f $errLine.Trim()) 'Error'
        } else {
            $ui.Status.Text = TL 'Игра закрылась сразу после запуска — смотри «Лог игры»' 'The game exited right after start — check the game log'
            Notice 'LarpX' (TL 'Игра закрылась сразу — проверь лог' 'The game closed at once — check the log') 'Warning'
        }
        Play-Cue 'error'
    })
    $script:WatchTimer.Start()
}

function Start-Game {
    try {
        Start-GameCore
    } catch {
        try {
            ('[' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + '] launch: ' + $_.Exception.Message + [Environment]::NewLine + $_.ScriptStackTrace) |
                Add-Content -Path (Join-Path $Root 'last-error.log') -Encoding UTF8
        } catch {}
        try {
            $ui.Status.Text = (TL 'Не удалось запустить: ' 'Could not start: ') + $_.Exception.Message
            Notice 'LarpX' ((TL 'Запуск не удался: {0}' 'Launch failed: {0}') -f $_.Exception.Message) 'Error'
        } catch {}
    }
}

function Start-GameCore {
    if (-not $GameDir -or -not (Test-Path (Get-TitlePath))) {
        $found = Find-GameDir
        if ($found) {
            $script:GameDir = $found
            try { Set-Content -Path $GameDirFile -Value $found -Encoding UTF8 } catch {}
        } else {
            $ui.Status.Text = TL 'Игра не найдена — укажи папку с game_scarlett_master.exe (Сервис → «Папка игры…»)' 'Game not found — pick the folder with game_scarlett_master.exe (Service → Game folder)'
            Notice 'LarpX' (TL 'Папка игры не найдена — укажи её вручную' 'Game folder not found — pick it manually') 'Warning'
            Play-Cue 'warn'
            return
        }
    }
    if ($script:proc -and -not $script:proc.HasExited) { return }
    Save-Config
    $script:SessionStart = Get-Date
    $script:SessionRunner = Split-Path $RT -Leaf
    $script:SessionSaved = $false
    $script:HealthText = ''; $script:HealthAt = $null
    $script:WarnGpu = $false; $script:WarnCpu = $false
    $script:SessionReported = $false
    $script:MonitorOut = $null

    $kind = Get-RuntimeKind $RT

    if ($kind -eq 'none') {
        $ui.Status.Text = TL 'В выбранной папке нет bin\launch.ps1, bin\larp.exe или vodka-launcher.exe — выбери раннер в списке' 'The selected folder has no bin\launch.ps1, bin\larp.exe or vodka-launcher.exe — pick a runner from the list'
        Play-Cue 'warn'
        return
    }

    if ($kind -eq 'vodka') {
        $vlauncher = Join-Path $RT 'vodka-launcher.exe'
        if (-not (Test-Path $vlauncher)) { $vlauncher = Join-Path $RT 'vodka.exe' }
        if (-not (Test-Path $vlauncher)) { $ui.Status.Text = TL 'VODKA: не найден vodka-launcher.exe или vodka.exe' 'VODKA: neither vodka-launcher.exe nor vodka.exe found'; Play-Cue 'warn'; return }
        try {
            $null = Sync-VodkaConfig
            $vl = Start-Process -FilePath $vlauncher -WorkingDirectory $RT -PassThru
            Start-Sleep -Milliseconds 900
            if ($vl -and $vl.HasExited -and $vl.ExitCode -ne 0) {
                $ui.Status.Text = TL 'VODKA Launcher закрылся с ошибкой — проверь launcher-config.json и папку игры' 'VODKA Launcher exited with an error — check launcher-config.json and the game folder'
                Play-Cue 'error'
                Notice 'LarpX' (TL 'VODKA Launcher не запустился' 'VODKA Launcher failed to start') 'Error'
                return
            }
            $ui.State.Text = TL 'VODKA LAUNCHER' 'VODKA LAUNCHER'
            $ui.LaunchText.Text = TL 'ОТКРЫТЬ VODKA LAUNCHER' 'OPEN VODKA LAUNCHER'
            $ui.Status.Text = TL 'VODKA Launcher открыт — запусти игру в нём: настройки, FG и профиль S/X задаются внутри VODKA' 'VODKA Launcher opened — start the game there: settings, FG and S/X profile live inside VODKA'
            Play-Cue 'start'
            Notice 'LarpX' (TL 'VODKA Launcher открыт' 'VODKA Launcher opened') 'Info'
        } catch {
            $ui.Status.Text = TL 'Не удалось открыть VODKA Launcher — проверь папку рантайма' 'Could not open VODKA Launcher — check the runtime folder'
            Play-Cue 'error'
        }
        return
    }

    if ($kind -eq 'larp') {
        $lp = Join-Path $RT 'bin\launch.ps1'
        $opt = Join-Path $RT 'options.ini'
        $fixedDirs = @(Repair-RuntimeDirs $RT)
        if ($fixedDirs.Count -gt 0) {
            Notice 'LarpX' ((TL 'Починил папки раннера: {0}' 'Repaired runner folders: {0}') -f ($fixedDirs -join ', ')) 'Info'
        }
        $stillBad = @(Get-BrokenRuntimeDirs $RT)
        if ($stillBad.Count -gt 0) {
            $ui.Status.Text = TL 'Папки cache/data у раннера битые — выбери другой раннер или папку игры' 'The runner cache/data folders are broken — pick another runner'
            Notice 'LarpX' ((TL 'Битые ссылки: {0}' 'Broken links: {0}') -f (($stillBad | ForEach-Object { $_.sub }) -join ', ')) 'Warning'
            Play-Cue 'warn'
            return
        }
        $script:PlayLog = Join-Path $RT 'logs\play.log'
        $script:ErrLog = Join-Path $RT 'logs\play.log.err'
        if (Test-Path $opt) {
            try {
                Set-IniValue $opt 'frame_rate' $state.fps
                Set-IniValue $opt 'stream_budget' "$($state.budget)"
            } catch {}
        }
        $psArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"' + $lp + '"'))
        if ($state.profile -eq 's') { $psArgs += '-SeriesS' }
        try {
            $script:proc = Start-Process -FilePath 'powershell.exe' -ArgumentList $psArgs -WorkingDirectory $RT -PassThru -WindowStyle Hidden
            $script:warmup = $false
            $script:ProcStart = Get-Date
            $ui.State.Text = TL 'ИГРА ЗАПУЩЕНА' 'GAME IS RUNNING'
            $ui.LaunchText.Text = TL 'ОСТАНОВИТЬ' 'STOP'
            $ui.Status.Text = ((TL 'Запуск через {0}: series-{1}, настройки из options.ini' 'Started via {0}: series-{1}, settings from options.ini') -f (Split-Path $RT -Leaf), $(if ($state.profile -eq 's') { 's' } else { 'x' }))
            try { $ui.Video.Pause() } catch {}
            Play-Cue 'start'
            Notice 'LarpX' (TL 'Игра запущена через стартер' 'Game started via the starter') 'Info'
            if ($script:TurboOn) { try { Set-GamePriority } catch {} }
            Watch-Launch
        } catch {
            $ui.Status.Text = TL 'Не удалось запустить стартер — проверь bin\launch.ps1 и game-dir.txt в папке рантайма' 'Could not start the starter — check bin\launch.ps1 and game-dir.txt in the runtime folder'
            Play-Cue 'error'
        }
        return
    }

    $exe = Join-Path $RT 'bin\larp.exe'
    if (-not (Test-Path $exe)) {
        $ui.Status.Text = TL 'bin\larp.exe не найден в папке рантайма' 'bin\larp.exe is missing in the runtime folder'
        Play-Cue 'warn'
        return
    }
    New-Item -ItemType Directory -Force $LogDir | Out-Null
    $fixedDirs = @(Repair-RuntimeDirs $RT)
    if ($fixedDirs.Count -gt 0) {
        Notice 'LarpX' ((TL 'Починил папки раннера: {0}' 'Repaired runner folders: {0}') -f ($fixedDirs -join ', ')) 'Info'
    }
    Apply-RuntimeEnv
    $argList = @('run', ('"' + (Get-TitlePath) + '"'), '--execute')
    if ($state.profile -eq 's') { $argList += @('--console', 'series-s') }
    $argList += @('--stream-budget', "$($state.budget)")
    $argList += @('--', '-skipToIIS')
    try {
        $script:proc = Start-Process -FilePath $exe -ArgumentList $argList -WorkingDirectory $RT -PassThru `
            -NoNewWindow -RedirectStandardOutput $PlayLog -RedirectStandardError $ErrLog
        if ($script:fpsHistory) { $script:fpsHistory.Clear() }
        Reset-Graph
        $script:warmup = $false
        $script:ProcStart = Get-Date
        $ui.State.Text = TL 'ИГРА ЗАПУЩЕНА' 'GAME IS RUNNING'
        $ui.LaunchText.Text = TL 'ОСТАНОВИТЬ' 'STOP'
        $ui.Status.Text = (TL 'Процесс {0} · {1} · {2} fps' 'Process {0} · {1} · {2} fps') -f $script:proc.Id, $state.profile.ToUpper(), $state.fps
        try { $ui.Video.Pause() } catch {}
        Play-Cue 'start'
        Notice 'LarpX' (TL 'Игра запущена — окно можно свернуть в трей' 'Game started — you can hide this window to tray') 'Info'
        if ($script:TurboOn) { try { Set-GamePriority } catch {} }
        Start-SessionMonitor
        Watch-Launch
    } catch {
        $ui.Status.Text = TL 'Ошибка запуска: проверь bin\larp.exe и папку игры (Сервис → «Папка игры…»)' 'Launch error: check bin\larp.exe and the game folder (Service → Game folder)'
        Play-Cue 'error'
        Notice 'LarpX' (TL 'Не удалось запустить игру — проверь папку рантайма и игры' 'Could not start the game — check the runtime and game folders') 'Error'
    }
}function Stop-Game {
    if ($script:WatchTimer) { try { $script:WatchTimer.Stop() } catch {} }
    if ($script:proc -and -not $script:proc.HasExited) {
        try { $script:proc.Kill() } catch {}
        Write-SessionReport
        Stop-SessionMonitor
        $ui.State.Text = TL 'ОСТАНОВЛЕНО' 'STOPPED'
        $ui.LaunchText.Text = TL 'ЗАПУСТИТЬ ИГРУ' 'LAUNCH GAME'
        $ui.Fps.Text = TL '— fps · — мс/кадр' '— fps · — ms/frame'
        $script:HealthText = ''
    }
}
function Start-WarmUp {
    if (-not $GameDir -or -not (Test-Path (Get-TitlePath))) {
        $ui.Status.Text = TL 'Не найдена игра: проверь game-dir.txt' 'Game not found: check game-dir.txt'
        return
    }
    if ($script:proc -and -not $script:proc.HasExited) {
        $ui.Status.Text = TL 'Сначала останови игру' 'Stop the game first'
        return
    }
    New-Item -ItemType Directory -Force $LogDir | Out-Null
    Apply-RuntimeEnv
    $env:LARP_PRELOAD = '1'
    $argList = @('run', ('"' + (Get-TitlePath) + '"'), '--execute')
    if ($state.profile -eq 's') { $argList += @('--console', 'series-s') }
    $argList += @('--stream-budget', "$($state.budget)")
    try {
        $script:proc = Start-Process -FilePath $LarpExe -ArgumentList $argList -WorkingDirectory $Root -PassThru `
            -NoNewWindow -RedirectStandardOutput $PlayLog -RedirectStandardError $ErrLog
        Remove-Item env:LARP_PRELOAD -ErrorAction SilentlyContinue
        $script:warmup = $true
        $script:ProcStart = Get-Date
        $ui.State.Text = TL 'ПРОГРЕВ ШЕЙДЕРОВ' 'WARM-UP'
        $ui.LaunchText.Text = TL 'ОСТАНОВИТЬ' 'STOP'
        $ui.Status.Text = TL 'Компилирую пайплайны — прогон завершится сам' 'Compiling pipelines — the run exits by itself'
        Notice 'LarpX' (TL 'Прогрев шейдеров запущен' 'Shader warm-up started') 'Info'
    } catch {
        $ui.Status.Text = (TL 'Ошибка прогрева: ' 'Warm-up error: ') + $_.Exception.Message
    }
}
$ui.Launch.Add_Click({ if ($script:proc -and -not $script:proc.HasExited) { Stop-Game } else { Start-Game } })
(N 'RailPlay').Add_Click({ Start-Game })
(N 'RailFolder').Add_Click({ Start-Process explorer.exe $Root })
(N 'BtnFolder').Add_Click({ Select-GameFolder })
(N 'BtnWarm').Add_Click({ Start-WarmUp })
function Protect-ReportText([string]$s) {
    if (-not $s) { return '' }
    foreach ($pair in @(@($env:USERPROFILE, '%USERPROFILE%'), @($env:USERNAME, '%USER%'), @($env:COMPUTERNAME, '%PC%'))) {
        if ($pair[0]) { $s = $s.Replace([string]$pair[0], [string]$pair[1]) }
    }
    $s = [regex]::Replace($s, '(?i)[A-Z]:\\Users\\[^\\\s"]+', '%USERPROFILE%')
    return $s
}

function Build-SupportReport {
    $dir = Join-Path $LogDir 'reports'
    New-Item -ItemType Directory -Force $dir | Out-Null
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $tmp = Join-Path $dir ('support-' + $stamp)
    New-Item -ItemType Directory -Force $tmp | Out-Null
    $sum = New-Object System.Collections.Generic.List[string]
    $sum.Add('# LarpX report')
    $sum.Add('')
    $sum.Add("version: $($script:Version)")
    $sum.Add("when: $((Get-Date).ToString('s'))")
    $sum.Add("runtime: $(Split-Path $RT -Leaf)")
    try {
        $os = Get-CimInstance Win32_OperatingSystem
        $sum.Add("os: $($os.Caption) $($os.Version) $($os.BuildNumber)")
    } catch {}
    try {
        $cpu = (Get-CimInstance Win32_Processor | Select-Object -First 1 -ExpandProperty Name)
        $ram = [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB)
        $sum.Add("cpu: $cpu")
        $sum.Add("ram: $ram GB")
    } catch {}
    try { $g = Get-GpuInfo; $sum.Add("gpu: $($g.name) · $($g.vram) GB") } catch {}
    $sum.Add('')
    $sum.Add('## runners')
    foreach ($r in @(Get-RuntimeList)) {
        $gd = ''
        try { $f = Join-Path $r 'game-dir.txt'; if (Test-Path -LiteralPath $f) { $gd = (Get-Content -LiteralPath $f -TotalCount 1).Trim() } } catch {}
        $sum.Add(('- {0} [{1}]' -f $r, (Get-RuntimeKind $r)) + $(if ($gd) { " game: $gd" } else { '' }))
    }
    $sum.Add('')
    $sum.Add('## last error')
    try {
        $e = @(Get-Content -LiteralPath $script:CrashLog -Tail 60 -ErrorAction SilentlyContinue)
        if ($e.Count -gt 0) { $sum.Add('```'); foreach ($l in $e) { $sum.Add($l) }; $sum.Add('```') } else { $sum.Add('none') }
    } catch {}
    $sum.Add('')
    $sum.Add('## game log tail')
    try {
        $tail = @(Read-LogTail $PlayLog 30)
        if ($tail.Count -gt 0) { $sum.Add('```'); foreach ($l in $tail) { $sum.Add($l) }; $sum.Add('```') } else { $sum.Add('none') }
    } catch {}
    $sum.Add('')
    $sum.Add('## session')
    try {
        $sess = Get-SessionReport
        if ($sess) {
            $sum.Add("samples: $($sess.samples); fps: see play.log")
            $sum.Add("ram free min: $($sess.minRamMb) MB; vram peak: $($sess.maxVramMb) MB")
            $sum.Add("gpu: avg $($sess.avgGpu)%, peak $($sess.maxGpu)%, temp peak $($sess.maxGpuTemp) C")
            $sum.Add("cpu: peak $($sess.maxCpu)%, temp peak $($sess.maxCpuTemp) C")
        } else { $sum.Add('no samples') }
    } catch {}

    $text = Protect-ReportText ($sum -join "`r`n")
    [IO.File]::WriteAllText((Join-Path $tmp 'summary.md'), $text, (New-Object Text.UTF8Encoding($true)))
    try {
        if (Test-Path -LiteralPath $script:CrashLog) {
            $raw = [IO.File]::ReadAllText($script:CrashLog)
            [IO.File]::WriteAllText((Join-Path $tmp 'last-error.log'), (Protect-ReportText $raw), (New-Object Text.UTF8Encoding($true)))
        }
    } catch {}
    try {
        if ($PlayLog -and (Test-Path -LiteralPath $PlayLog)) {
            Copy-Item -LiteralPath $PlayLog -Destination (Join-Path $tmp 'play.log') -Force -ErrorAction SilentlyContinue
        }
    } catch {}
    try {
        $csv = Get-ChildItem $LogDir -Filter 'monitor-*.csv' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if ($csv) { Copy-Item -LiteralPath $csv.FullName -Destination (Join-Path $tmp 'monitor.csv') -Force -ErrorAction SilentlyContinue }
    } catch {}

    $zip = Join-Path $dir ('support-' + $stamp + '.zip')
    try {
        Compress-Archive -Path (Join-Path $tmp '*') -DestinationPath $zip -Force
    } catch {}
    try { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue } catch {}
    return [pscustomobject]@{ zip = $zip; summary = $text; body = ($text.Substring(0, [Math]::Min(3500, $text.Length))) }
}

(N 'BtnZipLogs').Add_Click({
    try {
        $rep = Build-SupportReport
        $ui.Status.Text = (TL 'Отчёт собран: ' 'Report saved: ') + $rep.zip
        try { Set-Clipboard -Value $rep.summary } catch {}
        $gh = 'https://github.com/sunsetcomp/LarpX/issues/new?labels=bug&title=' + [uri]::EscapeDataString('LarpX report ' + $script:Version) + '&body=' + [uri]::EscapeDataString($rep.body)
        $ans = [System.Windows.MessageBox]::Show(
            (TL ("Отчёт сохранён и скопирован:`r`n$($rep.zip)`r`n`r`nПриложи этот zip к issue.`r`nОткрыть страницу GitHub? Нужен аккаунт GitHub — без него issue не отправится.") ("Report saved and copied:`r`n$($rep.zip)`r`n`r`nAttach this zip to the issue.`r`nOpen the GitHub page? A GitHub account is required.")),
            'LarpX', 'YesNo', 'Question')
        if ($ans -eq 'Yes') { Start-Process $gh }
        $ui.ShaderLog.Text = (TL 'Отчёт: ' 'Report: ') + $rep.zip
    } catch { $ui.Status.Text = 'report: ' + $_.Exception.Message }
})
(N 'BtnConfigCheck').Add_Click({    try {
        $env:LARP_CACHE_DIR = Join-Path $RT 'cache'
        $env:LARP_DATA_DIR = Join-Path $RT 'data'
        if (Get-TitlePath) { $env:LARP_GAME_DIR = Split-Path (Get-TitlePath) -Parent }
        $old = [Console]::OutputEncoding
        try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}
        $out = & $LarpExe config 2>&1
        try { [Console]::OutputEncoding = $old } catch {}
        $ui.Log.Text = ($out -join "`r`n")
        $ui.Status.Text = TL 'config выведен в лог' 'config printed to the log'
    } catch { $ui.Status.Text = 'config: ' + $_.Exception.Message }
})
(N 'BtnRuntime').Add_Click({ Show-RunPicker })
(N 'BtnQSpeed').Add_Click({ Apply-Quick 'speed' })
(N 'BtnQBalance').Add_Click({ Apply-Quick 'balance' })
(N 'BtnQQuality').Add_Click({ Apply-Quick 'quality' })
(N 'BtnCopyCmd').Add_Click({
    $title = Get-TitlePath
    if (-not $title -or -not (Test-Path $title)) {
        $ui.Status.Text = TL 'Игра не найдена — проверь папку игры' 'Game not found — check the game folder'
        return
    }
    $cmd = '"{0}" run "{1}" --execute --console series-{2} --stream-budget {3} -- -skipToIIS' -f $LarpExe, $title, $state.profile, $state.budget
    try {
        Set-Clipboard -Value $cmd
        $ui.ShaderLog.Text = $cmd
        $ui.Status.Text = TL 'Команда запуска скопирована в буфер' 'Launch command copied to clipboard'
    } catch { $ui.Status.Text = 'copy: ' + $_.Exception.Message }
})
$ui.BtnRuntime.Content = (TL 'Рантайм: ' 'Runtime: ') + (Split-Path $RT -Leaf)
try { Save-UiSettings } catch {}

(N 'BtnNv').Add_Click({
    $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    $msg = TL ("nv-profile меняет shader heap драйвера NVIDIA и требует прав администратора.`r`n`r`nДальше появится окно UAC — нажми «Да».`r`n`r`nЕсли окна нет или «Да» недоступно:`r`n- закрой LarpX и запусти LarpX.exe (или LarpX.cmd) правой кнопкой -> «Запуск от имени администратора»;`r`n- либо Пуск -> UAC -> включи запросы.`r`n`r`nСейчас ты " + $(if ($isAdmin) { 'уже с правами администратора — окно не появится.' } else { 'без прав администратора.' }) + "`r`n`r`nПродолжить?") ("nv-profile changes the NVIDIA driver shader heap and needs administrator rights.`r`n`r`nA UAC prompt will appear — press Yes.`r`n`r`nIf it does not appear: close LarpX and start LarpX.exe (or LarpX.cmd) with right-click -> Run as administrator.`r`n`r`nContinue?")
    $ans = [System.Windows.MessageBox]::Show($msg, (TL 'LarpX · права администратора' 'LarpX · administrator rights'), 'YesNo', 'Question')
    if ($ans -ne 'Yes') { $ui.Status.Text = TL 'nv-profile отменён' 'nv-profile cancelled'; return }
    try {
        Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList @(
            '-NoProfile', '-Command',
            ("& '$LarpExe' nv-profile --mb 2048; Write-Host ''; Write-Host '" + (TL 'Готово. Нажми Enter.' 'Done. Press Enter.') + "'; Read-Host | Out-Null")
        ) -ErrorAction Stop | Out-Null
        $ui.Status.Text = TL 'nv-profile запущен — подтверди окно UAC' 'nv-profile started — confirm the UAC prompt'
        Notice 'LarpX' (TL 'Подтверди окно UAC, чтобы применить nv-profile' 'Confirm the UAC prompt to apply nv-profile') 'Info'
    } catch {
        $code = 0
        try { $code = $_.Exception.NativeErrorCode } catch {}
        if ($code -eq 1223) {
            $ui.Status.Text = TL 'UAC отклонён — nv-profile не применён' 'UAC declined — nv-profile was not applied'
            Notice 'LarpX' (TL 'Окно UAC закрыто без согласия. Запусти LarpX от имени администратора и повтори.' 'The UAC prompt was dismissed. Start LarpX as administrator and try again.') 'Warning'
        } else {
            $ui.Status.Text = 'nv-profile: ' + $_.Exception.Message
        }
    }
})
(N 'BtnBackup').Add_Click({
    if (-not $ProfileDir) { $ui.Status.Text = TL 'Папка data не найдена' 'data folder not found'; return }
    $saves = Join-Path $ProfileDir 'saves'
    if (-not (Test-Path $saves)) { $ui.Status.Text = TL 'Сохранений пока нет' 'No saves yet'; return }
    $dest = Join-Path $ProfileDir ('saves_backup_' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
    try { Copy-Item $saves $dest -Recurse -Force; $ui.Status.Text = ((TL 'Бэкап сохранений: {0}' 'Saves backed up: {0}') -f (Split-Path $dest -Leaf)) }
    catch { $ui.Status.Text = ((TL 'Бэкап: {0}' 'Backup: {0}') -f $_.Exception.Message) }
})
(N 'BtnCrash').Add_Click({
    $crash = if ($ProfileDir) { Join-Path $ProfileDir 'crashes.log' } else { $null }
    if ($crash -and (Test-Path $crash)) { Start-Process notepad.exe $crash }
    else { $ui.Status.Text = TL 'Краш-лог пуст или не найден — хороший знак' 'Crash log is empty or missing — good sign' }
})
(N 'BtnLogOpen').Add_Click({ if ($PlayLog -and (Test-Path -LiteralPath $PlayLog)) { Start-Process notepad.exe $PlayLog } else { $ui.Status.Text = TL 'Лога ещё нет' 'No log yet' } })

# ---- system auto-tune ----
$script:BackupDir  = Join-Path $Root 'backup'
$script:BackupFile = Join-Path $script:BackupDir 'windows-backup.json'

function Get-RegState([string]$path, [string]$name) {
    $o = @{ path = $path; name = $name; exists = $false; value = $null; kind = 'String' }
    try {
        $key = Get-Item -Path $path -ErrorAction Stop
        $item = Get-ItemProperty -Path $path -Name $name -ErrorAction Stop
        $o.exists = $true
        $o.value = $item.$name
        $o.kind = $key.GetValueKind($name).ToString()
    } catch {}
    return $o
}
function Set-RegState([string]$path, [string]$name, $value, [string]$kind) {
    if (-not (Test-Path $path)) { New-Item -Path $path -Force | Out-Null }
    Set-ItemProperty -Path $path -Name $name -Value $value -Type $kind -Force
}
function Restore-RegState($r) {
    if ($r.exists) {
        if (-not (Test-Path $r.path)) { New-Item -Path $r.path -Force | Out-Null }
        Set-ItemProperty -Path $r.path -Name $r.name -Value $r.value -Type $r.kind -Force
    } elseif (Test-Path $r.path) {
        Remove-ItemProperty -Path $r.path -Name $r.name -ErrorAction SilentlyContinue
    }
}
function Get-ActivePlanGid {
    $out = powercfg /getactivescheme 2>$null
    if ($out -match '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})') { return $Matches[1] }
    return $null
}

function Invoke-Tune {
    $lines = New-Object System.Collections.Generic.List[string]
    $regs  = New-Object System.Collections.Generic.List[object]
    $backup = @{ when = (Get-Date).ToString('s'); plan = $null; reg = @() }
    $exe = Get-TitlePath
    New-Item -ItemType Directory -Force $script:BackupDir | Out-Null

    if ((N 'ChkPower').IsChecked) {
        $backup.plan = Get-ActivePlanGid
        try {
            powercfg /setactive SCHEME_MIN 2>$null
            $lines.Add((TL '✔ План питания → Высокая производительность' '✔ Power plan → High performance'))
        } catch {
            $lines.Add((TL '✖ План питания: не удалось' '✖ Power plan: failed'))
        }
    }

    if ((N 'ChkWindowsSafe').IsChecked) {
        $dwords = @(
            @('HKCU:\Software\Microsoft\GameBar', 'AutoGameModeEnabled', 1, (TL 'Game Mode включён' 'Game Mode enabled')),
            @('HKCU:\Software\Microsoft\GameBar', 'AllowAutoGameMode', 1, (TL 'Game Mode разрешён для всех игр' 'Game Mode allowed for all games')),
            @('HKCU:\System\GameConfigStore', 'GameDVR_Enabled', 0, (TL 'Game DVR выключен' 'Game DVR disabled')),
            @('HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR', 'AppCaptureEnabled', 0, (TL 'Фоновая запись выключена' 'Background capture disabled'))
        )
        foreach ($d in $dwords) {
            try { $regs.Add((Get-RegState $d[0] $d[1])); Set-RegState $d[0] $d[1] $d[2] 'DWord'; $lines.Add("✔ $($d[3])") }
            catch { $lines.Add("✖ $($d[3]): $($_.Exception.Message)") }
        }
        $strings = @(
            @('HKCU:\Control Panel\Mouse', 'MouseSpeed', '0', (TL 'Ускорение мыши выключено' 'Mouse acceleration off')),
            @('HKCU:\Control Panel\Mouse', 'MouseThreshold1', '0', (TL 'Порог мыши 1 сброшен' 'Mouse threshold 1 reset')),
            @('HKCU:\Control Panel\Mouse', 'MouseThreshold2', '0', (TL 'Порог мыши 2 сброшен' 'Mouse threshold 2 reset'))
        )
        foreach ($d in $strings) {
            try { $regs.Add((Get-RegState $d[0] $d[1])); Set-RegState $d[0] $d[1] $d[2] 'String'; $lines.Add("✔ $($d[3])") }
            catch { $lines.Add("✖ $($d[3]): $($_.Exception.Message)") }
        }
        if ($exe -and (Test-Path $exe)) {
            try {
                $p = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
                $regs.Add((Get-RegState $p $exe)); Set-RegState $p $exe 'GpuPreference=2;' 'String'
                $lines.Add((TL '✔ GPU-приоритет для игры: высокая производительность' '✔ GPU preference for the game: high performance'))
            } catch { $lines.Add('✖ ' + (TL 'GPU-приоритет: ' 'GPU preference: ') + $_.Exception.Message) }
            try {
                $p = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers'
                $regs.Add((Get-RegState $p $exe)); Set-RegState $p $exe '~ DISABLEDXMAXIMIZEDWINDOWEDMODE' 'String'
                $lines.Add((TL '✔ Оптимизации полного экрана отключены для игры' '✔ Fullscreen optimizations disabled for the game'))
            } catch { $lines.Add('✖ ' + (TL 'Оптимизации полного экрана: ' 'Fullscreen optimizations: ') + $_.Exception.Message) }
        }
    }

    $fx = N 'ChkVisualFx'
    if ($fx -and $fx.IsChecked) {
        [void]$steps.Add((& $regStep 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects' 'VisualFXSetting' 2 'DWord' (TL 'визуальные эффекты: приоритет производительности' 'visual effects: performance first')))
        [void]$steps.Add((& $regStep 'HKCU:\Control Panel\Desktop' 'MenuShowDelay' '0' 'String' (TL 'задержка меню убрана' 'menu delay removed')))
        [void]$steps.Add((& $regStep 'HKCU:\Control Panel\Desktop' 'DragFullWindows' '0' 'String' (TL 'перетаскивание окон без содержимого' 'drag windows without content')))
        [void]$steps.Add((& $regStep 'HKCU:\Control Panel\Desktop\WindowMetrics' 'MinAnimate' '0' 'String' (TL 'анимация сворачивания выключена' 'minimize animation off')))
        [void]$steps.Add((& $regStep 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'TaskbarAnimations' 0 'DWord' (TL 'анимации панели задач выключены' 'taskbar animations off')))
        [void]$steps.Add((& $regStep 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'ListviewAlphaSelect' 0 'DWord' (TL 'прозрачное выделение выключено' 'translucent selection off')))
        [void]$steps.Add((& $regStep 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'ListviewShadow' 0 'DWord' (TL 'тени значков выключены' 'icon shadows off')))
        [void]$steps.Add((& $regStep 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' 'EnableTransparency' 0 'DWord' (TL 'прозрачность Windows выключена' 'Windows transparency off')))
    }

    $wp = N 'ChkWinPerf'
    if ($wp -and $wp.IsChecked) {
        [void]$steps.Add((& $regStep 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games' 'GPU Priority' 8 'DWord' (TL 'игровой приоритет GPU' 'game GPU priority')))
        [void]$steps.Add((& $regStep 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games' 'Priority' 6 'DWord' (TL 'приоритет игровых задач' 'game task priority')))
        [void]$steps.Add((& $regStep 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games' 'Scheduling Category' 'High' 'String' (TL 'категория планирования: High' 'scheduling category: High')))
        [void]$steps.Add((& $regStep 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games' 'SFIO Priority' 'High' 'String' (TL 'приоритет ввода-вывода: High' 'I/O priority: High')))
        [void]$steps.Add((& $regStep 'HKCU:\System\GameConfigStore' 'GameDVR_FSEBehaviorMode' 2 'DWord' (TL 'эксклюзивный полный экран (FSE)' 'exclusive fullscreen (FSE)')))
        [void]$steps.Add((& $regStep 'HKCU:\System\GameConfigStore' 'GameDVR_HonorUserFSEBehaviorMode' 1 'DWord' (TL 'уважать настройку FSE' 'honor the FSE setting')))
        [void]$steps.Add((& $regStep 'HKCU:\Software\Microsoft\GameBar' 'UseNexusForGameBarEnabled' 0 'DWord' (TL 'Game Bar без Nexus' 'Game Bar without Nexus')))
    }
    if ((N 'ChkLarp').IsChecked) {
        $p = Apply-Preset $state.vram
        $nm = if ($script:Lang -ne 'ru' -and $p.nameEn) { $p.nameEn } else { $p.name }
        $lines.Add("✔ " + (TL 'Профиль LarpX' 'LarpX profile') + ": $nm")
        $lines.Add("   " + (TL 'консоль' 'console') + " $($p.profile.ToUpper()), $($p.fps) fps, " + (TL 'бюджет' 'budget') + " $($p.budget) MB")
        $lines.Add("   $($p.upscaler.ToUpper())/$($p.mode), FG $($p.fg), Reflex $($p.reflex), " + (TL 'текстуры' 'textures') + " $($p.tex), " + (TL 'разрешение' 'resolution') + " $($p.res)")
    }

    if ((N 'ChkDefender').IsChecked) {
        try {
            Start-Process powershell.exe -Verb RunAs -ArgumentList @('-NoProfile', '-Command',
                ("Add-MpPreference -ExclusionPath '$Root'; Write-Host '" + (TL 'Готово' 'Done') + "'; Start-Sleep 2"))
            $lines.Add((TL '… Defender: запрошено исключение (подтверди UAC)' '… Defender: exclusion requested (confirm UAC)'))
        } catch { $lines.Add("✖ Defender: $($_.Exception.Message)") }
    }
    if ((N 'ChkNv').IsChecked) {
        try {
            Start-Process powershell.exe -Verb RunAs -ArgumentList @('-NoProfile', '-Command',
                ("& '$LarpExe' nv-profile --mb 2048; Write-Host '" + (TL 'Готово' 'Done') + "'; Start-Sleep 2"))
            $lines.Add((TL '… NVIDIA: запрошен nv-profile --mb 2048 (подтверди UAC)' '… NVIDIA: nv-profile --mb 2048 requested (confirm UAC)'))
        } catch { $lines.Add("✖ NVIDIA: $($_.Exception.Message)") }
    }

    $backup.reg = $regs
    ([pscustomobject]$backup | ConvertTo-Json -Depth 6) | Set-Content -Path $script:BackupFile -Encoding UTF8
    $lines.Add('')
    $lines.Add((TL 'Бэкап изменений: backup\windows-backup.json (кнопка «Откатить»)' 'Changes saved to backup\windows-backup.json (Roll back)'))
    return $lines
}

function Invoke-Rollback {
    $lines = New-Object System.Collections.Generic.List[string]
    if (-not (Test-Path $script:BackupFile)) { $lines.Add((TL 'Бэкапа нет — откатывать нечего' 'No backup — nothing to roll back')); return $lines }
    $b = Get-Content $script:BackupFile -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($b.plan) {
        try { powercfg /setactive $b.plan 2>$null; $lines.Add((TL '✔ План питания восстановлен' '✔ Power plan restored')) }
        catch { $lines.Add((TL '✖ План питания: не удалось' '✖ Power plan: failed')) }
    }
    foreach ($r in $b.reg) {
        try { Restore-RegState $r; $lines.Add('✔ ' + (TL 'Возврат: ' 'Restored: ') + $r.name) }
        catch { $lines.Add("✖ $($r.name): $($_.Exception.Message)") }
    }
    if ($b.when) { $lines.Add(''); $lines.Add((TL 'Данные бэкапа: ' 'Backup date: ') + $b.when) }
    return $lines
}

function Get-Preflight {
    $lines = New-Object System.Collections.Generic.List[string]
    $ok = { param($c) if ($c) { '✔' } else { '✖' } }
    $exe = Get-TitlePath
    $lines.Add((& $ok ($exe -and (Test-Path $exe))) + " " + (TL 'Игра найдена' 'Game found'))
    $lines.Add((& $ok (Test-Path $LarpExe)) + " " + (TL 'larp.exe на месте' 'larp.exe present'))
    $lines.Add((& $ok (Test-Path (Join-Path $BinDir 'dlss\nvngx_dlss.dll'))) + " " + (TL 'DLSS-библиотеки' 'DLSS libraries'))
    $free = [math]::Round((Get-PSDrive C).Free / 1GB)
    $lines.Add((& $ok ($free -gt 5)) + " " + (TL "Свободно на диске: $free ГБ" "Disk free: $free GB"))
    $lines.Add((& $ok ($state.vram -gt 0)) + " " + (TL "Видеопамять: $($state.vram) ГБ" "VRAM: $($state.vram) GB"))
    return ($lines -join "`n")
}

(N 'BtnAutoTune').Add_Click({
    try {
        Show-Fade $ui.Overlay2
        $ui.TxtPreflight.Text = Get-Preflight
    } catch {
        try { ('AUTOTUNE: ' + $_.Exception.Message) | Add-Content -Path $script:CrashLog -Encoding UTF8 } catch {}
    }
})
(N 'BtnCloseTune').Add_Click({ $ui.Overlay2.Visibility = 'Collapsed' })
(N 'BtnRunTune').Add_Click({
    Start-TuneAnimated
})
(N 'BtnRollback').Add_Click({
    $lines = Invoke-Rollback
    $ui.TuneLog.Text = ($lines -join "`r`n")
    $ui.Status.Text = TL 'Откат выполнен' 'Rollback finished'
    Play-Cue 'ok'
    Notice 'LarpX' (TL 'Изменения отменены' 'Changes rolled back') 'Info'
})
$ui.Overlay2.Add_MouseLeftButtonDown({ param($s, $e) if ($e.OriginalSource -eq $ui.Overlay2) { $ui.Overlay2.Visibility = 'Collapsed' } })

# ---- log watcher ----
function New-GraphGeometry {
    param($Pts, [double]$Bottom = -1)
    $geo = New-Object System.Windows.Media.PathGeometry
    $fig = New-Object System.Windows.Media.PathFigure
    $fill = $Bottom -ge 0
    $n = $Pts.Count
    if ($fill) {
        $fig.StartPoint = New-Object System.Windows.Point($Pts[0].X, $Bottom)
        [void]$fig.Segments.Add((New-Object System.Windows.Media.LineSegment($Pts[0], $true)))
    } else {
        $fig.StartPoint = $Pts[0]
    }
    $fig.IsFilled = $fill
    for ($i = 0; $i -lt $n - 1; $i++) {
        $p0 = if ($i -gt 0) { $Pts[$i - 1] } else { $Pts[$i] }
        $p1 = $Pts[$i]
        $p2 = $Pts[$i + 1]
        $p3 = if ($i + 2 -lt $n) { $Pts[$i + 2] } else { $Pts[$i + 1] }
        $seg = New-Object System.Windows.Media.BezierSegment
        $seg.Point1 = New-Object System.Windows.Point(($p1.X + ($p2.X - $p0.X) / 6), ($p1.Y + ($p2.Y - $p0.Y) / 6))
        $seg.Point2 = New-Object System.Windows.Point(($p2.X - ($p3.X - $p1.X) / 6), ($p2.Y - ($p3.Y - $p1.Y) / 6))
        $seg.Point3 = $p2
        [void]$fig.Segments.Add($seg)
    }
    if ($fill) {
        [void]$fig.Segments.Add((New-Object System.Windows.Media.LineSegment((New-Object System.Windows.Point($Pts[$n - 1].X, $Bottom)), $true)))
        $fig.IsClosed = $true
    }
    [void]$geo.Figures.Add($fig)
    return $geo
}
function Reset-Graph {
    $ui.GraphLine.Data = $null
    $ui.GraphHalo.Data = $null
    $ui.GraphFill.Data = $null
    $ui.GraphDot.Visibility = 'Collapsed'
    $ui.GraphTarget.X2 = 0
    $ui.TxtGraphTarget.Visibility = 'Collapsed'
    $ui.TxtGraphHi.Text = ''
}
$script:fpsHistory = New-Object System.Collections.ArrayList
if (-not ('LxMem' -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class LxMem {
    [StructLayout(LayoutKind.Sequential)]
    public struct MEMORYSTATUSEX {
        public uint dwLength; public uint dwMemoryLoad;
        public ulong ullTotalPhys; public ulong ullAvailPhys;
        public ulong ullTotalPageFile; public ulong ullAvailPageFile;
        public ulong ullTotalVirtual; public ulong ullAvailVirtual; public ulong ullAvailExtendedVirtual;
    }
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool GlobalMemoryStatusEx(ref MEMORYSTATUSEX lpBuffer);
    public static ulong[] Get() {
        var m = new MEMORYSTATUSEX();
        m.dwLength = (uint)Marshal.SizeOf(typeof(MEMORYSTATUSEX));
        if (!GlobalMemoryStatusEx(ref m)) return new ulong[] { 0, 0 };
        return new ulong[] { m.ullTotalPhys, m.ullAvailPhys };
    }
}
"@
}

$timer = New-Object Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromSeconds(1)
$timer.Add_Tick({
    try { Complete-DeepRunnerScan } catch {}
    try { if ((N 'Overlay10') -and (N 'Overlay10').Visibility -eq 'Visible') { Update-LogsPage } } catch {}
    try { $c = N 'TxtConsole'; if ($c -and $c.Text -ne $ui.Log.Text) { $c.Text = $ui.Log.Text; $c.ScrollToEnd() } } catch {}
    try {
        $m = [LxMem]::Get()
        $used = ($m[0] - $m[1]) / 1GB
        $total = $m[0] / 1GB
        $ui.GpuChip.Text = "$($script:GpuShort) · RAM {0:0.0}/{1:0.0} GB" -f $used, $total
        if ($script:Sys -and $script:Sys.cpu) {
            $cs = [string]$script:Sys.cpu
            if ($cs.Length -gt 29) { $cs = $cs.Substring(0, 29) + '…' }
            $ui.GpuChip.Text = "$($script:GpuShort) · $cs · RAM {0:0.0}/{1:0.0} GB" -f $used, $total
        }
        if ($script:proc -and -not $script:proc.HasExited -and $script:ProcStart) {
            if ($script:OverlayOn -and -not $script:OvWin) { try { Start-GameOverlay } catch {} }
            $el = (Get-Date) - $script:ProcStart
            $base = if ($script:warmup) { TL 'прогрев: {0:mm\:ss}' 'warm-up: {0:mm\:ss}' -f $el } else { TL 'в игре: {0:mm\:ss}' 'session: {0:mm\:ss}' -f $el }
            $ui.Play.Text = $base + $(if ($script:HealthText) { ' · ' + $script:HealthText } else { '' })
            $now = Get-Date
            if (-not $script:HealthAt -or ($now - $script:HealthAt).TotalSeconds -ge 5) {
                $script:HealthAt = $now
                $s = Get-MonitorLast
                if ($s) {
                    $bits = @()
                    $gu = $s['gpu_util']; $gt = $s['gpu_temp_c']; $ct = $s['cpu_temp_c']
                    if ($gu -match '^\d+$') { $bits += "GPU $gu%" }
                    if ($gt -match '^\d+$') { $bits += "$gt°C" }
                    if ($ct -match '^\d+(\.\d+)?$') { $bits += ('CPU {0}°C' -f [math]::Round([double]$ct)) }
                    $script:HealthText = ($bits -join ' · ')
                    if ($gt -match '^\d+$' -and [int]$gt -ge 86 -and -not $script:WarnGpu) {
                        $script:WarnGpu = $true
                        Notice 'LarpX' ((TL 'GPU {0} °C — жарко. Подними вентиляторы или опусти лимит кадров.' 'GPU {0} °C — hot. Raise the fans or lower the frame cap.') -f $gt) 'Warning'
                    }
                    if ($ct -match '^\d+(\.\d+)?$' -and [double]$ct -ge 95 -and -not $script:WarnCpu) {
                        $script:WarnCpu = $true
                        Notice 'LarpX' ((TL 'CPU {0} °C — проверь охлаждение.' 'CPU {0} °C — check cooling.') -f [math]::Round([double]$ct)) 'Warning'
                    }
                }
            }
        } elseif ($script:proc -and $script:proc.HasExited) {
            try {
                Write-SessionReport
                Save-SessionRecord
                Stop-SessionMonitor
                try { Stop-GameOverlay } catch {}
                try { Show-CrashDiagnosis } catch {}
                $ui.State.Text = TL 'ГОТОВ К ЗАПУСКУ' 'READY TO LAUNCH'
                $ui.LaunchText.Text = if ($script:IsVodka) { TL 'ОТКРЫТЬ VODKA LAUNCHER' 'OPEN VODKA LAUNCHER' } else { TL 'ЗАПУСТИТЬ ИГРУ' 'LAUNCH GAME' }
                $ui.Play.Text = ''
                $script:HealthText = ''
                $ui.Fps.Text = TL '— fps · — мс/кадр' '— fps · — ms/frame'
                $script:proc = $null
            } catch {}
        } elseif (-not $script:proc) {
            $ui.Play.Text = ''
        }
    } catch {}
    try {
        if ($script:ScanJob -and $script:ScanJob.State -ne 'Running') {
            if ($script:ScanJob.State -eq 'Completed') {
                try {
                    $raw = (Receive-Job $script:ScanJob -ErrorAction Stop | Out-String).Trim()
                    if ($raw) { $script:CacheStats = $raw | ConvertFrom-Json }
                } catch {}
            }
            Remove-Job $script:ScanJob -Force -ErrorAction SilentlyContinue
            $script:ScanJob = $null
            Update-CachePanel
        }
        if ($script:CopyProc -and $script:CopyProc.HasExited) {
            $code = $script:CopyProc.ExitCode
            $secs = [int](((Get-Date) - $script:CopyStarted).TotalSeconds)
            $script:CopyProc = $null
            $ui.ShaderCopyBar.Visibility = 'Collapsed'
            $lines = @()
            $lines += ((TL 'Готово за {0} с · robocopy код {1}' 'Done in {0}s · robocopy exit {1}') -f $secs, $code)
            if ($code -ge 8) { $lines += (TL 'Были ошибки — проверь права и свободное место.' 'Errors — check permissions and free space.') }
            $ui.ShaderLog.Text = ($lines -join "`r`n")
            $ui.Status.Text = TL 'Кэш шейдеров обновлён' 'Shader cache updated'
            $script:CacheStats = $null
            Start-CacheScan
        }
    } catch {}
    if ($PlayLog -and (Test-Path -LiteralPath $PlayLog)) {
        try {
            $tail = @(Read-LogTail $PlayLog 24)
            $logText = ($tail -join "`r`n")
            if ($logText -ne $ui.Log.Text) {
                $ui.Log.Text = $logText
                $ui.Log.ScrollToEnd()
            }
            $live = $script:proc -and -not $script:proc.HasExited
            if (-not $live -and -not $script:proc) { $ui.Fps.Text = TL '— fps · — мс/кадр' '— fps · — ms/frame' }
            $fpsLine = if ($live) { $tail | Where-Object { $_ -match 'fps,' } | Select-Object -Last 1 } else { $null }
            if ($fpsLine -match '(\d+(?:[.,]\d+)?)\s*fps,\s*(\d+(?:[.,]\d+)?)\s*ms/frame') {
                $ui.Fps.Text = ((TL '{0} fps · {1} мс/кадр' '{0} fps · {1} ms/frame') -f $Matches[1], $Matches[2])
                $num = [double]($Matches[1] -replace ',', '.')
                if ($num -gt 0) {
                    [void]$script:fpsHistory.Add($num)
                    if ($script:fpsHistory.Count -gt 40) { $script:fpsHistory.RemoveAt(0) }
                    $avg = ($script:fpsHistory | Measure-Object -Average).Average
                    $ui.Avg.Text = ((TL 'средний {0:N1} fps за последние {1} замеров' 'average {0:N1} fps over last {1} samples') -f $avg, $script:fpsHistory.Count)

                    if ($script:fpsHistory.Count -ge 2) {
                        $vals = @($script:fpsHistory)
                        $gw = if ($ui.GraphArea.ActualWidth -gt 40) { $ui.GraphArea.ActualWidth } else { 300 }
                        $gh = if ($ui.GraphArea.ActualHeight -gt 20) { $ui.GraphArea.ActualHeight } else { 64 }
                        $padT = 9; $padB = 7
                        $target = [double]$state.fps
                        $hi = [Math]::Max((($vals | Measure-Object -Maximum).Maximum), $target) + 8
                        $lo = [Math]::Min((($vals | Measure-Object -Minimum).Minimum), $target) - 8
                        if ($lo -lt 0) { $lo = 0 }
                        $hi = [Math]::Ceiling($hi / 10) * 10
                        $lo = [Math]::Floor($lo / 10) * 10
                        if (($hi - $lo) -lt 20) { $hi = $lo + 20 }
                        $span = $hi - $lo
                        $pts = New-Object 'System.Collections.Generic.List[System.Windows.Point]'
                        for ($pi = 0; $pi -lt $vals.Count; $pi++) {
                            $gx = $gw * $pi / ($vals.Count - 1)
                            $gy = $padT + (1 - (($vals[$pi] - $lo) / $span)) * ($gh - $padT - $padB)
                            $pts.Add((New-Object System.Windows.Point([Math]::Round($gx, 1), [Math]::Round($gy, 1))))
                        }
                        $ui.GraphLine.Data = (New-GraphGeometry $pts)
                        $ui.GraphHalo.Data = $ui.GraphLine.Data
                        $ui.GraphFill.Data = (New-GraphGeometry $pts $gh)
                        $last = $pts[$pts.Count - 1]
                        [System.Windows.Controls.Canvas]::SetLeft($ui.GraphDot, $last.X - 3.5)
                        [System.Windows.Controls.Canvas]::SetTop($ui.GraphDot, $last.Y - 3.5)
                        $ui.GraphDot.Visibility = 'Visible'
                        $ty = $padT + (1 - (($target - $lo) / $span)) * ($gh - $padT - $padB)
                        $ui.GraphTarget.X2 = $gw
                        [System.Windows.Controls.Canvas]::SetTop($ui.GraphTarget, [Math]::Round($ty, 1))
                        [System.Windows.Controls.Canvas]::SetLeft($ui.TxtGraphTarget, 8)
                        [System.Windows.Controls.Canvas]::SetTop($ui.TxtGraphTarget, 1)
                        $ui.TxtGraphTarget.Text = (TL "цель $([int]$target) fps" "target $([int]$target) fps")
                        $ui.TxtGraphTarget.Visibility = 'Visible'
                        $ui.TxtGraphHi.Text = "$([int]$hi)"
                    }

                    $stageShown = $false
                    if ($script:proc -and -not $script:proc.HasExited) {
                        $plines = $tail | Where-Object { $_ -match 'pipelines' }
                        $frames = $tail | Where-Object { $_ -match 'frame \d+ evaluated|first frame fed|first present' }
                        if ($plines -and -not $frames) {
                            $ui.ShaderBar.Visibility = 'Visible'
                            $ui.Stage.Visibility = 'Visible'
                            $ui.Stage.Text = TL 'Компиляция шейдеров — первый запуск может занять до часа. Не закрывай игру.' 'Compiling shaders — the first run can take up to an hour. Do not close the game.'
                            $stageShown = $true
                        }
                    }
                    if (-not $stageShown) {
                        $ui.ShaderBar.Visibility = 'Collapsed'
                        $ui.Stage.Visibility = 'Collapsed'
                    }
                }
            }
        } catch {}
    }
    if ($script:proc) {
        if ($script:proc.HasExited) {
            if ($script:warmup) {
                $script:warmup = $false
$script:proc = $null
$script:warmup = $false
$script:MonitorProc = $null
$script:MonitorOut = $null
                $ui.State.Text = TL 'ПРОГРЕВ ГОТОВ' 'WARM-UP DONE'
                $ui.LaunchText.Text = TL 'ЗАПУСТИТЬ ИГРУ' 'LAUNCH GAME'
                $ui.Status.Text = TL 'Пайплайны скомпилированы — запускай игру' 'Pipelines compiled — launch the game'
                $ui.Play.Text = ''
                Play-Cue 'ok'
                Notice 'LarpX' (TL 'Шейдеры прогреты' 'Shaders warmed up') 'Info'
                return
            }
            $ui.State.Text = TL 'ИГРА ЗАКРЫТА' 'GAME CLOSED'
            Stop-SessionMonitor
            Update-Diagnosis
            $ui.LaunchText.Text = TL 'ЗАПУСТИТЬ ИГРУ' 'LAUNCH GAME'
            $ui.Status.Text = ((TL 'Процесс завершён (код {0})' 'Process exited (code {0})') -f $script:proc.ExitCode)
            if ($script:proc.ExitCode -ne 0) {
                Play-Cue 'warn'
                Notice 'LarpX' ((TL 'Игра закрылась с ошибкой (код {0}) — открой «Краш-лог»' 'Game exited with code {0} — open the crash log') -f $script:proc.ExitCode) 'Warning'
            } else {
                Play-Cue 'ok'
                Notice 'LarpX' (TL 'Игра закрыта' 'Game closed') 'Info'
            }
            if ($script:VideoOn -and $win.IsVisible) { try { $ui.Video.Play() } catch {} }
            $script:proc = $null
        }
    }
})
$timer.Start()

# ---- live system monitor (low overhead) --------------------------------
$script:LiveBusy = $false
$script:LiveCpu = $null
$script:LiveVram = $null
$script:LiveGpu = $null
$script:LiveGpuAt = [datetime]::MinValue
$script:LiveGpuPs = $null
$script:LiveGpuHandle = $null

function Initialize-LiveCounters {
    try {
        $c = New-Object System.Diagnostics.PerformanceCounter('Processor Information', '% Processor Time', '_Total')
        [void]$c.NextValue()
        $script:LiveCpu = $c
    } catch {}
    try {
        $cat = New-Object System.Diagnostics.PerformanceCounterCategory('GPU Adapter Memory')
        $best = $null; $bestVal = -1
        foreach ($n in @($cat.GetInstanceNames())) {
            try {
                $p = New-Object System.Diagnostics.PerformanceCounter('GPU Adapter Memory', 'Dedicated Usage', $n)
                $v = [double]$p.NextValue()
                if ($v -gt $bestVal) { $bestVal = $v; $best = $p }
            } catch {}
        }
        if ($best) { [void]$best.NextValue(); $script:LiveVram = $best }
    } catch {}
}
Initialize-LiveCounters

if (-not ('LxGpu' -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Diagnostics;
using System.Threading;
public static class LxGpu {
    public static volatile int Value = -1;
    private static Thread _t;
    public static void Start() {
        if (_t != null) return;
        _t = new Thread(Loop);
        _t.IsBackground = true;
        _t.Priority = ThreadPriority.BelowNormal;
        _t.Start();
    }
    private static void Loop() {
        while (true) {
            try {
                var cat = new PerformanceCounterCategory("GPU Engine");
                int sum = 0;
                foreach (var n in cat.GetInstanceNames()) {
                    if (n.IndexOf("engtype_3D", StringComparison.OrdinalIgnoreCase) < 0) continue;
                    try {
                        using (var p = new PerformanceCounter("GPU Engine", "Utilization Percentage", n, true)) {
                            sum += (int)p.NextValue();
                        }
                    } catch {}
                }
                if (sum > 100) sum = 100;
                Value = sum;
            } catch {}
            Thread.Sleep(12000);
        }
    }
}
"@
}
[LxGpu]::Start()
$liveTimer = New-Object Windows.Threading.DispatcherTimer
$liveTimer.Interval = [TimeSpan]::FromSeconds(2)
$liveTimer.Add_Tick({
    if ($script:LiveBusy) { return }
    $script:LiveBusy = $true
    try {
        if ($script:Win -and $script:Win.WindowState -eq [System.Windows.WindowState]::Minimized) { return }
        $script:LiveGpu = [LxGpu]::Value
        if ($script:LiveGpu -lt 0) { $script:LiveGpu = $null }
        $cpu = $null; $vram = $null
        try { if ($script:LiveCpu) { $cpu = [int]$script:LiveCpu.NextValue() } } catch {}
        try { if ($script:LiveVram) { $vram = [double]$script:LiveVram.NextValue() / 1GB } } catch {}
        $m = [LxMem]::Get()
        $used = ($m[0] - $m[1]) / 1GB
        $total = $m[0] / 1GB
        $parts = @()
        if ($null -ne $script:LiveGpu) { $parts += ('GPU {0}%' -f $script:LiveGpu) }
        if ($null -ne $vram) { $parts += ('VRAM {0:0.0}/{1} GB' -f $vram, [int]$state.vram) }
        if ($null -ne $cpu) { $parts += ('CPU {0}%' -f $cpu) }
        $parts += ('RAM {0:0.0}/{1:0.0} GB' -f $used, $total)
        $txt = ($parts -join ' · ')
        $el = N 'TxtLive'
        if ($el -and $el.Text -ne $txt) { $el.Text = $txt }
    } catch {} finally { $script:LiveBusy = $false }
})
$liveTimer.Start()

# ---- init ----
$ui.Path.Text = $Root + " · " + (Split-Path $RT -Leaf)
$gpu = Get-GpuInfo
$state.vram = if ($gpu.vram -gt 0) { $gpu.vram } else { 8 }
$ui.GpuChip.Text = if ($gpu.vram -gt 0) { "$($gpu.name) · $($gpu.vram) GB" } else { $gpu.name }
$script:GpuShort = if ($gpu.vram -gt 0) { "$($gpu.name) · $($gpu.vram) GB" } else { $gpu.name }
$ui.VramDetected.Text = TL "`Видеокарта: $($gpu.name) · видеопамять $($state.vram) ГБ" "`GPU: $($gpu.name) · VRAM $($state.vram) GB"
(N 'ChkWindowsSafe').IsChecked = $true
(N 'ChkPower').IsChecked = $true
(N 'ChkWinPerf').IsChecked = $true
(N 'ChkLarp').IsChecked = $true
try {
    $cpu = (Get-CimInstance Win32_Processor | Select-Object -First 1).Name
    $ram = [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB)
    $disk = [math]::Round((Get-PSDrive C).Free / 1GB)
    $ui.TxtHw.Text = ((TL '{0} · ОЗУ {1} ГБ · {2} · {3} ГБ VRAM · свободно {4} ГБ' '{0} · RAM {1} GB · {2} · {3} GB VRAM · {4} GB free') -f $cpu.Trim(), $ram, $gpu.name, $state.vram, $disk)
} catch { $ui.TxtHw.Text = $gpu.name }
if (-not $GameDir -or -not (Test-Path (Get-TitlePath))) {
    $ui.Status.Text = TL 'Игра не найдена — запусти configure.cmd или поправь game-dir.txt' 'Game not found — run configure.cmd or fix game-dir.txt'
}
if ($PlayLog -and (Test-Path -LiteralPath $PlayLog)) {
    $tail = @(Read-LogTail $PlayLog 24)
    if ($tail.Count -gt 0) { $ui.Log.Text = ($tail -join "`r`n") }
} elseif ($script:IsVodka) {
    $ui.Log.Text = (TL 'VODKA Launcher пишет свой лог в папку раннера: RTXMFG-vodka-*.log — открой её кнопкой «📁» в VODKA.' 'VODKA Launcher writes its own log into the runner folder: RTXMFG-vodka-*.log — open it with “📁” in VODKA.')
}
Select-Preset (Get-Bucket $state.vram) | Out-Null
$ui.State.Text = TL 'ГОТОВ К ЗАПУСКУ' 'READY TO LAUNCH'
try {
    $le = Get-Item -LiteralPath $script:CrashLog -ErrorAction SilentlyContinue
    if ($le -and $le.Length -gt 0 -and ((Get-Date) - $le.LastWriteTime).TotalHours -lt 24) {
        $ui.Status.Text = TL 'В прошлый раз была ошибка — кнопка «Отчёт» отправит её автору' 'The last run logged an error — “Report” sends it to the author'
    }
} catch {}

# ---- video background ----
$videoFile = Join-Path $Root 'media\trailer.mp4'
if ((Test-Path $videoFile) -and $ui.Video) {
    try {
        $ui.Video.Source = New-Object System.Uri($videoFile)
        $ui.Video.Add_MediaEnded({ try { $ui.Video.Position = [TimeSpan]::Zero; $ui.Video.Play() } catch {} })
        if ($script:VideoOn) { $ui.Video.Play() } else { (N 'BtnVideo').Opacity = 0.4 }
    } catch { $ui.VideoLayer.Visibility = 'Collapsed' }
} else {
    $ui.VideoLayer.Visibility = 'Collapsed'
    (N 'BtnVideo').IsEnabled = $false
    (N 'BtnVideo').Opacity = 0.3
}

# ---- tray ----
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$script:Tray = New-Object System.Windows.Forms.NotifyIcon
$script:Tray.Icon = [System.Drawing.SystemIcons]::Application
$script:Tray.Text = 'LarpX'
$script:Tray.Visible = $true
$trayMenu = New-Object System.Windows.Forms.ContextMenuStrip
$null = $trayMenu.Items.Add((TL 'Открыть LarpX' 'Open LarpX'))
$null = $trayMenu.Items.Add((TL 'Запустить игру' 'Launch game'))
$null = $trayMenu.Items.Add((TL 'Выход' 'Exit'))
$trayMenu.Items[0].Add_Click({ $win.Show(); $win.WindowState = 'Normal'; $win.Activate(); if ($script:VideoOn) { try { $ui.Video.Play() } catch {} } })
$trayMenu.Items[1].Add_Click({ Start-Game })
$trayMenu.Items[2].Add_Click({ $script:Tray.Visible = $false; $script:Tray.Dispose(); $win.Close() })
$script:Tray.ContextMenuStrip = $trayMenu
$script:Tray.Add_DoubleClick({ $win.Show(); $win.WindowState = 'Normal'; $win.Activate(); if ($script:VideoOn) { try { $ui.Video.Play() } catch {} } })
$win.Add_Closed({ try { Save-UiSettings } catch {}; try { $script:Tray.Visible = $false; $script:Tray.Dispose() } catch {} })
# ---- sound, notices, drag and drop ----
$script:BeepCode = 'using System.Runtime.InteropServices; public static class NativeBeep { [DllImport("kernel32.dll")] public static extern bool Beep(int freq, int dur); }'
try { Add-Type -TypeDefinition $script:BeepCode -ErrorAction Stop } catch {}
$script:SfxDir = Join-Path $Root 'media\sfx'
function New-CueFile([string]$path, $notes) {
    $rate = 22050
    $samples = New-Object System.Collections.Generic.List[Int16]
    foreach ($nt in $notes) {
        $freq = [double]$nt[0]
        $count = [int][math]::Max(1, ($rate * [double]$nt[1] / 1000.0))
        $att = [int][math]::Max(1, ($count * 0.12))
        $rel = [int][math]::Max(1, ($count * 0.5))
        for ($i = 0; $i -lt $count; $i++) {
            $env = 1.0
            if ($i -lt $att) { $env = $i / [double]$att }
            if ($i -ge ($count - $rel)) { $env = [math]::Min($env, ($count - $i) / [double]$rel) }
            $s = [math]::Sin(2 * [math]::PI * $freq * $i / $rate) + 0.3 * [math]::Sin(2 * [math]::PI * $freq * 2.0 * $i / $rate)
            $samples.Add([int16]([math]::Round($s / 1.3 * $env * 0.6 * 32767)))
        }
        $gap = [int]($rate * 0.010)
        for ($i = 0; $i -lt $gap; $i++) { $samples.Add([int16]0) }
    }
    $fs = [System.IO.File]::Create($path)
    $bw = New-Object System.IO.BinaryWriter($fs)
    try {
        $dataLen = $samples.Count * 2
        $bw.Write([char[]]'RIFF'); $bw.Write([int](36 + $dataLen)); $bw.Write([char[]]'WAVE')
        $bw.Write([char[]]'fmt '); $bw.Write([int]16); $bw.Write([int16]1); $bw.Write([int16]1)
        $bw.Write([int]$rate); $bw.Write([int]($rate * 2)); $bw.Write([int16]2); $bw.Write([int16]16)
        $bw.Write([char[]]'data'); $bw.Write([int]$dataLen)
        foreach ($smp in $samples) { $bw.Write($smp) }
    } finally { $bw.Close(); $fs.Close() }
}
$script:CueDefs = @{
    ok    = @(@(784, 55), @(1046, 95))
    start = @(@(523, 60), @(659, 60), @(988, 110))
    warn  = @(@(523, 90), @(392, 130))
    error = @(@(330, 110), @(220, 180))
    tap   = @(@(1174, 30))
}
$script:Players = @{}
try {
    if (-not (Test-Path $script:SfxDir)) { New-Item -ItemType Directory -Path $script:SfxDir -Force | Out-Null }
    foreach ($ck in $script:CueDefs.Keys) {
        $cf = Join-Path $script:SfxDir ('cue-' + $ck + '.wav')
        if (-not (Test-Path $cf)) { New-CueFile $cf $script:CueDefs[$ck] }
        $pl = New-Object System.Media.SoundPlayer ($cf)
        try { $pl.Load() } catch {}
        $script:Players[$ck] = $pl
    }
} catch {}
function Play-Cue([string]$kind) {
    if (-not $script:SoundOn) { return }
    $pl = $script:Players[$kind]
    if ($pl) { try { $pl.Play(); return } catch {} }
    $seq = switch ($kind) {
        'ok'    { @(@(880, 70), @(1180, 100)) }
        'warn'  { @(@(620, 100), @(440, 140)) }
        'error' { @(@(340, 140), @(240, 190)) }
        'start' { @(@(660, 70), @(990, 110)) }
        default { @(@(880, 90)) }
    }
    foreach ($n in $seq) { try { [NativeBeep]::Beep([int]$n[0], [int]$n[1]) | Out-Null } catch {} }
}
function Notice([string]$title, [string]$text, [string]$kind = 'Info') {
    try { if ($script:Tray) { $script:Tray.ShowBalloonTip(3000, $title, $text, $kind) } } catch {}
}

$win.AllowDrop = $true
function Resolve-GameDir([string]$path) {
    if (-not $path -or -not (Test-Path $path)) { return $null }
    if (Test-Path (Join-Path $path 'game_scarlett_master.exe')) { return $path }
    $nested = Join-Path $path 'Game'
    if (Test-Path (Join-Path $nested 'game_scarlett_master.exe')) { return $nested }
    $parent = Split-Path $path -Parent
    if ($parent) {
        $sibling = Join-Path $parent 'Game'
        if (Test-Path (Join-Path $sibling 'game_scarlett_master.exe')) { return $sibling }
    }
    return $null
}
function Set-GameFolder([string]$path) {
    $resolved = Resolve-GameDir $path
    if (-not $resolved) {
        $ui.Status.Text = TL 'Не нашёл игру: выбери папку Game, Larp или CNF-Larp' 'Game not found: pick the Game, Larp or CNF-Larp folder'
        Play-Cue 'warn'
        return $false
    }
    Set-Content -Path $GameDirFile -Value $resolved -Encoding UTF8
    $script:GameDir = $resolved
    $ui.Status.Text = (TL 'Папка игры: ' 'Game folder: ') + $resolved
    Play-Cue 'ok'
    Notice 'LarpX' (TL 'Папка игры обновлена' 'Game folder updated') 'Info'
    return $true
}
function Select-GameFolder {
    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
        $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
        $dlg.Description = TL 'Выбери папку игры (внутри должен быть game_scarlett_master.exe)' 'Pick the game folder (it must contain game_scarlett_master.exe)'
        $dlg.ShowNewFolderButton = $false
        if ($script:GameDir -and (Test-Path $script:GameDir)) { $dlg.SelectedPath = $script:GameDir }
        elseif (Test-Path $Root) { $dlg.SelectedPath = (Split-Path $Root -Parent) }
        if ($dlg.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }
        [void](Set-GameFolder $dlg.SelectedPath)
    } catch {
        $ui.Status.Text = (TL 'Не удалось открыть выбор папки: ' 'Could not open the folder picker: ') + $_.Exception.Message
    }
}
function Add-RunnerFromFolder {
    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
        $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
        $dlg.Description = TL 'Выбери папку нового порта или раннера (launch.ps1, larp.exe или vodka-launcher.exe)' 'Pick the new port or runner folder (launch.ps1, larp.exe or vodka-launcher.exe)'
        $dlg.ShowNewFolderButton = $false
        if ($script:RT -and (Test-Path -LiteralPath $script:RT)) { $dlg.SelectedPath = $script:RT }
        elseif (Test-Path -LiteralPath $Root) { $dlg.SelectedPath = (Split-Path $Root -Parent) }
        if ($dlg.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }
        $path = $dlg.SelectedPath
        if (Test-RunnerFolder $path) {
            $full = ([string]$path).TrimEnd([char]'\', [char]'/')
            $known = $false
            foreach ($x in @($script:FoundRuntimes)) {
                if ($x -and ([string]$x).TrimEnd([char]'\', [char]'/') -ieq $full) { $known = $true; break }
            }
            if (-not $known) { $script:FoundRuntimes = @($script:FoundRuntimes) + @($full) }
            $script:RunnerCache = $null
            $script:SelRuntime = $full
            Set-ActiveRuntime $full
            try { Build-RunList } catch {}
            try { Build-RunnerCards } catch {}
            Notice 'LarpX' ((TL 'Порт добавлен: ' 'Port added: ') + (Split-Path $full -Leaf) + ' · ' + (Format-RuntimeKind (Get-RuntimeKind $full))) 'Info'
            $ui.Status.Text = (TL 'Активный порт: ' 'Active port: ') + $full
            Play-Cue 'ok'
            return
        }
        $game = Resolve-GameDir $path
        if ($game) { [void](Set-GameFolder $game); return }
        Notice 'LarpX' (TL 'В этой папке нет ни раннера (launch.ps1, larp.exe, vodka-launcher.exe), ни игры (game_scarlett_master.exe). Выбери папку Larp, CNF-Larp, vodka-win64 или Game.' 'This folder has neither a runner (launch.ps1, larp.exe, vodka-launcher.exe) nor the game (game_scarlett_master.exe). Pick the Larp, CNF-Larp, vodka-win64 or Game folder.') 'Warning'
        Play-Cue 'warn'
    } catch {
        $ui.Status.Text = (TL 'Не удалось открыть выбор папки: ' 'Could not open the folder picker: ') + $_.Exception.Message
    }
}
$win.Add_Drop({
    param($s, $e)
    try {
        $items = $e.Data.GetData([System.Windows.DataFormats]::FileDrop)
        if (-not $items) { return }
        $path = [string]$items[0]
        if (Test-Path $path -PathType Leaf) { $path = Split-Path $path -Parent }
        [void](Set-GameFolder $path)
    } catch {}
})

# =====================================================================
# LarpX 1.8.x runtime: system sense, VRAM guard, overlays, advisor,
# owner stats, session diagnostics and the notification centre.
# Everything here works without admin rights; nothing is sent anywhere
# except explicit read-only GitHub API calls for public counters.
# =====================================================================

$script:Ver = '2.7.0'

function New-LxBrush([int]$a, [int]$r, [int]$g, [int]$b) {
    return (New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.Color]::FromArgb($a, $r, $g, $b)))
}

# ---- notification centre -------------------------------------------------
$script:ToastItems = New-Object System.Collections.ArrayList

function Show-Toast([string]$title, [string]$text, [string]$kind = 'Info') {
    if (-not $script:NotifyOn) { return }
    $stack = N 'ToastStack'
    if (-not $stack) { return }
    try {
        $border = New-Object System.Windows.Controls.Border
        $border.CornerRadius = New-Object System.Windows.CornerRadius 12
        $border.Padding = [System.Windows.Thickness]::new(14,10,14,10)
        $border.Margin = New-Object System.Windows.Thickness 0,0,0,8
        $border.Width = 320
        $border.Background = New-LxBrush 236 18 12 26
        $border.BorderThickness = New-Object System.Windows.Thickness 1
        $accent = switch ($kind) { 'Warning' { @(90, 255, 176, 59) } 'Error' { @(120, 255, 80, 110) } default { @(90, 57, 240, 200) } }
        $border.BorderBrush = New-LxBrush $accent[0] $accent[1] $accent[2] $accent[3]
        $sp = New-Object System.Windows.Controls.StackPanel
        $t1 = New-Object System.Windows.Controls.TextBlock
        $t1.Text = $title
        $t1.FontSize = 11
        $t1.FontWeight = 'SemiBold'
        $t1.Foreground = New-LxBrush 255 255 246 251
        $t2 = New-Object System.Windows.Controls.TextBlock
        $t2.Text = $text
        $t2.FontSize = 10.5
        $t2.TextWrapping = 'Wrap'
        $t2.Margin = New-Object System.Windows.Thickness 0,3,0,0
        $t2.Foreground = New-LxBrush 255 216 203 234
        [void]$sp.Children.Add($t1)
        [void]$sp.Children.Add($t2)
        $border.Child = $sp
        $border.Opacity = 0
        if ($kind -eq 'Telegram') {
            $border.Cursor = 'Hand'
            $border.ToolTip = TL 'Открыть Telegram' 'Open Telegram'
            $border.Add_MouseLeftButtonUp({ try { Start-Process $script:TelegramUrl } catch {} })
        }
        [void]$stack.Children.Insert(0, $border)
        $fade = New-Object System.Windows.Media.Animation.DoubleAnimation 0, 1, ([TimeSpan]::FromMilliseconds(180))
        $border.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $fade)
        $secs = if ($kind -eq 'Telegram') { 30 } else { 6 }
        [void]$script:ToastItems.Add(@{ el = $border; until = (Get-Date).AddSeconds($secs) })
        while ($stack.Children.Count -gt 4) { $stack.Children.RemoveAt($stack.Children.Count - 1) }
    } catch { try { Add-Content -Path (Join-Path $Root 'last-error.log') -Value ('toast: ' + $_.Exception.Message + ' @ ' + $_.ScriptStackTrace) -Encoding UTF8 } catch {} }
}

function Notice([string]$title, [string]$text, [string]$kind = 'Info') {
    Show-Toast $title $text $kind
    if (-not $script:NotifyOn) { return }
    try { if ($script:Tray) { $script:Tray.ShowBalloonTip(2500, $title, $text, $kind) } } catch {}
}

$toastTimer = New-Object Windows.Threading.DispatcherTimer
$toastTimer.Interval = [TimeSpan]::FromSeconds(1)
$toastTimer.Add_Tick({
    $now = Get-Date
    $stack = N 'ToastStack'
    for ($i = $script:ToastItems.Count - 1; $i -ge 0; $i--) {
        if ($now -ge $script:ToastItems[$i].until) {
            try { if ($stack) { [void]$stack.Children.Remove($script:ToastItems[$i].el) } } catch {}
            $script:ToastItems.RemoveAt($i)
        }
    }
})
$toastTimer.Start()

# ---- Discord community ad -----------------------------------------------
$script:DiscordAdFirst = New-Object Windows.Threading.DispatcherTimer
$script:DiscordAdFirst.Interval = [TimeSpan]::FromSeconds(15)
$script:DiscordAdFirst.Add_Tick({
    try { $script:DiscordAdFirst.Stop() } catch {}
    try {
        $msg = TL 'Подпишись на наш Telegram-канал @larpxcommunity — гайды по настройкам, пресеты, помощь и новости LarpX. Нажми на это уведомление или на кнопку Telegram.' 'Subscribe to our Telegram channel @larpxcommunity — setup guides, presets, help and LarpX news. Click this notification or the Telegram button.'
        Notice 'LarpX · Telegram' $msg 'Telegram'
        try { Add-Content -Path (Join-Path $Root 'logs\boot.log') -Value ((Get-Date).ToString('HH:mm:ss.fff') + ' discord-ad') -Encoding UTF8 } catch {}
    } catch { try { Add-Content -Path (Join-Path $Root 'logs\boot.log') -Value ('discord-ad-error: ' + $_.Exception.Message) -Encoding UTF8 } catch {} }
})
$script:DiscordAdFirst.Start()
$script:DiscordAdTimer = New-Object Windows.Threading.DispatcherTimer
$script:DiscordAdTimer.Interval = [TimeSpan]::FromMinutes(30)
$script:DiscordAdTimer.Add_Tick({
    try {
        $msg = TL 'Подпишись на наш Telegram-канал @larpxcommunity — гайды по настройкам, пресеты, помощь и новости LarpX. Нажми на это уведомление или на кнопку Telegram.' 'Subscribe to our Telegram channel @larpxcommunity — setup guides, presets, help and LarpX news. Click this notification or the Telegram button.'
        Notice 'LarpX · Telegram' $msg 'Telegram'
    } catch {}
})
$script:DiscordAdTimer.Start()

# ---- system sense -------------------------------------------------------
$script:Sys = [ordered]@{ cpu = 'CPU'; cores = 0; threads = 0; ram = 0; os = ''; build = ''; screen = ''; free = 0; total = 0; gpu = ''; vram = 0 }

function Get-SystemInfo {
    $o = [ordered]@{ cpu = 'CPU'; cores = 0; threads = 0; ram = 0; os = ''; build = ''; screen = ''; free = 0; total = 0; gpu = ''; vram = 0 }
    try {
        $p = Get-CimInstance Win32_Processor -ErrorAction Stop | Select-Object -First 1
        if ($p) {
            $o.cpu = ($p.Name -replace '\s+', ' ').Trim()
            $o.cores = [int]$p.NumberOfCores
            $o.threads = [int]$p.NumberOfLogicalProcessors
        }
    } catch {}
    try {
        $o.ram = [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB)
        $os = Get-CimInstance Win32_OperatingSystem
        $o.os = ([string]$os.Caption).Trim()
        $o.build = [string]$os.BuildNumber
    } catch {}
    try {
        $d = Get-PSDrive C
        $o.free = [math]::Round($d.Free / 1GB, 1)
        $o.total = [math]::Round(($d.Used + $d.Free) / 1GB, 1)
        $vc = Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue | Where-Object { $_.CurrentHorizontalResolution -gt 0 } | Select-Object -First 1
        if ($vc) {
            $o.screen = "$([int]$vc.CurrentHorizontalResolution)x$([int]$vc.CurrentVerticalResolution)"
        } else {
            $o.screen = "$([int][System.Windows.SystemParameters]::PrimaryScreenWidth)x$([int][System.Windows.SystemParameters]::PrimaryScreenHeight)"
        }
    } catch {}
    $o.gpu = $script:GpuShort
    $o.vram = [int]$state.vram
    return $o
}

function Update-SysChip {
    $u = [LxMem]::Get()
    $usedRam = ($u[0] - $u[1]) / 1GB
    $totalRam = $u[0] / 1GB
    $cpuShort = $script:Sys.cpu
    if ($cpuShort.Length -gt 34) { $cpuShort = $cpuShort.Substring(0, 34) + '…' }
    $ui.GpuChip.Text = ("{0} · {1} · RAM {2:0.0}/{3:0.0} GB" -f $script:Sys.gpu, $cpuShort, $usedRam, $totalRam)
}

# ---- heavy processes (VRAM / RAM guard) ---------------------------------
$script:SysProcNames = @('system','idle','registry','smss','csrss','wininit','winlogon','services','lsass','svchost',
    'fontdrvhost','dwm','explorer','spoolsv','audiodg','sihost','ctfmon','taskhostw','runtimebroker','searchindexer',
    'searchapp','searchui','searchprotocolhost','searchfilterhost','securityhealthservice','securityhealthsystray',
    'msmpeng','nissrv','mpdefendercoreservice','smartscreen','wudfhost','dllhost','wmiprvse','trustedinstaller',
    'tiworker','msiexec','conhost','powershell','pwsh','windowsterminal','startmenuexperiencehost',
    'shellexperiencehost','applicationframehost','textinputhost','lockapp','useroobebroker','backgroundtaskhost',
    'taskmgr','regedit','gamebarftserver','systemsettings','larp','larpx','game_scarlett_master','monitor','wscript','cscript','memory compression','secure system','system idle process')

$script:VramHungry = @('chrome','msedge','firefox','opera','opera_gx','brave','yandex','vivaldi','discord','discordptb',
    'obs64','msiafterburner','rtss','nvidia share','nvidia overlay','gamebar','xboxgamebarwidgets','steamwebhelper')

function Get-HeavyProcesses([int]$MinMb = 350) {
    $res = New-Object System.Collections.ArrayList
    $skip = @($PID)
    foreach ($p in (Get-Process -ErrorAction SilentlyContinue)) {
        try {
            if ($p.Id -le 4 -or $skip -contains $p.Id) { continue }
            $n = $p.ProcessName.ToLowerInvariant()
            if ($script:SysProcNames -contains $n) { continue }
            $ws = [double]$p.WorkingSet64 / 1MB
            if ($ws -lt $MinMb) { continue }
            $title = ''
            try { $title = [string]$p.MainWindowTitle } catch {}
            [void]$res.Add([pscustomobject]@{ id = $p.Id; name = $p.ProcessName; ws = [int][math]::Round($ws); title = $title; hungry = ($script:VramHungry -contains $n) })
        } catch {}
    }
    return @($res | Sort-Object ws -Descending)
}

function Get-ProcessPressure {
    $list = @(Get-HeavyProcesses 250)
    $total = 0
    foreach ($p in $list) { $total += $p.ws }
    return [pscustomobject]@{ list = $list; totalMb = $total; count = $list.Count }
}

function Update-ProcPanel {
    $panel = N 'ProcList'
    if (-not $panel) { return }
    $panel.Children.Clear()
    $list = @(Get-HeavyProcesses)
    $hint = N 'TxtProcHint'
    if ($list.Count -eq 0) {
        $tb = New-Object System.Windows.Controls.TextBlock
        $tb.Text = TL 'Крупных фоновых процессов нет — память свободна.' 'No big background processes — memory is free.'
        $tb.Foreground = New-LxBrush 255 185 166 210
        $tb.FontSize = 11
        [void]$panel.Children.Add($tb)
        if ($hint) { $hint.Text = TL 'На карте 8 ГБ VRAM лишние 1–2 ГБ решают. Закрываем только игры, браузеры и программы — системные процессы не трогаем.' 'On an 8 GB card extra 1–2 GB matter. Only games, browsers and apps are closed — system processes are never touched.' }
        return
    }
    $sum = 0
    foreach ($p in $list) {
        $sum += $p.ws
        $cb = New-Object System.Windows.Controls.CheckBox
        try { $cb.Style = $win.FindResource('Check') } catch {}
        $label = (TL '{0} — {1:N0} МБ' '{0} — {1:N0} MB') -f $p.name, $p.ws
        if ($p.hungry) { $label += '  ·  ' + (TL 'держит VRAM' 'holds VRAM') }
        if ($p.title) {
            $t = $p.title
            if ($t.Length -gt 40) { $t = $t.Substring(0, 40) + '…' }
            $label += "  —  $t"
        }
        $cb.Content = $label
        $cb.Tag = $p.id
        $cb.IsChecked = [bool]$p.hungry
        $cb.Margin = New-Object System.Windows.Thickness 0,0,0,7
        $cb.FontSize = 11
        [void]$panel.Children.Add($cb)
    }
    if ($hint) {
        $hint.Text = ((TL 'Найдено {0} процессов на {1:N1} ГБ. Отмечены те, что обычно держат VRAM. Системные процессы в список не попадают.' 'Found {0} processes using {1:N1} GB. Those that usually hold VRAM are ticked. System processes are never listed.') -f $list.Count, ($sum / 1024))
    }
}

function Close-SelectedProcesses {
    $panel = N 'ProcList'
    if (-not $panel) { return }
    $closed = 0
    $names = New-Object System.Collections.Generic.List[string]
    foreach ($child in @($panel.Children)) {
        if ($child -is [System.Windows.Controls.CheckBox] -and $child.IsChecked) {
            try {
                $pr = Get-Process -Id ([int]$child.Tag) -ErrorAction Stop
                if ($script:SysProcNames -contains $pr.ProcessName.ToLowerInvariant()) { continue }
                Stop-Process -Id $pr.Id -Force -ErrorAction Stop
                $names.Add($pr.ProcessName)
                $closed++
            } catch {}
        }
    }
    Update-ProcPanel
    if ($closed -gt 0) {
        $txt = $names -join ', '
        $ui.Status.Text = ((TL 'Закрыто процессов: {0}' 'Closed processes: {0}') -f $closed)
        Notice 'LarpX' ((TL 'Освобождено: {0} процессов ({1})' 'Freed: {0} processes ({1})') -f $closed, $txt) 'Info'
        Play-Cue 'ok'
    } else {
        $ui.Status.Text = TL 'Ничего не отмечено' 'Nothing selected'
    }
}

function Show-ProcPanel {
    Show-Fade (N 'Overlay4')
    Update-ProcPanel
}

# ---- overlays -----------------------------------------------------------
$script:OverlayDefs = @(
    [pscustomobject]@{ label = 'Discord'; procs = @('discord','discordptb','discordcanary'); note = (TL 'оверлей и аппаратное ускорение' 'overlay and hardware acceleration') },
    [pscustomobject]@{ label = 'NVIDIA App / GeForce'; procs = @('nvidia app','nvidia app helper','nvidia overlay','nvidia share','nvidia web helper','nvsphelper64','nvidia geforce experience'); note = (TL 'Alt+Z, ShadowPlay, фильтры' 'Alt+Z, ShadowPlay, filters') },
    [pscustomobject]@{ label = 'Xbox Game Bar'; procs = @('gamebar','gamebarftserver','xboxgamebarwidgets','gamebarelevatedserver'); note = (TL 'виджеты и фоновая запись' 'widgets and background capture') },
    [pscustomobject]@{ label = 'RivaTuner / Afterburner'; procs = @('rtss','rtsshlp64','msiafterburner'); note = (TL 'OSD-счётчик и мониторинг' 'OSD counter and monitoring') },
    [pscustomobject]@{ label = (TL 'OBS / захват' 'OBS / capture'); procs = @('obs64','obs32'); note = (TL 'захват экрана и кодирование' 'screen capture and encoding') }
)

function Get-OverlayHits {
    $all = @(Get-Process -ErrorAction SilentlyContinue)
    $res = New-Object System.Collections.ArrayList
    foreach ($d in $script:OverlayDefs) {
        $hits = @($all | Where-Object { $d.procs -contains $_.ProcessName.ToLowerInvariant() })
        [void]$res.Add([pscustomobject]@{ def = $d; hits = $hits })
    }
    return @($res)
}

function Update-OverlayPanel {
    $panel = N 'OverlayList'
    if (-not $panel) { return }
    $panel.Children.Clear()
    $any = 0
    foreach ($row in (Get-OverlayHits)) {
        $tb = New-Object System.Windows.Controls.TextBlock
        $tb.FontSize = 11.5
        $tb.Margin = New-Object System.Windows.Thickness 0,0,0,7
        if ($row.hits.Count -gt 0) {
            $any++
            $tb.Text = ("● {0} — {1} ({2})" -f $row.def.label, (TL 'запущен' 'running'), $row.def.note)
            $tb.Foreground = New-LxBrush 255 255 217 190
        } else {
            $tb.Text = ("○ {0} — {1}" -f $row.def.label, (TL 'не запущен' 'not running'))
            $tb.Foreground = New-LxBrush 255 140 120 160
        }
        [void]$panel.Children.Add($tb)
    }
    $hint = N 'TxtOvHint'
    if ($hint) {
        if ($any -eq 0) {
            $hint.Text = TL 'Оверлеев не найдено — производительность ничего не теряет.' 'No overlays found — nothing is stealing performance.'
        } else {
            $hint.Text = ((TL 'Найдено оверлеев: {0}. Один клик закроет их процессы — их можно запустить снова.' 'Overlays found: {0}. One click closes them — you can start them again.') -f $any)
        }
    }
}

function Disable-Overlays {
    $killed = New-Object System.Collections.Generic.List[string]
    foreach ($row in (Get-OverlayHits)) {
        foreach ($p in $row.hits) {
            try {
                Stop-Process -Id $p.Id -Force -ErrorAction Stop
                $killed.Add($row.def.label)
            } catch {}
        }
    }
    try { Set-RegState 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' 'AppCaptureEnabled' 0 'DWord' } catch {}
    Update-OverlayPanel
    if ($killed.Count -gt 0) {
        $u = ($killed | Select-Object -Unique) -join ', '
        $ui.Status.Text = ((TL 'Отключено оверлеев: {0}' 'Overlays disabled: {0}') -f $killed.Count)
        Notice 'LarpX' ((TL 'Закрыты оверлеи: {0}' 'Overlays closed: {0}') -f $u) 'Info'
        Play-Cue 'ok'
    } else {
        $ui.Status.Text = TL 'Оверлеи не запущены' 'No overlays running'
    }
}

# ---- resolution ---------------------------------------------------------
$script:ResOpts = @('default','1280x720','1600x900','1920x1080','1920x1200','2560x1440','2560x1600','3840x2160')

function Set-ResolutionValue([string]$v) {
    $state.res = $v
    Save-Config
    Build-ResPanel
    $ui.Status.Text = (TL 'Разрешение: ' 'Resolution: ') + $(if ($v -eq 'default') { TL 'как в игре' 'as in game' } else { $v })
    Play-Cue 'tap'
}

function Build-ResPanel {
    $panel = N 'ResPanel'
    if (-not $panel) { return }
    $panel.Children.Clear()
    foreach ($r in $script:ResOpts) {
        $rb = New-Object System.Windows.Controls.RadioButton
        try { $rb.Style = $win.FindResource('Pill') } catch {}
        $rb.GroupName = 'res'
        $rb.Content = $(if ($r -eq 'default') { TL 'как в игре' 'as in game' } else { $r -replace 'x', '×' })
        $rb.Margin = New-Object System.Windows.Thickness 0,0,6,6
        $rb.IsChecked = ($state.res -eq $r)
        $rb.Tag = $r
        $rb.Add_Checked({ param($s, $e) if ($script:syncing) { return }; if ($s.Tag) { Set-ResolutionValue ([string]$s.Tag) } })
        [void]$panel.Children.Add($rb)
    }
}

# ---- FPS estimate and advice -------------------------------------------
$script:GpuScores = @{
    '5090' = 2.20; '5080' = 1.80; '5070' = 1.42; '5060' = 1.00; '5050' = 0.74
    '4090' = 2.00; '4080' = 1.66; '4070' = 1.30; '4060' = 0.95
    '3090' = 1.55; '3080' = 1.26; '3070' = 1.04; '3060' = 0.84
    '2080' = 0.96; '2070' = 0.80; '2060' = 0.70
    '1680' = 0.62; '1660' = 0.58; '1650' = 0.48; '1630' = 0.44
    '1080' = 0.62; '1070' = 0.52; '1060' = 0.42
}

function Get-FpsEstimate {
    $score = 1.0
    $name = [string]$script:GpuShort
    if ($name -match '(\d{4})') {
        $num = $Matches[1]
        if ($script:GpuScores.ContainsKey($num)) { $score = [double]$script:GpuScores[$num] }
    }
    $res = $state.res
    if (-not $res -or $res -eq 'default') {
        $res = '1920x1080'
        if ($script:Sys.screen -match '^(\d+)x(\d+)$') { $res = $script:Sys.screen }
    }
    $w = 1920; $h = 1080
    if ($res -match '^(\d+)x(\d+)$') { $w = [int]$Matches[1]; $h = [int]$Matches[2] }
    $pix = [Math]::Max(0.35, ($w * $h) / (1920.0 * 1080.0))
    $base = 38.0 * $score / $pix
    $up = 1.0
    if ($state.upscaler -ne 'off') {
        $modeF = 1.0
        switch ($state.mode) { 'quality' { $modeF = 1.45 } 'balanced' { $modeF = 1.70 } 'performance' { $modeF = 2.05 } default { $modeF = 1.0 } }
        if ($state.upscaler -eq 'fsr') { $modeF = $modeF * 0.92 }
        $up = $modeF
    }
    $tex = 1.0
    switch ($state.tex) { '1 level down' { $tex = 1.03 } '2 levels down' { $tex = 1.06 } }
    $prof = if ($state.profile -eq 'x') { 1.10 } else { 1.00 }
    $ramPen = if ($script:Sys.ram -le 8) { 0.80 } elseif ($script:Sys.ram -le 16) { 0.94 } else { 1.0 }
    $cpuPen = if ($script:Sys.threads -lt 8) { 0.88 } else { 1.0 }
    $fps = [int][math]::Round($base * $up * $tex * $prof * $ramPen * $cpuPen)
    if ($fps -lt 8) { $fps = 8 }
    $fg = 1
    switch ($state.fg) { '2x' { $fg = 2 } '3x' { $fg = 3 } '4x' { $fg = 4 } }
    $shown = [Math]::Min(240, $fps * $fg)
    $mode = if ($state.upscaler -eq 'off') { TL 'нативно' 'native' } else { "$($state.upscaler.ToUpper()) $($state.mode)" }
    $txt = ((TL '≈ {0} fps с FG ({1} базовых) · {2}×{3} · {4}' '≈ {0} fps with FG ({1} base) · {2}×{3} · {4}') -f $shown, $fps, $w, $h, $mode)
    return [pscustomobject]@{ base = $fps; shown = $shown; text = $txt }
}

function Update-FpsEstimate {
    $e = Get-FpsEstimate
    $el = N 'TxtFpsEst'
    if ($el) { $el.Text = (TL 'прогноз: ' 'estimate: ') + $e.text }
    $big = N 'TxtEstimate'
    if ($big) { $big.Text = (TL 'Прогноз по твоему железу: ' 'Estimate for your hardware: ') + $e.text }
}

function Update-Advice {
    $box = N 'TxtAdvice'
    if (-not $box) { return }
    $l = New-Object System.Collections.Generic.List[string]
    $prof = if ($state.profile -eq 's') { 'Series S' } else { 'Series X' }
    $l.Add((TL "Профиль: $prof, $($state.fps) fps, бюджет $($state.budget) MB" "Profile: $prof, $($state.fps) fps, budget $($state.budget) MB"))
    if ($state.vram -le 8) {
        $l.Add((TL '• 8 ГБ VRAM: держи бюджет стриминга ≤ 3800 и текстуры «−1». Это убирает подгрузки и мыло на ходу.' '• 8 GB VRAM: keep stream budget ≤ 3800 and textures at −1. This removes streaming stutter.'))
        $l.Add((TL '• DLSS Quality обычно выгоднее FSR по картинке; Performance — если не хватает 10–15 fps.' '• DLSS Quality usually looks better than FSR; Performance if you are 10–15 fps short.'))
    } elseif ($state.vram -le 12) {
        $l.Add((TL '• 12 ГБ хватает на бюджет 5000 и полные текстуры. Апскейлер оставь на Quality — картинка чище.' '• 12 GB is enough for a 5000 budget and full textures. Keep the upscaler at Quality.'))
    } else {
        $l.Add((TL '• 16+ ГБ: можно 6200 MB, Quality и FG 3x — запас по памяти большой.' '• 16+ GB: 6200 MB, Quality and FG 3x are fine — plenty of headroom.'))
    }
    if ($script:Sys.ram -le 16) {
        $l.Add((TL '• ОЗУ 16 ГБ: браузер с десятком вкладок забирает 1–3 ГБ. Перед игрой закрой его — это самый дешёвый прирост.' '• 16 GB RAM: a browser with ten tabs takes 1–3 GB. Close it before playing — the cheapest win.'))
    }
    $pressure = Get-ProcessPressure
    if ($pressure.count -gt 0) {
        $l.Add(((TL '• Сейчас в фоне {0} процессов на {1:N1} ГБ — открой «Память» и закрой лишние.' '• Right now {0} processes hold {1:N1} GB — open “Memory” and close the extra ones.') -f $pressure.count, ($pressure.totalMb / 1024)))
    }
    $ov = @(Get-OverlayHits | Where-Object { $_.hits.Count -gt 0 })
    if ($ov.Count -gt 0) {
        $names = ($ov | ForEach-Object { $_.def.label }) -join ', '
        $l.Add(((TL '• Запущены оверлеи: {0}. Кнопка «Оверлеи» выключит их за один клик (2–20% fps).' '• Overlays running: {0}. The “Overlays” button disables them in one click (2–20% fps).') -f $names))
    }
    if ($script:Sys.free -lt 15) {
        $l.Add(((TL '• Свободно {0} ГБ — игре нужен запас на кэш шейдеров. Освободи хотя бы 20 ГБ.' '• {0} GB free — the game needs room for the shader cache. Free at least 20 GB.') -f $script:Sys.free))
    }
    if ($script:Sys.screen -match '^(\d+)x(\d+)$' -and [int]$Matches[1] -ge 2560) {
        $l.Add((TL '• Монитор 2560×1600: рендерь в 1920×1080 с DLSS Quality и масштабируй — разницы почти нет, а fps выше на 20–30%.' '• 2560×1600 screen: render at 1920×1080 with DLSS Quality and upscale — barely any difference, 20–30% more fps.'))
    }
    $l.Add('')
    $l.Add((TL 'Для «красиво»: QUALITY-пресет, DLSS Quality, FG 2x, бюджет 5000.' 'For “pretty”: QUALITY preset, DLSS Quality, FG 2x, budget 5000.'))
    $l.Add((TL 'Для «плавно»: MAX FPS, DLSS Performance, FG 3x, бюджет 3000 и текстуры −1.' 'For “smooth”: MAX FPS, DLSS Performance, FG 3x, budget 3000 and textures −1.'))
    $box.Text = ($l -join "`r`n")
}

# ---- owner statistics (public GitHub counters only) --------------------
$script:Repository = 'sunsetcomp/LarpX'
$script:OwnerUser = 'vasil_udzus1i'
$script:OwnerPc = 'DESKTOP'

function Test-OwnerMode {
    if ($script:OwnerMode) { return $true }
    if ($env:USERNAME -eq $script:OwnerUser) {
        $script:OwnerMode = $true
        return $true
    }
    return $false
}

$script:StatsFetch = {
    param([string]$Base)
    $hdr = @{ 'User-Agent' = ('LarpX/' + $script:Ver); 'Accept' = 'application/vnd.github+json' }
    try {
        $rel = Invoke-RestMethod -Uri ("$Base/releases") -Headers $hdr -TimeoutSec 20
    } catch {
        $code = 0
        try { $code = [int]$_.Exception.Response.StatusCode.value__ } catch {}
        [pscustomobject]@{ ok = $false; code = $code } | ConvertTo-Json -Compress
        return
    }
    $rows = @()
    foreach ($r in $rel) {
        $assets = @()
        $cnt = 0
        foreach ($a in $r.assets) {
            $assets += [pscustomobject]@{ name = [string]$a.name; mb = [math]::Round($a.size / 1MB, 1); count = [int]$a.download_count }
            $cnt += [int]$a.download_count
        }
        $rows += [pscustomobject]@{ tag = [string]$r.tag_name; count = $cnt; when = [string]$r.published_at; assets = $assets }
    }
    $stars = -1; $forks = -1; $issues = -1
    try {
        $repo = Invoke-RestMethod -Uri $Base -Headers $hdr -TimeoutSec 15
        $stars = [int]$repo.stargazers_count
        $forks = [int]$repo.forks_count
        $issues = [int]$repo.open_issues_count
    } catch {}
    [pscustomobject]@{ ok = $true; rows = $rows; stars = $stars; forks = $forks; issues = $issues } | ConvertTo-Json -Depth 6 -Compress
}

function Format-StatsText($data) {
    $l = New-Object System.Collections.Generic.List[string]
    $verLine = ('LarpX {0} · ' + (TL 'ветка' 'branch') + ' {1}') -f $script:Ver, $script:Repository
    $l.Add($verLine)
    $l.Add('')
    $total = 0
    foreach ($r in $data.rows) {
        $total += [int]$r.count
        $when = ''
        if ($r.when) { try { $when = ([datetime]$r.when).ToLocalTime().ToString('yyyy-MM-dd HH:mm') } catch {} }
        $l.Add(("{0,-12} {1,8} {2,10}  {3}" -f $r.tag, $r.count, (TL 'скачиваний' 'downloads'), $when))
        foreach ($a in $r.assets) {
            $l.Add(("             └ {0} · {1:N1} MB · {2}" -f $a.name, $a.mb, $a.count))
        }
    }
    $l.Add('')
    $l.Add(((TL 'Всего скачиваний: {0}' 'Total downloads: {0}') -f $total))
    if ([int]$data.stars -ge 0) {
        $l.Add(((TL 'Звёзд: {0} · форков: {1} · открытых issues: {2}' 'Stars: {0} · forks: {1} · open issues: {2}') -f $data.stars, $data.forks, $data.issues))
    }
    $l.Add('')
    $localLine = (TL 'Локально: сессий игры — {0}, средний fps последней — {1}' 'Local: game sessions — {0}, last average fps — {1}') -f (Get-SessionCount), (Get-LastFps)
    $l.Add($localLine)
    $script:StatsTotal = [int]$total
    $script:StatsAt = Get-Date
    return ($l -join "`r`n")
}

function Save-SessionRecord {
    if ($script:SessionSaved -or -not $script:SessionStart) { return }
    try {
        $secs = [int]((Get-Date) - $script:SessionStart).TotalSeconds
        if ($secs -lt 5) { return }
        $avg = ''
        try {
            if ($script:fpsHistory -and $script:fpsHistory.Count -gt 0) {
                $avg = '{0:N1}' -f (($script:fpsHistory | Measure-Object -Average).Average)
            }
        } catch {}
        $csv = Join-Path $LogDir 'sessions.csv'
        if (-not (Test-Path $csv)) { 'date,durationSec,avgFps,runner' | Set-Content $csv -Encoding UTF8 }
        ('{0},{1},{2},{3}' -f $script:SessionStart.ToString('s'), $secs, $avg, $script:SessionRunner) | Add-Content $csv -Encoding UTF8
    } catch {} finally { $script:SessionSaved = $true }
}

function Get-LocalStatsText {
    $lines = New-Object System.Collections.Generic.List[string]
    $sessions = 0; $last = ''
    try {
        $f = Join-Path $LogDir 'sessions.log'
        if (Test-Path $f) {
            $rows = @(Get-Content -LiteralPath $f -Encoding UTF8 | Where-Object { $_ })
            $sessions = $rows.Count
            if ($sessions -gt 0) { $last = [string]$rows[-1] }
        }
    } catch {}
    $minutes = 0; $avgFps = ''; $bestFps = ''; $runners = @{}
    try {
        $csv = Join-Path $LogDir 'sessions.csv'
        if (Test-Path $csv) {
            $rows = @(Import-Csv -LiteralPath $csv)
            $secs = 0; $fps = @()
            foreach ($r in $rows) {
                $secs += [int]$r.durationSec
                if ($r.avgFps) {
                    $v = [double]($r.avgFps -replace ',', '.')
                    if ($v -gt 0) { $fps += $v }
                }
                if ($r.runner) { $runners[$r.runner] = 1 + [int]$runners[$r.runner] }
            }
            $minutes = [math]::Round($secs / 60)
            if ($fps.Count -gt 0) {
                $avgFps = '{0:N1}' -f (($fps | Measure-Object -Average).Average)
                $bestFps = '{0:N1}' -f (($fps | Measure-Object -Maximum).Maximum)
            }
        }
    } catch {}
    $errors = 0; $lastError = ''
    try {
        if ($PlayLog -and (Test-Path -LiteralPath $PlayLog)) {
            $bad = @(Select-String -LiteralPath $PlayLog -SimpleMatch 'Error:' -Encoding UTF8 -ErrorAction SilentlyContinue)
            $errors = $bad.Count
            if ($errors -gt 0) { $lastError = ([string]$bad[-1].Line).Trim() }
        }
    } catch {}
    $lines.Add((TL '— Локальная статистика —' '— Local statistics —'))
    $lines.Add(((TL 'Сессий: {0} · последняя: {1}' 'Sessions: {0} · last: {1}') -f $sessions, $(if ($last) { $last } else { '—' })))
    $lines.Add(((TL 'Наиграно: {0} мин · средний fps: {1} · лучший: {2}' 'Played: {0} min · average fps: {1} · best: {2}') -f $minutes, $(if ($avgFps) { $avgFps } else { '—' }), $(if ($bestFps) { $bestFps } else { '—' })))
    if ($runners.Count -gt 0) {
        $top = ($runners.GetEnumerator() | Sort-Object Value -Descending | ForEach-Object { "$($_.Key) ×$($_.Value)" }) -join ' · '
        $lines.Add((TL 'Запуски по раннерам: ' 'Launches by runner: ') + $top)
    }
    if ($errors -gt 0) { $lines.Add(((TL 'Ошибок в логе: {0} · последняя: {1}' 'Log errors: {0} · last: {1}') -f $errors, $lastError)) }
    else { $lines.Add((TL 'Ошибок в логе: нет' 'Log errors: none')) }
    try {
        if ($script:CacheStats -and $script:CacheStats.current -and $script:CacheStats.current.ok) {
            $lines.Add(((TL 'Кэш шейдеров: {0:N0} файлов · {1}' 'Shader cache: {0:N0} files · {1}') -f $script:CacheStats.current.files, (Format-Size ([double]$script:CacheStats.current.bytes))))
        }
    } catch {}
    try {
        $up = '—'
        if ($script:LxStarted) {
            $ts = (Get-Date) - $script:LxStarted
            $up = '{0:00}:{1:00}' -f [int]$ts.TotalHours, $ts.Minutes
        }
        $disk = ''
        try { $disk = '{0:N0} GB' -f ((Get-PSDrive C).Free / 1GB) } catch {}
        $lines.Add('')
        $lines.Add((TL '— Лаунчер —' '— Launcher —'))
        $lines.Add(((TL 'Версия: {0} · запусков: {1} · аптайм: {2}' 'Version: {0} · launches: {1} · uptime: {2}') -f $script:Version, $script:Launches, $up))
        $lines.Add(((TL 'Рантайм: {0} · профиль: {1} fps, бюджет {2} MB · диск C: {3}' 'Runtime: {0} · profile: {1} fps, budget {2} MB · disk C: {3}') -f (Split-Path $script:RT -Leaf), $state.fps, $state.budget, $disk))
        $recent = @()
        try {
            $csv = Join-Path $LogDir 'sessions.csv'
            if (Test-Path $csv) { $recent = @(Import-Csv -LiteralPath $csv | Select-Object -Last 4) }
        } catch {}
        if ($recent.Count -gt 0) {
            $lines.Add((TL 'Последние сессии:' 'Recent sessions:'))
            foreach ($r in $recent) {
                $mins = [math]::Round(([int]$r.durationSec) / 60)
                $lines.Add(((TL '  {0} · {1} мин · {2} fps · {3}' '  {0} · {1} min · {2} fps · {3}') -f $r.date, $mins, $r.avgFps, $r.runner))
            }
        }
        $crashSize = 0; $crashDate = ''
        if (Test-Path -LiteralPath $script:CrashLog) {
            $fi = Get-Item -LiteralPath $script:CrashLog -ErrorAction SilentlyContinue
            if ($fi -and $fi.Length -gt 0) { $crashSize = $fi.Length; $crashDate = $fi.LastWriteTime.ToString('dd.MM HH:mm') }
        }
        if ($crashSize -gt 0) { $lines.Add(((TL 'Краш-лог: {0:0} КБ · {1}' 'Crash log: {0:0} KB · {1}') -f ($crashSize / 1KB), $crashDate)) }
        else { $lines.Add((TL 'Краш-лог: чистый' 'Crash log: clean')) }
    } catch {}
    $lines.Add(((TL 'Раннер: {0} · игра: {1}' 'Runner: {0} · game: {1}') -f $script:SessionRunner, $(if ($GameDir) { $GameDir } else { (TL 'не найдена' 'not found') })))
    return ($lines -join "`r`n")
}

function Get-SessionCount {
    $n = 0
    try {
        $f = Join-Path $LogDir 'sessions.log'
        if (Test-Path $f) { $n = @(Get-Content $f | Where-Object { $_ }).Count }
    } catch {}
    return $n
}

function Get-LastFps {
    try {
        $v = @($script:fpsHistory)
        if ($v.Count -gt 0) { return ('{0:N1}' -f (($v | Measure-Object -Average).Average)) }
    } catch {}
    return '—'
}

# ---- session monitor (autonomous sampling while the game runs) ---------
$script:MonitorPath = Join-Path $Root 'monitor.ps1'
$script:MonitorBody = @'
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

'@

function Ensure-MonitorScript {
    $need = $true
    if (Test-Path $script:MonitorPath) {
        try {
            $txt = [IO.File]::ReadAllText($script:MonitorPath)
            if ($txt -match '# v3') { $need = $false }
        } catch { $need = $true }
    }
    if ($need) {
        [IO.File]::WriteAllText($script:MonitorPath, $script:MonitorBody, (New-Object Text.UTF8Encoding($true)))
    }
}

function Start-SessionMonitor {
    try {
        if (-not $script:proc) { return }
        Ensure-MonitorScript
        New-Item -ItemType Directory -Force $LogDir | Out-Null
        $out = Join-Path $LogDir ('monitor-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.csv')
        $script:MonitorOut = $out
        $script:MonitorProc = Start-Process -FilePath 'powershell.exe' -ArgumentList @(
            '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden',
            '-File', ('"' + $script:MonitorPath + '"'),
            '-GamePid', "$($script:proc.Id)", '-OutFile', ('"' + $out + '"')
        ) -PassThru -WindowStyle Hidden
        Add-Content -Path (Join-Path $LogDir 'sessions.log') -Value ((Get-Date).ToString('s')) -Encoding UTF8
    } catch {}
}

function Stop-SessionMonitor {
    try { if ($script:MonitorProc -and -not $script:MonitorProc.HasExited) { $script:MonitorProc.Kill() } } catch {}
    $script:MonitorProc = $null
}

function Get-MonitorLast {
    $f = $script:MonitorOut
    if (-not $f -or -not (Test-Path -LiteralPath $f)) { return $null }
    try {
        $line = Get-Content -LiteralPath $f -Tail 1 -Encoding UTF8
        if (-not $line) { return $null }
        $h = @{}
        $head = 'ts,ram_free_mb,vram_used_mb,gpu_util,gpu_temp_c,gpu_power_w,gpu_clock_mhz,gpu_mem_clock_mhz,gpu_fan_pct,cpu_load,cpu_temp_c,cpu_clock_mhz,top_name,top_ws_mb'
        if ($line -eq $head) { return $null }
        $cols = $head -split ','
        $vals = $line -split ','
        for ($i = 0; $i -lt $cols.Count -and $i -lt $vals.Count; $i++) { $h[$cols[$i]] = $vals[$i] }
        return $h
    } catch { return $null }
}

function Get-SessionReport {
    $files = @(Get-ChildItem $LogDir -Filter 'monitor-*.csv' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)
    if ($files.Count -eq 0) { return $null }
    $rows = @()
    try { $rows = @(Import-Csv $files[0].FullName) } catch {}
    if ($rows.Count -lt 3) { return $null }
    $minRam = 999999; $maxVram = 0; $maxCpu = 0; $maxGpu = 0; $maxTemp = 0; $maxCpuTemp = 0
    $sumUtil = 0; $nUtil = 0; $topName = ''; $topWs = 0
    foreach ($r in $rows) {
        if ($r.ram_free_mb -match '^\d+$') { $rf = [int]$r.ram_free_mb; if ($rf -lt $minRam) { $minRam = $rf } }
        if ($r.vram_used_mb -match '^\d+$') { $vm = [int]$r.vram_used_mb; if ($vm -gt $maxVram) { $maxVram = $vm } }
        if ($r.cpu_load -match '^\d+$') { $cu = [int]$r.cpu_load; if ($cu -gt $maxCpu) { $maxCpu = $cu } }
        if ($r.gpu_util -match '^\d+$') { $gu = [int]$r.gpu_util; $sumUtil += $gu; $nUtil++; if ($gu -gt $maxGpu) { $maxGpu = $gu } }
        if ($r.gpu_temp_c -match '^\d+$') { $gt = [int]$r.gpu_temp_c; if ($gt -gt $maxTemp) { $maxTemp = $gt } }
        if ($r.cpu_temp_c -match '^\d+(\.\d+)?$') { $ct = [double]$r.cpu_temp_c; if ($ct -gt $maxCpuTemp) { $maxCpuTemp = $ct } }
        if ($r.top_ws_mb -match '^\d+$' -and [int]$r.top_ws_mb -gt $topWs) { $topWs = [int]$r.top_ws_mb; $topName = [string]$r.top_name }
    }
    $avgUtil = if ($nUtil -gt 0) { [math]::Round($sumUtil / $nUtil) } else { 0 }
    return [pscustomobject]@{
        file = $files[0].FullName
        samples = $rows.Count
        minRamMb = $minRam
        maxVramMb = $maxVram
        maxCpu = $maxCpu
        avgGpu = $avgUtil
        maxGpu = $maxGpu
        maxGpuTemp = $maxTemp
        maxCpuTemp = $maxCpuTemp
        topName = $topName
        topWsMb = $topWs
    }
}

function Write-SessionReport {
    if ($script:SessionReported) { return }
    try {
        $s = Get-SessionReport
        if (-not $s) { return }
        $script:SessionReported = $true
        $dir = Join-Path $LogDir 'reports'
        New-Item -ItemType Directory -Force $dir | Out-Null
        $fps = ''
        try {
            $tail = @(Read-LogTail $PlayLog 400)
            $vals = @()
            foreach ($ln in $tail) {
                if ($ln -match '(\d+(?:[.,]\d+)?)\s*fps,\s*(\d+(?:[.,]\d+)?)\s*ms/frame') { $vals += [double]($Matches[1] -replace ',', '.') }
            }
            if ($vals.Count -gt 0) {
                $avg = [math]::Round(($vals | Measure-Object -Average).Average, 1)
                $min = ($vals | Measure-Object -Minimum).Minimum
                $fps = "$avg fps avg, $min fps min"
            }
        } catch {}
        $name = 'session-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.md'
        $path = Join-Path $dir $name
        $lines = @(
            '# LarpX session report',
            '',
            "version: $($script:Version)",
            "when: $((Get-Date).ToString('s'))",
            "runner: $(Split-Path $RT -Leaf)",
            "fps: $fps",
            "samples: $($s.samples)",
            "ram free, min: $($s.minRamMb) MB",
            "vram peak: $($s.maxVramMb) MB",
            "gpu load: avg $($s.avgGpu)%, peak $($s.maxGpu)%",
            "gpu temp, peak: $($s.maxGpuTemp) C",
            "cpu load, peak: $($s.maxCpu)%",
            "cpu temp, peak: $($s.maxCpuTemp) C",
            "top process: $($s.topName) ($($s.topWsMb) MB)",
            "raw csv: $(Split-Path $s.file -Leaf)"
        )
        [IO.File]::WriteAllText($path, ($lines -join "`r`n"), (New-Object Text.UTF8Encoding($true)))
    } catch {}
}

function Get-SessionDiagnosis {
    $l = New-Object System.Collections.Generic.List[string]
    $files = @(Get-ChildItem $LogDir -Filter 'monitor-*.csv' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)
    if ($files.Count -eq 0) { return $null }
    $rows = @()
    try { $rows = @(Import-Csv $files[0].FullName) } catch {}
    if ($rows.Count -lt 10) { return $null }
    $minRam = 999999; $maxVram = 0; $maxCpu = 0; $topName = ''; $topWs = 0; $lowRamHits = 0
    $maxTemp = 0; $maxCpuTemp = 0; $maxGpu = 0
    foreach ($r in $rows) {
        $rf = [int]$r.ram_free_mb
        if ($rf -lt $minRam) { $minRam = $rf }
        if ($rf -lt 900) { $lowRamHits++ }
        $vm = [int]$r.vram_used_mb
        if ($vm -gt $maxVram) { $maxVram = $vm }
        $cu = [int]$r.cpu_load
        if ($cu -gt $maxCpu) { $maxCpu = $cu }
        if ([int]$r.top_ws_mb -gt $topWs) { $topWs = [int]$r.top_ws_mb; $topName = [string]$r.top_name }
        if ($r.gpu_temp_c -match '^\d+$') { $gt = [int]$r.gpu_temp_c; if ($gt -gt $maxTemp) { $maxTemp = $gt } }
        if ($r.cpu_temp_c -match '^\d+(\.\d+)?$') { $ct = [double]$r.cpu_temp_c; if ($ct -gt $maxCpuTemp) { $maxCpuTemp = $ct } }
        if ($r.gpu_util -match '^\d+$') { $gu = [int]$r.gpu_util; if ($gu -gt $maxGpu) { $maxGpu = $gu } }
    }
    $vramTotal = [int]$state.vram * 1024
    $found = $false
    if ($minRam -lt 1200) {
        $found = $true
        $l.Add(((TL '• Мало свободной ОЗУ: минимум {0:N0} МБ. Браузер и мессенджеры вытесняют игру в файл подкачки.' '• Low free RAM: minimum {0:N0} MB. Browsers and messengers push the game into the page file.') -f $minRam))
    }
    if ($vramTotal -gt 0 -and $maxVram -gt ($vramTotal * 0.94)) {
        $found = $true
        $l.Add(((TL '• VRAM заполнена на {0:N0} из {1:N0} МБ — снизь бюджет стриминга и текстуры на шаг.' '• VRAM filled to {0:N0} of {1:N0} MB — drop the stream budget and textures one step.') -f $maxVram, $vramTotal))
    }
    if ($maxCpu -ge 92) {
        $found = $true
        $l.Add(((TL '• CPU загружался до {0}% — проверь фоновые процессы и план питания.' '• CPU peaked at {0}% — check background processes and the power plan.') -f $maxCpu))
    }
    if ($topName -and $topWs -gt 1800 -and $topName -notmatch 'larp|game_scarlett') {
        $found = $true
        $l.Add(((TL '• В фоне работал {0} и держал {1:N1} ГБ — закрой его перед запуском.' '• {0} ran in the background and held {1:N1} GB — close it before launching.') -f $topName, ($topWs / 1024)))
    }
    if (-not $found) {
        $l.Add((TL '• Просадок по памяти и CPU не зафиксировано — система отработала ровно.' '• No memory or CPU drops detected — the system held up fine.'))
    }
    if ($maxTemp -ge 84) {
        $l.Add(((TL '• GPU грелась до {0} °C — подними вентиляторы или опусти лимит кадров.' '• GPU peaked at {0} °C — raise the fans or lower the frame cap.') -f $maxTemp))
    }
    if ($maxCpuTemp -ge 90) {
        $l.Add(((TL '• CPU грелся до {0} °C — проверь охлаждение и план питания.' '• CPU peaked at {0} °C — check cooling and the power plan.') -f [math]::Round($maxCpuTemp, 1)))
    }
    $peak = (TL 'Пик: GPU {0}% · {1} °C · VRAM {2:N0} МБ · ОЗУ свободно {3:N0} МБ' 'Peak: GPU {0}% · {1} °C · VRAM {2:N0} MB · RAM free {3:N0} MB') -f $maxGpu, $maxTemp, $maxVram, $minRam
    $l.Add($peak)
    $samplesLine = (TL 'Замеров: {0}, файл {1}' 'Samples: {0}, file {1}') -f $rows.Count, (Split-Path $files[0].FullName -Leaf)
    $l.Add($samplesLine)
    return ($l -join "`r`n")
}

function Update-Diagnosis {
    try {
        $txt = Get-SessionDiagnosis
        if (-not $txt) { return }
        $card = N 'DiagCard'
        $el = N 'TxtDiag'
        if ($el) { $el.Text = $txt }
        if ($card) { $card.Visibility = 'Visible' }
    } catch {}
}

# ---- crash diagnosis ----------------------------------------------------
$script:CrashCause = ''
function Get-CrashLine {
    param($lines, $patterns)
    foreach ($l in $lines) {
        $ll = ([string]$l).ToLowerInvariant()
        foreach ($pat in $patterns) { if ($ll -match $pat) { return [string]$l } }
    }
    return $null
}
function Get-CrashDiagnosis {
    $files = New-Object System.Collections.Generic.List[string]
    foreach ($f in @($script:CrashLog, $script:ErrLog)) { if ($f) { [void]$files.Add($f) } }
    try {
        if ($script:ProfileDir) {
            $c = Join-Path $script:ProfileDir 'crashes.log'
            if (Test-Path -LiteralPath $c) { [void]$files.Add($c) }
        }
    } catch {}
    $lines = New-Object System.Collections.Generic.List[string]
    foreach ($f in $files) {
        if (-not $f -or -not (Test-Path -LiteralPath $f)) { continue }
        try {
            foreach ($l in @(Get-Content -LiteralPath $f -Tail 200 -ErrorAction Stop)) {
                if ($l -and $l.Trim()) { [void]$lines.Add([string]$l) }
            }
        } catch {}
    }
    if ($lines.Count -eq 0) { return $null }
    $mark = '(?i)(error|err:|failed|failure|panic|fatal|exception|crash|aborted|denied|not found|cannot|unable|os error)'
    $errs = @($lines | Where-Object {
        $l = [string]$_
        if ($l -match '(?i)\bWARN(ING)?\b' -and $l -notmatch '(?i)\b(ERROR|CRITICAL|FATAL|PANIC)\b') { return $false }
        return ($l -match $mark)
    })
    if ($errs.Count -eq 0) { return $null }

    $vram  = Get-CrashLine $errs @('out of memory','device_removed','0x887a0005','vk_error_out_of_device_memory','failed to allocate','allocation failed','memory budget')
    $dll   = Get-CrashLine $errs @('0xc0000135','dll not found','cannot find.*\.dll','\.dll.*not found','entry point','module not found','vcruntime','msvcp140','nvngx','d3d12\.dll','dxgi\.dll','sl\.interposer','os error 126','не найден указанный модуль')
    $drv   = Get-CrashLine $errs @('tdr','device hung','0x887a0006','0x887a0007','display driver','driver.*(crash|reset|timeout)')
    $cache = Get-CrashLine $errs @('os error 183','junction','shader cache','pipeline.*(fail|error)','cache.*(fail|error|open)','0x80070003')
    $disk  = Get-CrashLine $errs @('os error 2\b','os error 3\b','no such file','path not found','cannot find the path')
    $ovl   = Get-CrashLine $errs @('rtss','rivatuner','overlay.*(hook|inject)','afterburner','mangohud','discord overlay','gfe.*overlay','0xc0000142')

    $heat = $null
    try {
        $mf = @(Get-ChildItem $LogDir -Filter 'monitor-*.csv' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1)
        if ($mf.Count -gt 0) {
            $gtMax = 0; $ctMax = 0
            foreach ($r in @(Get-Content -LiteralPath $mf[0].FullName -Tail 240 -Encoding UTF8)) {
                $p = ([string]$r).Split(',')
                if ($p.Count -ge 11) {
                    $a = 0; if ([int]::TryParse($p[4], [ref]$a) -and $a -gt $gtMax) { $gtMax = $a }
                    $b = 0; if ([int]::TryParse($p[10], [ref]$b) -and $b -gt $ctMax) { $ctMax = $b }
                }
            }
            if ($gtMax -ge 86) { $heat = ('GPU ' + $gtMax + ' °C') }
            elseif ($ctMax -ge 95) { $heat = ('CPU ' + $ctMax + ' °C') }
        }
    } catch {}

    $missing = $null
    try {
        $t = Get-TitlePath
        if (-not $t -or -not (Test-Path -LiteralPath $t)) {
            $missing = TL 'game_scarlett_master.exe не найден в папке игры' 'game_scarlett_master.exe is missing from the game folder'
        } else {
            $b = Join-Path $RT 'bin'
            if (Test-Path -LiteralPath $b) {
                $need = @(Get-ChildItem -LiteralPath $b -Filter '*.dll' -File -ErrorAction SilentlyContinue | Where-Object { $_.Length -lt 1024 })
                if ($need.Count -gt 0) { $missing = (TL 'подозрительные (пустые) DLL в bin: ' 'suspicious (empty) DLLs in bin: ') + (($need | ForEach-Object { $_.Name }) -join ', ') }
            }
        }
    } catch {}

    if ($vram) { $cause = 'vram'; $line = $vram }
    elseif ($missing) { $cause = 'files'; $line = $missing }
    elseif ($heat) { $cause = 'heat'; $line = $heat + ' — ' + (TL 'перегрев во время сессии' 'overheated during the session') }
    elseif ($dll) { $cause = 'dll'; $line = $dll }
    elseif ($drv) { $cause = 'driver'; $line = $drv }
    elseif ($ovl) { $cause = 'overlay'; $line = $ovl }
    elseif ($cache) { $cause = 'cache'; $line = $cache }
    elseif ($disk) { $cause = 'disk'; $line = $disk }
    else { $cause = 'unknown'; $line = $errs[$errs.Count - 1] }

    if ($line.Length -gt 220) { $line = $line.Substring(0, 220) + '…' }
    switch ($cause) {
        'vram'   { $title = TL 'Похоже на нехватку видеопамяти — игра выгрузила GPU-устройство.' 'Looks like VRAM ran out — the game lost the GPU device.'; $action = TL 'Снизить настройки: MAX FPS, бюджет 2200, DLSS performance' 'Lower settings: MAX FPS, 2200 MB budget, DLSS performance' }
        'dll'    { $title = TL 'Не хватает DLL или компонента рядом с игрой/раннером.' 'A DLL or component next to the game/runner is missing.'; $action = TL 'Открыть папку bin раннера' 'Open the runner bin folder' }
        'driver' { $title = TL 'Похоже на сбой драйвера (TDR / device hung).' 'Looks like a driver reset (TDR / device hung).'; $action = TL 'Отключить оверлеи и проверить драйвер' 'Disable overlays and check the driver' }
        'cache'  { $title = TL 'Похоже на битый кэш шейдеров или пайплайнов.' 'Looks like a broken shader/pipeline cache.'; $action = TL 'Пересоздать папки кэша и открыть панель шейдеров' 'Recreate cache folders and open the shader panel' }
        'disk'   { $title = TL 'Игра не нашла файл — проверь пути и папку игры.' 'The game could not find a file — check paths and the game folder.'; $action = TL 'Починить пути раннера и папку игры' 'Repair runner paths and the game folder' }
        'files'  { $title = TL 'Файлы игры или раннера не на месте — игра не может их прочитать.' 'Game or runner files are missing — the game cannot read them.'; $action = TL 'Открыть проверку целостности' 'Open the integrity check' }
        'heat'   { $title = TL 'Перегрев: температура дошла до предела, драйвер сбросил устройство.' 'Overheating: the temperature hit the limit and the driver reset the device.'; $action = TL 'Открыть оверлей и снизить настройки' 'Open the overlay and lower settings' }
        'overlay'{ $title = TL 'Конфликт со сторонним оверлеем (RTSS/Afterburner/Discord).' 'Conflict with a third-party overlay (RTSS/Afterburner/Discord).'; $action = TL 'Отключить оверлеи и запустить снова' 'Disable overlays and launch again' }
        default  { $title = TL 'В логе есть ошибка, но причина не распознана — отправь отчёт автору.' 'The log has an error, but the cause is not recognised — send a report.'; $action = TL 'Открыть краш-лог' 'Open the crash log' }
    }
    return [pscustomobject]@{ cause = $cause; title = $title; line = $line; text = ($title + [Environment]::NewLine + (TL 'Лог: ' 'Log: ') + $line); action = $action }
}
function Show-CrashDiagnosis {
    try {
        $d = Get-CrashDiagnosis
        if (-not $d) { return }
        $el = N 'TxtDiag'; $card = N 'DiagCard'; $btn = N 'BtnFixCrash'
        if ($el) { $el.Text = $d.text }
        if ($card) { $card.Visibility = 'Visible' }
        if ($btn) { $btn.Visibility = 'Visible'; $btn.ToolTip = $d.action }
        $script:CrashCause = $d.cause
    } catch {}
}
function Invoke-CrashFix {
    try {
        $d = Get-CrashDiagnosis
        if (-not $d) { return }
        switch ($d.cause) {
            'vram' {
                Apply-Quick 'speed'
                try { Sync-UI } catch {}
                Notice 'LarpX' (TL 'Снижены настройки: MAX FPS, бюджет 2200 MB, DLSS performance. Перезапусти игру.' 'Settings lowered: MAX FPS, 2200 MB budget, DLSS performance. Restart the game.') 'Info'
            }
            'cache' {
                try { Repair-RuntimeDirs $RT } catch {}
                try { Show-Shaders } catch {}
                Notice 'LarpX' (TL 'Кэш проверен и пересоздан. Если не помогло — импортируй шейдеры из Larp.' 'Cache checked and recreated. If it did not help, import shaders from Larp.') 'Info'
            }
            'dll' {
                $bin = Join-Path $RT 'bin'
                if (Test-Path -LiteralPath $bin) { Start-Process explorer.exe $bin }
                Notice 'LarpX' (TL 'Открыл bin раннера. Сверь DLL с рабочей папкой Larp и переустанови раннер, если файла нет.' 'Opened the runner bin. Compare the DLLs with a working Larp folder and reinstall the runner if a file is missing.') 'Warning'
            }
            'driver' {
                try { Invoke-Button 'RailOv' } catch {}
                Notice 'LarpX' (TL 'Проверь драйвер NVIDIA: переустанови с чистой установкой и отключи оверлеи.' 'Check the NVIDIA driver: clean-install it and disable overlays.') 'Warning'
            }
            'disk' {
                try { Repair-RuntimeDirs $RT } catch {}
                try { if ($GameDir -and (Test-Path -LiteralPath $GameDir)) { [void](Set-GameFolder $GameDir) } } catch {}
                Notice 'LarpX' (TL 'Пути проверены. Если игра не находится — укажи папку игры кнопкой «Папка игры…».' 'Paths checked. If the game is not found, point at it with “Game folder…”.') 'Info'
            }
            'files' {
                try { Show-Page 'service' } catch {}
                Notice 'LarpX' (TL 'Открыл обслуживание: проверь игру, DLL и junction, при проблемах нажми «Исправить».' 'Opened maintenance: check the game, DLLs and junctions, press “Fix” if needed.') 'Warning'
            }
            'heat' {
                try { if (-not $script:OverlayOn) { Toggle-GameOverlay } } catch {}
                try { Apply-Quick 'speed' } catch {}
                Notice 'LarpX' (TL 'Температуры у предела: включил оверлей и снизил настройки. Проверь охлаждение и пыль.' 'Temperatures at the limit: overlay on and settings lowered. Check cooling and dust.') 'Warning'
            }
            'overlay' {
                try { if ($script:OverlayOn) { Toggle-GameOverlay } } catch {}
                Notice 'LarpX' (TL 'Отключил свой оверлей. Закрой RTSS, MSI Afterburner и Discord overlay перед запуском.' 'Turned off our overlay. Close RTSS, MSI Afterburner and Discord overlay before launching.') 'Warning'
            }
            default { try { Invoke-Button 'BtnCrash' } catch {} }
        }
        $ui.Status.Text = (TL 'Диагностика: ' 'Diagnosis: ') + $d.title
    } catch {}
}

# ---- wiring -------------------------------------------------------------
function Show-AdvPanel {
    Show-Fade (N 'Overlay7')
    Build-ResPanel
    Update-Advice
    Update-FpsEstimate
}

$script:StatsTotal = $null
$script:StatsBase = $null
$script:StatsAt = $null
$script:StatsTimer = $null

$script:StatsJob = $null
$script:StatsPoll = $null

function Update-StatsView {
    $box = N 'TxtStats'
    if (-not $box) { return }
    if ($script:StatsJob -and $script:StatsJob.State -eq 'Running') { return }
    if ($script:StatsJob) { try { Remove-Job $script:StatsJob -Force } catch {}; $script:StatsJob = $null }
    $script:StatsJob = Start-Job -ScriptBlock $script:StatsFetch -ArgumentList ("https://api.github.com/repos/{0}" -f $script:Repository)
    if (-not $script:StatsPoll) {
        $script:StatsPoll = New-Object Windows.Threading.DispatcherTimer
        $script:StatsPoll.Interval = [TimeSpan]::FromMilliseconds(600)
        $script:StatsPoll.Add_Tick({ Complete-StatsRefresh })
    }
    $script:StatsPoll.Start()
    if (-not $script:StatsAt) { $box.Text = (TL 'Загружаю счётчики…' 'Loading counters…') + "

" + (Get-LocalStatsText) }
}

function Complete-StatsRefresh {
    if (-not $script:StatsJob) {
        if ($script:StatsPoll) { $script:StatsPoll.Stop() }
        return
    }
    if ($script:StatsJob.State -eq 'Running') { return }
    $box = N 'TxtStats'
    $when = N 'TxtStatsWhen'
    $local = Get-LocalStatsText
    try {
        if ($script:StatsJob.State -ne 'Completed') {
            if ($box) { $box.Text = (TL 'Не удалось получить счётчики GitHub — проверь интернет.' 'Could not read GitHub counters — check the connection.') + "

" + $local }
            if ($when) { $when.Text = TL 'Обновление не удалось' 'Refresh failed' }
            return
        }
        $raw = (Receive-Job $script:StatsJob -ErrorAction Stop | Out-String).Trim()
        $data = $raw | ConvertFrom-Json
        if (-not $data.ok) {
            $code = 0
            if ($data.code) { $code = [int]$data.code }
            if ($code -eq 403 -or $code -eq 429) {
                if ($box) { $box.Text = (TL 'GitHub ограничил запросы: 60 в час на IP. Счётчики вернутся после сброса, обычно в течение часа.' 'GitHub rate limit reached: 60 per hour per IP. Counters return after the reset, usually within an hour.') + "

" + $local }
                if ($when) { $when.Text = TL 'Лимит GitHub — автообновление приостановлено' 'GitHub limit — auto-refresh paused' }
                Stop-StatsTimer
            } else {
                if ($box) { $box.Text = (TL 'Не удалось получить счётчики GitHub (HTTP ' 'Could not read GitHub counters (HTTP ') + $code + ').' + "

" + $local }
                if ($when) { $when.Text = TL 'Обновление не удалось' 'Refresh failed' }
            }
            return
        }
        if ($box) { $box.Text = (Format-StatsText $data) + "

" + $local }
        if ($when) {
            if ($null -eq $script:StatsBase) { $script:StatsBase = [int]$script:StatsTotal }
            $delta = [int]$script:StatsTotal - [int]$script:StatsBase
            $when.Text = ((TL 'Обновлено {0} · всего {1} · +{2} за сеанс · автообновление каждые 5 минут' 'Updated {0} · total {1} · +{2} this session · auto-refresh every 5 minutes') -f $script:StatsAt.ToString('HH:mm:ss'), $script:StatsTotal, $delta)
        }
    } catch {
        if ($box) { $box.Text = 'stats: ' + $_.Exception.Message }
    } finally {
        try { Remove-Job $script:StatsJob -Force } catch {}
        $script:StatsJob = $null
        if ($script:StatsPoll) { $script:StatsPoll.Stop() }
    }
}
function Start-StatsTimer {
    if (-not $script:StatsTimer) {
        $script:StatsTimer = New-Object Windows.Threading.DispatcherTimer
        $script:StatsTimer.Interval = [TimeSpan]::FromSeconds(300)
        $script:StatsTimer.Add_Tick({
            $ov = N 'Overlay6'
            if (-not $ov -or $ov.Visibility -ne 'Visible') { return }
            Update-StatsView
        })
    }
    $script:StatsTimer.Start()
    Update-StatsView
}
function Stop-StatsTimer {
    if ($script:StatsTimer) { $script:StatsTimer.Stop() }
    if ($script:StatsPoll) { $script:StatsPoll.Stop() }
}

function Show-StatsPanel {
    Show-Fade (N 'Overlay6')
    Start-StatsTimer
}

$script:Sys = Get-SystemInfo
Update-SysChip
(N 'BtnBell').Opacity = if ($script:NotifyOn) { 1 } else { 0.4 }
(N 'BtnBell').Add_Click({
    $script:NotifyOn = -not $script:NotifyOn
    Save-UiSettings
    (N 'BtnBell').Opacity = if ($script:NotifyOn) { 1 } else { 0.4 }
    $ui.Status.Text = if ($script:NotifyOn) { TL 'Уведомления включены' 'Notifications on' } else { TL 'Уведомления выключены' 'Notifications off' }
    if ($script:NotifyOn) { Show-Toast 'LarpX' (TL 'Уведомления снова включены' 'Notifications are back on') 'Info' }
})
(N 'BtnCloseProc').Add_Click({ (N 'Overlay4').Visibility = 'Collapsed' })
(N 'BtnProcRefresh').Add_Click({ Update-ProcPanel })
(N 'BtnProcClose').Add_Click({ Close-SelectedProcesses })
(N 'Overlay4').Add_MouseLeftButtonDown({ param($s, $e) if ($e.OriginalSource -eq (N 'Overlay4')) { (N 'Overlay4').Visibility = 'Collapsed' } })
(N 'BtnCloseOv').Add_Click({ (N 'Overlay5').Visibility = 'Collapsed' })
(N 'BtnOvRefresh').Add_Click({ Update-OverlayPanel })
(N 'BtnOvDisable').Add_Click({ Disable-Overlays })
(N 'Overlay5').Add_MouseLeftButtonDown({ param($s, $e) if ($e.OriginalSource -eq (N 'Overlay5')) { (N 'Overlay5').Visibility = 'Collapsed' } })
(N 'BtnCloseStats').Add_Click({ (N 'Overlay6').Visibility = 'Collapsed'; Stop-StatsTimer })
(N 'BtnStatsRefresh').Add_Click({ Update-StatsView })
(N 'BtnStatsLogs').Add_Click({ try { Start-Process explorer.exe $LogDir } catch {} })
(N 'BtnStatsReport').Add_Click({ Invoke-Button 'BtnZipLogs' })
(N 'BtnStatsCopy').Add_Click({
    try {
        Set-Clipboard -Value ((N 'TxtStats').Text)
        $ui.Status.Text = TL 'Статистика скопирована' 'Stats copied'
    } catch { $ui.Status.Text = 'copy: ' + $_.Exception.Message }
})
(N 'BtnStatsCsv').Add_Click({
    try {
        $rep = Join-Path $LogDir 'reports'
        New-Item -ItemType Directory -Force $rep | Out-Null
        $out = Join-Path $rep ('sessions-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.csv')
        $src = Join-Path $LogDir 'sessions.csv'
        if (Test-Path -LiteralPath $src) {
            Copy-Item -LiteralPath $src -Destination $out -Force
        } else {
            $rows = @()
            $f = Join-Path $LogDir 'sessions.log'
            if (Test-Path -LiteralPath $f) {
                $rows = @(Get-Content -LiteralPath $f -Encoding UTF8 | Where-Object { $_ } | ForEach-Object {
                    [pscustomobject]@{ date = [string]$_; durationSec = ''; avgFps = ''; runner = '' }
                })
            }
            if ($rows.Count -eq 0) { $rows = @([pscustomobject]@{ date = ''; durationSec = ''; avgFps = ''; runner = '' }) }
            $rows | Export-Csv -LiteralPath $out -NoTypeInformation -Encoding UTF8
        }
        $ui.Status.Text = (TL 'Сессии выгружены: ' 'Sessions exported: ') + $out
        Notice 'LarpX' (TL 'CSV сессий готов' 'Sessions CSV ready') 'Info'
    } catch { $ui.Status.Text = 'csv: ' + $_.Exception.Message }
})
(N 'BtnCloseAdv').Add_Click({ (N 'Overlay7').Visibility = 'Collapsed' })
(N 'BtnAdvApply').Add_Click({ Save-Config; (N 'Overlay7').Visibility = 'Collapsed'; $ui.Status.Text = TL 'Настройки сохранены' 'Settings saved'; Play-Cue 'ok' })
(N 'Overlay7').Add_MouseLeftButtonDown({ param($s, $e) if ($e.OriginalSource -eq (N 'Overlay7')) { (N 'Overlay7').Visibility = 'Collapsed' } })

(N 'RailProc').Add_Click({ Show-ProcPanel })
(N 'RailOv').Add_Click({ (N 'Overlay5').Visibility = 'Visible'; Update-OverlayPanel })
(N 'RailAdv').Add_Click({ Show-AdvPanel })

if (Test-OwnerMode) {
    $rb = N 'RailStats'
    if ($rb) {
        $rb.Visibility = 'Visible'
        $rb.Add_Click({ Show-StatsPanel })
    }
}

Update-OverlayPanel
Update-Diagnosis
Update-FpsEstimate
Update-Advice

# VRAM guard: warn once on start when an 8 GB card is paired with hungry processes.
try {
    $pressure = Get-ProcessPressure
    if ($script:Sys.vram -gt 0 -and $script:Sys.vram -le 10 -and $pressure.totalMb -gt 2500) {
        $names = ($pressure.list | Select-Object -First 3 | ForEach-Object { $_.name }) -join ', '
        Show-Toast 'LarpX' ((TL 'На {0} ГБ VRAM в фоне занято {1:N1} ГБ ({2}). Открой «Память» — закроешь лишнее одним кликом.' '{0} GB VRAM: {1:N1} GB held by background apps ({2}). Open “Memory” to close them in one click.') -f $script:Sys.vram, ($pressure.totalMb / 1024), $names) 'Warning'
    }
    $ovOn = @(Get-OverlayHits | Where-Object { $_.hits.Count -gt 0 })
    if ($ovOn.Count -gt 0) {
        Show-Toast 'LarpX' ((TL 'Найдены оверлеи: {0} — до 20% fps. Отключить можно на вкладке «Оверлеи».' 'Overlays found: {0} — up to 20% fps. Disable them on the “Overlays” tab.') -f (($ovOn | ForEach-Object { $_.def.label }) -join ', ')) 'Warning'
    }
} catch {}

# ---- 1.8: animated Windows tuning with a dry-run safety net ------------
$script:TuneSteps = $null
$script:TuneIdx = 0
$script:TuneRegs = $null
$script:TunePlanGid = $null
$script:TuneLines = $null

function New-TuneSteps {
    $steps = New-Object System.Collections.ArrayList
    $script:TuneRegs = New-Object System.Collections.Generic.List[object]
    $script:TunePlanGid = $null

    if ((N 'ChkPower').IsChecked) {
        [void]$steps.Add([pscustomobject]@{
            label = TL 'План питания → высокая производительность' 'Power plan → high performance'
            run = {
                $script:TunePlanGid = Get-ActivePlanGid
                powercfg /setactive SCHEME_MIN 2>$null | Out-Null
                return (TL 'план питания переключён (был {0})' 'power plan switched (was {0})') -f $script:TunePlanGid
            }
        })
    }

    $regStep = {
        param($path, $name, $value, $kind, $label)
        return [pscustomobject]@{
            label = $label
            path = $path
            name = $name
            value = $value
            kind = $kind
            run = {
                param($st)
                if ($st.path -notlike 'HKCU:*') { throw (TL 'запрещённый путь: ' 'forbidden path: ') + $st.path }
                $script:TuneRegs.Add((Get-RegState $st.path $st.name))
                Set-RegState $st.path $st.name $st.value $st.kind
                return $st.label
            }
        }
    }

    if ((N 'ChkWindowsSafe').IsChecked) {
        [void]$steps.Add((& $regStep 'HKCU:\Software\Microsoft\GameBar' 'AutoGameModeEnabled' 1 'DWord' (TL 'Game Mode включён' 'Game Mode on')))
        [void]$steps.Add((& $regStep 'HKCU:\Software\Microsoft\GameBar' 'AllowAutoGameMode' 1 'DWord' (TL 'Game Mode разрешён для всех игр' 'Game Mode allowed for all games')))
        [void]$steps.Add((& $regStep 'HKCU:\System\GameConfigStore' 'GameDVR_Enabled' 0 'DWord' (TL 'Game DVR выключен' 'Game DVR off')))
        [void]$steps.Add((& $regStep 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' 'AppCaptureEnabled' 0 'DWord' (TL 'фоновая запись выключена' 'background capture off')))
        [void]$steps.Add((& $regStep 'HKCU:\Control Panel\Mouse' 'MouseSpeed' '0' 'String' (TL 'ускорение мыши выключено' 'mouse acceleration off')))
        [void]$steps.Add((& $regStep 'HKCU:\Control Panel\Mouse' 'MouseThreshold1' '0' 'String' (TL 'порог мыши 1 сброшен' 'mouse threshold 1 reset')))
        [void]$steps.Add((& $regStep 'HKCU:\Control Panel\Mouse' 'MouseThreshold2' '0' 'String' (TL 'порог мыши 2 сброшен' 'mouse threshold 2 reset')))
        $exe = Get-TitlePath
        if ($exe -and (Test-Path $exe)) {
            [void]$steps.Add((& $regStep 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences' $exe 'GpuPreference=2;' 'String' (TL 'GPU-приоритет игры: высокая производительность' 'game GPU preference: high performance')))
            [void]$steps.Add((& $regStep 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers' $exe '~ DISABLEDXMAXIMIZEDWINDOWEDMODE' 'String' (TL 'оптимизации полного экрана отключены' 'fullscreen optimizations off')))
        }
    }

    if ((N 'ChkVisualFx').IsChecked) {
        [void]$steps.Add((& $regStep 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects' 'VisualFXSetting' 2 'DWord' (TL 'визуальные эффекты: приоритет производительности' 'visual effects: performance first')))
        [void]$steps.Add((& $regStep 'HKCU:\Control Panel\Desktop' 'MenuShowDelay' '0' 'String' (TL 'задержка меню убрана' 'menu delay removed')))
        [void]$steps.Add((& $regStep 'HKCU:\Control Panel\Desktop' 'DragFullWindows' '0' 'String' (TL 'перетаскивание окон без содержимого' 'drag windows without content')))
        [void]$steps.Add((& $regStep 'HKCU:\Control Panel\Desktop\WindowMetrics' 'MinAnimate' '0' 'String' (TL 'анимация сворачивания выключена' 'minimize animation off')))
        [void]$steps.Add((& $regStep 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'TaskbarAnimations' 0 'DWord' (TL 'анимации панели задач выключены' 'taskbar animations off')))
        [void]$steps.Add((& $regStep 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'ListviewAlphaSelect' 0 'DWord' (TL 'прозрачное выделение выключено' 'translucent selection off')))
        [void]$steps.Add((& $regStep 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'ListviewShadow' 0 'DWord' (TL 'тени значков выключены' 'icon shadows off')))
        [void]$steps.Add((& $regStep 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' 'EnableTransparency' 0 'DWord' (TL 'прозрачность Windows выключена' 'Windows transparency off')))
    }

    if ((N 'ChkWinPerf').IsChecked) {
        $games = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games'
        [void]$steps.Add((& $regStep $games 'GPU Priority' 8 'DWord' (TL 'игровой приоритет GPU: 8' 'game GPU priority: 8')))
        [void]$steps.Add((& $regStep $games 'Priority' 6 'DWord' (TL 'приоритет игровых задач: 6' 'game task priority: 6')))
        [void]$steps.Add((& $regStep $games 'Scheduling Category' 'High' 'String' (TL 'категория планирования: High' 'scheduling category: High')))
        [void]$steps.Add((& $regStep $games 'SFIO Priority' 'High' 'String' (TL 'приоритет ввода-вывода: High' 'I/O priority: High')))
        [void]$steps.Add((& $regStep $games 'Background Only' 'False' 'String' (TL 'игры не считаются фоновой задачей' 'games are not a background task')))
        $gcs = 'HKCU:\System\GameConfigStore'
        [void]$steps.Add((& $regStep $gcs 'GameDVR_FSEBehaviorMode' 2 'DWord' (TL 'эксклюзивный полный экран (FSE)' 'exclusive fullscreen (FSE)')))
        [void]$steps.Add((& $regStep $gcs 'GameDVR_HonorUserFSEBehaviorMode' 1 'DWord' (TL 'уважать настройку FSE' 'honor the FSE setting')))
        [void]$steps.Add((& $regStep $gcs 'GameDVR_DXGIHonorFSEWindowsCompatible' 1 'DWord' (TL 'DXGI: полноэкранный режим без подмены' 'DXGI: no fullscreen swap')))
        [void]$steps.Add((& $regStep $gcs 'GameDVR_EFSEFeatureFlags' 0 'DWord' (TL 'флаги EFSE обнулены' 'EFSE flags cleared')))
        $gdvr = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR'
        [void]$steps.Add((& $regStep $gdvr 'GameDVR_Enabled' 0 'DWord' (TL 'Game DVR выключен' 'Game DVR off')))
        [void]$steps.Add((& $regStep $gdvr 'AppCaptureEnabled' 0 'DWord' (TL 'захват приложения выключен' 'app capture off')))
        [void]$steps.Add((& $regStep $gdvr 'HistoricalCaptureEnabled' 0 'DWord' (TL 'фоновая история захвата выключена' 'background capture history off')))
        [void]$steps.Add((& $regStep 'HKCU:\Software\Microsoft\GameBar' 'UseNexusForGameBarEnabled' 0 'DWord' (TL 'Game Bar без Nexus' 'Game Bar without Nexus')))
        [void]$steps.Add((& $regStep 'HKCU:\Software\Microsoft\GameBar' 'ShowStartupPanel' 0 'DWord' (TL 'стартовая панель Game Bar скрыта' 'Game Bar startup panel hidden')))
        [void]$steps.Add((& $regStep 'HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications' 'GlobalUserDisabled' 1 'DWord' (TL 'фоновые приложения отключены' 'background apps disabled')))
        [void]$steps.Add((& $regStep 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search' 'BackgroundAppToggle' 0 'DWord' (TL 'поиск не работает в фоне' 'search does not run in background')))
        [void]$steps.Add((& $regStep 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager' 'SilentInstalledAppsEnabled' 0 'DWord' (TL 'тихая установка приложений запрещена' 'silent app installs off')))
        [void]$steps.Add((& $regStep 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'StartupDelayInMSec' 0 'DWord' (TL 'задержка старта оболочки снята' 'shell startup delay removed')))
        $sp = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
        [void]$steps.Add((& $regStep $sp 'NetworkThrottlingIndex' 4294967295 'DWord' (TL 'сетевой троттлинг снят' 'network throttling removed')))
        [void]$steps.Add((& $regStep $sp 'SystemResponsiveness' 10 'DWord' (TL 'CPU отдан играм (10%)' 'CPU reserved for games (10%)')))
        [void]$steps.Add((& $regStep 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'DisallowShaking' 1 'DWord' (TL 'встряхивание окон (Aero Shake) выключено' 'Aero Shake off')))
        [void]$steps.Add((& $regStep 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'TaskbarDa' 0 'DWord' (TL 'виджеты панели задач выключены' 'taskbar widgets off')))
        [void]$steps.Add((& $regStep 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'TaskbarMn' 0 'DWord' (TL 'новости панели задач выключены' 'taskbar news off')))
        [void]$steps.Add((& $regStep 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'ShowSyncProviderNotifications' 0 'DWord' (TL 'уведомления синхронизации выключены' 'sync notifications off')))
        $search = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search'
        [void]$steps.Add((& $regStep $search 'BingSearchEnabled' 0 'DWord' (TL 'поиск Bing в меню Пуск выключен' 'Bing search in Start off')))
        [void]$steps.Add((& $regStep $search 'CortanaConsent' 0 'DWord' (TL 'Cortana отключена' 'Cortana off')))
        $cdm = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
        [void]$steps.Add((& $regStep $cdm 'SubscribedContent-338388Enabled' 0 'DWord' (TL 'советы Windows выключены' 'Windows tips off')))
        [void]$steps.Add((& $regStep $cdm 'SubscribedContent-338389Enabled' 0 'DWord' (TL 'рекламные предложения выключены' 'promotional offers off')))
        [void]$steps.Add((& $regStep $cdm 'SystemPaneSuggestionsEnabled' 0 'DWord' (TL 'подсказки в параметрах выключены' 'settings suggestions off')))
    }

    if ((N 'ChkLarp').IsChecked) {
        [void]$steps.Add([pscustomobject]@{
            label = TL 'Профиль LarpX и настройки игры' 'LarpX profile and game settings'
            run = {
                $p = Apply-Preset $state.vram
                $nm = if ($script:Lang -eq 'en' -and $p.nameEn) { $p.nameEn } else { $p.name }
                return ((TL 'профиль {0}: {1} fps, бюджет {2} MB, {3}/{4}' 'profile {0}: {1} fps, budget {2} MB, {3}/{4}') -f $nm, $p.fps, $p.budget, $p.upscaler.ToUpper(), $p.mode)
            }
        })
    }

    if ((N 'ChkDefender').IsChecked) {
        [void]$steps.Add([pscustomobject]@{
            label = TL 'Defender: исключение для папки игры' 'Defender: game folder exclusion'
            run = {
                Start-Process powershell.exe -Verb RunAs -ArgumentList @('-NoProfile', '-Command',
                    "Add-MpPreference -ExclusionPath '$Root'; Start-Sleep 1") | Out-Null
                return (TL 'запрошено исключение (подтверди UAC)' 'exclusion requested (confirm UAC)')
            }
        })
    }
    if ((N 'ChkNv').IsChecked) {
        [void]$steps.Add([pscustomobject]@{
            label = TL 'NVIDIA: shader heap 2048 МБ' 'NVIDIA: 2048 MB shader heap'
            run = {
                Start-Process powershell.exe -Verb RunAs -ArgumentList @('-NoProfile', '-Command',
                    "& '$LarpExe' nv-profile --mb 2048; Start-Sleep 1") | Out-Null
                return (TL 'запрошен nv-profile (подтверди UAC)' 'nv-profile requested (confirm UAC)')
            }
        })
    }
    return $steps
}

function Add-TuneLine([string]$text) {
    [void]$script:TuneLines.Add($text)
    $box = N 'TuneLog'
    if ($box) { $box.Text = ($script:TuneLines -join "`r`n"); $box.ScrollToEnd() }
}

function Stop-TuneAnimated {
    if ($script:TuneTimer) { $script:TuneTimer.Stop() }
    $script:TuneSteps = $null
    $b = N 'BtnRunTune'
    if ($b) { $b.IsEnabled = $true }
}

function Start-TuneAnimated {
    if ($script:TuneSteps) { return }
    $safety = N 'ChkWindowsSafe'
    $plan = @(New-TuneSteps)
    $script:TuneLines = New-Object System.Collections.Generic.List[string]
    if ($plan.Count -eq 0) {
        Add-TuneLine (TL 'Ничего не выбрано — поставь галочки слева.' 'Nothing selected — tick the items on the left.')
        return
    }
    $script:TuneSteps = $plan
    $script:TuneIdx = 0
    Add-TuneLine (TL 'Применяю по шагам. Все изменения пишутся в backup\windows-backup.json — в любой момент можно откатить.' 'Applying step by step. Every change is written to backup\windows-backup.json and can be rolled back.')
    Add-TuneLine ''
    $bar = N 'TuneBar'
    if ($bar) { $bar.Value = 0 }
    $b = N 'BtnRunTune'
    if ($b) { $b.IsEnabled = $false }
    if (-not $script:TuneTimer) {
        $script:TuneTimer = New-Object Windows.Threading.DispatcherTimer
        $script:TuneTimer.Interval = [TimeSpan]::FromMilliseconds(430)
        $script:TuneTimer.Add_Tick({
            if (-not $script:TuneSteps) { return }
            $total = $script:TuneSteps.Count
            if ($script:TuneIdx -ge $total) {
                New-Item -ItemType Directory -Force $script:BackupDir | Out-Null
                $backup = @{ when = (Get-Date).ToString('s'); plan = $script:TunePlanGid; reg = $script:TuneRegs }
                ([pscustomobject]$backup | ConvertTo-Json -Depth 6) | Set-Content -Path $script:BackupFile -Encoding UTF8
                Add-TuneLine ''
                Add-TuneLine (TL 'Готово. Бэкап: backup\windows-backup.json · кнопка «Откатить» вернёт прежние значения.' 'Done. Backup: backup\windows-backup.json · “Roll back” restores the previous values.')
                $bar2 = N 'TuneBar'
                if ($bar2) { $bar2.Value = 100 }
                $st = N 'TxtTuneStep'
                if ($st) { $st.Text = TL 'Готово' 'Done' }
                $ui.Status.Text = TL 'Автонастройка выполнена' 'Auto-tune finished'
                Play-Cue 'ok'
                Notice 'LarpX' (TL 'Автонастройка выполнена — можно запускать игру' 'Auto-tune finished — ready to launch') 'Info'
                Stop-TuneAnimated
                return
            }
            $step = $script:TuneSteps[$script:TuneIdx]
            $script:TuneIdx++
            $st2 = N 'TxtTuneStep'
            if ($st2) { $st2.Text = (($script:TuneIdx) -as [string]) + '/' + $total + ' · ' + $step.label }
            try {
                $res = & $step.run $step
                Add-TuneLine ('✔ ' + $step.label)
                if ($res) { Add-TuneLine ('   ' + $res) }
            } catch {
                Add-TuneLine ('✖ ' + $step.label + ': ' + $_.Exception.Message)
            }
            $bar3 = N 'TuneBar'
            if ($bar3) { $bar3.Value = [math]::Round(100.0 * $script:TuneIdx / $total) }
        })
    }
    $script:TuneTimer.Start()
}

# ---- 1.8: GTA VI trailer on the background -----------------------------
$trailerDst = Join-Path $Root 'media\trailer.mp4'
$trailerSrc = Join-Path $env:USERPROFILE 'Downloads\gta6_trailer_1920.mp4'
if (-not (Test-Path $trailerDst) -and (Test-Path $trailerSrc)) {
    try {
        New-Item -ItemType Directory -Force (Split-Path $trailerDst -Parent) | Out-Null
        Copy-Item $trailerSrc $trailerDst -Force
    } catch {}
}
if ((Test-Path $trailerDst) -and $ui.Video) {
    try {
        $ui.Video.Source = New-Object System.Uri($trailerDst)
        $ui.Video.Add_MediaEnded({ try { $ui.Video.Position = [TimeSpan]::Zero; $ui.Video.Play() } catch {} })
        $ui.VideoLayer.Visibility = 'Visible'
        (N 'BtnVideo').IsEnabled = $true
        (N 'BtnVideo').Opacity = if ($script:VideoOn) { 1 } else { 0.4 }
        if ($script:VideoOn) { $ui.Video.Play() }
    } catch {}
}


# ---- full unload -------------------------------------------------------
function Invoke-FullShutdown {
    try { if ($script:StatsTimer) { $script:StatsTimer.Stop() } } catch {}
    try { if ($script:StatsPoll) { $script:StatsPoll.Stop() } } catch {}
    try {
        if ($script:StatsJob) {
            Stop-Job $script:StatsJob -ErrorAction SilentlyContinue
            Remove-Job $script:StatsJob -Force -ErrorAction SilentlyContinue
            $script:StatsJob = $null
        }
    } catch {}
    try { Stop-SessionMonitor } catch {}
    try { Remove-Item env:LARP_PRELOAD -ErrorAction SilentlyContinue } catch {}
    try { if ($script:Tray) { $script:Tray.Visible = $false; $script:Tray.Dispose() } } catch {}
    try { Save-UiSettings } catch {}
    try { $win.Hide() } catch {}
    try { $win.Close() } catch {}
    [Environment]::Exit(0)
}

(N 'BtnQuit').Add_Click({ Invoke-FullShutdown })
(N 'BtnQuit').ToolTip = TL 'Полностью закрыть и выгрузить процессы' 'Quit and unload everything'

# ---- update check ------------------------------------------------------
function Test-LauncherUpdate {
    $hdr = @{ 'User-Agent' = ('LarpX/' + $script:Ver); Accept = 'application/vnd.github+json' }
    try {
        $rel = Invoke-RestMethod -Uri 'https://api.github.com/repos/sunsetcomp/LarpX/releases/latest' -Headers $hdr -TimeoutSec 20
        $latest = ([string]$rel.tag_name).Trim().TrimStart('v', 'V')
        $cur = $script:Ver
        $newer = $false
        try { $newer = ([version]$latest -gt [version]$cur) } catch { $newer = ($latest -ne $cur) }
        if ($newer) {
            $ui.Status.Text = ((TL 'Доступна версия {0} — открываю страницу релиза' 'Version {0} is available — opening the release page') -f $latest)
            Notice 'LarpX' ((TL 'Новая версия {0} (у тебя {1})' 'New version {0} (you have {1})') -f $latest, $cur) 'Info'
            if ($rel.html_url) { Start-Process $rel.html_url }
        } else {
            $ui.Status.Text = ((TL 'Обновлений нет: у тебя последняя {0}' 'No updates: you are on {0}') -f $cur)
            Notice 'LarpX' (TL 'У тебя последняя версия' 'You are up to date') 'Info'
        }
    } catch {
        $code = 0
        try { $code = [int]$_.Exception.Response.StatusCode.value__ } catch {}
        if ($code -eq 403 -or $code -eq 429) {
            $ui.Status.Text = TL 'GitHub ограничил запросы (60 в час на IP) — попробуй позже' 'GitHub rate limit (60 per hour per IP) — try later'
            Notice 'LarpX' (TL 'Лимит GitHub: проверка обновлений временно недоступна' 'GitHub limit: update check is temporarily unavailable') 'Warning'
        } else {
            $ui.Status.Text = (TL 'Не удалось проверить обновления: ' 'Update check failed: ') + $_.Exception.Message
            Notice 'LarpX' (TL 'Проверка обновлений не удалась' 'Update check failed') 'Warning'
        }
    }
}

(N 'BtnUpdate').Add_Click({ Test-LauncherUpdate })
# =====================================================================
# Ready-made settings.ini profiles (author: Marshall Majestic)
# =====================================================================
$script:PresetAuthor = 'Marshall Majestic'
$script:PresetTg = 'https://t.me/marshall_majestic'

$script:PresetTexts = @{
    quality = @'
[picture]
frame_generation = 4x
frame_generator = dlss
upscaler_mode = quality
reflex = on
first_person = off
upscaler_sharpening = 1
upscaler = dlss

[untested]
desired_fps = 60
directional_shadow_quality = high
global_illumination_quality = high
graphics_quality_preset = 3
lighting_quality = high
local_shadow_quality = high
mirror_quality = medium
particle_quality = high
reflection_quality = high
texture_quality = ultra
volumetrics_quality = ultra
water_quality = ultra
bvh_quality = ultra
hair_gpu_memory_budget = medium
vehicle_lod_bias = 1
vehicle_hd_count = 8
'@
    balance = @'
[picture]
frame_generation = 2x
frame_generator = dlss
upscaler_mode = quality
reflex = on
first_person = off
upscaler_sharpening = 1
upscaler = dlss

[untested]
desired_fps = 60
directional_shadow_quality = medium
global_illumination_quality = high
graphics_quality_preset = 2
lighting_quality = high
local_shadow_quality = medium
mirror_quality = low
particle_quality = high
reflection_quality = high
texture_quality = high
volumetrics_quality = high
water_quality = high
bvh_quality = high
hair_gpu_memory_budget = medium
vehicle_lod_bias = 1
vehicle_hd_count = 8
'@
    perf = @'
[picture]
frame_generation = 2x
frame_generator = dlss
upscaler_mode = performance
reflex = boost
first_person = off
upscaler_sharpening = 1
upscaler = dlss

[untested]
desired_fps = 60
directional_shadow_quality = medium
global_illumination_quality = medium
graphics_quality_preset = 1
lighting_quality = medium
local_shadow_quality = medium
mirror_quality = low
particle_quality = medium
reflection_quality = medium
texture_quality = medium
volumetrics_quality = medium
water_quality = medium
bvh_quality = medium
hair_gpu_memory_budget = low
vehicle_lod_bias = 0
vehicle_hd_count = 4
'@
}

function Get-SelectedPresetName {
    if ((N 'SegPreBalance').IsChecked) { return 'balance' }
    if ((N 'SegPrePerf').IsChecked) { return 'perf' }
    return 'quality'
}

function Get-SettingsTargets {
    $list = New-Object System.Collections.Generic.List[string]
    $roots = New-Object System.Collections.Generic.List[string]
    $roots.Add($Root)
    $parent = Split-Path $Root -Parent
    foreach ($d in (Get-ChildItem $parent -Directory -ErrorAction SilentlyContinue)) { $roots.Add($d.FullName) }
    foreach ($r in $roots) {
        $data = Join-Path $r 'data'
        if (Test-Path $data) {
            foreach ($dir in (Get-ChildItem $data -Directory -ErrorAction SilentlyContinue)) {
                $f = Join-Path $dir.FullName 'settings.ini'
                if (Test-Path $f) { $list.Add($f) }
            }
        }
        $f2 = Join-Path $r 'settings.ini'
        if (Test-Path $f2) { $list.Add($f2) }
    }
    $vodkaData = Join-Path $env:APPDATA 'app.skuza.vodka\data'
    $vodkaCfg = Join-Path $env:APPDATA 'app.skuza.vodka\launcher-config.json'
    if (Test-Path $vodkaCfg) {
        try { $vc = Get-Content $vodkaCfg -Raw -Encoding UTF8 | ConvertFrom-Json; if ($vc.paths.dataDir) { $vodkaData = [string]$vc.paths.dataDir } } catch {}
    }
    if (Test-Path $vodkaData) {
        foreach ($dir in (Get-ChildItem $vodkaData -Directory -ErrorAction SilentlyContinue)) {
            $f = Join-Path $dir.FullName 'settings.ini'
            if (Test-Path $f) { $list.Add($f) }
        }
    }
    return @($list | Select-Object -Unique)
}

function Update-PresetPanel {
    $name = Get-SelectedPresetName
    $reco = N 'TxtPresetReco'
    if ($reco) { $reco.Text = ((TL 'Рекомендуется: NVIDIA RTX 5060 · Ryzen 7 · 16 ГБ ОЗУ' 'Recommended: NVIDIA RTX 5060 · Ryzen 7 · 16 GB RAM') + ' · ' + $script:GpuShort) }
    $titles = @{ quality = (TL 'Качество — как в исходнике автора' 'Quality — the author''s original'); balance = (TL 'Баланс — текстуры на шаг ниже' 'Balance — textures one step down'); perf = (TL 'Производительность — выше fps' 'Performance — more fps') }
    $info = N 'TxtPresetInfo'
    if ($info) {
        $lines = @($script:PresetTexts[$name] -split "`r?`n" | Where-Object { $_ -and -not $_.StartsWith('[') })
        $info.Text = ($titles[$name] + "`r`n" + ($lines -join ' · '))
    }
    $found = @(Get-SettingsTargets)
    $files = N 'TxtPresetFiles'
    if ($files) {
        if ($found.Count -eq 0) {
            $files.Text = TL 'settings.ini не найден ни в LarpX, ни в соседних папках — укажи папку игры.' 'settings.ini was not found in LarpX or the neighbouring folders — set the game folder.'
        } else {
            $files.Text = ((TL 'Найдено файлов: {0}' 'Files found: {0}') -f $found.Count) + " — " + (($found | ForEach-Object { (Split-Path $_ -Leaf) + ' @ ' + ((Get-Item $_).Directory.Parent.Parent.Name) }) -join '; ')
        }
    }
}

function Apply-SettingsPreset {
    $name = Get-SelectedPresetName
    $targets = @(Get-SettingsTargets)
    $log = N 'TxtPresetLog'
    $out = New-Object System.Collections.Generic.List[string]
    if ($targets.Count -eq 0) {
        $out.Add((TL 'Нечего менять: settings.ini не найден.' 'Nothing to change: settings.ini was not found.'))
        if ($log) { $log.Text = ($out -join "`r`n") }
        return
    }
    $text = (($script:PresetTexts[$name] -split "`r?`n") -join "`r`n")
    if (-not $text.EndsWith("`r`n")) { $text += "`r`n" }
    $stamp = (Get-Date -Format 'yyyyMMdd-HHmmss')
    $bak = ((N 'ChkPresetBak').IsChecked -eq $true)
    foreach ($t in $targets) {
        try {
            if ($bak) { Copy-Item -LiteralPath $t -Destination ($t + '.bak-' + $stamp) -Force }
            [IO.File]::WriteAllText($t, $text, (New-Object Text.UTF8Encoding($false)))
            $out.Add('OK  ' + $t)
        } catch {
            $out.Add('ERR ' + $t + ' — ' + $_.Exception.Message)
        }
    }
    $out.Add('')
    $doneLine = (TL 'Готово. Профиль: {0}. Бэкапы рядом: *.bak-{1}' 'Done. Profile: {0}. Backups next to the files: *.bak-{1}') -f $name, $stamp
    $out.Add($doneLine)
    if ($log) { $log.Text = ($out -join "`r`n") }
    $ui.Status.Text = ((TL 'Применены готовые настройки: {0} файлов' 'Ready-made settings applied: {0} files') -f $targets.Count)
    Play-Cue 'ok'
    Notice 'LarpX' ((TL 'Настройки автора применены ({0} файлов)' 'Author settings applied ({0} files)') -f $targets.Count) 'Info'
    Update-PresetPanel
}

function Show-Presets {
    Show-Fade (N 'Overlay8')
    Update-PresetPanel
}

# ---- smooth overlay animation -----------------------------------------
function Show-Fade($el) {
    if (-not $el) { return }
    $el.Visibility = 'Visible'
    $el.Opacity = 0
    $anim = New-Object System.Windows.Media.Animation.DoubleAnimation 0, 1, ([TimeSpan]::FromMilliseconds(170))
    try { $el.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $anim) } catch { $el.Opacity = 1 }
}

(N 'RailPresets').Add_Click({ Show-Presets })
(N 'BtnClosePresets').Add_Click({ (N 'Overlay8').Visibility = 'Collapsed' })
(N 'Overlay8').Add_MouseLeftButtonDown({ param($s, $e) if ($e.OriginalSource -eq (N 'Overlay8')) { (N 'Overlay8').Visibility = 'Collapsed' } })
(N 'BtnPresetRefresh').Add_Click({ Update-PresetPanel })
(N 'BtnPresetApply').Add_Click({ Apply-SettingsPreset })
(N 'SegPreQuality').Add_Click({ Update-PresetPanel })
(N 'SegPreBalance').Add_Click({ Update-PresetPanel })
(N 'SegPrePerf').Add_Click({ Update-PresetPanel })
(N 'BtnTg').Add_Click({ Start-Process $script:PresetTg })
(N 'BtnTg').ToolTip = TL 'Telegram-канал автора конфигов: Marshall Majestic' 'Telegram channel of the settings author: Marshall Majestic'

# window fade-in
$win.Add_Loaded({
    try {
        $win.Opacity = 0
        $a = New-Object System.Windows.Media.Animation.DoubleAnimation 0, 1, ([TimeSpan]::FromMilliseconds(320))
        $win.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $a)
    } catch { $win.Opacity = 1 }
})


# ---- runner scan and first-run path prompt -----------------------------
$script:RunnerJob = $null
$script:RunnerTimer = $null
$script:DeepJob = $null
$script:DeepTimer = $null
if (-not $script:FoundRuntimes) { $script:FoundRuntimes = @() }

function Start-RunnerScan {
    if ($script:RunnerJob -and $script:RunnerJob.State -eq 'Running') { return }
    $ui.Status.Text = TL 'Сканирую диск на larp.exe / vodka.exe…' 'Scanning the disk for larp.exe / vodka.exe…'
    $script:RunnerJob = Start-Job -ScriptBlock {
        $names = @('larp.exe','vodka.exe')
        $roots = @()
        foreach ($d in @('C:\','D:\','E:\','F:\')) { if (Test-Path -LiteralPath $d) { $roots += $d } }
        $extra = @((Join-Path $env:USERPROFILE 'Downloads'), (Join-Path $env:USERPROFILE 'Desktop'), (Join-Path $env:USERPROFILE 'Documents'))
        foreach ($d in $roots) {
            $extra += (Join-Path $d 'Games')
            $extra += (Join-Path $d 'Program Files')
            $extra += (Join-Path $d 'Program Files (x86)')
        }
        $out = New-Object System.Collections.Generic.List[string]
        foreach ($r in $roots) {
            try { foreach ($f in (Get-ChildItem -LiteralPath $r -Recurse -File -Depth 2 -Include $names -ErrorAction SilentlyContinue)) { $out.Add($f.FullName) } } catch {}
        }
        foreach ($r in $extra) {
            if (-not (Test-Path -LiteralPath $r)) { continue }
            try { foreach ($f in (Get-ChildItem -LiteralPath $r -Recurse -File -Depth 3 -Include $names -ErrorAction SilentlyContinue)) { $out.Add($f.FullName) } } catch {}
        }
        $out | Select-Object -Unique
    }    if (-not $script:RunnerTimer) {
        $script:RunnerTimer = New-Object Windows.Threading.DispatcherTimer
        $script:RunnerTimer.Interval = [TimeSpan]::FromSeconds(2)
        $script:RunnerTimer.Add_Tick({ Complete-RunnerScan })
    }
    $script:RunnerTimer.Start()
}

function Complete-RunnerScan {
    if (-not $script:RunnerJob) { if ($script:RunnerTimer) { $script:RunnerTimer.Stop() }; return }
    if ($script:RunnerJob.State -eq 'Running') { return }
    $paths = @()
    try { $paths = @(Receive-Job $script:RunnerJob -ErrorAction SilentlyContinue) } catch {}
    try { Remove-Job $script:RunnerJob -Force -ErrorAction SilentlyContinue } catch {}
    $script:RunnerJob = $null
    if ($script:RunnerTimer) { $script:RunnerTimer.Stop() }
    $dirs = @()
    foreach ($one in $paths) {
        $d = Split-Path -Parent $one
        if ((Split-Path $d -Leaf) -ieq 'bin') { $d = Split-Path $d -Parent }
        if (-not $d) { continue }
        if (-not (Test-RunnerFolder $d)) { continue }
        if ($dirs -notcontains $d) { $dirs += $d }
    }
    $script:FoundRuntimes = $dirs
    try {
        New-Item -ItemType Directory -Force $LogDir | Out-Null
        $dirs | Set-Content (Join-Path $LogDir 'runners-found.txt') -Encoding UTF8
    } catch {}
    $ui.Status.Text = ((TL 'Найдено папок с раннерами: {0} — logs\runners-found.txt' 'Runner folders found: {0} — logs\runners-found.txt') -f $dirs.Count)
    Notice 'LarpX' ((TL 'Сканирование ПК завершено: {0} папок' 'PC scan finished: {0} folders') -f $dirs.Count) 'Info'
}

function Start-DeepRunnerScan {
    if ($script:DeepJob) { return }
    $roots = New-Object System.Collections.Generic.List[string]
    foreach ($drv in @('C:\', 'D:\', 'E:\', 'F:\', 'G:\')) { if (Test-Path -LiteralPath $drv) { $roots.Add($drv) } }
    foreach ($u in @((Join-Path $env:USERPROFILE 'Desktop'), (Join-Path $env:USERPROFILE 'Downloads'), (Join-Path $env:USERPROFILE 'Documents'))) {
        if (Test-Path -LiteralPath $u) { $roots.Add($u) }
    }
    if ($roots.Count -eq 0) { return }
    $skip = $script:ScanSkipDirs
    $script:DeepJob = Start-Job -ScriptBlock {
        param($roots, $skip, $budget, $depth)
        foreach ($root in $roots) {
            if (-not (Test-Path -LiteralPath $root)) { continue }
            $q = New-Object System.Collections.Generic.Queue[object]
            $q.Enqueue(@($root.TrimEnd('\'), 0))
            $visited = 0
            while ($q.Count -gt 0 -and $visited -lt $budget) {
                $item = $q.Dequeue()
                $dir = [string]$item[0]
                $lvl = [int]$item[1]
                $isRunner = $false
                foreach ($m in @('vodka-launcher.exe', 'vodka.exe', 'bin\launch.ps1', 'bin\larp.exe')) {
                    if ([System.IO.File]::Exists((Join-Path $dir $m))) { $isRunner = $true; break }
                }
                if ($isRunner) { $dir; continue }
                if ($lvl -ge $depth) { continue }
                try { $kids = [System.IO.Directory]::GetDirectories($dir) } catch { continue }
                foreach ($k in $kids) {
                    $visited++
                    if ($visited -gt $budget) { break }
                    $leaf = [System.IO.Path]::GetFileName($k).ToLowerInvariant()
                    if (-not $leaf) { continue }
                    if ($skip -contains $leaf) { continue }
                    $q.Enqueue(@($k, $lvl + 1))
                }
            }
        }
    } -ArgumentList $roots.ToArray(), $skip, 12000, 6
}

function Complete-DeepRunnerScan {
    if (-not $script:DeepJob) { return }
    if ($script:DeepJob.State -eq 'Running') { return }
    $dirs = @()
    try { $dirs = @(Receive-Job $script:DeepJob -ErrorAction SilentlyContinue) } catch {}
    try { Remove-Job $script:DeepJob -Force -ErrorAction SilentlyContinue } catch {}
    $script:DeepJob = $null
    $added = 0
    $known = New-Object 'System.Collections.Generic.HashSet[string]'
    foreach ($r in @($script:FoundRuntimes)) { if ($r) { [void]$known.Add(([string]$r).ToLowerInvariant()) } }
    foreach ($d in $dirs) {
        if (-not $d) { continue }
        if (-not (Test-RunnerFolder $d)) { continue }
        if ($known.Add(([string]$d).ToLowerInvariant())) { $script:FoundRuntimes += [string]$d; $added++ }
    }
    if ($added -gt 0) {
        $script:RunnerCache = $null
        try { if ((N 'Overlay9') -and (N 'Overlay9').Visibility -eq 'Visible') { Build-RunList } } catch {}
        try { Build-RunnerCards } catch {}
        Notice 'LarpX' ((TL 'Глубокий поиск: ещё {0} папок с раннерами' 'Deep scan: {0} more runner folders') -f $added) 'Info'
    }
}

(N 'BtnScan').Add_Click({ Start-RunnerScan })
(N 'BtnScan').ToolTip = TL 'Просканировать диск и найти larp.exe / vodka.exe' 'Scan the disk for larp.exe / vodka.exe'

if ($script:IsVodka) {
    $ui.LaunchText.Text = TL 'ОТКРЫТЬ VODKA LAUNCHER' 'OPEN VODKA LAUNCHER'
    (N 'BtnRuntime').ToolTip = TL 'Рантайм: VODKA запускается через vodka-launcher.exe' 'Runtime: VODKA starts via vodka-launcher.exe'
}

if (-not $GameDir -or -not (Test-Path (Get-TitlePath))) {
    $win.Add_Loaded({
        try {
            $ans = [System.Windows.MessageBox]::Show(
                (TL 'Игра не найдена. Указать папку с game_scarlett_master.exe сейчас?' 'Game not found. Pick the folder with game_scarlett_master.exe now?'),
                'LarpX', 'YesNo', 'Question')
            if ($ans -eq 'Yes') { Select-GameFolder }
        } catch {}
    })
}

$win.Add_Loaded({
    try {
        $script:DeepTimer = New-Object Windows.Threading.DispatcherTimer
        $script:DeepTimer.Interval = [TimeSpan]::FromSeconds(3)
        $script:DeepTimer.Add_Tick({ try { $script:DeepTimer.Stop() } catch {}; Start-DeepRunnerScan })
        $script:DeepTimer.Start()
    } catch {}
})

# ---- runtime picker ----------------------------------------------------
$script:SelRuntime = $RT

function Get-RuntimeKind([string]$path) {
    if (-not $path -or -not (Test-Path -LiteralPath $path)) { return 'none' }
    if (Test-LauncherFolder $path) { return 'none' }
    if (Test-Path (Join-Path $path 'vodka-launcher.exe')) { return 'vodka' }
    if (Test-Path (Join-Path $path 'vodka.exe')) { return 'vodka' }
    if (Test-Path (Join-Path $path 'bin\launch.ps1')) { return 'larp' }
    if (Test-Path (Join-Path $path 'bin\larp.exe')) { return 'direct' }
    return 'none'
}
function Format-RuntimeKind([string]$kind) {
    switch ($kind) {
        'vodka' { return 'VODKA · vodka-launcher.exe' }
        'larp' { return 'launch.ps1 · series-s/x' }
        'direct' { return 'bin\larp.exe' }
        default { return (TL 'неизвестно' 'unknown') }
    }
}
function Set-ActiveRuntime([string]$path) {
    $script:RT = $path
    Set-Variable -Name RT -Value $path -Scope Script
    $script:BinDir = Join-Path $path 'bin'
    Set-Variable -Name BinDir -Value $script:BinDir -Scope Script
    $script:IsVodka = (Get-RuntimeKind $path) -eq 'vodka'
    $script:LarpExe = if ($script:IsVodka) { Join-Path $path 'vodka.exe' } else { Join-Path $path 'bin\larp.exe' }
    $script:OptIni = Join-Path $path 'options.ini'
    if (-not (Test-Path -LiteralPath $script:OptIni)) { $script:OptIni = Join-Path $Root 'options.ini' }
    $script:DataRoot = Join-Path $path 'data'
    $script:ProfileDir = $null
    if (Test-Path -LiteralPath $script:DataRoot) {
        try { $script:ProfileDir = (Get-ChildItem -LiteralPath $script:DataRoot -Directory -ErrorAction Stop | Sort-Object Name | Select-Object -First 1).FullName } catch {}
    }
    $script:SettingsIni = if ($script:ProfileDir) { Join-Path $script:ProfileDir 'settings.ini' } else { $null }
    $script:PlayLog = if ($script:IsVodka) { Get-VodkaLog $path } else { Join-Path $path 'logs\play.log' }
    $script:ErrLog = $script:PlayLog + '.err'
    try { (N 'BtnRuntime').Content = (TL 'Рантайм: ' 'Runtime: ') + (Split-Path $path -Leaf) } catch {}
    try { $ui.Path.Text = $Root + ' · ' + (Split-Path $path -Leaf) } catch {}
    if ($script:IsVodka) {
        try {
            $ui.Log.Text = (TL 'VODKA Launcher пишет свой лог в папку раннера: RTXMFG-vodka-*.log — открой её кнопкой «📁» в VODKA.' 'VODKA Launcher writes its own log into the runner folder: RTXMFG-vodka-*.log — open it with “📁” in VODKA.')
        } catch {}
    } else {
        try {
            if ($script:PlayLog -and (Test-Path -LiteralPath $script:PlayLog)) { $ui.Log.Text = ((@(Read-LogTail $script:PlayLog 24)) -join "`r`n") }
        } catch {}
    }
    try { Load-RuntimeSettings; Sync-UI } catch {}
    Save-UiSettings
}
function Update-RunInfo {
    $t = N 'TxtRunInfo'
    if (-not $t) { return }
    $name = Split-Path $script:SelRuntime -Leaf
    switch (Get-RuntimeKind $script:SelRuntime) {
        'vodka' { $t.Text = ((TL 'VODKA ({0}): откроется vodka-launcher.exe — игру запускаешь в нём.' 'VODKA ({0}): opens vodka-launcher.exe — start the game there.') -f $name) }
        'larp' { $t.Text = ((TL 'Larp ({0}): запуск через bin\launch.ps1, настройки из options.ini.' 'Larp ({0}): started via bin\launch.ps1, settings from options.ini.') -f $name) }
        'direct' { $t.Text = ((TL 'Прямой запуск bin\larp.exe из {0}.' 'Direct launch of bin\larp.exe from {0}.') -f $name) }
        default { $t.Text = TL 'В папке нет launch.ps1, larp.exe или vodka-launcher.exe' 'No launch.ps1, larp.exe or vodka-launcher.exe in this folder' }
    }
}
function Build-RunList {
    $panel = N 'RunList'
    if (-not $panel) { return }
    $panel.Children.Clear()
    $list = @(Get-RuntimeList)
    if ($list.Count -eq 0) {
        $t0 = N 'TxtRunInfo'
        if ($t0) { $t0.Text = TL 'Раннеров не нашёл. Нажми «🔍 Найти раннеры на ПК» или укажи папку игры кнопкой «Папка игры…».' 'No runners found. Use “🔍 Find runners on PC” or point at the game folder via “Game folder…”.' }
        return
    }
    if ($list.Count -gt 0 -and ($list -notcontains $script:SelRuntime)) { $script:SelRuntime = $list[0] }
    foreach ($path in $list) {
        $rb = New-Object System.Windows.Controls.RadioButton
        try { $rb.Style = $win.FindResource('Pill') } catch {}
        $rb.GroupName = 'run'
        $rb.Content = (Split-Path $path -Leaf) + '  ·  ' + (Format-RuntimeKind (Get-RuntimeKind $path))
        $rb.Margin = New-Object System.Windows.Thickness 0,0,6,6
        $rb.Tag = $path
        $rb.IsChecked = ($path -eq $script:SelRuntime)
        $rb.Add_Checked({ param($s, $e) $script:SelRuntime = [string]$s.Tag; Update-RunInfo })
        [void]$panel.Children.Add($rb)
    }
    Update-RunInfo
}
function Show-RunPicker {
    Show-Fade (N 'Overlay9')
    Build-RunList
}

(N 'BtnCloseRun').Add_Click({ (N 'Overlay9').Visibility = 'Collapsed' })
(N 'Overlay9').Add_MouseLeftButtonDown({ param($s, $e) if ($e.OriginalSource -eq (N 'Overlay9')) { (N 'Overlay9').Visibility = 'Collapsed' } })
(N 'BtnRunSelected').Add_Click({
    try {
        $sel = $script:SelRuntime
        try {
            foreach ($c in @((N 'RunList').Children)) { if ($c -and $c.IsChecked -and $c.Tag) { $sel = [string]$c.Tag } }
        } catch {}
        if ($sel) { Set-ActiveRuntime $sel }
        (N 'Overlay9').Visibility = 'Collapsed'
        Start-Game
    } catch {
        try {
            ('[' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + '] picker: ' + $_.Exception.Message + [Environment]::NewLine + $_.ScriptStackTrace) |
                Add-Content -Path (Join-Path $Root 'last-error.log') -Encoding UTF8
        } catch {}
        try { $ui.Status.Text = (TL 'Ошибка выбора раннера: ' 'Runner selection error: ') + $_.Exception.Message } catch {}
    }
})

# ---- dashboard, pages and cards ----------------------------------------
function Get-Brush([string]$hex) { return (New-Object System.Windows.Media.BrushConverter).ConvertFromString($hex) }

function Invoke-Button([string]$name) {
    try {
        $el = N $name
        if ($el) { $el.RaiseEvent((New-Object System.Windows.RoutedEventArgs([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))) }
    } catch {}
}

function Show-Page([string]$page) {
    foreach ($o in @('Overlay', 'Overlay2', 'Overlay3', 'Overlay4', 'Overlay5', 'Overlay6', 'Overlay7', 'Overlay8', 'Overlay9', 'Overlay10', 'Overlay11', 'Overlay12', 'Overlay13')) {
        try { (N $o).Visibility = 'Collapsed' } catch {}
    }
    switch ($page) {
        'runners' { Show-RunPicker }
        'logs' { Update-LogsPage; Show-Fade (N 'Overlay10') }
        'settings' { Show-Fade (N 'Overlay2') }
        'tools' { Show-Fade (N 'Overlay11') }
        'setups' { Build-SetupsList; Build-TweaksList; Show-Fade (N 'Overlay12') }
        'service' { Show-Integrity; Show-DiskReport; Show-Fade (N 'Overlay13') }
    }
}

function Update-LogsPage {
    try {
        $raw = [string]$ui.Log.Text
        $all = @($raw -split "`r?`n")
        $lines = $all
        try {
            $q = ([string](N 'TxtLogQuery').Text).Trim()
            if ($q) { $lines = @($lines | Where-Object { $_.IndexOf($q, [StringComparison]::OrdinalIgnoreCase) -ge 0 }) }
        } catch {}
        try {
            if ([bool](N 'ChkLogErrors').IsChecked) {
                $lines = @($lines | Where-Object { $_ -match '(?i)(error|warn|fail|exception|panic|fatal|crash|denied)' })
            }
        } catch {}
        $peek = N 'LogPeek'
        if ($peek) { $peek.Text = ($lines -join "`r`n") }
        $cnt = N 'TxtLogCount'
        if ($cnt) { $cnt.Text = (TL 'Строк: {0} из {1}' 'Lines: {0} of {1}') -f $lines.Count, $all.Count }
    } catch {}
}

function Get-RunnerBrands {
    return @(
        @{ key = 'larpcity'; label = 'larpcity'; sub = 'LarpCity · launch.ps1'; match = '^Larp$' },
        @{ key = 'cnf'; label = 'CNF Larp'; sub = 'CNF · launch.ps1'; match = '^CNF-Larp$' },
        @{ key = 'gimzzy'; label = 'Gimzzy'; sub = 'GitHub fork'; match = '^Gimzzy' },
        @{ key = 'vodka'; label = 'VODKA'; sub = 'vodka-launcher.exe'; match = '^vodka' },
        @{ key = 'clancy'; label = 'Clancy Larp'; sub = 'GitHub fork'; match = '^Clancy' },
        @{ key = 'whiskey'; label = 'Whiskey'; sub = 'GitHub fork'; match = '^Whiskey' },
        @{ key = 'shadder'; label = 'SHADDER'; sub = 'Larp fork'; match = '^Shadder' },
        @{ key = 'kelvaroq'; label = 'Kelvaroq'; sub = 'Community port'; match = '^Kelvaroq' }
    )
}

function New-CardText([string]$text, [double]$size, [string]$color, [string]$weight = 'Normal') {
    $t = New-Object System.Windows.Controls.TextBlock
    $t.Text = $text
    $t.FontSize = $size
    $t.Foreground = Get-Brush $color
    $t.FontWeight = $weight
    $t.TextTrimming = 'CharacterEllipsis'
    return $t
}

function Build-RunnerCards {
    $panel = N 'CardsPanel'
    if (-not $panel) { return }
    $panel.Children.Clear()
    $all = @(Get-RuntimeList)
    $active = 0
    $palette = @('#3ECF8E', '#E9B44C', '#3ECF8E', '#E5484D', '#FF5C86', '#2F80ED', '#A855F7', '#F97316')
    $idx = 0
    foreach ($b in @(Get-RunnerBrands)) {
        $path = $null
        foreach ($rp in $all) {
            $leaf = Split-Path $rp -Leaf
            if ($leaf -match $b.match) { $path = $rp; break }
        }
        if ($path) { $active++ }
        $pct = switch ($b.key) {
            'vodka' { 94 }
            'larpcity' { 92 }
            'cnf' { 88 }
            'clancy' { 92 }
            'whiskey' { 93 }
            'shadder' { 93 }
            'kelvaroq' { 0 }
            default { if ($path) { 100 } else { 0 } }
        }
        $card = New-Object System.Windows.Controls.Border
        $card.Width = 232; $card.Height = 98
        $card.Margin = [System.Windows.Thickness]::new(0,0,10,10)
        $card.CornerRadius = New-Object System.Windows.CornerRadius 14
        $card.Background = Get-Brush '#12161A'
        $card.BorderBrush = Get-Brush '#232A33'
        $card.BorderThickness = [System.Windows.Thickness]::new(1)
        $card.Padding = [System.Windows.Thickness]::new(12,10,12,10)
        $card.Cursor = 'Hand'
        $sp = New-Object System.Windows.Controls.StackPanel
        $title = New-CardText $b.label 14 '#FFFFFF' 'Bold'
        $sub = New-CardText $b.sub 9.5 '#8A93A3'
        $bar = New-Object System.Windows.Controls.ProgressBar
        $bar.Height = 5; $bar.Margin = [System.Windows.Thickness]::new(0,8,0,4)
        $bar.Minimum = 0; $bar.Maximum = 100; $bar.Value = $pct
        $bar.Foreground = Get-Brush $palette[$idx % $palette.Count]
        $bar.Background = Get-Brush ('#33' + $palette[$idx % $palette.Count].Substring(1))
        $bar.BorderThickness = [System.Windows.Thickness]::new(0)
        $stateText = if ($b.key -eq 'kelvaroq') { 'COMING SOON' } elseif ($pct -eq 100) { 'AVAILABLE' } elseif ($pct -gt 0) { "$pct% READY" } else { 'NOT INSTALLED' }
        $state = New-CardText $stateText 9.5 $(if ($b.key -eq 'kelvaroq') { '#F97316' } elseif ($pct -ge 90) { '#8FF3DE' } elseif ($pct -gt 0) { '#E9B44C' } else { '#6A7180' })
        [void]$sp.Children.Add($title)
        [void]$sp.Children.Add($sub)
        [void]$sp.Children.Add($bar)
        [void]$sp.Children.Add($state)
        $card.Child = $sp
        $card.ToolTip = if ($path) { $path } else { TL 'Раннер не найден' 'Runner not found' }
        $card.Tag = $path
        $card.Add_MouseLeftButtonUp({
            param($s, $e)
            $target = $s.Tag
            if ($target) {
                Set-ActiveRuntime ([string]$target)
                $ui.Status.Text = (TL 'Раннер: ' 'Runner: ') + (Split-Path $target -Leaf)
                Notice 'LarpX' ((TL 'Выбран {0}' 'Selected {0}') -f (Split-Path $target -Leaf)) 'Info'
            } else {
                $ui.Status.Text = TL 'Этот раннер не найден — нажми «Добавить порт»' 'This runner is not installed — use “Add port”'
            }
        })
        [void]$panel.Children.Add($card)
        $idx++
    }
    $count = N 'TxtActiveCount'
    if ($count) { $count.Text = (TL 'Active Runners: {0}' 'Active Runners: {0}') -f $active }
}

(N 'NavHome').Add_Click({ Show-Page 'home' })
(N 'NavRunners').Add_Click({ Show-Page 'runners' })
(N 'NavLogs').Add_Click({ Show-Page 'logs' })
(N 'NavSettings').Add_Click({ Show-Page 'settings' })
(N 'NavTools').Add_Click({ Show-Page 'tools' })
(N 'NavUpdate').Add_Click({ Invoke-Button 'BtnUpdate' })
(N 'NavStats').Add_Click({ Show-StatsPanel })
(N 'BtnDashReport').Add_Click({ Invoke-Button 'BtnZipLogs' })
(N 'BtnDlVodka').Add_Click({ try { Start-Process 'https://netleek-oficial.netlify.app' } catch {} })
(N 'BtnGithub').Add_Click({ param($s, $e) try { Start-Process 'https://github.com/sunsetcomp/LarpX' } catch {} })
(N 'BtnDlLarp').Add_Click({ try { Start-Process 'https://netleek-oficial.netlify.app' } catch {} })
(N 'NavVault').Add_Click({ Show-Presets })
(N 'BtnVaultOpen').Add_Click({ try { Start-Process explorer.exe (Join-Path $Root 'presets') } catch {} })
(N 'BtnBuildWatch').Add_Click({ try { Start-Process 'https://buildwatch.online/' } catch {} })
(N 'BtnMods').Add_Click({ try { Start-Process 'https://gtavimods.org/ru/u/sunsetcomp' } catch {} })
(N 'BtnDiscord').Add_Click({ param($s, $e)
    try {
        if ($script:TelegramUrl) { Start-Process $script:TelegramUrl }
        else {
            $msg = TL 'Подпишись на Telegram-канал @larpxcommunity — гайды, пресеты и новости LarpX.' 'The author is creating his community soon — the Discord link will appear here as soon as the server opens. Watch LarpX updates.'
            [System.Windows.MessageBox]::Show($msg, 'LarpX · Telegram', 'OK', 'Information') | Out-Null
        }
    } catch {}
})
function Apply-VaultFile([string]$name) {
    try {
        $file = Join-Path $Root ('presets\' + $name)
        if (-not (Test-Path -LiteralPath $file)) { Notice 'LarpX' ((TL 'Файл не найден: {0}' 'File not found: {0}') -f $name) 'Warning'; return }
        $targets = @(Get-SettingsTargets)
        if ($targets.Count -eq 0) { Notice 'LarpX' (TL 'settings.ini не найден ни в одной папке — укажи папку игры.' 'settings.ini was not found in any folder — set the game folder.') 'Warning'; return }
        $text = [IO.File]::ReadAllText($file, [Text.UTF8Encoding]::new($false))
        $stamp = (Get-Date -Format 'yyyyMMdd-HHmmss')
        $out = New-Object System.Collections.Generic.List[string]
        foreach ($t in $targets) {
            try {
                Copy-Item -LiteralPath $t -Destination ($t + '.bak-' + $stamp) -Force
                [IO.File]::WriteAllText($t, $text, (New-Object Text.UTF8Encoding($false)))
                [void]$out.Add('OK  ' + $t)
            } catch { [void]$out.Add('ERR ' + $t + ' — ' + $_.Exception.Message) }
        }
        $log = N 'TxtPresetLog'; if ($log) { $log.Text = ($out -join "`r`n") }
        Notice 'LarpX' ((TL 'Применён готовый файл: {0} ({1} шт.)' 'Ready file applied: {0} ({1} files)') -f $name, $targets.Count) 'Info'
        Play-Cue 'ok'
    } catch { Notice 'LarpX' ('vault: ' + $_.Exception.Message) 'Error' }
}
(N 'BtnVault1').Add_Click({ Apply-VaultFile 'settings.ini' })
(N 'BtnVault2').Add_Click({ Apply-VaultFile 'settings-1.ini' })

function Install-AllSaves {
    try {
        $zip = Join-Path $Root 'saves\saves.zip'
        if (-not (Test-Path -LiteralPath $zip)) {
            $url = 'https://github.com/sunsetcomp/LarpX/releases/download/v2.6.0/saves.zip'
            New-Item -ItemType Directory -Force (Split-Path $zip) | Out-Null
            Invoke-WebRequest -Uri $url -OutFile $zip -UseBasicParsing -TimeoutSec 120
        }
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $ex = Join-Path $env:TEMP ('larpx-saves-' + (Get-Date -Format 'HHmmss'))
        if (Test-Path $ex) { Remove-Item $ex -Recurse -Force }
        [IO.Compression.ZipFile]::ExtractToDirectory($zip, $ex)
        $src = Join-Path $ex 'saves'
    if (-not (Test-Path -LiteralPath $src)) { throw (TL 'в архиве нет папки saves' 'the archive has no saves folder') }
        $dst = Join-Path $ProfileDir 'saves'
        $stamp = (Get-Date -Format 'yyyyMMdd-HHmmss')
        if (Test-Path -LiteralPath $dst) { Copy-Item -LiteralPath $dst -Destination ($dst + '_backup_' + $stamp) -Recurse -Force }
        New-Item -ItemType Directory -Force $dst | Out-Null
        Copy-Item (Join-Path $src '*') $dst -Recurse -Force
        Notice 'LarpX' (TL 'Сохранения 100% сюжета установлены. Старые сейвы сохранены рядом как saves_backup_<дата>.' '100% story saves installed. Old saves are kept next to them as saves_backup_<date>.') 'Info'
        Play-Cue 'ok'
        try { Start-Process explorer.exe $dst } catch {}
    } catch { Notice 'LarpX' ('saves: ' + $_.Exception.Message) 'Error' }
}
(N 'BtnSaves').Add_Click({ Install-AllSaves })
function Start-I18nAudit {
    try {
        $found = New-Object System.Collections.Generic.List[string]
        $seen = @{}
        $stack = New-Object System.Collections.Generic.Stack[object]
        $stack.Push($win)
        while ($stack.Count -gt 0) {
            $el = $stack.Pop()
            if ($null -eq $el) { continue }
            try {
                $txt = ''
                if ($el -is [System.Windows.Controls.TextBlock]) { $txt = [string]$el.Text }
                elseif ($el -is [System.Windows.Controls.TextBox]) { $txt = [string]$el.Text }
                elseif ($el -is [System.Windows.Controls.ContentControl] -and $el.Content -is [string]) { $txt = [string]$el.Content }
                if ($txt -and $txt.Length -lt 300 -and $txt -match '[А-Яа-яЁё]' -and -not $seen.ContainsKey($txt)) { $seen[$txt] = 1; [void]$found.Add($txt) }
                $tt = $null
                try { $tt = $el.ToolTip } catch {}
                if ($tt -is [string] -and $tt -match '[А-Яа-яЁё]' -and -not $seen.ContainsKey($tt)) { $seen[$tt] = 1; [void]$found.Add($tt) }
            } catch {}
            try {
                foreach ($c in [System.Windows.LogicalTreeHelper]::GetChildren($el)) { $stack.Push($c) }
            } catch {}
        }
        $out = Join-Path $Root ('i18n-audit-' + $script:Lang + '.txt')
        Set-Content -Path $out -Value $found -Encoding UTF8
        try { Add-Content -Path (Join-Path $Root 'logs\boot.log') -Value ((Get-Date).ToString('HH:mm:ss.fff') + ' i18n-audit: ' + $found.Count) -Encoding UTF8 } catch {}
        $win.Close()
    } catch {
        try { Add-Content -Path (Join-Path $Root 'logs\boot.log') -Value ((Get-Date).ToString('HH:mm:ss.fff') + ' i18n-audit error: ' + $_.Exception.Message) -Encoding UTF8 } catch {}
        try { $win.Close() } catch {}
    }
}
(N 'BtnTReport').Add_Click({ Invoke-Button 'BtnZipLogs' })
(N 'BtnTStats').Add_Click({ Show-StatsPanel })
(N 'BtnDashUpdate').Add_Click({ Invoke-Button 'BtnUpdate' })
(N 'BtnDashAdd').Add_Click({ Add-RunnerFromFolder })
(N 'BtnDashRunners').Add_Click({ Show-Page 'runners' })
(N 'BtnDashLaunch').Add_Click({ Invoke-Button 'BtnLaunch' })
(N 'BtnDashLaunch2').Add_Click({ Invoke-Button 'BtnLaunch' })
(N 'BtnCloseLogs').Add_Click({ (N 'Overlay10').Visibility = 'Collapsed' })
(N 'BtnCloseTools').Add_Click({ (N 'Overlay11').Visibility = 'Collapsed' })
(N 'BtnLogsRefresh').Add_Click({ Update-LogsPage })
(N 'BtnLogsOpenFile').Add_Click({ Invoke-Button 'BtnLogOpen' })
(N 'TxtLogQuery').Add_TextChanged({ Update-LogsPage })
(N 'ChkLogErrors').Add_Click({ Update-LogsPage })
(N 'BtnTScan').Add_Click({ Invoke-Button 'BtnScan' })
(N 'BtnTFolder').Add_Click({ Invoke-Button 'BtnFolder' })
(N 'BtnTShaders').Add_Click({ Invoke-Button 'RailShaders' })
(N 'BtnTNv').Add_Click({ Invoke-Button 'BtnNv' })
(N 'BtnTBackup').Add_Click({ Invoke-Button 'BtnBackup' })
(N 'BtnTCrash').Add_Click({ Invoke-Button 'BtnCrash' })
(N 'BtnTMemory').Add_Click({ Invoke-Button 'RailProc' })
(N 'BtnTOverlays').Add_Click({ Invoke-Button 'RailOv' })
(N 'BtnTAdvisor').Add_Click({ Invoke-Button 'RailAdv' })
(N 'BtnTPresets').Add_Click({ Invoke-Button 'RailPresets' })
(N 'BtnTUpdate').Add_Click({ Invoke-Button 'BtnUpdate' })
(N 'BtnTBuildWatch').Add_Click({ try { Start-Process 'https://buildwatch.online/' } catch {} })
(N 'BtnTMods').Add_Click({ try { Start-Process 'https://gtavimods.org/ru/u/sunsetcomp' } catch {} })
(N 'BtnFixCrash').Add_Click({ Invoke-CrashFix })
# ---- setups & tweak catalog --------------------------------------------
$script:SetupsDir = Join-Path $Root 'setups'
if (-not (Test-Path $script:SetupsDir)) { try { New-Item -ItemType Directory -Force $script:SetupsDir | Out-Null } catch {} }

function Get-SetupFiles { try { return @(Get-ChildItem $script:SetupsDir -Filter '*.json' -File | Sort-Object Name) } catch { return @() } }

function Build-SetupsList {
    $lb = N 'SetupsList'; if (-not $lb) { return }
    $lb.Items.Clear()
    foreach ($f in Get-SetupFiles) { [void]$lb.Items.Add($f.Name) }
}

function Build-TweaksList {
    $panel = N 'TweaksList'; if (-not $panel) { return }
    $panel.Children.Clear()
    $q = ''; try { $q = ([string](N 'TxtTweakQuery').Text).Trim() } catch {}
    $risk = 'all'; try { $risk = [string](N 'CmbTweakRisk').SelectedItem } catch {}
    $n = 0
    foreach ($tw in @($script:Tweaks)) {
        $gName = Get-TweakGroup ([string]$tw.group)
        if ($q) {
            $hay = ($tw.ru + ' ' + $tw.en + ' ' + $tw.group + ' ' + $gName + ' ' + $tw.path + ' ' + $tw.name)
            if ($hay.IndexOf($q, [StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
        }
        if ($risk -and $risk -ne 'all' -and $tw.risk -ne $risk) { continue }
        $cb = New-Object System.Windows.Controls.CheckBox
        try { $cb.Style = $win.FindResource('Check') } catch {}
        $cb.Tag = $tw.id
        $cb.Margin = [System.Windows.Thickness]::new(0,0,0,4)
        $nm = if ($script:Lang -eq 'ru') { [string]$tw.ru } else { [string]$tw.en }
        $cb.Content = ($nm + '  ·  ' + $gName)
        $cb.ToolTip = ($tw.path + '\' + $tw.name + ' = ' + $tw.value + ' [' + $tw.risk + ']')
        $col = switch ($tw.risk) { 'danger' { '#FF8FA3' } 'warn' { '#FFD9BE' } default { '#D9CBEA' } }
        $hx = ([string]$col).Trim().TrimStart('#')
        try { $cb.Foreground = New-LxBrush 255 ([Convert]::ToInt32($hx.Substring(0,2),16)) ([Convert]::ToInt32($hx.Substring(2,2),16)) ([Convert]::ToInt32($hx.Substring(4,2),16)) } catch {}
        [void]$panel.Children.Add($cb)
        $n++
    }
    $c = N 'TxtTweaksCount'
    if ($c) { $c.Text = (TL 'В каталоге: {0} · показано: {1}' 'Catalog: {0} · shown: {1}') -f @($script:Tweaks).Count, $n }
}

function Get-SelectedTweakIds {
    $ids = New-Object System.Collections.Generic.List[string]
    $panel = N 'TweaksList'; if (-not $panel) { return @() }
    foreach ($cb in $panel.Children) { try { if ($cb.IsChecked) { [void]$ids.Add([string]$cb.Tag) } } catch {} }
    return @($ids)
}

function Apply-TweakItems($items) {
    $items = @($items)
    if ($items.Count -eq 0) { Notice 'LarpX' (TL 'Ничего не выбрано' 'Nothing selected') 'Warning'; return }
    $danger = @($items | Where-Object { $_.risk -eq 'danger' })
    if ($danger.Count -gt 0) {
        $msg = (TL 'Среди выбранных {0} опасных твиков. Они могут ограничить систему. Применить?' 'You picked {0} dangerous tweaks. They may restrict the system. Apply?') -f $danger.Count
        if ([System.Windows.MessageBox]::Show($msg, 'LarpX', 'YesNo', 'Warning') -ne 'Yes') { return }
    }
    $regs = New-Object System.Collections.Generic.List[object]
    $ok = 0; $fail = 0
    foreach ($tw in $items) {
        try {
            $regs.Add((Get-RegState $tw.path $tw.name))
            Set-RegState $tw.path $tw.name $tw.value $tw.kind
            $ok++
        } catch { $fail++ }
    }
    try {
        $dir = Join-Path $Root 'backup'; New-Item -ItemType Directory -Force $dir | Out-Null
        @{ when = (Get-Date).ToString('s'); plan = 'catalog'; reg = $regs } | ConvertTo-Json -Depth 6 | Set-Content (Join-Path $dir 'windows-backup.json') -Encoding UTF8
    } catch {}
    $ui.Status.Text = (TL 'Твики: применено {0}, ошибок {1}' 'Tweaks applied: {0}, errors: {1}') -f $ok, $fail
    Notice 'LarpX' ((TL 'Применено твиков: {0}. Ошибок: {1}. Бэкап сохранён.' 'Tweaks applied: {0}. Errors: {1}. Backup saved.') -f $ok, $fail) 'Info'
}

function Save-SetupFromSelection {
    $ids = @(Get-SelectedTweakIds)
    if ($ids.Count -eq 0) { Notice 'LarpX' (TL 'Сначала отметь твики для сетапа' 'Tick the tweaks for the setup first') 'Warning'; return }
    Add-Type -AssemblyName Microsoft.VisualBasic -ErrorAction SilentlyContinue
    $name = ''
    try { $name = [Microsoft.VisualBasic.Interaction]::InputBox((TL 'Имя сетапа (файл setups\<имя>.json)' 'Setup name (file setups\<name>.json)'), 'LarpX · Setups', ('setup-' + (Get-Date -Format 'yyyyMMdd-HHmm'))) } catch {}
    if (-not $name) { return }
    $safe = (($name -replace '[\\/:*?"<>|]', '-')).Trim()
    $file = Join-Path $script:SetupsDir ($safe + '.json')
    $data = @{
        name = $name; created = (Get-Date).ToString('s'); version = $script:Version
        tweaks = $ids
        game = @{ fps = $state.fps; budget = $state.budget; upscaler = $state.upscaler; mode = $state.mode; fg = $state.fg; tex = $state.tex }
    }
    try {
        $data | ConvertTo-Json -Depth 5 | Set-Content $file -Encoding UTF8
        Build-SetupsList
        Notice 'LarpX' ((TL 'Сетап сохранён: {0}' 'Setup saved: {0}') -f $safe) 'Info'
    } catch { Notice 'LarpX' ('save: ' + $_.Exception.Message) 'Error' }
}

function Apply-SelectedSetup {
    $lb = N 'SetupsList'
    if (-not $lb -or -not $lb.SelectedItem) { Notice 'LarpX' (TL 'Выбери сетап в списке' 'Pick a setup') 'Warning'; return }
    $file = Join-Path $script:SetupsDir ([string]$lb.SelectedItem)
    try { $d = Get-Content $file -Raw -Encoding UTF8 | ConvertFrom-Json } catch { Notice 'LarpX' ('read: ' + $_.Exception.Message) 'Error'; return }
    $items = @()
    foreach ($id in @($d.tweaks)) {
        $tw = @($script:Tweaks) | Where-Object { $_.id -eq $id } | Select-Object -First 1
        if ($tw) { $items += $tw }
    }
    if ($items.Count -gt 0) { Apply-TweakItems $items }
    try {
        if ($d.game) {
            $state.fps = $d.game.fps; $state.budget = $d.game.budget; $state.upscaler = $d.game.upscaler
            $state.mode = $d.game.mode; $state.fg = $d.game.fg; $state.tex = $d.game.tex
            Save-Config; Sync-UI
        }
    } catch {}
    Notice 'LarpX' ((TL 'Сетап применён: {0}' 'Setup applied: {0}') -f $d.name) 'Info'
}

function Remove-SelectedSetup {
    $lb = N 'SetupsList'
    if (-not $lb -or -not $lb.SelectedItem) { return }
    $name = [string]$lb.SelectedItem
    if ([System.Windows.MessageBox]::Show(((TL 'Удалить сетап «{0}»?' 'Delete setup “{0}”?') -f $name), 'LarpX', 'YesNo', 'Question') -ne 'Yes') { return }
    try { Remove-Item (Join-Path $script:SetupsDir $name) -Force; Build-SetupsList } catch {}
}

# ---- service: integrity, disk, overlay ---------------------------------
function Test-GameIntegrity {
    $out = New-Object System.Collections.Generic.List[object]
    $add = { param($ok, $name, $detail, $fix) $out.Add([pscustomobject]@{ ok = [bool]$ok; name = $name; detail = $detail; fix = $fix }) }
    try {
        $title = Get-TitlePath
        if ($title -and (Test-Path -LiteralPath $title)) { & $add $true (TL 'Игра' 'Game') ('game_scarlett_master.exe · ' + (Split-Path $title -Parent)) 'file' }
        else { & $add $false (TL 'Игра' 'Game') (TL 'game_scarlett_master.exe не найден' 'game_scarlett_master.exe not found') 'game' }
    } catch { & $add $false (TL 'Игра' 'Game') (TL 'ошибка проверки' 'check failed') 'game' }
    try {
        $kind = Get-RuntimeKind $RT
        if ($kind -eq 'none') { & $add $false (TL 'Раннер' 'Runner') ((TL 'в ' 'in ') + (Split-Path $RT -Leaf) + (TL ' нет launch.ps1/larp.exe/vodka' ' no launch.ps1/larp.exe/vodka')) 'runner' }
        else { & $add $true (TL 'Раннер' 'Runner') ((Split-Path $RT -Leaf) + ' · ' + (Format-RuntimeKind $kind)) 'runner' }
    } catch { & $add $false (TL 'Раннер' 'Runner') (TL 'ошибка проверки' 'check failed') 'runner' }
    try {
        $bin = Join-Path $RT 'bin'
        if (Test-Path -LiteralPath $bin) {
            $hasExe = (Test-Path -LiteralPath (Join-Path $bin 'larp.exe')) -or (Test-Path -LiteralPath (Join-Path $bin 'launch.ps1'))
            $dlss = 0
            foreach ($dd in @($bin, (Join-Path $bin 'dlss'))) {
                if (Test-Path -LiteralPath $dd) { $dlss += @(Get-ChildItem -LiteralPath $dd -File -Filter 'nvngx_dlss*.dll' -ErrorAction SilentlyContinue).Count }
            }
            if (-not $hasExe) { & $add $false (TL 'Раннер в bin' 'Runner in bin') (TL 'нет ни larp.exe, ни launch.ps1' 'neither larp.exe nor launch.ps1') 'bin' }
            elseif ($dlss -gt 0) { & $add $true (TL 'DLL и DLSS' 'DLL and DLSS') ((TL 'bin в порядке · DLSS-файлов: ' 'bin OK · DLSS files: ') + $dlss) 'bin' }
            else { & $add $true 'DLL' (TL 'bin в порядке, DLSS-файлов нет — игра пойдёт без DLSS' 'bin OK, no DLSS files — the game will run without DLSS') 'bin' }
        } else { & $add $true 'DLL' (TL 'папка bin не используется (VODKA)' 'bin folder is not used (VODKA)') 'bin' }
    } catch {}
    try {
        $broken = @(Get-BrokenRuntimeDirs $RT)
        if ($broken.Count -eq 0) { & $add $true 'Junction' (TL 'cache и data в порядке' 'cache and data OK') 'repair' }
        else { & $add $false ('Junction: ' + (($broken | ForEach-Object { $_.sub }) -join ', ')) (TL 'битые ссылки' 'broken links') 'repair' }
    } catch {}
    try {
        if ($GameDir -and (Test-Path -LiteralPath $GameDir)) { & $add $true (TL 'Папка игры' 'Game folder') $GameDir 'file' }
        else { & $add $false (TL 'Папка игры' 'Game folder') (TL 'не указана' 'not set') 'game' }
    } catch {}
    return $out.ToArray()
}
function Show-Integrity {
    $panel = N 'IntegrityList'; if (-not $panel) { return }
    $panel.Children.Clear()
    $res = @(Test-GameIntegrity)
    foreach ($r in $res) {
        $tb = New-Object System.Windows.Controls.TextBlock
        $tb.Margin = [System.Windows.Thickness]::new(0,0,0,6)
        $tb.TextWrapping = 'Wrap'
        $tb.FontSize = 11
        $tb.Foreground = Get-Brush $(if ($r.ok) { '#8FF3DE' } else { '#FF8FA3' })
        $tb.Text = (($(if ($r.ok) { '✓' } else { '✗' })) + '  ' + $r.name + ' — ' + $r.detail)
        [void]$panel.Children.Add($tb)
    }
    $bad = @($res | Where-Object { -not $_.ok }).Count
    $h = N 'TxtIntegrityHint'
    if ($h) { $h.Text = if ($bad -eq 0) { (TL 'Всё на месте: проверок {0}' 'All good: {0} checks') -f $res.Count } else { (TL 'Проблем: {0} из {1}' 'Problems: {0} of {1}') -f $bad, $res.Count } }
}
function Invoke-IntegrityFix {
    try {
        $fixed = @(Repair-RuntimeDirs $RT)
        Show-Integrity
        if ($fixed.Count -gt 0) { Notice 'LarpX' ((TL 'Починено: {0}' 'Fixed: {0}') -f ($fixed -join ', ')) 'Info' }
        else { Notice 'LarpX' (TL 'Битых junction не найдено' 'No broken junctions') 'Info' }
    } catch { Notice 'LarpX' ('fix: ' + $_.Exception.Message) 'Error' }
}
function Get-DirSize([string]$dir) {
    $size = 0; $count = 0
    if (-not $dir -or -not (Test-Path -LiteralPath $dir)) { return @{ size = 0; count = 0 } }
    try { foreach ($f in @(Get-ChildItem -LiteralPath $dir -Recurse -File -ErrorAction SilentlyContinue)) { $size += $f.Length; $count++ } } catch {}
    return @{ size = $size; count = $count }
}
function Show-DiskReport {
    $panel = N 'DiskList'; if (-not $panel) { return }
    $panel.Children.Clear()
    $items = @(
        @{ name = (TL 'Кэш шейдеров' 'Shader cache'); dir = (Join-Path $RT 'cache') },
        @{ name = (TL 'Логи и отчёты' 'Logs & reports'); dir = $LogDir },
        @{ name = (TL 'Бэкапы' 'Backups'); dir = (Join-Path $Root 'backup') },
        @{ name = (TL 'Сетапы' 'Setups'); dir = (Join-Path $Root 'setups') }
    )
    foreach ($it in $items) {
        $s = Get-DirSize $it.dir
        $tb = New-Object System.Windows.Controls.TextBlock
        $tb.Margin = [System.Windows.Thickness]::new(0,0,0,8)
        $tb.FontSize = 11
        $tb.Foreground = Get-Brush '#D9CBEA'
        $tb.Text = ('{0}: {1} · {2} {3}' -f $it.name, (Format-Size $s.size), $s.count, (TL 'файлов' 'files'))
        [void]$panel.Children.Add($tb)
    }
    $free = ''
    try { $free = Format-Size ((Get-PSDrive C).Free) } catch {}
    $h = N 'TxtDiskHint'
    if ($h) { $h.Text = (TL 'Свободно на C: {0}. Кэш чистится только с подтверждением.' 'Free on C: {0}. Cache is cleared only after confirmation.') -f $free }
}
function Clear-Disk([string]$kind) {
    try {
        if ($kind -eq 'logs') {
            $n = 0; $sz = 0
            foreach ($f in @(Get-ChildItem $LogDir -Recurse -File -Include 'monitor-*.csv','*.log' -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-7) })) {
                try { $sz += $f.Length; Remove-Item $f.FullName -Force; $n++ } catch {}
            }
            Notice 'LarpX' ((TL 'Удалено логов: {0} · {1}' 'Logs removed: {0} · {1}') -f $n, (Format-Size $sz)) 'Info'
        } elseif ($kind -eq 'reports') {
            $dir = Join-Path $LogDir 'reports'
            $n = 0; $sz = 0
            if (Test-Path $dir) { foreach ($f in @(Get-ChildItem $dir -File -ErrorAction SilentlyContinue)) { try { $sz += $f.Length; Remove-Item $f.FullName -Force; $n++ } catch {} } }
            Notice 'LarpX' ((TL 'Удалено отчётов: {0} · {1}' 'Reports removed: {0} · {1}') -f $n, (Format-Size $sz)) 'Info'
        } elseif ($kind -eq 'cache') {
            $cache = Join-Path $RT 'cache'
            if (-not (Test-Path $cache)) { return }
            if ([System.Windows.MessageBox]::Show((TL 'Очистить кэш шейдеров? Игра пересоберёт его заново — первый запуск будет долгим.' 'Clear the shader cache? The game will rebuild it — the first launch will be slow.'), 'LarpX', 'YesNo', 'Warning') -ne 'Yes') { return }
            $n = 0; $sz = 0
            foreach ($f in @(Get-ChildItem $cache -Recurse -File -ErrorAction SilentlyContinue)) { try { $sz += $f.Length; Remove-Item $f.FullName -Force; $n++ } catch {} }
            Notice 'LarpX' ((TL 'Кэш очищен: {0} файлов · {1}' 'Cache cleared: {0} files · {1}') -f $n, (Format-Size $sz)) 'Info'
        }
        Show-DiskReport
    } catch { Notice 'LarpX' ('disk: ' + $_.Exception.Message) 'Error' }
}

# ---- in-game overlay ---------------------------------------------------
$script:OverlayOn = $false
$script:OvWin = $null
$script:OvTimer = $null
if (-not ('LxWin' -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class LxWin {
    [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr hWnd, int nIndex);
    [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr hWnd, int nIndex, int dwNewLong);
}
"@
}
function Start-GameOverlay {
    if ($script:OvWin) { return }
    try {
        $w = New-Object System.Windows.Window
        $w.WindowStyle = 'None'; $w.AllowsTransparency = $true; $w.Background = 'Transparent'
        $w.Topmost = $true; $w.ShowInTaskbar = $false; $w.ResizeMode = 'NoResize'
        $w.Width = 250; $w.Height = 118
        $w.Left = [System.Windows.SystemParameters]::PrimaryScreenWidth - 270
        $w.Top = 18
        $b = New-Object System.Windows.Controls.Border
        $b.CornerRadius = [System.Windows.CornerRadius]::new(14)
        $b.Background = New-LxBrush 232 10 12 18
        $b.BorderBrush = New-LxBrush 110 255 92 134
        $b.BorderThickness = [System.Windows.Thickness]::new(1)
        $b.Padding = [System.Windows.Thickness]::new(12,8,12,8)
        $sp = New-Object System.Windows.Controls.StackPanel
        $t1 = New-Object System.Windows.Controls.TextBlock
        $t1.Name = 'OvFps'; $t1.Text = '— FPS'; $t1.FontFamily = 'Bahnschrift'; $t1.FontSize = 24; $t1.FontWeight = 'Bold'
        $t1.Foreground = Get-Brush '#FF5C86'
        $t2 = New-Object System.Windows.Controls.TextBlock
        $t2.Name = 'OvGpu'; $t2.Text = 'GPU — · — °C'; $t2.FontSize = 10.5; $t2.Foreground = Get-Brush '#8FF3DE'; $t2.Margin = [System.Windows.Thickness]::new(0,2,0,0)
        $t3 = New-Object System.Windows.Controls.TextBlock
        $t3.Name = 'OvCpu'; $t3.Text = 'CPU — · VRAM —'; $t3.FontSize = 10.5; $t3.Foreground = Get-Brush '#D9CBEA'; $t3.Margin = [System.Windows.Thickness]::new(0,2,0,0)
        $t4 = New-Object System.Windows.Controls.TextBlock
        $t4.Name = 'OvTemps'; $t4.Text = '—'; $t4.FontSize = 9.5; $t4.Foreground = Get-Brush '#E9B44C'; $t4.Margin = [System.Windows.Thickness]::new(0,2,0,0)
        [void]$sp.Children.Add($t1); [void]$sp.Children.Add($t2); [void]$sp.Children.Add($t3); [void]$sp.Children.Add($t4)
        $b.Child = $sp
        $w.Content = $b
        $w.Show()
        $script:OvWin = $w
        try {
            $helper = New-Object System.Windows.Interop.WindowInteropHelper($w)
            $hwnd = $helper.Handle
            $ex = [LxWin]::GetWindowLong($hwnd, -20)
            [void][LxWin]::SetWindowLong($hwnd, -20, ($ex -bor 0x20 -bor 0x80000 -bor 0x80))
        } catch {}
        $script:OvTimer = New-Object Windows.Threading.DispatcherTimer
        $script:OvTimer.Interval = [TimeSpan]::FromSeconds(1)
        $script:OvTimer.Add_Tick({ Update-GameOverlay })
        $script:OvTimer.Start()
        Update-GameOverlay
    } catch {}
}
function Update-GameOverlay {
    try {
        if (-not $script:OvWin) { return }
        $fps = '— FPS'
        try { $m = [regex]::Match([string]$ui.Fps.Text, '(\d+)\s*fps'); if ($m.Success) { $fps = $m.Groups[1].Value + ' FPS' } } catch {}
        $gpu = [LxGpu]::Value
        $cpu = $null; $vram = $null
        try { if ($script:LiveCpu) { $cpu = [int]$script:LiveCpu.NextValue() } } catch {}
        try { if ($script:LiveVram) { $vram = [double]$script:LiveVram.NextValue() / 1GB } } catch {}
        $mon = Get-MonitorLast
        $gt = ''; $ct = ''
        if ($mon) { if ($mon['gpu_temp_c']) { $gt = [string]$mon['gpu_temp_c'] } ; if ($mon['cpu_temp_c']) { $ct = [string]$mon['cpu_temp_c'] } }
        $g = $script:OvWin.FindName('OvFps'); if ($g) { $g.Text = $fps }
        $g = $script:OvWin.FindName('OvGpu'); if ($g) { $g.Text = ('GPU {0}%' -f $gpu) + $(if ($gt) { ' · ' + $gt + '°C' } else { '' }) }
        $g = $script:OvWin.FindName('OvCpu'); if ($g) { $g.Text = ('CPU {0}%' -f $(if ($null -ne $cpu) { $cpu } else { '—' })) + $(if ($null -ne $vram) { (' · VRAM {0:0.0}/{1} GB' -f $vram, [int]$state.vram) } else { '' }) }
        $g = $script:OvWin.FindName('OvTemps'); if ($g) { $g.Text = if ($ct) { 'CPU ' + $ct + '°C' } else { 'LarpX overlay' } }
    } catch {}
}
function Stop-GameOverlay {
    try { if ($script:OvTimer) { $script:OvTimer.Stop() } } catch {}
    $script:OvTimer = $null
    try { if ($script:OvWin) { $script:OvWin.Close() } } catch {}
    $script:OvWin = $null
}
function Toggle-GameOverlay {
    $script:OverlayOn = -not $script:OverlayOn
    if ($script:OverlayOn) { Start-GameOverlay; Notice 'LarpX' (TL 'Оверлей включён: FPS, GPU, CPU, VRAM и температуры поверх игры' 'Overlay on: FPS, GPU, CPU, VRAM and temperatures over the game') 'Info' }
    else { Stop-GameOverlay; Notice 'LarpX' (TL 'Оверлей выключен' 'Overlay off') 'Info' }
}

# ---- VRAM boost -------------------------------------------------------
$script:BoostSafeNames = @('Lively','Lively Wallpaper','WidgetBoard','steamwebhelper','steam','copilotapp','mpv','Happ','RazerAppEngine','CefSharp.BrowserSubprocess','Telegram','DiscordPTB','msedgewebview2','msedge')

function Get-VramList {
    $list = New-Object System.Collections.Generic.List[object]
    try {
        $c = Get-Counter '\GPU Process Memory(*)\Dedicated Usage' -ErrorAction Stop
        foreach ($s in $c.CounterSamples) {
            $mb = [int]($s.CookedValue / 1MB)
            if ($mb -lt 8) { continue }
            $idText = ($s.InstanceName -split '_')[1]
            if (-not $idText) { continue }
            $proc = Get-Process -Id $idText -ErrorAction SilentlyContinue
            if (-not $proc) { continue }
            $list.Add([pscustomobject]@{ pid = $proc.Id; name = $proc.ProcessName; mb = $mb })
        }
    } catch {}
    return $list.ToArray()
}

function Invoke-VramBoost {
    try {
        $before = @(Get-VramList)
        $totalBefore = [int](($before | Measure-Object mb -Sum).Sum)
        $cand = @($before | Where-Object { $script:BoostSafeNames -contains $_.name -and $_.name -ne 'explorer' } | Sort-Object mb -Descending)
        $sum = [int](($cand | Measure-Object mb -Sum).Sum)
        if ($cand.Count -eq 0) {
            Notice 'LarpX' ((TL 'Фоновых программ, держащих VRAM, не найдено. Занято: {0} МБ.' 'No background programs holding VRAM were found. In use: {0} MB.') -f $totalBefore) 'Info'
            return
        }
        $names = ($cand | ForEach-Object { $_.name + ' ' + $_.mb + ' MB' }) -join ', '
        $q = (TL ('Освободить VRAM? Будут закрыты: ' + $names + ' (всего ' + $sum + ' МБ).') ('Free VRAM? These will be closed: ' + $names + ' (total ' + $sum + ' MB).'))
        if ([System.Windows.MessageBox]::Show($q, 'LarpX', 'YesNo', 'Question') -ne 'Yes') { return }
        $closed = 0; $freed = 0
        foreach ($c in $cand) {
            try { Stop-Process -Id $c.pid -Force -ErrorAction Stop; $closed++; $freed += $c.mb } catch {}
        }
        try { if ($ui.Video) { $ui.Video.Pause() } } catch {}
        Start-Sleep -Milliseconds 900
        $after = @(Get-VramList)
        $totalAfter = [int](($after | Measure-Object mb -Sum).Sum)
        Notice 'LarpX' ((TL 'Закрыто: {0} · освобождено ≈{1} МБ VRAM. Было {2} МБ, стало {3} МБ.' 'Closed: {0} · freed ≈{1} MB VRAM. Was {2} MB, now {3} MB.') -f $closed, $freed, $totalBefore, $totalAfter) 'Info'
    } catch { Notice 'LarpX' ('boost: ' + $_.Exception.Message) 'Error' }
}

function Set-VodkaRtOff {
    $cfg = Join-Path $env:APPDATA 'app.skuza.vodka\launcher-config.json'
    if (-not (Test-Path -LiteralPath $cfg)) {
        Notice 'LarpX' (TL 'Конфиг VODKA не найден — RT не изменён.' 'VODKA config not found — RT unchanged.') 'Warning'
        return
    }
    try {
        Copy-Item $cfg ($cfg + '.bak-larpx') -Force
        $j = Get-Content $cfg -Raw | ConvertFrom-Json
        $old = [string]$j.launch.rt
        if ($old -eq 'off') {
            Notice 'LarpX' (TL 'VODKA: трассировка уже выключена (off).' 'VODKA: ray tracing is already off.') 'Info'
            return
        }
        $j.launch.rt = 'off'
        $json = $j | ConvertTo-Json -Depth 10
        [IO.File]::WriteAllText($cfg, $json, (New-Object Text.UTF8Encoding($false)))
        Notice 'LarpX' ((TL 'VODKA: трассировка была «{0}», стала off. Применится при следующем запуске игры.' 'VODKA: ray tracing was {0}, now off. Applies on the next game start.') -f $old) 'Info'
    } catch { Notice 'LarpX' ('rt: ' + $_.Exception.Message) 'Error' }
}

$script:TurboOn = $false
function Set-GamePriority {
    try {
        foreach ($n in @('game_scarlett_master', 'larp')) {
            foreach ($pr in @(Get-Process -Name $n -ErrorAction SilentlyContinue)) {
                try { if ($pr.PriorityClass -ne 'High') { $pr.PriorityClass = 'High' } } catch {}
            }
        }
    } catch {}
}
function Invoke-TurboBoost {
    try {
        $done = New-Object System.Collections.Generic.List[string]
        Apply-Quick 'speed'
        try { Sync-UI } catch {}
        [void]$done.Add((TL 'пресет MAX FPS (60 fps, бюджет 2200, DLSS performance, текстуры −2)' 'MAX FPS preset (60 fps, 2200 budget, DLSS performance, textures −2)'))
        $script:TurboOn = $true

        $bk = Join-Path $Root 'backup\turbo-backup.json'
        $saved = @{}
        if (Test-Path $bk) {
            try {
                $raw = Get-Content $bk -Raw -Encoding UTF8 | ConvertFrom-Json
                foreach ($p in $raw.PSObject.Properties) { $saved[$p.Name] = $p.Value }
            } catch {}
        }
        $pairs = @(
            @{ k = 'HKCU:\Software\Microsoft\GameBar'; n = 'AllowAutoGameMode'; v = 1 },
            @{ k = 'HKCU:\Software\Microsoft\GameBar'; n = 'AutoGameModeEnabled'; v = 1 },
            @{ k = 'HKCU:\Software\Microsoft\GameBar'; n = 'ShowStartupPanel'; v = 0 },
            @{ k = 'HKCU:\System\GameConfigStore'; n = 'GameDVR_Enabled'; v = 0 },
            @{ k = 'HKCU:\System\GameConfigStore'; n = 'GameDVR_FSEBehaviorMode'; v = 2 },
            @{ k = 'HKCU:\Control Panel\Desktop'; n = 'Win32PrioritySeparation'; v = 38 }
        )
        $applied = 0
        foreach ($x in $pairs) {
            try {
                if (-not (Test-Path $x.k)) { New-Item -Path $x.k -Force | Out-Null }
                $full = ($x.k + '\' + $x.n)
                if (-not $saved.ContainsKey($full)) {
                    $cur = $null
                    try { $cur = (Get-ItemProperty -Path $x.k -Name $x.n -ErrorAction Stop).$($x.n) } catch {}
                    $saved[$full] = $cur
                }
                Set-ItemProperty -Path $x.k -Name $x.n -Value $x.v -Type DWord -ErrorAction Stop
                $applied++
            } catch {}
        }
        try {
            New-Item -ItemType Directory -Force (Split-Path $bk) | Out-Null
            ($saved | ConvertTo-Json -Depth 3) | Set-Content -Path $bk -Encoding UTF8
        } catch {}
        [void]$done.Add(((TL 'твики Windows (HKCU, бэкап backup\turbo-backup.json): {0} из {1}' 'Windows tweaks (HKCU, backup): {0} of {1}') -f $applied, $pairs.Count))

        try { Set-VodkaRtOff } catch {}
        try { Invoke-VramBoost } catch {}
        Set-GamePriority
        [void]$done.Add((TL 'приоритет процесса игры — High' 'game process priority — High'))

        Notice 'LarpX' ((TL 'ТУРБО включён: {0}. Реальный эффект 5–15%, в разы — нет; это максимум без смены железа.' 'TURBO is on: {0}. Realistic gain 5–15%, not times — the maximum without new hardware.') -f ($done -join '; ')) 'Info'
    } catch { Notice 'LarpX' ('turbo: ' + $_.Exception.Message) 'Error' }
}
(N 'BtnTurbo').Add_Click({ Invoke-TurboBoost })
(N 'BtnTBoost').Add_Click({ Invoke-VramBoost })
(N 'BtnTRtOff').Add_Click({ Set-VodkaRtOff })
(N 'BtnTService').Add_Click({ Show-Page 'service' })
(N 'BtnCloseService').Add_Click({ (N 'Overlay13').Visibility = 'Collapsed' })
(N 'BtnIntegrityCheck').Add_Click({ Show-Integrity })
(N 'BtnIntegrityFix').Add_Click({ Invoke-IntegrityFix })
(N 'BtnIntegrityBin').Add_Click({ try { Start-Process explorer.exe (Join-Path $RT 'bin') } catch {} })
(N 'BtnDiskLogs').Add_Click({ Clear-Disk 'logs' })
(N 'BtnDiskReports').Add_Click({ Clear-Disk 'reports' })
(N 'BtnDiskCache').Add_Click({ Clear-Disk 'cache' })
(N 'BtnDiskOpen').Add_Click({ try { Start-Process explorer.exe $Root } catch {} })
(N 'BtnTOverlay').Add_Click({ Toggle-GameOverlay })
(N 'NavSetups').Add_Click({ Show-Page 'setups' })
(N 'BtnCloseSetups').Add_Click({ (N 'Overlay12').Visibility = 'Collapsed' })
(N 'BtnSetupSave').Add_Click({ Save-SetupFromSelection })
(N 'BtnSetupApply').Add_Click({ Apply-SelectedSetup })
(N 'BtnSetupDelete').Add_Click({ Remove-SelectedSetup })
(N 'BtnSetupFolder').Add_Click({ try { Start-Process explorer.exe $script:SetupsDir } catch {} })
(N 'BtnTweaksApply').Add_Click({ Apply-TweakItems (Get-SelectedTweakIds) })
(N 'TxtTweakQuery').Add_TextChanged({ Build-TweaksList })
(N 'CmbTweakRisk').Add_SelectionChanged({ Build-TweaksList })
$win.Add_Loaded({ try { foreach ($x in @('all','safe','warn','danger')) { [void](N 'CmbTweakRisk').Items.Add($x) }; (N 'CmbTweakRisk').SelectedIndex = 0 } catch {} })
$win.Add_Loaded({ try { Build-RunnerCards } catch { try { ("[cards] " + $_.Exception.Message + [Environment]::NewLine + $_.ScriptStackTrace) | Add-Content -Path (Join-Path $Root 'last-error.log') -Encoding UTF8 } catch {} } })
$win.Add_Loaded({ try { Show-CrashDiagnosis } catch {} })
if ($I18nAudit) { $win.Add_Loaded({ try { Start-I18nAudit } catch {} }) }

$bootLog = Join-Path $Root 'logs\boot.log'
function Write-Boot([string]$m) { try { Add-Content -Path $bootLog -Value ((Get-Date).ToString('HH:mm:ss.fff') + ' ' + $m) -Encoding UTF8 } catch {} }
$win.Add_Closing({ param($s, $e) Write-Boot ('closing ' + $e) })
$win.Add_Closed({ Write-Boot 'closed' })
Write-Boot 'before ShowDialog'
[void]$win.ShowDialog()
Write-Boot 'after ShowDialog'
































































