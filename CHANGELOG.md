# Changelog

## 2.7.0
- Полный английский перевод интерфейса: все надписи, подсказки и панели XAML, каталог из 300 твиков (включая 98 ранее непереведённых названий и все группы), статусы, уведомления и служебные сообщения (список твиков, отчёт статистики, проверка целостности, трей, options.ini-комментарии, диалоги). Аудит окна в английском режиме — 0 русских строк.
- Новые языки: украинский, немецкий, испанский. Кнопка языка в шапке циклически переключает RU → EN → UK → DE → ES и показывает текущий код (RU/EN/UK/DE/ES); выбор сохраняется в `ui.json`.
- Переводы интерфейса для новых языков лежат в `lang\uk.json`, `lang\de.json`, `lang\es.json` (пары «русская строка → перевод» для XAML, групп твиков; словарь `tl` для динамических сообщений). Если ключа нет — используется английский.
- Параметры запуска: `-UiLang en|uk|de|es` (принудительный язык) и `-I18nAudit` (обход окна, запись не переведённых строк в `i18n-audit-<язык>.txt`).
- Уведомления/логи, которые задаются кодом (TL), для UK/DE/ES пока показываются по-английски; названия твиков в каталоге для этих языков — английские (группы переведены). Базу `tl` в `lang\*.json` можно дополнять.

## 2.6.0
- Telegram вместо Discord: кнопка в сайдбаре, аватарка, ссылка `https://t.me/larpxcommunity`; всплывающее уведомление теперь просит подписаться на Telegram-канал @larpxcommunity и кликабельно.
- «Хранилище настроек» (кнопка «Пресеты» в сайдбаре): готовые конфиги Marshall Majestic (Качество / Баланс / Производительность) и файлы `settings.ini`, `settings (1).ini` из папки `presets` — применить в один клик с бэкапом.
- «100% сюжет (сейвы)»: кнопка скачивает `saves.zip` с релиза, устанавливает сохранения в `$ProfileDir\saves` и сохраняет бэкап старых сейвов.
- Кнопка «Настройки Marshall» убрана с главной — её место заняла «100% сюжет (сейвы)».

## 2.5.0
- New: **TURBO** button on the Home screen — one click applies the MAX FPS preset, frees VRAM by closing background apps (Lively, WidgetBoard, mpv, Steam web helper, Copilot and similar) with a confirmation list, switches VODKA ray tracing off, turns on Game Mode / turns off Game DVR and the Game Bar startup panel via HKCU (backup in `backup\turbo-backup.json`) and raises the game process priority to High.
- The launcher now sets the game process priority to High automatically on launch while TURBO is on.
- Honest note: measured on an 8 GB RTX 5060, background + settings give roughly 5–15%, not multiple times — the launcher cannot change the layer's frame cost.


## 2.4.0
- New: “Maintenance” panel (Tools → 🛠 Обслуживание) — five integrity checks at once: the game executable, the active runner, the runner `bin` (with DLSS files in `bin\dlss`), broken `cache`/`data` junctions and the game folder. One click “Fix” recreates the broken junctions.
- New: the maintenance panel includes a disk manager: shader cache, logs, backups and setups with real sizes and file counts, plus one-click cleanup — logs older than 7 days, report files, and the shader cache (only after confirmation).
- New: in-game overlay (Tools → 🖥 Оверлей в игре): a frameless always-on-top strip over the game with FPS, GPU load, temperature, CPU, VRAM and RAM. It appears automatically when the game starts, hides with the game and stays click-through.
- New: crash diagnosis now also recognises overheating (GPU ≥ 86 °C, CPU ≥ 95 °C during the last session), missing game files or suspicious empty DLLs in `bin`, and third-party overlay hooks (RTSS, Afterburner, Discord, Game Bar) — each with its own fix action.
- Fixed: the integrity check no longer reports DLSS files as missing when they live in the runner's `bin\dlss` folder.

## 2.3.0
- New: “Setups” tab — tick Windows tweaks, save them as `setups\<name>.json`, copy the file to another PC and apply with one click. Setups also store the game profile (fps, budget, upscaler, FG, textures).
- New: a catalog of **300 Windows tweaks** in `tweaks.json` with groups (Games, Explorer, Privacy, Store, Search, Network, Input, Graphics, Disk, Security) and risk marks: 256 safe, 27 careful, 17 dangerous.
- New: search and risk filter in the catalog, red/orange colouring, confirmation before dangerous tweaks, automatic `backup\windows-backup.json` for rollback.
- New: “Open setups folder” button to drop your own JSON files into the launcher.

