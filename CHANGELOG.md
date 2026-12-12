# Changelog

## 1.7.0
- New: three quick presets in the Performance card — **MAX FPS** (60 fps, 2200 MB, DLSS performance, textures −2), **BALANCE** (40 fps, 3000 MB, DLSS quality, textures −1), **QUALITY** (60 fps, 5000 MB, DLSS quality, textures full).
- New: **copy cmd** button — copies the exact `larp.exe` command line for the current profile to the clipboard (handy for bug reports).
- New: the launcher remembers the window position between runs (`winX` / `winY` in `ui.json`).
- Version chip `v1.7` in the header.

## 1.6.0
- New: runtime picker — one button cycles `LarpX` / `Larp` / `CNF-Larp` (any sibling with `bin\larp.exe`), saves the choice in `ui.json` and restarts the launcher.
- Cache, data, DLSS/FSR folders and `settings.ini` now follow the selected runtime, so a warm-up or a launch always uses that build's own environment.
- Version chip `v1.6` in the header.

## 1.5.0
- New: shader warm-up (`LARP_PRELOAD=1`) button in the Shaders panel.
- New: live header chip — GPU, VRAM and current RAM usage, refreshed every second.
- New: session and warm-up timer in the state card.
- New: `zip-logs` (log bundle for bug reports) and `config` (game / cache / data paths) buttons.
- LarpX restored as a runtime folder: `bin\` plus junctions to `Larp\cache` and `Larp\data`.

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
