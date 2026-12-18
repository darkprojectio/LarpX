# Changelog

## 4.1.1 — 18.12.2026

- **Extra modules fixes**:
  - Python detection no longer mistakes the Windows Store stub for a working runtime: `python --version` / `py --version` must exit successfully.
  - Running the Lua module without any plugins now returns a clear message (`No Lua plugins found. Add .lua files to data/plugins`) instead of a confusing “plugin not found: hello”.
  - Lua plugin errors are now shown as a toast, and “Run all” reports how many modules failed instead of always playing the success cue.
- **Website redesign**: new responsive homepage with a hero preview, feature cards, screenshot gallery with lightbox, live telemetry charts (days, hours, versions, platforms, runners, events), repository activity and contributors, searchable/filterable release table with expandable asset lists, FAQ, theme toggle (dark/light), share buttons and direct download links.
- Version **4.1.1**; TypeScript typecheck, i18n check and Rust tests pass.

## 4.1.0 — 18.12.2026

- **New languages and tools**: alongside Rust and TypeScript, LarpX Next now ships optional modules in **C++**, **C#**, **Go**, **Python** and **Lua 5.4**.
  - **C++ (MSVC, Win32)** — `tools/bin/larpx-probe-cpp.exe`: native Windows version, CPU count, RAM, page size, drives, process count and uptime probe.
  - **C# (.NET Framework)** — `tools/bin/larpx-probe-cs.exe`: managed runtime, process working set, threads, OS/CPU and drives probe.
  - **Go** — `tools/bin/larpx-probe-go.exe`: Go runtime, drives, file metadata, directory scan and SHA-256 integrity mode.
  - **Python** — `tools/python/larpx_doctor.py`: Python runtime, drives, environment and `--check <file>`/`--pretty` diagnostics.
  - **Lua 5.4 (mlua, vendored)** — Lua plugin host in Rust; plugins live in `data/plugins/*.lua` and can return JSON-friendly tables.
- **Tools → Extra modules**: new panel lists every module, shows availability, runs a single module or all of them, and runs Lua plugins; JSON output is shown in the card.
- New Rust commands: `extra_status`, `extra_run`, `extra_plugins`, `extra_run_plugin`; Rust test suite extended with Lua table/array conversion (17 tests).
- `scripts/release.ps1` now bundles `tools/` and `data/plugins/` into the Windows archive; `bump-version.mjs` updates both version fields in `packages.yml`.

## 4.0.1 — 18.12.2026

- **Play time fix**: if the launcher or game was closed unexpectedly, the stale session is now closed on the next start — play time is no longer inflated by offline hours.
- **Americas theme fixes**: added the missing **Larpcity (Community)** runner card on the Launch page so all six runner cards are always shown; runner selection is also safe if the list is empty.
- **Backend cleanup**: removed an unused HTTP client from the telemetry summary and cleaned up Rust dead-code warnings (`profile_for_ui`, `publish_raw`, `AppState::log`).
- Version **4.0.1**; TypeScript typecheck, i18n check and Rust tests pass.

## 4.0.0 — 17.12.2026