## 2.2.1
- New: the Discord button now opens the community server — https://discord.gg/rnX4stanG (built into the launcher and `ui.json`).
- New: a clickable Discord promo toast appears 15 seconds after launch and repeats every 30 minutes; clicking it opens the server.
- Fixed: the promo respects the notification toggle (🔔).

## 2.2.0
- New: two more port cards — SHADDER (93% ready, violet) and Kelvaroq (coming soon, orange).
- New: the trailer background is back — its clip rectangle was stuck at 1200×880 and now covers the whole window.
- New: 13 more per-user Windows tweaks: network throttling off, SystemResponsiveness 10, Aero Shake off, taskbar widgets and news off, Bing/Cortana off, tips and promotional offers off (31 tweaks in total).
- New: richer statistics — launcher launches, uptime, last four sessions, crash-log state, free disk space, active profile and runtime, plus a “Report” button right in Statistics.
- Fixed: the launcher now remembers its own launch counter in `ui.json`.

## 2.1.0
- New: every tab now follows the Home dashboard style — Tools with four cards, Logs with search and an “errors only” filter, Runners and Statistics with card layouts and captions, Settings with a “what to enable” card.
- New: low-overhead live monitoring — CPU and VRAM come from native performance counters every 2 s, RAM from a single API call, and GPU utilisation is sampled every 12 s in a background runspace, so the window never freezes. Monitoring pauses while the window is minimised and updates the label only when the numbers change.
- New: “BuildWatch” (port status) and “GTA VI Mods” buttons on the Home screen and in Tools.
- New: Discord and GitHub moved to the sidebar above “Check for update”.
- New: Clancy Larp card is pink at 92% ready, Whiskey is blue at 93% ready.
- New: crash diagnosis recognises VRAM, DLL, driver (TDR), shader-cache and path failures and offers a one-click “Fix”; WARN-only log lines no longer trigger it.
- Fixed: an empty last-error.log no longer shows the “last run logged an error” banner.

## 2.0.0
- New: “Port Runner Dashboard” home screen — text sidebar (Home / Runners / Logs / Settings / Tools / Statistics), six runner cards with live status, chips and an in-window log console.
- New: “Add Port / Build” asks for a folder, adds it as a runner (or updates the game folder) and makes it active.
- New: Discord and GitHub buttons under the links; the Discord one says the author's community is coming soon.
- New: the session monitor also logs GPU temperature, power, core and memory clocks, fan speed, CPU temperature (when the board exposes it) and CPU clock.
- New: while the game runs the status line shows live «GPU %, °C, CPU °C» and warns once when the GPU passes 86 °C or the CPU 95 °C.
- New: after every session a short report is written to `logs\reports\session-*.md` (FPS average/min, VRAM peak, GPU load and temperature, CPU peak, top background process).
- New: “Report” button builds an anonymised support zip (`logs\reports\support-*.zip`): summary, last error, game log tail, monitor CSV, hardware — user name, profile path and PC name are replaced with placeholders — then offers to open a pre-filled GitHub issue.
- New: the last-session card now shows temperature peaks and a one-line peak summary.
- New: if the previous run left an error, the status line points at the “Report” button.
- Changed: `monitor.ps1` is updated automatically when an older copy is found.

