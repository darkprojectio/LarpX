# Security — “this is not a virus”

The launcher looks suspicious to antivirus engines because it **starts PowerShell without a console window**. Below is how to verify every step yourself.

## What LarpX.exe does

`LarpX.exe` is a 15 KB wrapper (`src/Launcher.cs`). It:

1. checks that `LarpX.ps1` sits next to it;
2. starts `powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File LarpX.ps1`;
3. that is all. No downloads, no unpacking, no hidden files, no autorun.

Build it yourself and compare:

```powershell
powershell -ExecutionPolicy Bypass -File build\build-exe.ps1
Get-FileHash .\LarpX.exe -Algorithm SHA256
```

Release hashes are in `SHA256SUMS.txt`.

## What LarpX.ps1 does

- Reads and writes only its own folder: `options.ini`, `ui.json`, `logs\`, `backup\`, `data\...\settings.ini`, `cache\`.
- Starts `bin\larp.exe` — the same file `series-s.cmd` from the repack starts.
- Sends no telemetry, installs no updates and makes no license checks. The only network call is one read-only `GET https://api.github.com/repos/sunsetcomp/LarpX/releases`, and it runs only when the owner stats tab (📊, shown on the author's PC only) is opened. Nothing is uploaded, no identifiers are sent. Verify: `Select-String -Path LarpX.ps1 -Pattern 'Invoke-WebRequest|WebClient|HttpClient|Start-BitsTransfer'` finds exactly one call, inside `Get-OwnerStatsText`.
- The Windows auto-tune changes `HKCU` (user profile) only, writes a backup to `backup\windows-backup.json` and can roll back. Services, `HKLM` and system files are untouched.
- `nv-profile` and the Defender exclusion run separately and only after a UAC prompt.

## False positives

Defender/SmartScreen may flag a “PowerShell dropper” because of `-WindowStyle Hidden -ExecutionPolicy Bypass`. That is expected for any PowerShell GUI launcher. Options:

- run `LarpX.cmd` instead of the exe;
- build `LarpX.exe` from source yourself (command above);
- report the file to Microsoft as a false positive: <https://www.microsoft.com/en-us/wdsi/filesubmission>.

## What is not in this repository

- Game files, `larp.exe`, images, fonts or Rockstar music.
- Obfuscation, encrypted strings, downloads of binaries from third-party hosts.
- Any network code at all.
