// Синхронно поднимает версию во всех файлах проекта.
// Запуск: node scripts/bump-version.mjs 3.3.0
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const version = process.argv[2];
if (!/^\d+\.\d+\.\d+$/.test(version || "")) {
  console.error("Использование: node scripts/bump-version.mjs <x.y.z>");
  process.exit(1);
}
const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const targets = [
  ["launcher/package.json", /("version"\s*:\s*")[^"]+(")/],
  ["launcher/src-tauri/Cargo.toml", /(^version\s*=\s*")[^"]+(")/m],
  ["launcher/src-tauri/tauri.conf.json", /("version"\s*:\s*")[^"]+(")/],
  ["launcher/src-tauri/src/state.rs", /(pub const APP_VERSION: &str = ")[^"]+(")/],
  ["launcher/src/main.ts", /(const VERSION_FALLBACK = ")[^"]+(")/],
  // необязательные: обновляются, если поле есть
  ["launcher/src-tauri/Cargo.lock", /(name = "larpx-next"\nversion = ")[^"]+(")/],
  [".github/workflows/packages.yml", /("name": "@sunsetcomp\/larpx-next",\n\s*"version": ")[^"]+(")/],
  [".github/workflows/packages.yml", /(version: ")[^"]+(" \})/],
];
const optional = new Set(["launcher/src-tauri/Cargo.lock", ".github/workflows/packages.yml"]);
for (const [rel, re] of targets) {
  const file = path.join(root, rel);
  if (!fs.existsSync(file)) {
    if (optional.has(rel)) continue;
    console.error(`нет файла ${rel}`);
    process.exit(1);
  }
  const before = fs.readFileSync(file, "utf8");
  const after = before.replace(re, (m, a, b) => `${a}${version}${b ?? ""}`);
  if (after === before) {
    if (optional.has(rel)) continue;
    console.error(`не найдено поле версии в ${rel}`);
    process.exit(1);
  }
  fs.writeFileSync(file, after);
  console.log(`${rel} -> ${version}`);
}
