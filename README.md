# LarpX Next 4.1.1

![LarpX Next — main window](screenshot-home.png)

![LarpX Next — English interface](screenshot-en.png)

<div align="center">

[![📊 REPOSITORY STATISTICS](https://img.shields.io/badge/REPO-STATS-22c55e?style=for-the-badge&logo=githubpages&logoColor=white&labelColor=0e7490)](https://sunsetcomp.github.io/LarpX/)
[![⬇️ DOWNLOAD LAUNCHER](https://img.shields.io/badge/DOWNLOAD-LAUNCHER-f97316?style=for-the-badge&logo=windows&logoColor=white&labelColor=7c3aed)](https://github.com/sunsetcomp/LarpX/releases/latest)
[![Releases and source](https://img.shields.io/badge/RELEASES-SOURCE-3b82f6?style=for-the-badge&logo=github&logoColor=white&labelColor=1e3a8a)](https://github.com/sunsetcomp/LarpX/releases)
[![Fluxer](https://img.shields.io/badge/FLUXER-JOIN%20SERVER-5865F2?style=for-the-badge&logoColor=white&labelColor=3b3fb6)](https://fluxer.gg/lwgea7Sl)
[![💬 DISCUSSIONS](https://img.shields.io/badge/DISCUSSIONS-COMMUNITY-fb7185?style=for-the-badge&logo=githubdiscussions&logoColor=white&labelColor=9f1239)](https://github.com/sunsetcomp/LarpX/discussions)
[![Project website](https://img.shields.io/badge/OPEN-WEBSITE-ec4899?style=for-the-badge&logo=googlechrome&logoColor=white&labelColor=7c3aed)](https://sunsetcomp.github.io/LarpX/)

**⭐ Enjoying LarpX Next? Please give the repository a star on GitHub — it helps the project grow!**

[![Star LarpX on GitHub](https://img.shields.io/badge/⭐%20STAR-LarpX%20on%20GitHub-facc15?style=for-the-badge&logo=github&logoColor=white&labelColor=7c3aed)](https://github.com/sunsetcomp/LarpX/stargazers)

**💜 Please subscribe to our Fluxer community — updates, support and all news are posted there! It really helps the project grow.**

[![Join LarpX on Fluxer](https://img.shields.io/badge/💜%20FLUXER-SUBSCRIBE%20%26%20JOIN-5865F2?style=for-the-badge&logoColor=white&labelColor=3b3fb6)](https://fluxer.gg/lwgea7Sl)

</div>

## 🇷🇺 LarpX Next — кратко

**LarpX Next** — бесплатный лаунчер для **GTA VI Recomp** на Windows (Rust + Tauri 2 + TypeScript): запуск игры и раннеров, ИИ-помощник, общий онлайн-чат, оверлей, твики и автообновление.

- [⬇ Скачать последнюю версию](https://github.com/sunsetcomp/LarpX/releases/latest)
- [🌐 Сайт со статистикой и релизами](https://sunsetcomp.github.io/LarpX/)
- [💜 Fluxer-сообщество — новости и поддержка](https://fluxer.gg/lwgea7Sl)
- [🧩 Как устроен проект](ARCHITECTURE.md)

**Поделиться проектом:** [Telegram](https://t.me/share/url?url=https%3A%2F%2Fsunsetcomp.github.io%2FLarpX%2F&text=LarpX%20Next%20%E2%80%94%20%D0%B1%D0%B5%D1%81%D0%BF%D0%BB%D0%B0%D1%82%D0%BD%D1%8B%D0%B9%20%D0%BB%D0%B0%D1%83%D0%BD%D1%87%D0%B5%D1%80%20GTA%20VI%20Recomp%20%D1%81%20%D0%98%D0%98-%D0%BF%D0%BE%D0%BC%D0%BE%D1%89%D0%BD%D0%B8%D0%BA%D0%BE%D0%BC%20%D0%B8%20%D0%BE%D0%BD%D0%BB%D0%B0%D0%B9%D0%BD-%D1%87%D0%B0%D1%82%D0%BE%D0%BC) · [ВКонтакте](https://vk.com/share.php?url=https%3A%2F%2Fsunsetcomp.github.io%2FLarpX%2F&title=LarpX%20Next%20%E2%80%94%20%D0%BB%D0%B0%D1%83%D0%BD%D1%87%D0%B5%D1%80%20GTA%20VI%20Recomp%20%D0%B4%D0%BB%D1%8F%20Windows) · [Пригласить во Fluxer](https://fluxer.gg/lwgea7Sl)

**LarpX Next** is a modern launcher for GTA VI Recomp (an unofficial PC recompilation project) built with **Rust + Tauri 2 + TypeScript (Vite) + WebView2**. One lightweight exe: game and runner launching, performance tuning, an AI assistant, a general online chat and auto-updates.

## Languages & Tech Stack
- **Rust** — native Tauri 2 backend (`launcher/src-tauri/src/*.rs`): runner launching, game and port discovery, tweaks, diagnostics, networking, MQTT client, auto-updates. ~3,500 lines.
- **TypeScript** — the entire UI (`launcher/src/*.ts`: `main.ts`, `i18n.ts`, `overlay.ts`, `aiConfig.ts`). No frameworks. ~3,300 lines.
- **CSS** — Vice / Ember / Violet / Ice / Palette Studio themes and component styles.
- **HTML** — `index.html`, `overlay.html` (WebView2).
- **Node.js** — build scripts, translation checks and site statistics generation.
- **C++** — native Win32 probe (`tools/cpp`, MSVC).
- **C#** — .NET Framework probe (`tools/csharp`, csc).
- **Go** — runtime, SHA-256 and directory probe (`tools/go`).
- **Python** — runtime, drive and checksum diagnostics (`tools/python/larpx_doctor.py`).
- **Lua 5.4** — plugin host (`tools/lua`, mlua vendored).

Build: `npm run tauri build` in `launcher/`. Ready-to-use exe: `LarpXNext.exe`. Requirements: Node.js 20+, Rust, MSVC Build Tools.

## Features
- **Home**: larpcity / CNF Larp / VODKA port cards, active runner selection, game launch and stop, live log, TURBO, add port/game folder, DLSS 5 button.
- **AI chat**: AnyModel (Laguna XS 2.1, Nemotron 3.5 Lightning, Nemotron 3 Nano Omni — free; Gemini Flash Lite, Claude Haiku 5.5 — with a 12-message daily limit), GPT-6 Luna; sees hardware, VRAM, disks, processes and the crash log; anti-flood and off-topic filter; answer ratings.
- **General chat**: real-time over MQTT, history survives restarts and updates, reactions, replies, online counter, typing indicator, mini-profiles, moderation, anti-flood. Motivation system: XP and levels, daily streak, daily bonus, daily quests, question of the day, achievements and a chat leaderboard.
- **Settings**: Series S/X profiles, FPS, streaming budget, upscaler, FG, 17 extra `settings.ini` parameters, game and runner folders, languages **EN / RU / DE / ES** (with country flags), themes. **English is the default interface language.**
- **Tools**: shaders and cache, file integrity, disks, processes and VRAM, overlays, presets, crash diagnostics, reports.
- **Tweaks**: 341 HKCU-only tweaks with backup and rollback.
- **Overlay**: separate click-through window over the game (GPU, temperature, VRAM, CPU, RAM, FPS sparkline).
- **Auto-updates**: checks for new versions on GitHub, shows an update window, downloads and installs directly in the launcher.
- **Community & news**: **Fluxer** server button and invite popup, news feed, **public Statistics page** (GitHub download/repo counters, local game sessions, product-telemetry dashboard: unique devices, DAU/WAU/MAU, peak online, versions, platforms, runners, events) and **logs**.
- **Install diagnostics & auto-tune**: one-click checks of the data files, runner, game folder and Windows build with a copyable report; auto-tune picks Speed / Balance / Quality from GPU VRAM and RAM.
- **Privacy**: telemetry is anonymous (random equipment tag + aggregates only) and can be switched off in Settings → Interface.
- **VODKA design mode**: one click in Settings → Interface → Interface design switches the whole launcher to the VODKA launcher look (black canvas, icon rail, flat rows, big white Play button) while keeping the LarpX name and every LarpX feature.
- **Americas Launcher theme**: Settings → Interface → Interface design → **Americas** — dark sidebar layout with Home (Quick Play hero, Recommended Runners, Play time, Planned Updates), Play → Launch → Larp Based / Darner runner setup page with runner cards, console toggle and command box.
- **Extra modules**: Tools → **Extra modules** — check and run C++, C#, Go and Python modules plus Lua plugins (`data/plugins/*.lua`) from one panel, with JSON output for every module.

## Data & Security
- Data is stored next to the app in `data/`: `ui.json`, `tweaks.json`, `presets/`, `saves/`, `lang/`, `logs/`, `backup/`.
- The source code is open and bundled with releases; secrets are not committed to the repository.
- Network requests are limited to trusted services (GitHub, anymodel.org, the chat broker); updates are installed only from GitHub domains.
- Tweaks are applied to HKCU only, always with a backup.

## Contributors
- **sunsetcomp** — creator and maintainer
- **Claude (Anthropic)** — AI development assistant
- **DeepSeek** — AI development assistant
- **cenagrynadru-commits** — community contributor (made a LarpX fork)

## Links
- Fluxer community — please subscribe: https://fluxer.gg/lwgea7Sl
- Star LarpX on GitHub: https://github.com/sunsetcomp/LarpX/stargazers
- Releases and ready exe: https://github.com/sunsetcomp/LarpX/releases
- Repository monitoring website: https://sunsetcomp.github.io/LarpX/
- Architecture: [ARCHITECTURE.md](ARCHITECTURE.md)
- Contributing: [CONTRIBUTING.md](CONTRIBUTING.md)
- Portfolio & polyglot showcase: https://sunsetcomp.github.io/showcase/
- 13 language mini-projects: https://github.com/sunsetcomp?tab=repositories&q=lang-
