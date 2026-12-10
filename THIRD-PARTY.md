# Third-party components

## LarpCity

- Project: **LarpCity** (GTA VI recomp), GPL-3.0.
- LarpX **does not contain** LarpCity files: it calls the already installed `bin\larp.exe` and reads `cache`, `data`, `logs`.
- The `Larp`, `CNF-Larp`, `Game` and `Launcher` folders belong to the repack and are never modified by the launcher.

## The game

Grand Theft Auto VI and all of its assets are the property of Rockstar Games / Take-Two Interactive. This repository does not distribute the game, its files, fonts or music.

## Technology used

- Windows PowerShell 5.1, WPF/XAML, WinForms (tray icon), Win32 (`Beep`).
- `robocopy.exe` (part of Windows) — shader-cache copying.
- The icon and logo are drawn in this repository as WPF vectors; the source is `build/render-icon.ps1`.
