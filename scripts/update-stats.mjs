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

const [repository, releases, languages] = await Promise.all([
  fetchJson(`/repos/${owner}/${repo}`),
  fetchAllReleases(),
  fetchJson(`/repos/${owner}/${repo}/languages`),
]);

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
};

const dir = new URL("../site/", import.meta.url);
await mkdir(dir, { recursive: true });
await writeFile(new URL("stats.json", dir), JSON.stringify(stats, null, 2) + "\n");
console.log(`stats.json updated: ${stats.releaseCount} releases, ${stats.totalDownloads} downloads, latest ${stats.latestRelease?.tag || "-"}`);
