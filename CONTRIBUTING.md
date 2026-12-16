# Участие в разработке

Спасибо за интерес к LarpX Next!

## Как собрать

Нужны Node.js 20+, Rust (stable, MSVC), MSVC Build Tools и WebView2 (есть в Windows 10/11).

```powershell
# из корня проекта
powershell -ExecutionPolicy Bypass -File scripts\build.ps1
```

Или вручную:

```powershell
cd launcher
npm install
npm run build
npm run tauri build
```

Готовый exe: `launcher\src-tauri\target\release\larpx-next.exe`.

> Для локальной сборки с ИИ создайте `launcher\src-tauri\src\ai_secret.rs` с функциями `key()` и `owner_code()` (в релизных исходниках лежит заглушка).

## Проверки перед PR

```powershell
cd launcher
npm run build
node ..\scripts\check-i18n.mjs
cd src-tauri
cargo test
```

## Стиль

- TypeScript: strict, без фреймворков; новые чистые функции — в отдельные модули.
- Rust: `mod`-файлы по зонам ответственности, сетевые запросы через `net::client`.
- Тексты интерфейса — через `t()`/`L()` в `i18n.ts` (RU/EN/DE/ES).
- Коммиты: краткий заголовок в императиве (`feat:`, `fix:`, `docs:`, `refactor:`).
