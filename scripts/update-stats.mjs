import { writeFile } from "node:fs/promises";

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
  const response = await fetch(`${apiBase}${path}`, { headers });
  if (!response.ok) {
    throw new Error(`GitHub API request failed (${response.status}): ${path}`);
  }
  return response.json();
}

const repositoryPromise = fetchJson(`/repos/${owner}/${repo}`);
const releasesPromise = (async () => {
  const allReleases = [];
  for (let page = 1; ; page += 1) {
    const releases = await fetchJson(`/repos/${owner}/${repo}/releases?per_page=100&page=${page}`);
    allReleases.push(...releases);
    if (releases.length < 100) {
      return allReleases;
    }
  }
})();
const [repository, releases] = await Promise.all([repositoryPromise, releasesPromise]);

const publishedReleases = releases
  .filter((release) => !release.draft)
  .map((release) => ({
    tag: release.tag_name,
    name: release.name || release.tag_name,
    downloads: release.assets.reduce((total, asset) => total + asset.download_count, 0),
    publishedAt: release.published_at,
  }));

const stats = {
  generatedAt: new Date().toISOString(),
  stars: repository.stargazers_count,
  forks: repository.forks_count,
  releaseCount: publishedReleases.length,
  latestRelease: publishedReleases[0]?.tag ?? null,
  totalDownloads: publishedReleases.reduce((total, release) => total + release.downloads, 0),
  releases: publishedReleases.slice(0, 8),
};

await writeFile(new URL("../site/stats.json", import.meta.url), `${JSON.stringify(stats, null, 2)}\n`);
console.log(`Updated stats for ${owner}/${repo} at ${stats.generatedAt}`);
