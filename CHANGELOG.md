# Changelog

## 3.7.0 — 17.12.2026

- **English is now the default interface language for everyone** (including existing installs — the language is switched to English once on update; you can still pick RU / DE / ES in Settings at any time).
- **Owner moderation in the general chat — ban and unban made simple**:
  - owner privileges are granted automatically on the owner's PC, or after entering the owner code in chat setup — no need to use the exact `sunset` nickname anymore;
  - ban a user by hovering over their message and clicking 🚫, or from their mini-profile; unban there as well;
  - new **Admin panel** in the chat (open by default for the owner) with a quick **Ban by nickname** field, the ban list with one-click unban (✕), chat lock and announcements;
  - banned users can no longer send messages, and their messages are hidden from all clients; the ban list is synced in real time for every user.
- **Improved English translation**: polished wording across the whole interface (78 updated strings) and localized the remaining hardcoded chat buttons, tooltips and admin texts.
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
