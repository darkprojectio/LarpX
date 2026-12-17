// Собирает публичную статистику репозитория LarpX для сайта GitHub Pages.
// Запуск: GITHUB_TOKEN=... node scripts/update-stats.mjs
import { writeFile, mkdir } from "node:fs/promises";

const owner = "sunsetcomp";
const repo = "LarpX";
const apiBase = "https://api.github.com";
const token = process.env.GITHUB_TOKEN;
const headers = {
  Accept: "application/vnd.github+json",
  "User-Agent": "LarpX-stats-dashboard",
  "X-GitHub-Api-Version": "2022-11-28",
  ...(token ? { Authorization: `Bearer ${token}` } : {}),
};

async function fetchJson(path) {
  const res = await fetch(`${apiBase}${path}`, { headers });
  if (!res.ok) throw new Error(`GitHub API ${res.status}: ${path}`);
  return res.json();
}

async function fetchAllReleases() {
  const all = [];
  for (let page = 1; page <= 10; page++) {
    const list = await fetchJson(`/repos/${owner}/${repo}/releases?per_page=100&page=${page}`);
    all.push(...list);
    if (list.length < 100) break;
  }
  return all;
}

async function fetchText(url) {
  try {
    const res = await fetch(url, { headers: { "User-Agent": "LarpX-stats-dashboard" } });
    if (!res.ok) return "";
    return await res.text();
  } catch {
    return "";
  }
}

function dayKey(ts) {
  return String(Math.floor(ts / 86400));
}

// Публичная телеметрия из textdb.online (те же ключи, что пишет лаунчер): анонимные агрегаты.
function parseDay(text) {
  try {
    const m = JSON.parse((text || "").trim());
    if (!m || typeof m !== "object") return null;
    return m;
  } catch {
    return null;
  }
}

async function fetchTelemetry(days = 14) {
  const base = Math.floor(Date.now() / 1000);
  const keys = [];
  for (let i = days - 1; i >= 0; i--) keys.push(dayKey(base - i * 86400));
  const docs = await Promise.all(keys.map((k) => fetchText(`https://textdb.online/larpx_telemetry_v1_${k}`).then(parseDay)));
  const users = new Set();
  const versions = {};
  const platforms = {};
  const events = {};
  const runners = {};
  const perDay = [];
  const installSet = new Set();
  let opens = 0;
  const hours = [];
  docs.forEach((doc, i) => {
    if (!doc) { perDay.push({ date: "", users: 0, newInstalls: 0 }); return; }
    const seen = doc.seen && typeof doc.seen === "object" ? doc.seen : {};
    const ids = Object.keys(seen);
    ids.forEach((id) => users.add(id));
    const pv = doc.pv || {};
    ids.filter((id) => seen[id] && seen[id].i).forEach((id) => installSet.add(id));
    opens += Number(pv.opens || 0);
    perDay.push({ date: "", users: ids.length, newInstalls: Number(pv.installs || 0) });
    for (const [k, v] of Object.entries(pv)) {
      if (k.startsWith("v|")) versions[k.slice(2)] = (versions[k.slice(2)] || 0) + Number(v || 0);
      else if (k.startsWith("os|")) platforms[k.slice(3)] = (platforms[k.slice(3)] || 0) + Number(v || 0);
    }
    for (const [k, v] of Object.entries(doc.ev || {})) events[k] = (events[k] || 0) + Number(v || 0);
    for (const [k, v] of Object.entries(doc.rv || {})) {
      const name = k.split("|")[0];
      runners[name] = (runners[name] || 0) + Number(v || 0);
    }
    for (const [hk, hv] of Object.entries(doc.hours || {})) {
      const h = Number(String(hk).replace(/^h/, "")) || 0;
      hours.push({ d: (base - (days - 1 - i) * 86400) / 86400 | 0, h, n: Number((hv && hv.n) || 0) });
    }
  });
  const toList = (obj) => Object.entries(obj).map(([k, n]) => ({ k, n })).sort((a, b) => b.n - a.n);
  return {
    totalUnique: users.size,
    installs: installSet.size,
    opens,
    perDay,
    versions: toList(versions),
    platforms: toList(platforms),
    events: toList(events),
    runners: toList(runners),
    onlineHours: hours.sort((a, b) => (a.d - b.d) || (a.h - b.h)).slice(-24),
    days,
    available: docs.some(Boolean),
  };
}

const [repository, releases, languages, contributors, commitActivity] = await Promise.all([
  fetchJson(`/repos/${owner}/${repo}`),
  fetchAllReleases(),
  fetchJson(`/repos/${owner}/${repo}/languages`),
  fetchJson(`/repos/${owner}/${repo}/contributors?per_page=100`).catch(() => []),
  fetchJson(`/repos/${owner}/${repo}/stats/commit_activity`).catch(() => null),
]);

const telemetry = await fetchTelemetry(14);

const published = releases
  .filter((r) => !r.draft)
  .sort((a, b) => new Date(b.published_at || b.created_at) - new Date(a.published_at || a.created_at));

const mapped = published.map((r) => {
  const assets = (r.assets || []).map((a) => ({
    name: a.name,
    downloads: a.download_count || 0,
    sizeMb: Math.round(((a.size || 0) / 1048576) * 10) / 10,
  }));
  return {
    tag: r.tag_name,
    name: r.name || r.tag_name,
    url: r.html_url,
    downloads: assets.reduce((s, a) => s + a.downloads, 0),
    assetsCount: assets.length,
    assets,
    publishedAt: r.published_at,
    prerelease: !!r.prerelease,
  };
});

const langTotal = Object.values(languages).reduce((s, v) => s + v, 0) || 1;
const langList = Object.entries(languages)
  .map(([name, bytes]) => ({ name, bytes, pct: Math.round((bytes / langTotal) * 1000) / 10 }))
  .sort((a, b) => b.bytes - a.bytes);

const latest = mapped[0] || null;
const stats = {
  generatedAt: new Date().toISOString(),
  repo: {
    fullName: repository.full_name,
    description: repository.description || "",
    htmlUrl: repository.html_url,
    stars: repository.stargazers_count,
    forks: repository.forks_count,
    watchers: repository.subscribers_count ?? repository.watchers_count ?? 0,
    openIssues: repository.open_issues_count,
    sizeKb: repository.size,
    defaultBranch: repository.default_branch,
    license: repository.license?.spdx_id || repository.license?.name || null,
    createdAt: repository.created_at,
    pushedAt: repository.pushed_at,
  },
  releaseCount: mapped.length,
  latestRelease: latest,
  totalDownloads: mapped.reduce((s, r) => s + r.downloads, 0),
  totalAssets: mapped.reduce((s, r) => s + r.assetsCount, 0),
  releases: mapped.slice(0, 30),
  languages: langList,
  stableRelease: mapped.find((r) => !r.prerelease) || latest,
  contributors: (Array.isArray(contributors) ? contributors : [])
    .map((c) => ({ login: c.login, avatar: c.avatar_url, contributions: c.contributions || 0 }))
    .slice(0, 12),
  commitActivity: Array.isArray(commitActivity)
    ? commitActivity.slice(-12).map((w) => ({ week: w.week, total: w.total }))
    : [],
  telemetry,
};

const dir = new URL("../site/", import.meta.url);
await mkdir(dir, { recursive: true });
await writeFile(new URL("stats.json", dir), JSON.stringify(stats, null, 2) + "\n");
console.log(`stats.json updated: ${stats.releaseCount} releases, ${stats.totalDownloads} downloads, latest ${stats.latestRelease?.tag || "-"}`);
