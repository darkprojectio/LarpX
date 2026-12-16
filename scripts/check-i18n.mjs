// Проверяет таблицу переводов i18n.ts: дубли ключей и структуру строк.
// Запуск: node scripts/check-i18n.mjs
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const file = path.join(root, "launcher", "src", "i18n.ts");
const src = fs.readFileSync(file, "utf8");
const lines = src.split(/\r?\n/);
const seen = new Map();
const errors = [];
let count = 0;

const rowRe = /^\s*\["([^"]+)",\s*(.*)\],?\s*$/;
for (let i = 0; i < lines.length; i++) {
  const m = rowRe.exec(lines[i]);
  if (!m) continue;
  count++;
  const key = m[1];
  if (seen.has(key)) errors.push(`дубль ключа "${key}": строки ${seen.get(key)} и ${i + 1}`);
  else seen.set(key, i + 1);
  const rest = m[2];
  const cols = [];
  let cur = "", inStr = false, esc = false;
  for (const ch of rest) {
    if (esc) { cur += ch; esc = false; continue; }
    if (ch === "\\") { cur += ch; esc = true; continue; }
    if (ch === '"') { inStr = !inStr; if (!inStr) { cols.push(cur); cur = ""; } continue; }
    if (inStr) cur += ch;
  }
  if (inStr || cols.length < 5) errors.push(`строка ${i + 1} (${key}): ожидается 5 колонок, найдено ${cols.length}`);
}

if (errors.length) {
  console.error(`i18n: найдено ошибок: ${errors.length}`);
  for (const e of errors.slice(0, 30)) console.error(" - " + e);
  process.exit(1);
}
console.log(`i18n OK: ${count} ключей, дублей и битых строк нет.`);
