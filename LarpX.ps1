# LarpX launcher for LarpCity (GTA VI recomp)
# GTA VI style UI + auto-tuned presets by VRAM.

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

$Root      = Split-Path -Parent $MyInvocation.MyCommand.Path
$LangFile  = Join-Path $Root 'ui.json'

# ---- settings first: the runtime folder lives in ui.json ----
$script:Lang = 'ru'; $script:Theme = 'vice'; $script:SoundOn = $true; $script:VideoOn = $true
$script:NotifyOn = $true; $script:OwnerMode = $false; $script:Version = '1.8.1'
$script:RT = $Root
if (Test-Path $LangFile) {
    try {
        $cfg = Get-Content $LangFile -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($cfg.lang) { $script:Lang = $cfg.lang }
        if ($cfg.theme) { $script:Theme = $cfg.theme }
        if ($null -ne $cfg.sound) { $script:SoundOn = [bool]$cfg.sound }
        if ($null -ne $cfg.video) { $script:VideoOn = [bool]$cfg.video }
        if ($null -ne $cfg.notify) { $script:NotifyOn = [bool]$cfg.notify }
        if ($null -ne $cfg.owner) { $script:OwnerMode = [bool]$cfg.owner }
        if ($cfg.runtime -and (Test-Path (Join-Path $cfg.runtime 'bin\larp.exe'))) { $script:RT = [string]$cfg.runtime }
    } catch {}
}
$RT        = $script:RT
$BinDir    = Join-Path $RT 'bin'
$LarpExe   = Join-Path $BinDir 'larp.exe'
$OptIni    = Join-Path $Root 'options.ini'
$LogDir    = Join-Path $Root 'logs'
$PlayLog   = Join-Path $LogDir 'play.log'
$ErrLog    = Join-Path $LogDir 'play.err.log'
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
if (Test-Path $DataRoot) {
    $ProfileDir = (Get-ChildItem $DataRoot -Directory | Sort-Object Name | Select-Object -First 1).FullName
}
$SettingsIni = if ($ProfileDir) { Join-Path $ProfileDir 'settings.ini' } else { $null }

