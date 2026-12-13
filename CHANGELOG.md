# Changelog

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
