# Сторонние компоненты

## LarpCity

- Проект: **LarpCity** (GTA VI recomp), лицензия GPL-3.0.
- Лаунчер LarpX **не содержит** файлов LarpCity: он вызывает уже установленный `bin\larp.exe` и читает `cache`, `data`, `logs`.
- Папки `Larp`, `CNF-Larp`, `Game`, `Launcher` принадлежат репаку и не изменяются лаунчером.

## Игра

Grand Theft Auto VI и все её ресурсы — собственность Rockstar Games / Take-Two Interactive. Репозиторий не распространяет игру, её файлы, шрифты или музыку.

## Использованные технологии

- Windows PowerShell 5.1, WPF/XAML, WinForms (иконка в трее), Win32 (`Beep`).
- `robocopy.exe` (входит в Windows) — копирование кэша шейдеров.
- Иконка и логотип нарисованы в этом репозитории (WPF-вектор), исходник — `build/render-icon.ps1`.