## 1.9.0
- New: runners are found by their marker files, not by folder names — anywhere within 3 levels of Desktop, Downloads, Documents, the user profile, `C:\Games`/`D:\Games`, the game folder and every fixed drive (2 levels on a drive, `Windows`/`Program Files`/`Users`/caches skipped). Names with spaces and Cyrillic work; a runner may sit inside the repack as `Game\Larp`.
- New: the game itself is found through `game-dir.txt` of every runner first, then by `game_scarlett_master.exe` in those same places, so a renamed repack or a game on another drive no longer breaks the launch.
- New: `LarpX.ps1 -ScanOnly` prints the detected runners, their kinds, `game-dir` hints and the search timings — a one-command way to check detection on someone else's PC.
- New: a quiet background pass goes deeper (repeated nested folders, up to 6 levels, 12 000 folders per drive) a few seconds after the window opens; new runners show up in the picker without a manual scan.
- Fixed: switching the runner now re-reads that runner's `options.ini` / `settings.ini`, so fps, budget and upscaler no longer stay from the previous runner.
- Fixed: stopping the game no longer triggers the “game exited” watchdog message; the watchdog is cancelled on a manual stop.
- Fixed: the game log card updates only when the log actually changed (no scroll jump every second).
- Fixed: an empty runner list explains what to do instead of showing a blank panel.
- Fixed: a launcher folder is recognised by `LarpX.exe` too, not only by `LarpX.ps1`.
- New: “Through what to launch” picker on the runtime button — a list of the runners found on the PC with their kind (Larp / CNF-Larp → `bin\launch.ps1`, VODKA → `vodka-launcher.exe`).
- New: the launcher itself and `LarpStarter` are never offered as runners — LarpX stays a launcher, the game is always started by a real runner.
- New: if `ui.json` still points at LarpX or at a removed folder, the launcher switches to the first real starter (Desktop / Downloads / `C:\Games` / next to the game) on start.
- New: VODKA is started through `vodka-launcher.exe`; `launcher-config.json` is kept in sync (`paths.gameDir`, `paths.larpExe`) so VODKA no longer points at a deleted `vodka-win64` folder.
- New: runner folders are checked before launch: a `cache` / `data` junction whose target is gone is repaired (cache re-linked to a runner that has shaders, data re-created) instead of the game dying with `os error 183`.
- New: 18 more per-user Windows tweaks (Multimedia “Games” profile, GPU priority, FSE, Game DVR / capture off, Game Bar, background apps, search, silent installs, shell startup delay) — all HKCU, backup + rollback.
- Fixed: the game log is read as UTF-8 and ANSI colour codes are stripped, so the log card is readable instead of `РЎРѕРІРµС‚РЅРёРє`.
- Fixed: `options.ini` is edited in place — comments and unknown keys of the runner survive instead of being overwritten by two lines.
- Fixed: `options.ini` / `settings.ini` / `game-dir.txt` are resolved against the selected runner, not the launcher folder.
- Fixed: a launch that dies at once now reports the first `Error:` line from the game log instead of silently staying on “Game is running”.
- Fixed: the “Optimize Windows and game” label is now “Optimize Windows” (no “and game”).
- Fixed: duplicate entries in the runner list (same folder with and without a trailing slash).
- Fixed: single instance — a second launcher window no longer opens.

## 1.8.0

- New: CPU / RAM / disk / screen auto-detect, shown in the header chip and in the tuning window.
- New: “Memory” panel (▤) — top background processes with RAM, VRAM-hungry apps pre-ticked, one click closes the selection. System processes are never listed or closed.
- New: “Overlays” panel (◎) — finds Discord, NVIDIA App / GeForce, Xbox Game Bar, RivaTuner / Afterburner, OBS and disables them in one click.
- New: “Advisor” panel (✦) — in-game resolution (written to `settings.ini`), hardware advice and a heuristic FPS estimate.
- New: two intents in auto-pick — “Красиво” (quality) and “Плавно” (smooth) — adjust the preset before it is applied.
- New: notification centre: in-app toasts, tray balloons and a 🔔 toggle; stored as `notify` in `ui.json`.
- New: owner-only stats tab (📊): public GitHub release counters only, no telemetry and nothing is uploaded.
- New: autonomous session monitor `monitor.ps1` samples RAM / VRAM / GPU / CPU while the game runs; the next launch shows a “last session” diagnosis card with the likely cause of the FPS drop.
- New: GTA VI trailer is picked up from `Downloads\gta6_trailer_1920.mp4` into `media\trailer.mp4` on first run.
- Windows tuning is animated: progress bar, per-step log, 430 ms between steps, backup written first, rollback unchanged.
- Fixed: the `TxtPreflight` key mismatch that crashed the launcher on “Optimize Windows and game” (and on F7).
- Fixed: `$host` clash in the toast renderer (PowerShell read-only automatic variable) which killed the window.
- Fixed: FPS estimate no longer uses DPI-scaled screen size and is capped to a sane value.
- Tweak: Memory Compression / Secure System excluded from the process list.

## 1.4.0
- New: “Shaders” panel — scans and imports the `shaders` / `pipelines` cache from the neighbouring `Larp` and `CNF-Larp` folders (robocopy, optional dstorage).
- New: GTA VI-style “L” logo instead of the `LX` badge, plus an application icon.
- New: `LarpX.exe` build (C# wrapper) and the repository layout.
- FPS graph: smooth curve, gradient fill, halo, last-sample dot, dashed target line, peak label, auto-scale with headroom.
- Taller window (1200×975), more compact cards — every service button is fully visible.
- Shaders button in the rail and in the Service card.

## 1.3.0
- Trailer video background with the `▦` toggle.
- Three themes: vice / violet / ice.
- Sounds via Win32 `Beep`, tray notifications.
- Fixed the restart when switching themes, added `last-error.log`.

## 1.2.0
- Windows auto-tune with backup and rollback.
- VRAM presets, preflight checks.

## 1.1.0
- Reads `options.ini` / `settings.ini`, writes the profile, log and average FPS.

## 1.0.0
- First version: start LarpCity, log, status.


