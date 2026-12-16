# LarpX Next 3.6.4

![LarpX Next — главное окно](screenshot-home.png)

<div align="center">

[![📊 СТАТИСТИКА РЕПОЗИТОРИЯ](https://img.shields.io/badge/%D0%A1%D0%A2%D0%90%D0%A2%D0%98%D0%A1%D0%A2%D0%98%D0%9A%D0%90-%D0%A0%D0%95%D0%9F%D0%9E%D0%97%D0%98%D0%A2%D0%9E%D0%A0%D0%98%D0%AF-22c55e?style=for-the-badge&logo=githubpages&logoColor=white&labelColor=0e7490)](https://sunsetcomp.github.io/LarpX/)
[![⬇️ СКАЧАТЬ ЛАУНЧЕР](https://img.shields.io/badge/%D0%A1%D0%9A%D0%90%D0%A7%D0%90%D0%A2%D0%AC-%D0%9B%D0%90%D0%A3%D0%9D%D0%A7%D0%95%D0%A0-f97316?style=for-the-badge&logo=windows&logoColor=white&labelColor=7c3aed)](https://github.com/sunsetcomp/LarpX/releases/latest)
[![Релизы и исходники](https://img.shields.io/badge/%D0%A0%D0%95%D0%9B%D0%98%D0%97%D0%AB-%D0%98%20%D0%98%D0%A1%D0%A5%D0%9E%D0%94%D0%9D%D0%98%D0%9A%D0%98-3b82f6?style=for-the-badge&logo=github&logoColor=white&labelColor=1e3a8a)](https://github.com/sunsetcomp/LarpX/releases)
[![Telegram](https://img.shields.io/badge/TELEGRAM-%D0%9A%D0%90%D0%9D%D0%90%D0%9B-06b6d4?style=for-the-badge&logo=telegram&logoColor=white&labelColor=0e7490)](https://t.me/larpxcommunity)
[![💬 ОБСУЖДЕНИЯ](https://img.shields.io/badge/%D0%9E%D0%91%D0%A1%D0%A3%D0%96%D0%94%D0%95%D0%9D%D0%98%D0%AF-%D0%A1%D0%9E%D0%9E%D0%91%D0%A9%D0%95%D0%A1%D0%A2%D0%92%D0%9E-fb7185?style=for-the-badge&logo=githubdiscussions&logoColor=white&labelColor=9f1239)](https://github.com/sunsetcomp/LarpX/discussions)
[![Сайт проекта](https://img.shields.io/badge/%D0%9E%D0%A2%D0%9A%D0%A0%D0%AB%D0%A2%D0%AC-%D0%A1%D0%90%D0%99%D0%A2-ec4899?style=for-the-badge&logo=googlechrome&logoColor=white&labelColor=7c3aed)](https://sunsetcomp.github.io/LarpX/)

</div>

**LarpX Next** — современный лаунчер для GTA VI Recomp (неофициальный PC-рекомпилятор) на **Rust + Tauri 2 + TypeScript (Vite) + WebView2**. Один лёгкий exe: запуск игры и раннеров, настройка производительности, ИИ-помощник, общий онлайн-чат и автообновление.

## Языки и технологии
- **Rust** — нативный бэкенд Tauri 2 (`launcher/src-tauri/src/*.rs`): запуск раннеров, поиск игры и портов, твики, диагностика, сеть, MQTT-клиент, автообновление. ~3 500 строк.
- **TypeScript** — весь интерфейс (`launcher/src/*.ts`: `main.ts`, `i18n.ts`, `overlay.ts`, `aiConfig.ts`). Без фреймворков. ~3 300 строк.
- **CSS** — темы Vice / Ember / Violet / Ice / Palette Studio и стили компонентов.
- **HTML** — `index.html`, `overlay.html` (WebView2).
- **Node.js** — скрипты сборки, проверки переводов, генерации статистики сайта.

Сборка: `npm run tauri build` в `launcher/` (Node.js 20+, Rust, MSVC Build Tools). Готовый exe — `LarpXNext.exe`.

## Возможности
- **Главная**: карточки портов larpcity / CNF Larp / VODKA, выбор активного раннера, запуск и остановка игры, живой лог, TURBO, добавление порта/папки игры, кнопка DLSS 5.
- **ИИ-чат**: AnyModel (Laguna XS 2.1, Nemotron 3.5 Lightning, Nemotron 3 Nano Omni — бесплатно; Gemini Flash Lite, Claude Haiku 5.5 — с дневным лимитом 12 сообщений), GPT-6 Luna; видит железо, VRAM, диски, процессы, краш-лог; антифлуд и фильтр оффтопа; оценки ответов.
- **Общий чат**: realtime через MQTT, история сохраняется после перезапуска и обновлений, реакции, ответы, онлайн-счётчик, «печатает…», мини-профили, модерация, антифлуд.
- **Настройки**: профили Series S/X, FPS, бюджет стриминга, апскейлер, FG, 17 дополнительных параметров `settings.ini`, папки игры и раннеров, языки **RU / EN / DE / ES**, темы.
- **Инструменты**: шейдеры и кэш, целостность файлов, диски, процессы и VRAM, оверлеи, пресеты, краш-диагностика, отчёты.
- **Твики**: 341 твик только HKCU с резервной копией и откатом.
- **Оверлей**: отдельное click-through окно поверх игры (GPU, температура, VRAM, CPU, RAM, FPS-спарклайн).
- **Автообновление**: проверка новых версий на GitHub, окно обновления, скачивание и установка прямо из лаунчера.
- **Лента новостей**, **статистика** и **логи**.

## Данные и безопасность
- Данные лежат рядом в `data/`: `ui.json`, `tweaks.json`, `presets/`, `saves/`, `lang/`, `logs/`, `backup/`.
- Исходный код открыт и прилагается к релизам; секреты в репозиторий не коммитятся.
- Сетевые запросы ограничены доверенными сервисами (GitHub, anymodel.org, брокер общего чата); обновления ставятся только с доменов GitHub.
- Твики применяются только к HKCU и всегда с резервной копией.

## Ссылки
- Релизы и готовый exe: https://github.com/sunsetcomp/LarpX/releases
- Сайт мониторинга репозитория: https://sunsetcomp.github.io/LarpX/
- Архитектура проекта: [ARCHITECTURE.md](ARCHITECTURE.md)
- Участие в разработке: [CONTRIBUTING.md](CONTRIBUTING.md)
