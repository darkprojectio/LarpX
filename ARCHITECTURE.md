# Архитектура LarpX Next

LarpX Next — настольный лаунчер GTA VI Recomp: **Rust + Tauri 2** (бэкенд) и **TypeScript + Vite + WebView2** (интерфейс). Один exe, без установки, данные лежат рядом в `data/`.

## Слои

```
┌─────────────────────────────────────────────────────────────┐
│  UI (WebView2)                                              │
│  launcher/src/main.ts        — страницы, роутинг, состояние │
│  launcher/src/i18n.ts        — переводы RU/EN/DE/ES         │
│  launcher/src/aiConfig.ts    — модели ИИ, лимиты (чистые)   │
│  launcher/src/overlay.ts     — игровой оверлей              │
│  launcher/src/style.css      — темы и компоненты            │
├─────────────────────────────────────────────────────────────┤
│  IPC-граница (Tauri invoke)                                 │
├─────────────────────────────────────────────────────────────┤
│  Rust-бэкенд (launcher/src-tauri/src)                       │
│  main.rs      — точка входа, команды ИИ/настроек/отзывов    │
│  state.rs     — AppState, UiConfig, пути, версия            │
│  launch.rs    — поиск раннеров/игры, запуск, профиль        │
│  maint.rs     — диски, шейдеры, целостность, обновления     │
│  tweaks.rs    — 341 твик HKCU, бэкап и откат                │
│  sys.rs       — GPU/CPU/RAM, процессы, оверлеи              │
│  community.rs — общий чат (textdb.online, polling)          │
│  telemetry.rs — продуктовая телеметрия, DAU/WAU/MAU, сводка │
│  mqtt.rs      — MQTT-клиент (чат, присутствие, телеметрия)  │
│  update.rs    — загрузка и установка обновлений             │
│  net.rs       — HTTP-клиент (IPv4), urlencode, валидация    │
│  util.rs      — запуск процессов, мелкие утилиты            │
│  ai_secret.rs — ключи (в исходниках релиза — заглушка)      │
└─────────────────────────────────────────────────────────────┘
```

## Ключевые решения

- **Единый сетевой слой (`net.rs`)**: все новые сетевые запросы идут через `net::client(timeout, ua)` с принудительным IPv4 — это чинит таймауты у провайдеров с нерабочим IPv6 в РФ. `net::urlenc` используется для form-запросов.
- **Модульность бэкенда**: команды общего чата (`community.rs`) и автообновления (`update.rs`) вынесены из `main.rs`, имеют юнит-тесты и не зависят от UI. `allowed_update_url` пускает загрузку только с доменов GitHub.
- **ИИ-слой**: конфиг моделей (`aiConfig.ts`) отделён от UI. `requestAI` перебирает бесплатные модели в режиме «Авто», платные (Gemini Flash Lite, Claude Haiku 5.5) имеют дневной лимит 12 сообщений на пользователя. `chatGuard` отсекает флуд, повторы и оффтоп до отправки запроса.
- **Экономия токенов**: `buildPcContext` собирает сжатый срез системы (GPU/CPU/RAM, диски, топ VRAM, 3 краша, только важные/последние строки лога) и режется до 1800 символов; в историю уходят 4 последних сообщения; `max_tokens = 700`.
- **Общий чат**: лёгкое key-value хранилище textdb.online, три ключа (`main`, `pres`, `typ`), опрос раз в 4 секунды. UI рендерит сообщения группами с сохранением прокрутки; админ-панель и мини-профиль — только для владельца (код в `ai_secret.rs`).
- **Автообновление**: `check_update` (GitHub Releases API) → окно обновления → `update::install_update` (скачивание ZIP, распаковка `tar.exe`, подмена файлов через `update.cmd`, перезапуск).
- **Безопасность**: твики только HKCU и с бэкапом; сеть — только доверенные хосты; ключи не коммитятся (`.gitignore` исключает `ai_secret.rs`).

## Телеметрия

- `telemetry.rs` — анонимная продуктовая статистика: `telemetry_register` (установка/запуск), `telemetry_heartbeat` (каждые 10 минут, часовые бакеты онлайна), `telemetry_event` (запуск игры, ошибка, автоподбор настроек), `telemetry_summary` (DAU/WAU/MAU, пик онлайна, версии, платформы, раннеры, события за N дней).
- Дневные агрегаты: `https://textdb.online/larpx_telemetry_v1_<day>`; публичные retained-топики `larpx/stats/online`, `larpx/stats/install` → сайт собирает панель «Пользователи лаунчера» в `scripts/update-stats.mjs` и показывает её на GitHub Pages.
- Отправку можно отключить в Настройках (`UiConfig.telemetry`). Пути, ники и личные данные не передаются.
- `self_diagnostics` / `crash_summary` (`maint.rs`) — диагностика установки для кнопки «Скопировать отчёт».


## Режимы оформления (skins)

- `larpx` (по умолчанию) — основной интерфейс лаунчера.
- `vodka` — стиль VODKA: чёрный фон, узкая иконочная колонка, плоские строки настроек, крупная белая кнопка Play (`launcher/src/vodka.css`, `renderHomeVodka`).
- `americas` — стиль Americas Launcher: тёмный сайдбар, главная Quick Play, страница Launch с карточками раннеров (`launcher/src/americas.css`, `renderHomeAmericas`, `renderPlayAmericas`).
- Выбор хранится в `UiConfig.skin` и переключается в Настройках → Interface → Interface design.

## Данные

`data/`: `ui.json` (настройки), `tweaks.json` (каталог), `lang/`, `presets/`, `saves/`, `backup/`, `setups/`, `logs/`, `reports/`, `feedback.txt`.

## Инфраструктура

- `.github/workflows/ci.yml` — `npm run build`, проверка i18n, `cargo test` и clippy на Windows, синтаксис скриптов (Node).
- `.github/workflows/pages.yml` — сборка `site/stats.json` и деплой сайта; `.github/workflows/packages.yml` — публикация `@sunsetcomp/larpx-next` в GitHub Packages.
- `scripts/build.ps1` — сборка exe одной командой.
- `scripts/bump-version.mjs` — синхронный подъём версии во всех файлах.
- `scripts/check-i18n.mjs` — проверка переводов (дубли и битые строки).
- `scripts/release.ps1` — упаковка и публикация релиза на GitHub.
- Шаблоны issue и `.editorconfig` / `.gitignore`.

## Правила разработки

1. Любая новая чистая логика — в отдельный модуль (`aiConfig.ts`, `net.rs`, `update.rs`) и с тестом.
2. Не добавлять ключи/секреты в исходники; для сборки использовать локальный `ai_secret.rs`.
3. Проверять: `npm run build`, `node scripts/check-i18n.mjs`, `cargo test`.
4. Версия поднимается только `npm run version:bump -- x.y.z` из `launcher/`.
