<div align="center">

<img src="https://raw.githubusercontent.com/sunsetcomp/LarpX/main/release-banner.png" alt="LarpX Next" width="100%" />

<h2 align="center">LarpX Next 4.1.0 — hybrid multi-language toolkit</h2>

[![⬇️ DOWNLOAD Windows x64](https://img.shields.io/badge/%E2%AC%87%EF%B8%8F%20DOWNLOAD-Windows%20x64-f97316?style=for-the-badge&logo=windows&logoColor=white&labelColor=7c3aed)](https://github.com/sunsetcomp/LarpX/releases/download/v4.1.0/LarpXNext-4.1.0-win64.zip)
[![📦 SOURCE CODE](https://img.shields.io/badge/%F0%9F%93%A6%20SOURCE-CODE-3b82f6?style=for-the-badge&logo=github&logoColor=white&labelColor=1e3a8a)](https://github.com/sunsetcomp/LarpX/releases/download/v4.1.0/LarpXNext-Source-4.1.0.zip)
[![🔐 SHA256 CHECKSUMS](https://img.shields.io/badge/%F0%9F%94%90%20SHA256-CHECKSUMS-22c55e?style=for-the-badge&logo=shield&logoColor=white&labelColor=166534)](https://github.com/sunsetcomp/LarpX/releases/download/v4.1.0/SHA256SUMS.txt)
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

### 4.1.0 — hybrid multi-language toolkit

LarpX Next is now a true hybrid: the existing **Rust + Tauri 2 + TypeScript** core is joined by real multi-language helpers wired into one **Tools → Hybrid modules** panel.

**New helpers**
- **C++ (MSVC / Win32)** — `larpx-probe-cpp.exe`: native Windows build, CPU count, RAM, page size and uptime.
- **C# (.NET Framework)** — `larpx-probe-cs.exe`: managed runtime, working set, OS and CPU probe.
- **Go** — `larpx-probe-go.exe`: Go runtime probe and optional SHA-256 file integrity mode.
- **Python** — `larpx_doctor.py`: Python runtime and system-drive diagnostics.
- **Lua 5.4 (mlua, vendored)** — plugin host for `data/plugins/*.lua`; plugins return tables converted to JSON.

**In the launcher**
- **Tools → Hybrid modules** checks every component, shows availability, runs one helper or all of them, and runs Lua plugins; output is shown as formatted JSON.
- New Rust commands: `hybrid_status`, `hybrid_run`, `hybrid_plugins`, `hybrid_run_plugin`.
- Release archive includes the `tools/` folder (binaries + sources and the example Lua plugin) plus `data/plugins/`.

### Downloads

- **LarpXNext-4.1.0-win64.zip** — ready-to-run launcher (unpack and run `LarpXNext.exe`).
- **LarpXNext-Source-4.1.0.zip** — source code.
- **SHA256SUMS.txt** — file checksums.

**Please subscribe to our Fluxer community: https://fluxer.gg/lwgea7Sl** — updates, support and news are posted there.

Thanks for using LarpX Next!