if ($script:Lang -notin @('ru', 'en')) { $script:Lang = 'ru' }
if ($script:Theme -notin @('vice', 'violet', 'ice')) { $script:Theme = 'vice' }
function Save-UiSettings {
    $wx = $null; $wy = $null
    try { if ($script:Win) { $wx = [int]$script:Win.Left; $wy = [int]$script:Win.Top } } catch {}
    @{ lang = $script:Lang; theme = $script:Theme; sound = $script:SoundOn; video = $script:VideoOn
       notify = $script:NotifyOn; owner = $script:OwnerMode
       runtime = $script:RT; winX = $wx; winY = $wy } |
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
}
function T([string]$key) {
    $d = $tr[$script:Lang]
    if ($d -and $d.ContainsKey($key)) { return $d[$key] }
    return $key
}
function TL([string]$ru, [string]$en) {
    if ($script:Lang -eq 'en') { return $en } else { return $ru }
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
    '⚙ Оптимизировать Windows и игру' = '⚙ Optimize Windows + game'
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
}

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
    $gpu = @{ name = 'GPU не определён'; vram = 0 }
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
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Bd" CornerRadius="11" Background="#14FFFFFF" BorderBrush="#26FFFFFF" BorderThickness="1" Padding="12,9">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#26FFFFFF"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#0DFFFFFF"/>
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
                <Setter TargetName="Bd" Property="Background" Value="#26FFFFFF"/>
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
      <RadialGradientBrush Center="0.85,0.05" GradientOrigin="0.85,0.05" RadiusX="0.95" RadiusY="0.95">
        <GradientStop Color="#5C2A0C" Offset="0"/>
        <GradientStop Color="#2A0F26" Offset="0.35"/>
        <GradientStop Color="#120A1C" Offset="0.7"/>
        <GradientStop Color="#080511" Offset="1"/>
      </RadialGradientBrush>
    </Border.Background>

    <Grid>
      <!-- decor -->
      <!-- video background -->
      <Grid x:Name="VideoLayer" IsHitTestVisible="False" ClipToBounds="True">
        <Grid.Clip>
          <RectangleGeometry Rect="0,0,1200,880" RadiusX="22" RadiusY="22"/>
        </Grid.Clip>
        <MediaElement x:Name="BgVideo" Stretch="UniformToFill" IsMuted="True" Volume="0"
                      LoadedBehavior="Manual" UnloadedBehavior="Manual" Opacity="0.38"/>
        <Border>
          <Border.Background>
            <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
              <GradientStop Color="#CC080511" Offset="0"/>
              <GradientStop Color="#A60A0712" Offset="0.42"/>
              <GradientStop Color="#F20A0712" Offset="1"/>
            </LinearGradientBrush>
          </Border.Background>
        </Border>
      </Grid>
      <Grid IsHitTestVisible="False" ClipToBounds="True">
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
          <ColumnDefinition Width="86"/>
          <ColumnDefinition Width="*"/>
        </Grid.ColumnDefinitions>
        <Grid.RowDefinitions>
          <RowDefinition Height="*"/>
          <RowDefinition Height="34"/>
        </Grid.RowDefinitions>

        <!-- rail -->
        <Border Grid.Column="0" Grid.RowSpan="2" BorderBrush="#1CFFFFFF" BorderThickness="0,0,1,0" Background="#3D08050F">
          <StackPanel Margin="0,22,0,16" HorizontalAlignment="Center">
            <Border Width="48" Height="48" CornerRadius="16" Background="#120A1E" BorderBrush="#33FF5C86" BorderThickness="1">
              <Grid>
                <Viewbox Margin="8">
                  <Canvas Width="800" Height="900">
                    <Path Data="M240 210 H350 L400 260 V540 H600 V660 L560 700 H240 Z" Fill="Transparent" Stroke="#FF5C86"
                          StrokeThickness="16" StrokeLineJoin="Miter" Opacity="0.4" RenderTransformOrigin="0.5,0.5">
                      <Path.RenderTransform><SkewTransform AngleX="-9"/></Path.RenderTransform>
                    </Path>
                    <Path Data="M240 210 H350 L400 260 V540 H600 V660 L560 700 H240 Z" Stroke="#FFF3DA"
                          StrokeThickness="7" StrokeLineJoin="Miter" StrokeStartLineCap="Square" StrokeEndLineCap="Square" RenderTransformOrigin="0.5,0.5">
                      <Path.Fill>
                        <LinearGradientBrush StartPoint="0.05,0" EndPoint="0.85,1">
                          <GradientStop Color="#FF4D9D" Offset="0"/>
                          <GradientStop Color="#FF6A3D" Offset="0.34"/>
                          <GradientStop Color="#FF9A2E" Offset="0.68"/>
                          <GradientStop Color="#FFD94A" Offset="1"/>
                        </LinearGradientBrush>
                      </Path.Fill>
                      <Path.RenderTransform><SkewTransform AngleX="-9"/></Path.RenderTransform>
                    </Path>
                  </Canvas>
                </Viewbox>
              </Grid>
            </Border>
            <TextBlock Text="LARPX" FontSize="8.5" Foreground="#8E79A8" HorizontalAlignment="Center" Margin="0,8,0,26"/>
            <Button x:Name="RailPlay" Style="{StaticResource RailBtn}" Content="&#9654;" ToolTip="Запустить игру"/>
            <Button x:Name="RailGfx"  Style="{StaticResource RailBtn}" Content="&#9889;" ToolTip="Оптимальные настройки"/>
            <Button x:Name="RailShaders" Style="{StaticResource RailBtn}" Content="&#9672;" ToolTip="Шейдеры: кэш и предзагрузка"/>
            <Button x:Name="RailProc" Style="{StaticResource RailBtn}" Content="&#9636;" ToolTip="Процессы и память"/>
            <Button x:Name="RailOv" Style="{StaticResource RailBtn}" Content="&#9678;" ToolTip="Оверлеи и фон"/>
            <Button x:Name="RailAdv" Style="{StaticResource RailBtn}" Content="&#10022;" ToolTip="Советник: разрешение, советы, прогноз FPS"/>
            <Button x:Name="RailStats" Style="{StaticResource RailBtn}" Content="&#128202;" ToolTip="Статистика (только для автора)" Visibility="Collapsed"/>
            <Button x:Name="RailFolder" Style="{StaticResource RailBtn}" Content="&#128193;" ToolTip="Папка LarpX"/>
          </StackPanel>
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
                <TextBlock Text="LARPX" FontFamily="Bahnschrift" FontSize="26" FontWeight="Bold" Foreground="#FFF6FB"/>
                <Border Background="#26FF2E6A" CornerRadius="6" Padding="7,2" Margin="12,4,0,0" VerticalAlignment="Center">
                  <TextBlock Text="GTA VI" FontSize="9.5" FontWeight="Bold" Foreground="#FF7FA6"/>
                </Border>
                <Border Background="#1AFFFFFF" CornerRadius="6" Padding="7,2" Margin="6,4,0,0" VerticalAlignment="Center">
                  <TextBlock Text="v1.8.1" FontSize="9.5" FontWeight="Bold" Foreground="#B9A6D2"/>
                </Border>
              </StackPanel>
              <TextBlock Text="GRAND THEFT AUTO VI · LARPCITY v1.3.0 · VICE CITY MODE"
                         FontSize="9.5" Foreground="#9A86B4" Margin="0,3,0,0"/>
            </StackPanel>

            <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center" Margin="0,0,16,0">
              <Border x:Name="GpuChip" Background="#14FFFFFF" BorderBrush="#26FFFFFF" BorderThickness="1" CornerRadius="12" Padding="12,6" Margin="0,0,12,0">
                <StackPanel Orientation="Horizontal">
                  <Ellipse Width="7" Height="7" Fill="#39F0C8" VerticalAlignment="Center" Margin="0,0,8,0"/>
                  <TextBlock x:Name="TxtGpuChip" Text="определяю видеокарту…" FontSize="10.5" Foreground="#D9CBEA" VerticalAlignment="Center"/>
                </StackPanel>
              </Border>
              <Button x:Name="BtnBell" Content="&#128276;" Width="34" Height="28" Style="{StaticResource WinBtn}" Margin="0,0,6,0" ToolTip="Уведомления вкл/выкл"/>
              <Button x:Name="BtnVideo" Content="&#9638;" Width="34" Height="28" Style="{StaticResource WinBtn}" Margin="0,0,6,0" ToolTip="Видеофон / Video background"/>
              <Button x:Name="BtnTheme" Content="&#9680;" Width="34" Height="28" Style="{StaticResource WinBtn}" Margin="0,0,6,0" ToolTip="Тема / Theme"/>
              <Button x:Name="BtnSound" Content="&#9834;" Width="34" Height="28" Style="{StaticResource WinBtn}" Margin="0,0,6,0" ToolTip="Звуки / Sound"/>
              <Button x:Name="BtnLang" Content="EN" Width="44" Height="28" Style="{StaticResource WinBtn}" Margin="0,0,12,0" ToolTip="Language / Язык"/>
              <Button x:Name="BtnQuit" Content="&#9211;" Width="34" Height="28" Style="{StaticResource WinBtn}" Margin="0,0,6,0" ToolTip="Полностью закрыть и выгрузить процессы"/>
              <Button x:Name="BtnMin" Content="&#8212;" Width="36" Height="28" Style="{StaticResource WinBtn}"/>
              <Button x:Name="BtnClose" Content="&#10005;" Width="36" Height="28" Style="{StaticResource WinBtn}" Margin="8,0,0,0"/>
            </StackPanel>
          </Grid>

          <Grid Grid.Row="1" Margin="24,0,24,6">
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
                  <Button x:Name="BtnAutoTune" Content="⚙ Оптимизировать Windows и игру" Style="{StaticResource Ghost}" Margin="0,8,0,0" Height="36"/>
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
                    </Grid.RowDefinitions>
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

            <StackPanel Margin="0,12,0,0">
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
              <CheckBox x:Name="ChkNv" Style="{StaticResource Check}">
                <StackPanel Orientation="Horizontal">
                  <Ellipse Width="8" Height="8" Fill="#FFB03B" VerticalAlignment="Center" Margin="0,0,6,0"/>
                  <TextBlock Text="NVIDIA: поднять shader heap через nv-profile --mb 2048 (нужен админ)" VerticalAlignment="Center"/>
                </StackPanel>
              </CheckBox>
            </StackPanel>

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
              <Button x:Name="BtnZipLogs" Content="zip-logs" Style="{StaticResource Ghost}" Width="96" Margin="0,0,8,0"
                      ToolTip="Собрать логи в архив для багрепорта"/>
              <Button x:Name="BtnConfigCheck" Content="config" Style="{StaticResource Ghost}" Width="96"
                      ToolTip="Показать пути кэша, данных и игры"/>
              <Button x:Name="BtnCopyCmd" Content="copy cmd" Style="{StaticResource Ghost}" Width="96" Margin="8,0,0,0" ToolTip="Скопировать команду запуска в буфер"/>
              <Button x:Name="BtnRuntime" Content="Рантайм" Style="{StaticResource Ghost}" Width="164" Margin="8,0,0,0"
                      ToolTip="Папка с bin\larp.exe, чьи кэш, данные и настройки использовать"/>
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
      <Grid x:Name="ToastHost" VerticalAlignment="Top" HorizontalAlignment="Right" Margin="0,78,18,0" IsHitTestVisible="False">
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
              </StackPanel>
              <Button x:Name="BtnCloseStats" Content="&#10005;" Width="34" Height="28" HorizontalAlignment="Right" VerticalAlignment="Top" Style="{StaticResource WinBtn}"/>
            </Grid>
            <TextBlock x:Name="TxtStatsNote" TextWrapping="Wrap" FontSize="9.5" Foreground="#7E6A99" Margin="0,8,0,0"
                       Text="Здесь только счётчики скачиваний релизов с GitHub. Персональные данные не собираются и никуда не отправляются."/>
            <TextBox x:Name="TxtStats" Height="250" Margin="0,12,0,0" IsReadOnly="True" BorderThickness="0" Background="#14FFFFFF"
                     Foreground="#E7DCF6" FontFamily="Consolas" FontSize="11" TextWrapping="Wrap" VerticalScrollBarVisibility="Auto"/>
            <TextBlock x:Name="TxtStatsWhen" Text="" FontSize="9.5" Foreground="#8FF3DE" Margin="0,8,0,0" TextWrapping="Wrap"/>
            <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,16,0,0">
              <Button x:Name="BtnStatsRefresh" Content="Обновить" Style="{StaticResource Ghost}" Width="130" Margin="0,0,10,0"/>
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
    </Grid>
  </Border>
