# Безопасность и «это не вирус»

Лаунчер выглядит подозрительно для антивирусов, потому что он **запускает PowerShell без окна консоли**. Ниже — как проверить каждый шаг самостоятельно.

## Что делает LarpX.exe

`LarpX.exe` — обёртка на 15 КБ (`src/Launcher.cs`). Она:

1. проверяет, что рядом лежит `LarpX.ps1`;
2. запускает `powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File LarpX.ps1`;
3. всё. Никаких загрузок, распаковок, скрытых файлов и автозапуска.

Собрать самому и сравнить:

```powershell
powershell -ExecutionPolicy Bypass -File build\build-exe.ps1
Get-FileHash .\LarpX.exe -Algorithm SHA256
```

Хэши релиза — в `SHA256SUMS.txt`.

## Что делает LarpX.ps1

- Читает и пишет только свою папку: `options.ini`, `ui.json`, `logs\`, `backup\`, `data\...\settings.ini`, `cache\`.
- Запускает `bin\larp.exe` — тот же файл, что и `series-s.cmd` из репака.
- Не открывает сетевых соединений: ни телеметрии, ни обновлений, ни «проверки лицензии». Проверить: `Select-String -Path LarpX.ps1 -Pattern 'Invoke-WebRequest|WebClient|HttpClient|Start-BitsTransfer'` — совпадений нет.
- Автонастройка Windows меняет только `HKCU` (профиль пользователя), пишет бэкап в `backup\windows-backup.json` и умеет откатываться. Службы, `HKLM` и системные файлы не трогает.
- `nv-profile` и исключение Defender запускаются отдельно и только после подтверждения UAC.

## Ложные срабатывания

Defender/SmartScreen может ругаться на «PowerShell dropper» из-за `-WindowStyle Hidden -ExecutionPolicy Bypass`. Это ожидаемо для любого GUI-лаунчера на PowerShell. Варианты:

- запускать `LarpX.cmd` вместо exe;
- собрать `LarpX.exe` из исходника самому (команда выше);
- отправить файл в Microsoft как false positive: <https://www.microsoft.com/en-us/wdsi/filesubmission>.

## Чего в репозитории нет

- Файлов игры, `larp.exe`, образов, шрифтов, музыки Rockstar.
- Обфускации, шифрования строк, скачивания бинарников с сторонних хостов.
- Сетевого кода вообще.
