<div align="center">

<img src="https://raw.githubusercontent.com/sunsetcomp/LarpX/main/release-banner.png" alt="LarpX Next" width="100%" />

<h2 align="center">LarpX Next 3.9.0 Beta — product telemetry, diagnostics & auto-tune</h2>

[![⬇️ DOWNLOAD Windows x64](https://img.shields.io/badge/%E2%AC%87%EF%B8%8F%20DOWNLOAD-Windows%20x64-f97316?style=for-the-badge&logo=windows&logoColor=white&labelColor=7c3aed)](https://github.com/sunsetcomp/LarpX/releases/download/v3.9.0/LarpXNext-3.9.0-win64.zip)
[![📦 SOURCE CODE](https://img.shields.io/badge/%F0%9F%93%A6%20SOURCE-CODE-3b82f6?style=for-the-badge&logo=github&logoColor=white&labelColor=1e3a8a)](https://github.com/sunsetcomp/LarpX/releases/download/v3.9.0/LarpXNext-Source-3.9.0.zip)
[![🔐 SHA256 CHECKSUMS](https://img.shields.io/badge/%F0%9F%94%90%20SHA256-CHECKSUMS-22c55e?style=for-the-badge&logo=shield&logoColor=white&labelColor=166534)](https://github.com/sunsetcomp/LarpX/releases/download/v3.9.0/SHA256SUMS.txt)
[![🗂️ ALL RELEASES](https://img.shields.io/badge/%F0%9F%97%82%EF%B8%8F%20ALL-RELEASES-64748b?style=for-the-badge&logo=github&logoColor=white&labelColor=334155)](https://github.com/sunsetcomp/LarpX/releases)

[![💜 FLUXER SUBSCRIBE & JOIN](https://img.shields.io/badge/%F0%9F%92%9C%20FLUXER-SUBSCRIBE%20%26%20JOIN-5865F2?style=for-the-badge&logoColor=white&labelColor=3b3fb6)](https://fluxer.gg/lwgea7Sl)
[![🌐 WEBSITE OPEN](https://img.shields.io/badge/%F0%9F%8C%90%20WEBSITE-OPEN-ec4899?style=for-the-badge&logo=googlechrome&logoColor=white&labelColor=7c3aed)](https://sunsetcomp.github.io/LarpX/)
[![⭐ STAR LarpX](https://img.shields.io/badge/%E2%AD%90%20STAR-LarpX-facc15?style=for-the-badge&logo=github&logoColor=white&labelColor=7c3aed)](https://github.com/sunsetcomp/LarpX/stargazers)
[![🐙 GITHUB REPOSITORY](https://img.shields.io/badge/%F0%9F%90%99%20GITHUB-REPOSITORY-181717?style=for-the-badge&logo=github&logoColor=white&labelColor=000000)](https://github.com/sunsetcomp/LarpX)

[![📖 README GUIDE](https://img.shields.io/badge/%F0%9F%93%96%20README-GUIDE-0ea5e9?style=for-the-badge&logoColor=white&labelColor=0c4a6e)](https://github.com/sunsetcomp/LarpX/blob/main/README.md)
[![📝 CHANGELOG HISTORY](https://img.shields.io/badge/%F0%9F%93%9D%20CHANGELOG-HISTORY-f59e0b?style=for-the-badge&logoColor=white&labelColor=78350f)](https://github.com/sunsetcomp/LarpX/blob/main/CHANGELOG.md)
[![🐞 ISSUES REPORT A BUG](https://img.shields.io/badge/%F0%9F%90%9E%20ISSUES-REPORT%20A%20BUG-fb7185?style=for-the-badge&logo=github&logoColor=white&labelColor=9f1239)](https://github.com/sunsetcomp/LarpX/issues)
[![💬 DISCUSSIONS COMMUNITY](https://img.shields.io/badge/%F0%9F%92%AC%20DISCUSSIONS-COMMUNITY-a78bfa?style=for-the-badge&logo=github&logoColor=white&labelColor=5b21b6)](https://github.com/sunsetcomp/LarpX/discussions)

</div>

---

### Beta 3.9.0 — infrastructure, telemetry, diagnostics

> **Beta / Pre-release**: early preview build. It is not served as the automatic update (which stays on the latest stable release).

**Product statistics (like big projects)**
- Anonymous installs and unique devices, **DAU / WAU / MAU**, peak online per hour, launcher opens, daily activity chart, version and platform breakdown, runner launches and product events (game launched, launch error, auto-tune applied).
- Daily aggregate store + retained MQTT topics under `larpx/stats/*`; a new `telemetry.rs` backend module builds the summary in parallel.
- The **Statistics page is now public** and shows a product-telemetry dashboard (KPI tiles, daily bars, hourly heartbeats, versions, platforms, events, runners) on top of the familiar GitHub counters.
- Telemetry is anonymous (random equipment tag + aggregates only; no paths, nicknames or personal data) and can be disabled in **Settings → Interface**.

**New features**
- **Install diagnostics** in Tools: checks `data/` files, active runner, game folder and Windows build, and copies a JSON report to the clipboard in one click.
- **Auto-tune settings** in Settings → Quick presets: picks Speed / Balance / Quality from detected GPU VRAM and RAM and applies it in one click.
- The GitHub Pages site now has a **Launcher users** panel powered by the same anonymous aggregates.

**Fixes & infrastructure**
- VODKA launches are now counted in launcher statistics (previously missed).
- AI chat, AnyModel and feedback now go through the unified IPv4 network layer (`net::client`), fixing timeouts on providers with broken IPv6.
- MQTT client reworked: queued publishing, ping keepalive, reconnects, one transport for chat, presence and telemetry; self-presence is refreshed every 15 s.
- Windows 11 is now detected correctly in system info/diagnostics.
- CI improved (concurrency, Rust cache, clippy, Node syntax checks); Pages and Packages workflows added to the repository; `bump-version.mjs` updates `Cargo.lock` and `packages.yml`; 14 Rust unit tests.
- All previous features are preserved: redesigned interface 1120×640, GTA 6 trailer background, port avatars, real-time community chat, overlay, themes, presets, tweaks, AI assistant and auto-update.

### Downloads

- **LarpXNext-3.9.0-win64.zip** — ready-to-run launcher (unpack and run `LarpXNext.exe`).
- **LarpXNext-Source-3.9.0.zip** — source code.
- **SHA256SUMS.txt** — file checksums.

**Please subscribe to our Fluxer community: https://fluxer.gg/lwgea7Sl** — updates, support and news are posted there.

Thanks for testing the LarpX Next beta!