</Window>
'@

if ($script:Lang -eq 'en') { foreach ($k in ($xamlEn.Keys | Sort-Object Length -Descending)) { $xaml = $xaml.Replace($k, $xamlEn[$k]) } }
if ($script:Theme -ne 'vice') { $tm = $themeMaps[$script:Theme]; if ($tm) { foreach ($k in $tm.Keys) { $xaml = $xaml.Replace($k, $tm[$k]) } } }
$reader = New-Object System.Xml.XmlNodeReader ([xml]$xaml)
$win = [Windows.Markup.XamlReader]::Load($reader)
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
$script:CacheSrc = [ordered]@{
    larp = @{ label = 'Larp'; path = (Join-Path $script:RecompRoot 'Larp\cache') }
    cnf  = @{ label = 'CNF-Larp'; path = (Join-Path $script:RecompRoot 'CNF-Larp\cache') }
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

$opt = Read-Options
if ($opt['frame_rate'] -in '30', '40', '60') { $state.fps = $opt['frame_rate'] }
if ($opt['stream_budget'] -match '^\d+$') { $state.budget = [int]$opt['stream_budget'] }
if ($SettingsIni) {
    $v = Get-IniValue $SettingsIni 'upscaler' 'default';       if ($v -ne 'default') { $state.upscaler = $v }
    $v = Get-IniValue $SettingsIni 'upscaler_mode' 'default';  if ($v -ne 'default') { $state.mode = $v }
    $v = Get-IniValue $SettingsIni 'frame_generation' 'default'; if ($v -ne 'default') { $state.fg = $v }
    $v = Get-IniValue $SettingsIni 'frame_generator' 'default';  if ($v -ne 'default') { $state.gen = $v }
    $v = Get-IniValue $SettingsIni 'reflex' 'default';         if ($v -ne 'default') { $state.reflex = $v }
    $v = Get-IniValue $SettingsIni 'texture_detail' 'default'; if ($v -ne 'default') { $state.tex = $v }
}
if ($state.fg -eq 'default') { $state.fg = '2x' }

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

function Save-Config {
    $lines = @(
        '; Настройки запуска LarpX (читаются при каждом старте игры).',
        '; frame_rate: 30, 40 или 60.',
        "frame_rate = $($state.fps)",
        '; stream_budget: бюджет стриминга текстур и геометрии в МБ.',
        "stream_budget = $($state.budget)"
    )
    [IO.File]::WriteAllText($OptIni, ($lines -join "`r`n") + "`r`n", (New-Object Text.UTF8Encoding($true)))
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
    $fg = if ($p.fg -eq 'off') { 'выключена' } else { "FG $($p.fg)" }
    $tex = switch ($p.tex) { 'full' { 'Full' } '1 level down' { TL '−1 уровень' '−1 level' } default { TL '−2 уровня' '−2 levels' } }
    $res = if ($p.res -eq 'default') { TL 'как в игре' 'as in game' } else { $p.res -replace 'x', '×' }
    $name = if ($script:Lang -eq 'en' -and $p.nameEn) { $p.nameEn } else { $p.name }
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
    $el = N $k; $key = $bind[$k][0]; $val = $bind[$k][1]
    $el.Add_Checked({ param($s, $e) if ($script:syncing) { return }; $state[$key] = $val; Save-Config }.GetNewClosure())
}
$ui.Slider.Add_ValueChanged({ param($s, $e) if ($script:syncing) { return }; $state.budget = [int]$ui.Slider.Value; $ui.Budget.Text = "$($state.budget)"; Sync-UI })

function Get-RuntimeList {
    $list = @($Root)
    $parent = Split-Path $Root -Parent
    foreach ($d in Get-ChildItem $parent -Directory -ErrorAction SilentlyContinue) {
        if ($d.FullName -ne $Root -and (Test-Path (Join-Path $d.FullName 'bin\larp.exe'))) { $list += $d.FullName }
    }
    return $list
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
        if (-not $script:SelfPath -or -not (Test-Path $script:SelfPath)) { throw ('скрипт не найден: ' + $script:SelfPath) }
        try { if ($script:VideoOn) { $ui.Video.Pause() } } catch {}
        $ui.Status.Text = (TL 'Перезапуск с новыми настройками…' 'Restarting with new settings…')
        $proc = Start-Process -FilePath 'powershell.exe' -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', ('"' + $script:SelfPath + '"')) -PassThru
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
        if (-not $ready) { throw 'новое окно не открылось' }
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
(N 'BtnMin').Add_Click({ try { $ui.Video.Pause() } catch {}; $win.Hide(); $script:Tray.ShowBalloonTip(1500, 'LarpX', 'Свёрнуто в трей — лаунчер и игра продолжают работать.', 'Info') })
(N 'BtnClose').Add_Click({ $win.Close() })
(N 'BtnLang').Content = if ($script:Lang -eq 'ru') { 'EN' } else { 'RU' }
(N 'BtnSound').Opacity = if ($script:SoundOn) { 1 } else { 0.4 }
(N 'BtnTheme').Content = switch ($script:Theme) { 'violet' { '◐' } 'ice' { '❄' } default { '◑' } }
(N 'BtnLang').Add_Click({
    $script:Lang = if ($script:Lang -eq 'ru') { 'en' } else { 'ru' }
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
    $ui.Overlay.Visibility = 'Visible'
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
        'F7' { $e.Handled = $true; $ui.Overlay2.Visibility = 'Visible'; $ui.TxtPreflight.Text = Get-Preflight }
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
    $bucket = $b
    (N "SegVram$b").Add_Click({ param($s, $e) Select-Preset $bucket }.GetNewClosure())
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

function Start-Game {
    if (-not $GameDir -or -not (Test-Path (Get-TitlePath))) {
        $ui.Status.Text = TL 'Не найдена игра: проверь game-dir.txt (configure.cmd)' 'Game not found: check game-dir.txt (configure.cmd)'
        return
    }
    if ($script:proc -and -not $script:proc.HasExited) { return }
    Save-Config
    New-Item -ItemType Directory -Force $LogDir | Out-Null
    $env:LARP_CACHE_DIR = Join-Path $RT 'cache'
    $env:LARP_DATA_DIR  = Join-Path $RT 'data'
    $env:LARP_FRAME_RATE = $state.fps
    $env:LARP_DLSS_PATH = Join-Path $BinDir 'dlss'
    $env:LARP_FSR_PATH  = Join-Path $BinDir 'fsr'
    $argList = @('run', ('"' + (Get-TitlePath) + '"'), '--execute')
    if ($state.profile -eq 's') { $argList += @('--console', 'series-s') }
    $argList += @('--stream-budget', "$($state.budget)")
    $argList += @('--', '-skipToIIS')
    try {
        $script:proc = Start-Process -FilePath $LarpExe -ArgumentList $argList -WorkingDirectory $Root -PassThru `
            -NoNewWindow -RedirectStandardOutput $PlayLog -RedirectStandardError $ErrLog
        if ($script:fpsHistory) { $script:fpsHistory.Clear() }
        Reset-Graph
        $script:warmup = $false
        $script:ProcStart = Get-Date
        $ui.State.Text = TL 'ИГРА ЗАПУЩЕНА' 'GAME IS RUNNING'
        $ui.LaunchText.Text = TL 'ОСТАНОВИТЬ' 'STOP'
        $ui.Status.Text = "Процесс $($script:proc.Id) · $($state.profile.ToUpper()) · $($state.fps) fps"
        try { $ui.Video.Pause() } catch {}
        Play-Cue 'start'
        Notice 'LarpX' (TL 'Игра запущена — окно можно свернуть в трей' 'Game started — you can hide this window to tray') 'Info'
        Start-SessionMonitor
    } catch {
        $ui.Status.Text = TL 'Ошибка запуска' 'Launch error' + ": $($_.Exception.Message)"
        Play-Cue 'error'
        Notice 'LarpX' ((TL 'Ошибка запуска: ' 'Launch error: ') + $_.Exception.Message) 'Error'
    }
}
function Stop-Game {
    if ($script:proc -and -not $script:proc.HasExited) {
        try { $script:proc.Kill() } catch {}
        Stop-SessionMonitor
        $ui.State.Text = TL 'ОСТАНОВЛЕНО' 'STOPPED'
        $ui.LaunchText.Text = TL 'ЗАПУСТИТЬ ИГРУ' 'LAUNCH GAME'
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
    $env:LARP_CACHE_DIR = Join-Path $RT 'cache'
    $env:LARP_DATA_DIR = Join-Path $RT 'data'
    $env:LARP_FRAME_RATE = $state.fps
    $env:LARP_DLSS_PATH = Join-Path $BinDir 'dlss'
    $env:LARP_FSR_PATH = Join-Path $BinDir 'fsr'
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
(N 'BtnZipLogs').Add_Click({
    try {
        New-Item -ItemType Directory -Force $LogDir | Out-Null
        Start-Process -FilePath $LarpExe -ArgumentList 'zip-logs' -WorkingDirectory $Root -Wait
        $zip = Get-ChildItem $Root -Filter 'larp-logs-*.zip' -File -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending | Select-Object -First 1
        $where = if ($zip) { $zip.FullName } else { $Root }
        $ui.Status.Text = (TL 'Логи: ' 'Logs: ') + $where
        $ui.ShaderLog.Text = (TL 'Архив логов: ' 'Log archive: ') + $where
    } catch { $ui.Status.Text = 'zip-logs: ' + $_.Exception.Message }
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
(N 'BtnRuntime').Add_Click({ Cycle-Runtime })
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

(N 'BtnNv').Add_Click({
    try {
        Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList @(
            '-NoProfile', '-Command',
            "& '$LarpExe' nv-profile --mb 2048; Write-Host ''; Write-Host 'nv-profile применён. Нажми Enter.'; Read-Host | Out-Null"
        )
        $ui.Status.Text = TL 'Запущен nv-profile (подтверди UAC)' 'nv-profile started (confirm UAC)'
    } catch { $ui.Status.Text = "nv-profile: $($_.Exception.Message)" }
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
(N 'BtnLogOpen').Add_Click({ if (Test-Path $PlayLog) { Start-Process notepad.exe $PlayLog } else { $ui.Status.Text = TL 'Лога ещё нет' 'No log yet' } })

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
                $lines.Add('✔ GPU-приоритет для игры: высокая производительность')
            } catch { $lines.Add("✖ GPU-приоритет: $($_.Exception.Message)") }
            try {
                $p = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers'
                $regs.Add((Get-RegState $p $exe)); Set-RegState $p $exe '~ DISABLEDXMAXIMIZEDWINDOWEDMODE' 'String'
                $lines.Add('✔ Оптимизации полного экрана отключены для игры')
            } catch { $lines.Add("✖ Оптимизации полного экрана: $($_.Exception.Message)") }
        }
    }

    if ((N 'ChkLarp').IsChecked) {
        $p = Apply-Preset $state.vram
        $nm = if ($script:Lang -eq 'en' -and $p.nameEn) { $p.nameEn } else { $p.name }
        $lines.Add("✔ " + (TL 'Профиль LarpX' 'LarpX profile') + ": $nm")
        $lines.Add("   " + (TL 'консоль' 'console') + " $($p.profile.ToUpper()), $($p.fps) fps, " + (TL 'бюджет' 'budget') + " $($p.budget) MB")
        $lines.Add("   $($p.upscaler.ToUpper())/$($p.mode), FG $($p.fg), Reflex $($p.reflex), " + (TL 'текстуры' 'textures') + " $($p.tex), " + (TL 'разрешение' 'resolution') + " $($p.res)")
    }

    if ((N 'ChkDefender').IsChecked) {
        try {
            Start-Process powershell.exe -Verb RunAs -ArgumentList @('-NoProfile', '-Command',
                "Add-MpPreference -ExclusionPath '$Root'; Write-Host 'Готово'; Start-Sleep 2")
            $lines.Add((TL '… Defender: запрошено исключение (подтверди UAC)' '… Defender: exclusion requested (confirm UAC)'))
        } catch { $lines.Add("✖ Defender: $($_.Exception.Message)") }
    }
    if ((N 'ChkNv').IsChecked) {
        try {
            Start-Process powershell.exe -Verb RunAs -ArgumentList @('-NoProfile', '-Command',
                "& '$LarpExe' nv-profile --mb 2048; Write-Host 'Готово'; Start-Sleep 2")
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
    if (-not (Test-Path $script:BackupFile)) { $lines.Add('Бэкапа нет — откатывать нечего'); return $lines }
    $b = Get-Content $script:BackupFile -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($b.plan) {
        try { powercfg /setactive $b.plan 2>$null; $lines.Add('✔ План питания восстановлен') }
        catch { $lines.Add('✖ План питания: не удалось') }
    }
    foreach ($r in $b.reg) {
        try { Restore-RegState $r; $lines.Add("✔ Возврат: $($r.name)") }
        catch { $lines.Add("✖ $($r.name): $($_.Exception.Message)") }
    }
    if ($b.when) { $lines.Add(''); $lines.Add("Данные бэкапа: $($b.when)") }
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
        $ui.Overlay2.Visibility = 'Visible'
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
            $el = (Get-Date) - $script:ProcStart
            $ui.Play.Text = if ($script:warmup) { TL 'прогрев: {0:mm\:ss}' 'warm-up: {0:mm\:ss}' -f $el } else { TL 'в игре: {0:mm\:ss}' 'session: {0:mm\:ss}' -f $el }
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
    if (Test-Path $PlayLog) {
        try {
            $tail = Get-Content $PlayLog -Tail 24 -ErrorAction Stop
            $ui.Log.Text = ($tail -join "`r`n")
            $ui.Log.ScrollToEnd()
            $fpsLine = $tail | Where-Object { $_ -match 'fps,' } | Select-Object -Last 1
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

# ---- init ----
$ui.Path.Text = $Root + " · " + (Split-Path $RT -Leaf)
$gpu = Get-GpuInfo
$state.vram = if ($gpu.vram -gt 0) { $gpu.vram } else { 8 }
$ui.GpuChip.Text = if ($gpu.vram -gt 0) { "$($gpu.name) · $($gpu.vram) GB" } else { $gpu.name }
$script:GpuShort = if ($gpu.vram -gt 0) { "$($gpu.name) · $($gpu.vram) GB" } else { $gpu.name }
$ui.VramDetected.Text = TL "`Видеокарта: $($gpu.name) · видеопамять $($state.vram) ГБ" "`GPU: $($gpu.name) · VRAM $($state.vram) GB"
(N 'ChkWindowsSafe').IsChecked = $true
(N 'ChkPower').IsChecked = $true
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
if (Test-Path $PlayLog) {
    $tail = Get-Content $PlayLog -Tail 24 -ErrorAction SilentlyContinue
    if ($tail) { $ui.Log.Text = ($tail -join "`r`n") }
}
Select-Preset (Get-Bucket $state.vram) | Out-Null
$ui.State.Text = TL 'ГОТОВ К ЗАПУСКУ' 'READY TO LAUNCH'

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
$null = $trayMenu.Items.Add('Открыть LarpX')
$null = $trayMenu.Items.Add('Запустить игру')
$null = $trayMenu.Items.Add('Выход')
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

$script:Ver = '1.8.1'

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
        $border.Padding = New-Object System.Windows.Thickness 14,10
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
        [void]$stack.Children.Insert(0, $border)
        $fade = New-Object System.Windows.Media.Animation.DoubleAnimation 0, 1, ([TimeSpan]::FromMilliseconds(180))
        $border.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $fade)
        [void]$script:ToastItems.Add(@{ el = $border; until = (Get-Date).AddSeconds(6) })
        while ($stack.Children.Count -gt 4) { $stack.Children.RemoveAt($stack.Children.Count - 1) }
    } catch {}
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
        $label = "{0} — {1:N0} МБ" -f $p.name, $p.ws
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
    (N 'Overlay4').Visibility = 'Visible'
    Update-ProcPanel
}

# ---- overlays -----------------------------------------------------------
$script:OverlayDefs = @(
    [pscustomobject]@{ label = 'Discord'; procs = @('discord','discordptb','discordcanary'); note = (TL 'оверлей и аппаратное ускорение' 'overlay and hardware acceleration') },
    [pscustomobject]@{ label = 'NVIDIA App / GeForce'; procs = @('nvidia app','nvidia app helper','nvidia overlay','nvidia share','nvidia web helper','nvsphelper64','nvidia geforce experience'); note = (TL 'Alt+Z, ShadowPlay, фильтры' 'Alt+Z, ShadowPlay, filters') },
    [pscustomobject]@{ label = 'Xbox Game Bar'; procs = @('gamebar','gamebarftserver','xboxgamebarwidgets','gamebarelevatedserver'); note = (TL 'виджеты и фоновая запись' 'widgets and background capture') },
    [pscustomobject]@{ label = 'RivaTuner / Afterburner'; procs = @('rtss','rtsshlp64','msiafterburner'); note = (TL 'OSD-счётчик и мониторинг' 'OSD counter and monitoring') },
    [pscustomobject]@{ label = 'OBS / захват'; procs = @('obs64','obs32'); note = (TL 'захват экрана и кодирование' 'screen capture and encoding') }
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
        $val = $r
        $rb.Add_Checked({ param($s, $e) if ($script:syncing) { return }; Set-ResolutionValue $val }.GetNewClosure())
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
'@

function Ensure-MonitorScript {
    if (-not (Test-Path $script:MonitorPath)) {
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

function Get-SessionDiagnosis {
    $l = New-Object System.Collections.Generic.List[string]
    $files = @(Get-ChildItem $LogDir -Filter 'monitor-*.csv' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)
    if ($files.Count -eq 0) { return $null }
    $rows = @()
    try { $rows = @(Import-Csv $files[0].FullName) } catch {}
    if ($rows.Count -lt 10) { return $null }
    $minRam = 999999; $maxVram = 0; $maxCpu = 0; $topName = ''; $topWs = 0; $lowRamHits = 0
    foreach ($r in $rows) {
        $rf = [int]$r.ram_free_mb
        if ($rf -lt $minRam) { $minRam = $rf }
        if ($rf -lt 900) { $lowRamHits++ }
        $vm = [int]$r.vram_used_mb
        if ($vm -gt $maxVram) { $maxVram = $vm }
        $cu = [int]$r.cpu_load
        if ($cu -gt $maxCpu) { $maxCpu = $cu }
        if ([int]$r.top_ws_mb -gt $topWs) { $topWs = [int]$r.top_ws_mb; $topName = [string]$r.top_name }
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

# ---- wiring -------------------------------------------------------------
function Show-AdvPanel {
    (N 'Overlay7').Visibility = 'Visible'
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
    if (-not $script:StatsAt) { $box.Text = TL 'Загружаю счётчики…' 'Loading counters…' }
}

function Complete-StatsRefresh {
    if (-not $script:StatsJob) {
        if ($script:StatsPoll) { $script:StatsPoll.Stop() }
        return
    }
    if ($script:StatsJob.State -eq 'Running') { return }
    $box = N 'TxtStats'
    $when = N 'TxtStatsWhen'
    try {
        if ($script:StatsJob.State -ne 'Completed') {
            if ($box) { $box.Text = TL 'Не удалось получить счётчики GitHub — проверь интернет.' 'Could not read GitHub counters — check the connection.' }
            if ($when) { $when.Text = TL 'Обновление не удалось' 'Refresh failed' }
            return
        }
        $raw = (Receive-Job $script:StatsJob -ErrorAction Stop | Out-String).Trim()
        $data = $raw | ConvertFrom-Json
        if (-not $data.ok) {
            $code = 0
            if ($data.code) { $code = [int]$data.code }
            if ($code -eq 403 -or $code -eq 429) {
                if ($box) { $box.Text = TL 'GitHub ограничил запросы: 60 в час на IP. Это лимит GitHub, а не сбой лаунчера — счётчики вернутся после сброса, обычно в течение часа.' 'GitHub rate limit reached: 60 per hour per IP. This is the GitHub limit, not a launcher failure — counters return after the reset, usually within an hour.' }
                if ($when) { $when.Text = TL 'Лимит GitHub — автообновление приостановлено' 'GitHub limit — auto-refresh paused' }
                Stop-StatsTimer
            } else {
                if ($box) { $box.Text = (TL 'Не удалось получить счётчики GitHub (HTTP ' 'Could not read GitHub counters (HTTP ') + $code + ').' }
                if ($when) { $when.Text = TL 'Обновление не удалось' 'Refresh failed' }
            }
            return
        }
        if ($box) { $box.Text = Format-StatsText $data }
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
    (N 'Overlay6').Visibility = 'Visible'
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
        $p = $path; $n = $name; $v = $value; $k = $kind; $lb = $label
        return [pscustomobject]@{
            label = $lb
            run = {
                if ($p -notlike 'HKCU:*') { throw (TL 'запрещённый путь: ' 'forbidden path: ') + $p }
                $script:TuneRegs.Add((Get-RegState $p $n))
                Set-RegState $p $n $v $k
                return $lb
            }.GetNewClosure()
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
                $res = & $step.run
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

# ---- 1.8: game folder auto-detect --------------------------------------
function Find-GameDir {
    $patterns = @('game_scarlett_master.exe')
    $roots = New-Object System.Collections.Generic.List[string]
    $roots.Add((Split-Path $Root -Parent))
    $roots.Add($Root)
    $roots.Add((Join-Path $env:USERPROFILE 'Downloads'))
    $roots.Add((Join-Path $env:USERPROFILE 'Desktop'))
    foreach ($base in $roots) {
        try {
            if (-not (Test-Path $base)) { continue }
            foreach ($dir in @(Get-ChildItem $base -Directory -ErrorAction SilentlyContinue)) {
                foreach ($p in $patterns) {
                    if (Test-Path (Join-Path $dir.FullName $p)) { return $dir.FullName }
                    $g = Join-Path $dir.FullName 'Game'
                    if (Test-Path (Join-Path $g $p)) { return $g }
                }
            }
        } catch {}
    }
    return $null
}

if (-not $GameDir -or -not (Test-Path (Get-TitlePath))) {
    $found = Find-GameDir
    if ($found) {
        $script:GameDir = $found
        try { Set-Content -Path $GameDirFile -Value $found -Encoding UTF8 } catch {}
        $ui.Status.Text = (TL 'Игра найдена автоматически: ' 'Game found automatically: ') + $found
    }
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
[void]$win.ShowDialog()


















