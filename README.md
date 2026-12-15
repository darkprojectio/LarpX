# LarpX

A desktop launcher for **GTA VI Recomp / LarpCity**: VRAM-based profiles, shader-cache preload, live FPS graph and safe Windows tuning — all in one window, no console.

![LarpX](assets/screenshot.png)

<div align="center">
  <h2>📊 Статистика репозитория</h2>
  <a href="https://sunsetcomp.github.io/LarpX/"><strong>Открыть интерактивную статистику LarpX →</strong></a>
  <br><br>
  <a href="https://sunsetcomp.github.io/LarpX/"><img alt="GitHub stars" src="https://img.shields.io/github/stars/sunsetcomp/LarpX?style=for-the-badge&color=9ee870"></a>
  <a href="https://sunsetcomp.github.io/LarpX/"><img alt="GitHub forks" src="https://img.shields.io/github/forks/sunsetcomp/LarpX?style=for-the-badge&color=9ee870"></a>
  <a href="https://sunsetcomp.github.io/LarpX/"><img alt="GitHub downloads" src="https://img.shields.io/github/downloads/sunsetcomp/LarpX/total?style=for-the-badge&color=9ee870"></a>
  <p><sub>Данные обновляются примерно раз в 5 минут. Скачивания не равны числу уникальных пользователей.</sub></p>
</div>

## Features

- **Start and stop the game** with one button; the launch log is shown in the window.
- **Console profile**: Series S / Series X, 30 / 40 / 60 fps cap, stream budget 2000–6400 MB.
- **Auto-pick by VRAM**: 4 / 6 / 8 / 12 / 16 GB → console, fps, budget, upscaler (DLSS/FSR), mode, frame generation, Reflex, textures, resolution. Two intents: **Красиво** (quality) and **Плавно** (smooth).
- **System sense**: CPU, cores/threads, RAM, disk, screen and GPU are detected automatically and shown in the header.
- **Memory guard (▤)**: shows the background processes that hold RAM/VRAM on an 8 GB card and closes the ticked ones in one click. System processes are never listed.
- **Overlay guard (◎)**: detects Discord, NVIDIA App / GeForce, Xbox Game Bar, RivaTuner / Afterburner and OBS, and disables them in one click.
- **Advisor (✦)**: sets the in-game resolution through `settings.ini`, gives tips for your build and estimates the expected FPS.
- **Session monitor**: `monitor.ps1` samples RAM / VRAM / GPU / CPU during the game; the next launch shows what most likely caused the FPS drop.
- **Shader cache** (the “◈ Shaders” button): scans `cache\shaders` and `cache\pipelines` in LarpX, `Larp` and `CNF-Larp`, shows how many files are missing and pulls them from a ready folder — no more one-hour shader compile on first launch.
- **FPS graph**: smooth curve, gradient fill, target line, 40-sample average.
- **Windows auto-tune** (HKCU only): Game Mode, Game DVR, mouse acceleration, GPU preference, fullscreen optimizations, power plan. Applied step by step with a progress bar; everything is written to `backup\windows-backup.json` first, and “Roll back” restores it.
- **nv-profile** and **Defender exclusion** — only after an explicit UAC prompt.
- **Notifications**: in-app toasts plus tray balloons, with a 🔔 on/off switch.
- **Owner stats (📊)**: release download counters from the public GitHub API; no telemetry is collected or sent.
- Themes (vice / violet / ice), trailer video background, sounds, tray, hotkeys, RU/EN UI.

## Requirements

- Windows 10/11 x64, PowerShell 5.1, .NET Framework 4.8 (shipped with Windows).
- The `LarpX` folder must sit next to the `Larp`, `CNF-Larp`, `Game` and `Launcher` folders of the repack: `bin\larp.exe` and `game-dir.txt` are taken from there.

## Installation

1. Unpack the archive into your `LarpX` folder (where `LarpX.ps1`, `bin\`, `data\` already live).
2. Check the game path in `game-dir.txt` or run `configure.cmd`.
### Choosing the game folder

The path in `game-dir.txt` points to the folder that holds `game_scarlett_master.exe`. In a normal repack that is `...\GTA.6.Recomp-InsaneRamZes\Game`, next to `Larp` and `CNF-Larp`.

Use **Service → Game folder…** and pick:

- `Game` — the game itself;
- the repack root (`GTA.6.Recomp-InsaneRamZes`) — LarpX finds `Game` inside it;
- `Larp` or `CNF-Larp` — LarpX looks for the game in the neighbouring `Game` folder.

The choice is saved to `game-dir.txt`, and dragging any of those folders onto the launcher window does the same. Note that `Larp` and `CNF-Larp` contain the launcher builds themselves: the game exe lives only in `Game`.
3. Start `LarpX.exe` (or `LarpX.cmd` if your antivirus blocks the exe).

`LarpX.exe` is only a wrapper: it starts `powershell -STA -File LarpX.ps1` without a console window. All logic is open in `LarpX.ps1`.

## Shader cache

The first LarpCity launch compiles shaders for 30–60 minutes. The “Shaders” panel solves that:

| Source | What it shows |
|---|---|
| `LarpX\cache` | current launcher cache |
| `Larp\cache` | cache of the neighbouring official build |
| `CNF-Larp\cache` | cache of the older repack build |

“Import from Larp” runs `robocopy` and copies the missing shader, pipeline and image files into `LarpX\cache`. The **dstorage** checkbox also copies the DirectStorage cache (+1–3 GB, faster world streaming). Nothing is deleted, and the import refuses to run while the game is running.

## Hotkeys

| Key | Action |
|---|---|
| `F5` | start / stop the game |
| `F6` | VRAM presets |
| `F7` | Windows auto-tune |
| `Esc` | close the overlay |

## Building LarpX.exe

```powershell
powershell -ExecutionPolicy Bypass -File build\build-exe.ps1
```

The script compiles `src\Launcher.cs` with the .NET Framework `csc.exe` and uses `assets\icon.ico`. To redraw the icon, run `build\render-icon.ps1`.

## Repository layout

```
LarpX.ps1          the whole UI and logic (WPF/XAML inside PowerShell)
LarpX.cmd          run without the exe
src/Launcher.cs    native wrapper for LarpX.exe
build/             exe and icon build scripts
assets/            icon, logo, screenshot
```

## Is this a virus?

`LarpX.exe` is a 15 KB wrapper that starts `LarpX.ps1`; all logic is open next to it. There is no network code, no obfuscation, and only `HKCU` is touched (with backup and rollback). A detailed breakdown and self-check commands are in `SECURITY.md`, checksums are in `SHA256SUMS.txt`.

## License and legal notice

The launcher code is released under **GPL-3.0** — see `LICENSE`.
LarpCity and the game files belong to their authors — see `THIRD-PARTY.md`. The launcher contains no game files and does not replace the game license.

This is an unofficial fan project, not affiliated with Rockstar Games / Take-Two Interactive. The repository contains no game assets, fonts, music or game code — only the launcher UI.

portwatch-verify-z4d2xbfdbyk9