- **VODKA-style design switch**: Settings → Interface → Interface design → **VODKA**. The whole launcher switches to the VODKA launcher look (pure black, big bold titles, narrow icon rail with Fluxer / GitHub / version tiles, flat settings rows with white segmented controls, big white split Play button) while keeping the **LarpX** name and all LarpX features.
- VODKA skin home screen ("Play"): huge title, GPU/VRAM line, status dots (game folder, components, shaders, PC recommendations), GRAPHICS section with Profile (Performance / Balanced / Quality), Console profile (Series S / X), Resolution, Upscaler + mode, texture quality, frame generation + Reflex, frame limit, port selection and runner pills; update banner appears when a new version is available.
- New `skin` setting in `ui.json` (`larpx` / `vodka`), saved on the backend; the default LarpX design is untouched and switches back instantly from the same button.
- **VODKA-style "by sunsetcomp"** caption under the LARPX wordmark, VODKA-style UE «Play» screen (Profile / Console profile / Resolution / Upscaler-TAAU / Textures / Frame generation / Reflex / Frame rate / Port rows + PC recommendations card) and matching settings layout.
- Micro-fixes: profile save no longer resets budget when the budget slider is not on screen; GPU/VRAM is loaded before the first paint so the GPU line is filled immediately.
- VODKA skin: AI chat is now monochrome and readable — dark assistant bubbles, white user bubbles with black text, monochrome AI avatar, dark input/chips/send button, no white-on-white; chat auto-scrolls after new messages.
- **Americas Launcher theme**: third design in Settings → Interface → Interface design → **Americas**. Southern-style dark UI: 260px sidebar with LarpX Launcher logo/version, Home, Play (Launch → Larp Based / Darner), Library (Save, Mods, Runtime, Game), More (Release Notes, Port Status, Settings, Support the project), Extra (Tools, Tweaks, AI Chat, General Chat, Statistics, Logs), bottom GitHub/Fluxer/power; home with video hero, Quick Play, Start setup, Recommended Runners (NVIDIA/AMD chips), Play time and Planned / Future Updates cards; Launch page with runner cards (Vodka, Larpcity (Community), Original CNF, Larp-AMD, Gimzzy, MiniXS), runner details, Install Source, Already have it?, warning and command box (help, launch, settings, update, runtime, home, clear).
- Play time tracking (minutes + last played date) and Americas window title bar with current page; Desktop\launcher\LarpXNext.exe updated.
## 3.9.0 — 17.12.2026

- **Product telemetry**: anonymous installs and unique devices, **DAU / WAU / MAU**, peak online per hour, launcher opens, local activity by days, version and platform breakdown, runner usage and product events. Aggregates live in a daily store (`textdb.online`, `larpx_telemetry_v1_<day>`) and in retained MQTT topics under `larpx/stats/*`; the backend (`telemetry.rs`) computes the summary in parallel (up to 10 workers).
- **Statistics page is now public** for every user and shows a new product-telemetry dashboard (KPI tiles, daily activity bars, hourly heartbeat chart, versions / platforms / events / runners) on top of the familiar GitHub download and repo counters.
- **Telemetry opt-out**: Settings → Interface → "Send anonymous statistics (version, OS, runner)". Only a random equipment tag and aggregates are sent — no paths, nicknames or personal data.
- **Install diagnostics** in Tools: checks `data/` files (ui.json, tweaks.json, lang, presets, saves, logs), active runner, game folder, Windows build and copies a JSON report to the clipboard with one click (`self_diagnostics`, `crash_summary`).
- **Auto-tune settings** in Settings → Quick presets: picks Speed / Balance / Quality from the detected GPU VRAM and RAM and applies it in one click.
- **Site improvements**: the GitHub Pages site now has a "Launcher users" panel fed from the same anonymous aggregates (stats.json is enriched by `update-stats.mjs`); deployments also trigger on new releases.
- **Fixes & infrastructure**:
  - VODKA launches are now counted in the launch/session counters (previously only larpcity and direct launches were counted).
  - Unified network layer: AI chat, AnyModel and feedback now use `net::client` (forced IPv4), fixing timeouts for providers with broken IPv6.
  - MQTT client reworked: queued publishing, ping keepalive, reconnects, and consolidated transport for chat, presence and telemetry; fixed self-presence pings (presence is refreshed every 15 s so users are counted online correctly).
  - `windows_version()` reports Windows 11 correctly (build parsed from the third version segment).
  - `quick_metrics` command for lightweight CPU/RAM sampling; `bump-version.mjs` now updates Cargo.lock and packages.yml too; CI extended with concurrency, cache, Node syntax checks, clippy; workflows `pages.yml` and `packages.yml` added to the repository.
  - 14 Rust unit tests (telemetry aggregation, date formatting, tag validation, MQTT topic checks, update URLs, users storage, network helpers).
## 3.8.0 — 17.12.2026

- **New interface inspired by Americas Launcher**: sidebar split into **Play / Library / Community** sections; the home page now has a runner rail on the left and a large hero card of the active runner (status, settings pills, launch/TURBO/overlay buttons) with the log and links underneath.
- **Settings redesigned** with a left section menu: Game profile, Quick presets, Interface, Folders, Extra settings — one panel at a time.
- **Window size** is now 1120×640 by default (minimum 980×560), so the launcher fits comfortably on any screen.
- **Fixed duplicate VODKA port**: copies like `vodka-win64 (2)` are no longer listed twice.
- **Port avatars**: larpcity, CNF Larp, VODKA, Pivo and generic SVG avatars are shown in the runner rail and on the Runners page.
- **GTA 6 trailer background**: the video background is back, stretched full-screen behind the whole launcher (faststart MP4 so playback starts reliably in WebView2).
- Compact sidebar (Fluxer + GitHub in one row) and a new 3.8.0 entry in the news feed.

## 3.7.0 — 17.12.2026

- **English is now the default interface language for everyone** (including existing installs — the language is switched to English once on update; you can still pick RU / DE / ES in Settings at any time).
- **Improved English translation**: polished wording across the whole interface (78 updated strings) and localized the remaining hardcoded chat buttons and tooltips.
- **General chat improvements**: more reliable chat actions, visible confirmations (toasts) and a slightly refreshed chat admin panel.
- Smaller fixes and wording consistency in the general chat and splash screen.

## 3.6.6 — 16.12.2026

- General chat: added motivation to post — XP and levels, daily streak, daily bonus for the first message, daily quests, question of the day, achievements, chat leaderboard and a level chip next to the nickname.
- Fixed launcher statistics: the unique users counter is filled again via MQTT and no longer resets because of an external storage error.
- Local statistics: the game sessions counter now shows a real value instead of a dash.
- The Telegram button has been replaced with **Fluxer** linking to https://fluxer.gg/lwgea7Sl; the startup popup also invites users to Fluxer.
- For the English language, the flag of England is now replaced with the United Kingdom flag (Union Jack).
- README: added the Fluxer link, a request to star the repository on GitHub, and an English interface screenshot `screenshot-en.png`.

## 3.6.5 — 16.12.2026

- New **LX** brand logo: application icon, loading splash, window header and launcher sidebar.
- Updated the monitoring website logo and favicon.
- Carefully rewritten changelog and fixed its encoding.
- Release sources now include the correct `owner_pc_hash` placeholder.

## 3.6.4 — 16.12.2026

- Fixed visibility of the Statistics tab: accessible to the owner only (via chat code or PC binding).

## 3.6.3 — 16.12.2026

- Fixed the MQTT CONNACK — general chat shows online users again.
- Owner statistics by PC and a reliable local chat cache.

## 3.6.2 — 16.12.2026

- Internal member badges for the team; public release notes remain neutral.

## 3.6.1 — 16.12.2026

- Fixed the in-app updater: fallback download link, safe archive extraction, reliable restart.

## 3.6.0 — 16.12.2026

- Anti-flood in the general chat: rate limits and protection against duplicate and spam messages.

## 3.5.0 — 16.12.2026

- General chat moved to MQTT: messages, online users, “typing…” and reactions in real time.
- Unique users and statistics on the server.

## 3.4.1 — 16.12.2026

- The Statistics tab is visible to the owner only.

## 3.4.0 — 16.12.2026

- Unique users counter and internal statistics.

## 3.3.0 — 16.12.2026

- Modular architecture: `net.rs`, `community.rs`, `update.rs`, `aiConfig.ts`, CI, scripts and documentation.

## 3.2.2 — 16.12.2026

- Messenger-style chat: bubbles, reactions, replies, avatars.

## 3.2.1 — 16.12.2026

- Removed the “Ask AI about FPS” button; the general chat has been renamed to “General chat”.

## 3.2.0 — 16.12.2026

- Claude Haiku 5.5 and token saving; anti-spam and off-topic filter in AI chat; 14 quick questions.
- General chat: reactions, replies, online users, “typing…”, moderation.
- News feed; in-app updates.

## 3.1.2 — 16.12.2026

- Free and low-cost AI models, paid message limit, provider selection.

## 3.1.1 — 16.12.2026

- AnyModel instead of Ollama and GigaChat, new website link, IPv4 connections.

## 3.1.0 — 16.12.2026

- Fully rewritten launcher in Rust + Tauri 2 + TypeScript (Vite, WebView2).
- Built-in AI chat with PC diagnostics, in-game overlay, loading splash, notifications.
- Settings, disks, game and runner discovery, 341 tweaks, presets, dark themes.
- Auto-updates, news feed, logs and statistics.

